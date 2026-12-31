# 星耀控制中心 R38 · 后端技术实现方案

> 版本：R38.0 · Phase 3 交付物
> 关联：`docs/architecture.md`、`docs/api.yaml`、`docs/PRD.md`
> 目标机：macOS 26.0+ 独占 / SDK 26.5 / MacBookPro16,2 SMBIOS + Ryzen 7 H 255 + Radeon 780M / `PhxBringup.kext`
> 实现语言：Swift 5.9+（与现有 SwiftPM 工程同 target 编译），无独立进程、无 HTTP 服务

---

## 0. 技术栈与选型声明

| 维度 | 选型 | 理由 |
|---|---|---|
| 平台 | macOS 26.0+ 独占 | `Package.swift` `platforms: [.macOS("26.0")]`；`Info.plist` `LSMinimumSystemVersion=26.0`；不保留 14.2 分支 |
| 采集并发 | `DispatchQueue(label: "local.xingyao.cc.sampler", qos: .utility, attributes: .serial)` + `DispatchSourceTimer(tolerance: 0.2)` | 主线程零同步 IO；避免 2 s 全量 `@Published` 扇出 |
| 单调时钟 | `mach_absolute_time()` + `mach_timebase_info` | 真实 Δt 供 EMA、有效频率与状态驻留判定，不受 wall-clock 跳变影响 |
| 进程内消息 | Combine `CurrentValueSubject` + `.removeDuplicates()` | 按域（power/driver/display/video/network/system/health）定点发布，未变化零通知 |
| 写入调度 | 单一串行 `OperationQueue`（`maxConcurrentOperationCount=1`） | 消除并发写入与静默吞点击；完整状态机 `idle/pending/authorizing/confirmed/failed/canceled` |
| 数据源驱动 | `IORegistryEntryCreateCFProperties`（单次合并读）、`IOServiceAddInterestNotification`、`notify_register_dispatch(IOPMPowerSource)`、`sysctlbyname`、`NSWorkspace.notificationCenter` | 本机无 `libIOReport.dylib`；**不使用 IOReport / AppleSMC PSTR 主路径** |
| 持久化 / ORM | **无外部数据库、无 ORM**；轻量结构化持久化使用 `UserDefaults`（SMU 校准系数 k 与有效窗口数），其余为进程内存中的值类型快照与定长环形缓冲 | 单用户菜单常驻进程，无需 SQLite/CoreData；避免额外 IO 与线程开销；`api.yaml` 契约全部为进程内接口 |
| 保留链路 | `ControlBridge` / `LocalAdmin` / `DRRConfirmation` / `SpeakerController` 内部实现**不改** | 仅通过 `CommandBus` 与后台队列调整调用边界 |

---

## 1. 核心业务逻辑与流程

### 1.1 权威功率数据流（最高优先级）

```
[AppleSmartBattery IORegistry 单次合并读]
        │  Voltage(mV) / InstantAmperage(64位二补码 mA) / ExternalConnected / IsCharging
        ▼
BatteryPowerCodec.decode(props) -> BatteryReading
        │  门控：present、6000<=V<=20000、I!=Int32.min、饱和 0xFFFFFFFFFFFFFFFF、
        │       |I|<=30000 mA、|P_mW|<=300000 mW
        ▼
RobustSmoother.update(signedWatts, Δt_monotonic, τ=0.8s|2.0s)
        │  median3 → |raw-median|>max(1.5W,0.4*|median|) 尖峰丢弃
        │  α = 1-exp(-Δt/τ); P̂=(1-α)P̂_prev+αP_median
        │  迟滞：external/charging/方向翻转需连续3样本 + |P|>=0.5W + 驻留>=2.0s
        ▼
SmuCalibrator.observe(...)   // 仅电池放电稳态 >=8s、|dP/dt|<0.5W/s、驱动新鲜
        │  k = clamp(median(k_i over 20 windows), 0.20, 1.50)
        │  confidence = min(1, N/20); <0.3 禁止输出校准估算
        ▼
PowerAuthorityArbiter.arbitrate(...) -> PowerArbitration
        │  I_IDLE = 150 mA
        ▼
Telemetry.arbitratedLiveWatts / powerAuthority / powerIsEstimate / powerConfidence
        │  liveWatts 计算属性只读 arbitratedLiveWatts
        │  绝对禁止接电时 return Double(apuMw)/1000
        ▼
UniqueFormatter.powerText(t)  // 不可观测 -> "—"；可观测 -> "%.1f W"
```

**仲裁真值表**（与 `architecture.md` §2.4 完全一致）：

| 条件 | authority | liveWatts | isEstimate |
|---|---|---|---|
| EC 有效 + `!external` + `I < -150` | `.batteryEC` | `max(0, -P̂_batt)` 权威 | false |
| EC 有效 + `external` + `I < -150` | `.batteryECSupplement` | 0（不可观测全量，仅知下限） | false |
| EC 有效 + `external` + `I > +150` | `.chargingEC` | 校准有效且驱动新鲜则 `k*socketMwAvg/1000`，否则 0 | 校准有效时 true |
| EC 有效 + `external` + `|I|<=150` | `.calibratedSMU` / `.unavailable` | `k*socketMwAvg/1000` 或 0 | true / false |
| EC 失效（无电池/门控失败） | `.calibratedSMU` / `.unavailable` | 同上，说明「EC 不可用 · 校准估算」 | true / false |
| 驱动停更 | 不影响 EC 权威路径 | 仅禁用 SMU 分项与校准估算 | — |

`apuEstimateWatts = Double(apuMw)/1000` **只作为分项诊断字段**，永远不进入 `arbitratedLiveWatts`。

### 1.2 驱动新鲜度门控

驱动依据 `PhxBringup.cpp`：`gPmMs=250`（`debug.phx_pm_ms`），GFXOFF 空闲且 `busy==0` 时 `pmTick()` 降频到 500 ms，GPU 唤醒立即恢复 250 ms；`debug.phx_pm_updates` 在 `pmStep()` 内单调自增。

```
driverFresh = (pmState == 1) && (pmMs > 0)
           && (pmUpdates > lastObservedUpdates)
           && (now - lastUpdatesChangeTime <= max(2*pmMs, 1500)/1000)
```
- `invalidateDriverGate()` 在睡眠/唤醒、屏灭/屏亮、首次启动时调用，清空基线，等待下一次 `pmUpdates` 增长后才恢复。
- 驱动停更 → SMU 分项冻结灰显，校准估算禁用，EC 权威路径不受影响。

### 1.3 自适应采样状态机（六态 + 四通道）

```
启动 ──► eventDriven（无可见 UI，高频暂停，>=10 s 保底 + IOKit 事件）
  │  弹窗/主窗可见 ──► visibleActive (P0 400ms / P1 1s / P2 10s)
  │                      │ 30s 无输入 ──► visibleIdle (P0 1s / P1 2s / P2 12s)
  │                      │ 写入完成/失败 ──► writeFollowUp (P3 500ms 回读 3-5s)
  │  睡眠/屏灭/锁屏 ──► suspended（取消全部定时器，零轮询，仅保留事件监听）
  │  唤醒事件 ──► waking（重置单调时钟/滤波器/驱动门控，立即完整采集一轮）
```

事件源回调**只向采样队列投递一次性唤醒信号**（`DispatchSource.makeSignalSource` / `notify_register_dispatch` 直接投递到采样队列），绝不在回调里读 IORegistry/sysctl：
- `IOServiceAddInterestNotification(kIOMainPortDefault, AppleSmartBattery, kIOGeneralInterest, ...)`
- `notify_register_dispatch(kIOPSNotifyPowerSource / kIOPSNotifyTimeRemaining, ...)`
- `NSWorkspace.shared.notificationCenter`：`willSleep`、`didWake`、`sessionDidBecomeActive`、`screenIsLocked`、`screenIsUnlocked`
- `NSApplication.didBecomeActive / didResignActive` + 窗口可见性联合判定

**有效采样频率**（不是盲轮询频率）：
- `ecSampleHz`：滑动 5 s 窗口内 `InstantAmperage` 相对上次发生变化且通过门控的样本数 / 窗口时长（EC 真实上限约 1 Hz）。
- `driverSampleHz`：滑动 5 s 窗口内 `phx_pm_updates` 增量 / 窗口时长（250 ms 周期 ≈ 4 Hz，GFXOFF 500 ms ≈ 2 Hz）。
- `effectiveSampleHz`：当前状态的 P0 输出频率（可见 ≤2 Hz，事件态 ≤0.1 Hz，睡眠 0 Hz）。

### 1.4 写入状态机与取消

```
UI/保留页 ──► CommandBus.submit(WriteCommand)
                 ├─ 串行 OperationQueue（不允许并发写入）
                 ├─ state = .pending → 若需管理员授权则 .authorizing
                 ├─ 调用原 ControlBridge / LocalAdmin / DRRConfirmation（不改内部）
                 ├─ 成功 → .confirmed + 触发 engine.wakeForWrite()（P3 回读 3-5s）
                 ├─ 失败 → .failed（中文内联说明 + 错误码映射）
                 └─ cancel(id) → 置 .canceled、停止 DRR 轮询、抑制后续结果
```
所有写入通过 `onStateChange` 同步 `TelemetryStore.busy`、进度文案与取消入口；`sound.poll()`、DRR 轮询均在 `.utility` 队列执行，主线程零同步 IPC。

---

## 2. 数据模型与"表"详细设计

本工程为进程内单点应用，无外部数据库与 ORM。以下以表结构形式明确**持久化表（UserDefaults）**、**设备数据源表（IORegistry / sysctl 只读）**与**进程内快照/域切片表**，作为数据契约落地依据。

### 2.1 持久化表 `smu_calibration`（UserDefaults key `xySmuCalibration`）

| 字段 | 类型 | 默认值 | 说明 |
|---|---|---|---|
| `k` | Double | 1.0 | 校准系数，`clamp(median(k_i), 0.20, 1.50)`；以 EWMA `0.7*old+0.3*new` 更新 |
| `confidence` | Double | 0.0 | `min(1, validWindowCount/20)`；`<0.3` 禁止输出 `.calibratedSMU` |
| `validWindowCount` | Int | 0 | 有效稳态窗口数（上限 20） |
| `ratios` | [Double] | [] | 最近 20 个窗口的 `P_discharge / (socketMwAvg/1000)` |
| `persistent` | Bool | true | 已写入 UserDefaults，重启后加载并需新窗口复核 |

### 2.2 持久化表 `preferences`（既有 UserDefaults 键，保持兼容）

| 键 | 类型 | 说明 |
|---|---|---|
| `xyGentle` | Bool | 后台应用节能开关 |
| `xyMenuStyle` | String | 菜单栏样式（`StatusBarStyle.rawValue`） |
| `xyPanelPolicy` | String | 刷新率跟随策略 |
| `xyTerminalAuth` | Bool | 终端授权模式（由 `LocalAdmin` 使用，未改动） |
| `showKeys54` | Bool | Fn 键提示开关 |

### 2.3 只读设备源表 `apple_smart_battery_ec`（单次合并 IORegistry 读）

| 字段 | 原始类型 | 解析方式 | 用途 |
|---|---|---|---|
| `Voltage` | NSNumber | `intValue` (mV) | `6000...20000` 门控，功率计算 |
| `InstantAmperage` | NSNumber (uint64 二补码) | `int32Value` / `Int64(bitPattern:)` | 带符号 mA，`>0` 充电 `<0` 放电；禁 `intValue` 截断 |
| `Amperage` | NSNumber | 回退源 | 无 `InstantAmperage` 时使用 |
| `ExternalConnected` | Bool | 直读 | 接电判定（迟滞后） |
| `IsCharging` | Bool | 直读 | 充电判定（迟滞后） |
| `BatteryInstalled` | Bool | 直读 | 电池在位门控 |
| `CurrentCapacity` / `MaxCapacity` | Int | 直读 | `battPct`、`battFullMah` |
| `DesignCapacity` / `CycleCount` | Int | 直读 | `battDesignMah`、`battCycle` |

### 2.4 只读设备源表 `phx_smu_sysctl`（`debug.phx_pm_*`）

| sysctl | Telemetry 字段 | 语义 |
|---|---|---|
| `debug.phx_pm_state` | `pmState` | 1 运行 / 0 未启动 / <0 故障 |
| `debug.phx_pm_ms` | `pmMs` | 驱动周期 250 / GFXOFF 空闲 500 |
| `debug.phx_pm_updates` | `pmUpdates` | 单调计数，新鲜度门控核心 |
| `debug.phx_pm_apu_mw` | `apuMw`、`apuEstimateWatts` | APU 封装估算，**仅分项诊断** |
| `debug.phx_pm_socket_mw_avg` | `socketMwAvg` | 校准参考基线 |
| `debug.phx_pm_socket_mw` | `socketMw` | 瞬时毛刺，仅诊断 |
| `debug.phx_pm_core_mw_avg` / `vdd_mw` / `soc_mw` | `coreMwAvg`、`vddMw`、`socMw` | SMU 分项 |
| `debug.phx_pm_gfxclk` / `busy` / `gfx_temp` / `soc_temp` | `gfxClk` / `gfxBusy` / `gfxTempC` / `socTempC` | GPU 状态与温度 |

### 2.5 进程内快照表 `Telemetry`（保持既有字段全兼容）

| 新增字段 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `arbitratedLiveWatts` | Double | 0 | 仲裁输出；`liveWatts` 计算属性只读此字段 |
| `powerAuthority` | PowerAuthority | `.unavailable` | 五态仲裁结果 |
| `powerIsEstimate` | Bool | false | true 时 UI 必须显示「估算」角标 |
| `powerConfidence` | Double | 0 | 0...1 |
| `calibrationK` | Double | 1 | 当前校准系数 |
| `apuEstimateWatts` | Double | 0 | APU 分项估算 W |
| `battChargeWatts` | Double | 0 | 充电功率 W |
| `driverFresh` | Bool | false | 驱动新鲜度门控 |
| `pmUpdates` / `pmMs` / `vddMw` | Int | 0 | 驱动新增字段 |
| `ecSampleHz` / `driverSampleHz` / `effectiveSampleHz` | Double | 0 | 有效采样频率 |
| `samplingState` | SamplingState | `.eventDriven` | 当前采样状态 |
| `powerExplanation` | String | "" | 面向用户的仲裁说明 |

### 2.6 按域发布切片（`DomainPublisher`，Equatable + `removeDuplicates()`）

| 域 | 切片类型 | 关键字段 |
|---|---|---|
| `power` | `PowerDomain` | `authority, liveWatts, isEstimate, confidence, calibrationK, batteryWatts, chargeWatts, apuEstimateWatts, battPct, battExternal, battCharging, explanation` |
| `driver` | `DriverDomain` | `pmState, pmMs, pmUpdates, driverFresh, apuMw, socketMw, socketMwAvg, coreMwAvg, vddMw, socMw, gfxClk, gfxBusy, gfxTempC, socTempC, throttler, dpmMin, dpmMax, hardMin, softMax` |
| `display` | `DisplayDomain` | `displayW, displayH, displayHz, drrOn, drrDetail, gammaReady, gammaDetail, zcEnabled, zcWaiting, zcPermanent, zcFlips, zcFaults, auxBrightnessMNits, panelEDID` |
| `video` | `VideoDomain` | `vcnUp, mmvm, vcnAv1Cap, vcnHevcBoardId, vcnSubmits, vcnStuck, vcnLostFences, mmvmFault` |
| `network` | `NetworkDomain` | `wifiUp, awdlUp, wifiTxMbps, wifiRssi, wifiChannel, wirelessSummary` |
| `system` | `SystemDomain` | `samplingState, effectiveSampleHz, ecSampleHz, driverSampleHz, powerExplanation, daemonState, chargeLimit, chargeStatusAvailable, lowPowerMode, xyProfile` |
| `health` | `HealthDomain` | `items: [HealthSummary], worstLevel: Int` |
| `summary` | `SummaryDomain` | `powerText, tempText, percentText, authority, isEstimate, worstLevel, samplingState`（菜单栏/总览三读数） |

---

## 3. 核心技术难点与解决方案

### 3.1 64 位二补码电流解析（根因修复）

`InstantAmperage` 在 IORegistry 中以无符号 64 位呈现负电流（如 `18446744073709548xxx`）。旧 `Telemetry.swift:504` 已使用 `NSNumber.int32Value` 取低 32 位有符号值；本方案在 `BatteryPowerCodec.decode` 中进一步区分 `objCType` 为 `Q/q` 的 64 位 NSNumber 与 `Int32.min`/`0xFFFFFFFFFFFFFFFF` 饱和哨兵，**严禁 `intValue` 截断**（会把 −3.6 A 误读为 +1.8e19 A）。

### 3.2 接电时整机功率不可观测的正确表达

实测 `debug.phx_pm_apu_mw ≈ socketMwAvg ≈ 12–15 W` 是 APU 封装级 SMU 估值，不含屏幕/SSD/Wi-Fi；EC 电压×带符号电流实测整机放电约 5 W，二者差 2–3 倍。接电时 EC 只能测得充电电流，无法分离「系统负载」与「充电功率」。因此：
- `.batteryEC` 为唯一权威整机值；
- `.batteryECSupplement` / `.chargingEC` 不伪造权威值，`powerText` 显示「—」或带「估算」角标的校准值；
- 校准系数 `k` 仅在电池放电稳态窗口拟合，`confidence < 0.3` 时禁用；
- `SmuCalibrator` 以 EWMA 持久化于 `UserDefaults`，重启后需新窗口复核。

### 3.3 单调时钟 Δt 与滤波稳定性

固定 2 s 周期下 EMA 会因采样节奏变化产生系统偏差。本方案采用 `RobustSmoother`：`median3` 去尖峰 + `α = 1 - exp(-Δt/τ)`（可见态 τ=0.8 s，隐藏/事件态 τ=2.0 s），Δt 由 `mach_absolute_time()` 计算；`Δt < 80 ms` 或 `> 5000 ms`（睡眠/唤醒）时重置滤波器与迟滞历史。状态翻转要求连续 3 个有效样本、`|P|≥0.5 W` 且驻留 ≥2.0 s。

### 3.4 并发、主线程保护与低耗电

- 采样全部在专用 `.utility` 串行队列执行；IOKit 事件回调仅 `signal` 唤醒源，不读属性。
- `suspended` 取消全部 `DispatchSourceTimer`，仅保留事件监听，睡眠态 0 轮询。
- 按域 `CurrentValueSubject + removeDuplicates()`，未变化不触发 SwiftUI/AppKit 更新；菜单栏文本不变零重绘。
- `sound.poll()` 与 DRR 轮询移出主线程，放到 `.utility` 队列；`ControlBridge.runAdmin` 在 `CommandBus` 的后台串行 OperationQueue 内调用，避免 `DispatchQueue.main.sync` 阻塞 UI 事件循环。

### 3.5 鉴权与写入安全

- `ControlBridge.allowedFiles` / `allowedValues` 白名单不修改，`CommandBus` 仅做参数校验与状态包装。
- 管理员授权通过原 `LocalAdmin`（`.command` 脚本 + `sudo`）或 `NSAppleScript` 链路完成；`CommandBus` 在 `.authorizing` 阶段显示进度与取消入口，最长 300 s 等待期 UI 全可交互。
- 取消语义：标记 `.canceled`、停止 DRR 轮询并抑制结果发布；已弹出的系统授权窗口仍由用户按原链路取消，不修改 `LocalAdmin.swift` 内部实现。

### 3.6 兼容门面策略

`TelemetryStore` 保留全部既有 `@Published` 属性与方法签名，使 7000 行既有 SwiftUI 页面零修改编译；内部将 `@Published telemetry` 扇出节流至 ≤2 Hz，同时向新 AppKit 前端暴露 `engine`、`commandBus`、`domainPublisher`、`setVisible(_:)`、`setUserActive(_:)`、`wakeForWrite()`。

---

## 4. 文件清单与 API 契约

| 文件 | 主要公开类型 / API |
|---|---|
| `backend/PowerCodec.swift` | `PowerAuthority`、`BatteryReading`、`BatteryPowerCodec`、`RobustSmoother`、`SmuCalibrator`、`PowerArbitration`、`PowerAuthorityArbiter.arbitrate(...)`、`UniqueFormatter` |
| `backend/SamplingEngine.swift` | `SamplingState`、`ChannelSchedule`、`MonotonicClock`、`SamplingEngine` |
| `backend/DomainPublisher.swift` | `DomainPublisher` 与 8 个 Equatable 域切片 |
| `backend/CommandBus.swift` | `WriteState`、`WriteCommand`、`CommandReceipt`、`CommandBus` |
| `Sources/XingyaoControlCenter/Telemetry.swift` | `Telemetry` 新增 15 字段 + `liveWatts` 改读仲裁结果；`TelemetryCollector` 合并 IORegistry 读、P0/P1/P2 分层采集、仲裁接入 |
| `Sources/XingyaoControlCenter/Store.swift` | 兼容门面 + `SamplingEngine`/`DomainPublisher`/`CommandBus` 接线 |
| `Package.swift` | macOS 26.0，`path: "."`，`sources` 纳入 `backend/*.swift` 与 `frontend/*.swift` |
| `scripts/build.sh` | `--disable-sandbox`、版本号 `64.3`（R38 架构重构的包版本，接续 64.2）、最低系统 `26.0` |

**关键调用签名**：

```swift
PowerAuthorityArbiter.arbitrate(
    battery: BatteryReading,
    smoothedBatteryWatts: Double,
    socketMwAvg: Int,
    apuMw: Int,
    driverFresh: Bool,
    calibrationK: Double,
    calibrationConfidence: Double
) -> PowerArbitration

domainPublisher.sink(PowerDomain.self) { domain in /* 主线程更新 UI */ }
commandBus.submit(WriteCommand(kind: .ctlWrite, key: "drr", value: "1"))
```

---

## 5. 验证计划

1. **L1 纯函数**：二补码 `18446744073709548000 → 负电流`；饱和哨兵/300 W/电压门控；仲裁六场景表驱动；`UniqueFormatter` 三端逐字一致。
2. **L2 快照**：主窗/弹窗/音频浅深两态，文字对比度 ≥4.5:1、命中区 ≥44pt、单一 amber 主色。
3. **L3 精度与功耗**：电池供电稳态对比 EC 真值误差 ≤±5%；无界面可见 ≥10 s 保底、睡眠 0 轮询；30 min 附加功耗 ≤0.15 W。
4. **编译**：`swift build -c release --disable-sandbox`；`docs/backend-solution.md` 结构完整性检查。
