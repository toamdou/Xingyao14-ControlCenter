# 星耀控制中心 R38 系统架构设计

> 版本：R38 · Phase 1 交付物
> 关联：`docs/PRD.md`、`docs/api.yaml`、`REDESIGN-RESEARCH.md`
> 目标机：macOS 26.7.6 / SDK 26.5 / MacBookPro16,2 SMBIOS + Ryzen 7 H 255 + Radeon 780M / `PhxBringup.kext`

---

## 0. 技术栈选定（强制声明）

| 层 | 选定技术 | 说明 |
|---|---|---|
| 平台 | **macOS 26.0+ 独占** | `Package.swift` `platforms: [.macOS("26.0")]`；`Info.plist` `LSMinimumSystemVersion = 26.0`；不保留 14.2 兼容分支与 `@available(macOS 14.2, *)` 降级代码 |
| 语言 / 构建 | Swift 5.9+ / SwiftPM / SDK 26.5，含 Objective-C++ 桥接 `XYDSP.mm` | 沿用现有工程组织，新增 XCTest `testTarget` |
| 主壳 UI | **AppKit**（`NSApplication`、`NSStatusItem`、`NSPopover`、`NSWindow`、`NSSplitViewController`、`NSGlassEffectView`、`NSGlassEffectContainerView`、`NSAlert`） | 方案 B：主壳与首屏/图表全部 AppKit 原生 |
| 图表 | **Core Animation `CAShapeLayer` 自绘**（路径仅在数据发布时更新，无持续 display-link 循环） | 固定 Y 量程、阈值虚线、时间刻度 |
| 保留子页 | **SwiftUI**（`NSHostingController` 承载音频与权限子页） | 仅做域级 ViewModel 适配，不改 `SpeakerController` / `AudioHAL` / `XYDSP.mm` / `LocalAdmin` / `ControlBridge` 实现 |
| 采集与仲裁 | Swift 值类型 + 专用低优先级串行 `DispatchQueue`（`qos: .utility` / `.background`）+ `Combine` 按域发布；`mach_absolute_time()` 单调时钟 | 彻底移出主线程，取代全局 2 s 全量 `@Published` 扇出 |
| 数据源 | `AppleSmartBattery` IORegistry + `IOPMPowerSource` / `IOServiceAddInterestNotification` + `debug.phx_pm_*` sysctl + `CoreWLAN` + 白名单文件 | **无 `IOReport` / `AppleSMC PSTR` 主路径**（本机无 `libIOReport.dylib`）；仅保留协议化扩展点 |
| 写入 | 单一串行 `OperationQueue` + `ControlBridge` 白名单 + `LocalAdmin` / `DRRConfirmation` 原链路 | 显式状态机，主线程零同步 IO |

**结论**：前端为「AppKit 主壳 + CAShapeLayer 自绘图表 + SwiftUI 保留页桥接」，后端为「事件驱动的协议化分层采集 + 权威功率仲裁引擎」，全栈 macOS 26+ 独占。

---

## 1. 模块分层图

```mermaid
flowchart TB
    subgraph Sources["事件源（内核 / 系统 / 用户）"]
        EC["AppleSmartBattery<br/>Voltage / InstantAmperage / ExternalConnected / IsCharging<br/>~1 Hz"]
        IOPM["IOPMPowerSource 通知<br/>kIOPSNotifyPowerSource / kIOPSNotifyTimeRemaining"]
        IOReg["IOServiceAddInterestNotification<br/>AppleSmartBattery / PhxAMDFB"]
        KEXT["PhxBringup.kext sysctl<br/>phx_pm_* / phx_pm_updates / phx_pm_ms"]
        SYS["NSWorkspace 睡眠唤醒 / 窗口可见 / 活跃屏"]
        CTL["/Users/Shared/gpu/ctl 白名单 + CoreWLAN + 文件"]
    end

    subgraph Capture["采集层（专用低优先级串行队列，零主线程 IO）"]
        PROTO["PowerSourceProtocol（可扩展数据源协议）<br/>MacBatteryECProbe · PhxDriverProbe · StaticDiagnosticsProbe"]
        EVT["EventWakeBus<br/>IOKit 通知 + NSWorkspace + 可见性"]
        CLOCK["MonotonicClock<br/>mach_absolute_time / Δt 校验"]
    end

    subgraph Arbitration["功率仲裁与精度层（纯函数，L1 可测）"]
        CODEC["BatteryPowerCodec<br/>二补码 / 饱和 / 300W 门限 / 方向判定"]
        FILTER["RobustSmoother<br/>median3 + Δt-EMA + 迟滞"]
        CAL["SmuCalibrator<br/>电池放电稳态窗口拟合系数 k"]
        ARB["PowerAuthorityArbiter<br/>powerAuthority 仲裁与回退"]
    end

    subgraph Engine["自适应采样引擎"]
        FSM["SamplingStateMachine<br/>suspended / eventDriven / visibleActive / visibleIdle / waking / writeFollowUp"]
        CH["分层通道 P0 250-500ms · P1 1-2s · P2 8-12s · P3 写入回读"]
    end

    subgraph Model["领域模型与按域发布"]
        SNAP["TelemetrySnapshot（不可变值类型）<br/>PowerDomain / DriverDomain / DisplayDomain / VideoDomain / NetworkDomain / SystemDomain / HealthDomain"]
        PUB["DomainPublisher（Equatable + removeDuplicates）<br/>取代 15 个 @Published 全量扇出"]
        CMDBUS["CommandBus（串行 OperationQueue）<br/>WriteState: idle/pending/authorizing/confirmed/failed"]
    end

    subgraph UI["AppKit 主壳（macOS 26+）"]
        BAR["StatusBarController<br/>NSStatusItem · 文本不变零重绘"]
        POP["NSPopover · NSGlassEffectContainerView"]
        WIN["NSWindow + NSSplitViewController<br/>NSGlassEffectView / ContainerView"]
        CHART["CAShapeLayer 自绘图表<br/>固定 Y 量程 / 阈值线 / 时间刻度"]
        NAV["SectionCoordinator 显式路由"]
        FMT["UniqueFormatter + XYThemeTokens<br/>单一 amber 主色 / AA / 44pt / SF Symbol"]
        BRIDGE["SwiftUIHostBridge（NSHostingController）"]
    end

    subgraph Retained["保留链路（不重写，仅适配）"]
        AUDIO["SpeakerController / AudioHAL / XYDSP.mm"]
        ADMIN["LocalAdmin / ControlBridge / DRRConfirmation"]
    end

    EC --> PROTO
    KEXT --> PROTO
    CTL --> PROTO
    IOPM --> EVT
    IOReg --> EVT
    SYS --> EVT
    EVT --> FSM
    PROTO --> CH
    FSM --> CH
    CH --> CLOCK --> CODEC --> FILTER --> CAL --> ARB
    CH --> SNAP
    ARB --> SNAP
    SNAP --> PUB
    PUB --> BAR
    PUB --> POP
    PUB --> WIN
    PUB --> CHART
    PUB --> BRIDGE
    NAV --> WIN
    NAV --> POP
    FMT --> BAR & POP & WIN & CHART
    BAR --> NAV
    CMDBUS --> ADMIN
    BRIDGE --> AUDIO
    BRIDGE --> CMDBUS
```

---

## 2. 数据源仲裁与精度数学模型

### 2.1 事实基线

| 数据源 | 物理含义 | 实测特征 | 允许用途 |
|---|---|---|---|
| `AppleSmartBattery`: `Voltage` × `InstantAmperage` | EC 测得的**电池端口**电压(mV) × 带符号电流(mA) | ≈ 5 W 真实整机放电；约 1 Hz 更新；IORegistry 零 root、低开销 | 电池供电时**整机功率权威源**；接电时**电池充/放电功率权威源** |
| `debug.phx_pm_socket_mw_avg` / `phx_pm_apu_mw` | SMU 13.0.4 `AverageSocketPower` / `ApuPower`，APU 封装级 | ≈ 12–15 W，与 EC 真值偏差 2–3 倍；不含屏幕/SSD/Wi-Fi/风扇 | APU/SoC/GPU 分项趋势与诊断，**必须标注「估算」** |
| `debug.phx_pm_socket_mw` | `CurrentSocketPower` 瞬时值 | 9–30 W 剧烈毛刺 | 仅诊断，禁止直接显示 |
| `debug.phx_pm_core_mw_avg` / `vdd_mw` / `soc_mw` | 核心平均 / VDDCR_VDD / VDDCR_SOC 轨功率 | SMU 分项 | 分项趋势与诊断 |
| `debug.phx_pm_updates` / `phx_pm_ms` | SMU 指标表读取单调计数 / 驱动周期（`gPmMs=250`，GFXOFF 空闲自动 500） | 驱动新鲜度判据 | 门控驱动数据有效性 |

驱动侧依据：`PhxBringup.cpp:270, 378, 415, 425-437, 5655-5728, 5817-5845`。`pmStep()` 以 `PHX_SMU_TABLE_SMU_METRICS` 更新 `gPm`；`pmTick()` 在 `gPmGfxoff==1 && gfxOffAllowed && busy==0 && ms<500` 时降为 500 ms，GPU 唤醒立即恢复 250 ms。

### 2.2 电池 EC 精度模型（纯函数 `BatteryPowerCodec`）

**输入解码**：`Voltage`（NSNumber → 整数 mV）、`InstantAmperage`（优先）或 `Amperage`（回退）。
- `InstantAmperage` 在 IORegistry 中常以无符号 64 位二补码呈现（如 `18446744073709548xxx` 表示负电流）。Swift 用 `NSNumber.int32Value` 取低 32 位有符号值（兼容 `Telemetry.swift:504` 已验证做法），或对显式 UInt64 做 `Int64(bitPattern:)` 后校验；**禁止用 `intValue` 直接截断为无符号正值**。
- 有符号约定：`I_mA > 0` = 充电（电流流入电池）；`I_mA < 0` = 放电（电池向系统供电）。

**有效性门控（任一失败即丢弃该样本并返回 `.invalid`）**：

| 门控 | 条件 | 理由 |
|---|---|---|
| 电池在位 | `BatteryInstalled == true` 且 `battPresent` | 无电池时 EC 数据无意义 |
| 电压合理 | `6000 <= V_mV <= 20000` | 排除 0 / 饱和 / 未初始化 |
| 电流饱和 | `I_mA != Int32.min` 且 `raw != 0xFFFFFFFFFFFFFFFF` | 排除哨兵值 |
| 电流量程 | `abs(I_mA) <= 30000` | 30 A 上限 |
| 功率量程 | `abs(P_mW) <= 300000`（300 W） | 与现有 `abs(battWatts) < 300` 一致 |
| 单调时钟 | `Δt = (mach_absolute_time() - last) / timebase`，`80 ms <= Δt <= 5000 ms` | 睡眠/唤醒后 Δt 超界时重置滤波器 |
| 电压突变 | `abs(ΔV_mV) / Δt <= 500 mV/s` | 排除瞬态毛刺 |

**功率计算（mW 精度，展示转 W）**：
```
P_batt_mW   = V_mV * I_mA / 1000          // 带符号；+ 充电，− 放电
P_discharge = max(0, -P_batt_mW) / 1000   // W，电池供电时的整机负载
P_charge    = max(0,  P_batt_mW) / 1000   // W，接电时的充电功率
```

**稳健平滑（限幅 + 中值 + Δt-EMA + 迟滞）**：
1. `median3`：保留最近 3 个有效原始样本，取中位数；若 `|raw − median| > max(1.5 W, 0.4 × median)` 判为尖峰并丢弃。
2. 时间常数指数平滑：`α = 1 − exp(−Δt / τ)`，`P̂ = (1 − α)·P̂_prev + α·P_median`；可见态 `τ = 0.8 s`，隐藏/事件态 `τ = 2.0 s`。Δt 使用真实单调时钟而非固定周期，避免采样间隔变化时产生系统偏差。
3. 状态翻转迟滞：`battExternal`、`battCharging`、充/放电方向翻转需连续 3 个有效样本且 `|P| ≥ 0.5 W`，并满足 ≥ 2.0 s 驻留时间，防止在 0 W 附近抖动。

**有效采样频率定义**：
- **源有效频率**：单位时间内 `InstantAmperage` 相对上次发生变化且通过门控的样本数（EC 约 1 Hz 上限）。
- **显示输出频率**：按域合并发布节流至 ≤ 2 Hz（可见态）；菜单栏文本变化时才触碰 AppKit。
- **驱动分项有效频率**：`phx_pm_updates` 每秒增量，250 ms 驱动周期下为 4 Hz，GFXOFF 空闲 500 ms 下为 2 Hz；UI 侧订阅 1 Hz，不追逐驱动毛刺。

### 2.3 SMU 校准模型（`SmuCalibrator`）

在电池放电稳态窗口拟合 SMU 与真实整机功率的比例：
```
窗口条件: !battExternal && !battCharging && P_batt_mW 有效
          && |dP_discharge/dt| < 0.5 W/s 持续 >= 8 s
          && phx_pm_updates 单调增长 && gfxBusy 与 displayHz 稳定
k_i = P_discharge / (socketMwAvg / 1000)
k   = clamp(median(k_i over recent 20 windows), 0.20, 1.50)
confidence = min(1.0, N_valid_windows / 20)
```
- `k` 以 EWMA 持久化于 `UserDefaults`，重启后保留但需新窗口复核。
- 物理局限：屏幕亮度、外设、Wi-Fi 会改变 `k`，因此**校准后仍是估算**，界面必须显示「估算」标识与置信度；`confidence < 0.3`（有效窗口 < 6）时不允许输出校准估算。
- 校准期间与接电期间均**不得**把 `apuMw` 直接写入 `liveWatts`。

### 2.4 `powerAuthority` 仲裁与回退策略

```
阈值 I_IDLE = 150 mA（约 1.8 W @12 V），用于区分电池静置与充/放电
```

| 优先级 | 条件 | `powerAuthority` | 整机 `liveWatts` | 充电/补电显示 | 说明 |
|---|---|---|---|---|---|
| 1 | 电池在位 + EC 有效 + `!battExternal` + `I < −I_IDLE` | `.batteryEC` | `P_discharge`（权威） | — | 唯一可精确测整机功率的场景 |
| 2 | 电池在位 + EC 有效 + `battExternal` + `I < −I_IDLE` | `.batteryECSupplement` | `nil`（不可观测全量）+ 下限标注 | 电池补电 `P_discharge` | 适配器功率不足，电池在放电；整机负载 ≥ `P_discharge` |
| 3 | 电池在位 + EC 有效 + `battExternal` + `I > +I_IDLE` | `.chargingEC` | `nil` 或 `calibratedSMU`（标注估算） | 充电功率 `P_charge` | 适配器同时供系统+充电，EC 无法分离系统负载；显式并列展示 |
| 4 | 电池在位 + EC 有效 + `battExternal` + `abs(I) ≤ I_IDLE` | `.calibratedSMU`（若 k 有效且驱动新鲜）否则 `.unavailable` | `k × socketMwAvg/1000`（估算）或 `nil` | 接电未充电 | 严禁无标注的 apuMw 直显 |
| 5 | EC 失效（无电池/读数门控失败） | `.calibratedSMU`（若可用）否则 `.unavailable` | 同上，标注「EC 不可用 · 估算」 | — | 回退但不伪称权威 |
| 6 | 驱动停更（见 2.5） | 不影响 EC 权威路径；仅禁用 SMU 分项显示 | — | — | 分项显示「驱动等待中」 |

**UI 语义约束**：`liveWatts` 为权威整机值时以 40pt amber 主数字呈现；当 `powerAuthority` 为估算/不可观测时，主数字位显示 `—` 或带「估算」角标的校准值，SMU 的 `apuMw` 只允许出现在「APU 封装估算」分项行。

### 2.5 驱动新鲜度门控

```
driverFresh = (debug.phx_pm_state == 1)
           && (debug.phx_pm_ms > 0)
           && (phx_pm_updates > lastUpdates)   // 在 max(2*phx_pm_ms, 1500) ms 窗口内
```
- `phx_pm_updates` 不增长（驱动 `pmPaused` / 睡眠 / `pmDead`）→ 置 `driverFresh = false`，冻结并灰显 SMU 分项，不沿用旧值冒充实时。
- 睡眠/唤醒后强制 `invalidateDriverGate()`，等待下一次 `phx_pm_updates` 增长。

---

## 3. 自适应采样引擎与状态机

### 3.1 状态机

```mermaid
stateDiagram-v2
    [*] --> eventDriven: 启动（LSUIElement 无窗口）
    eventDriven --> visibleActive: 弹窗展开 / 主窗可见且活跃
    visibleActive --> visibleIdle: 30s 无输入且窗口仍可见
    visibleIdle --> visibleActive: 用户输入 / 功率突变事件
    visibleActive --> eventDriven: 全部窗口关闭
    visibleIdle --> eventDriven: 全部窗口关闭
    eventDriven --> suspended: 系统睡眠 / 屏幕熄灭 / 会话锁定
    visibleActive --> suspended: 系统睡眠 / 屏幕熄灭
    visibleIdle --> suspended: 系统睡眠 / 屏幕熄灭
    suspended --> waking: NSWorkspace didWake / 屏幕唤醒
    waking --> visibleActive: 有可见窗口
    waking --> eventDriven: 无可见窗口
    eventDriven --> writeFollowUp: CommandBus 写入成功
    visibleActive --> writeFollowUp: CommandBus 写入成功
    writeFollowUp --> visibleActive: 3-5s 回读确认完成（有窗口）
    writeFollowUp --> eventDriven: 3-5s 回读确认完成（无窗口）
```

| 状态 | 触发条件 | 行为 |
|---|---|---|
| `suspended` | 睡眠 / 屏灭 / 锁屏 | **取消所有定时器**，仅保留 IOKit/NSWorkspace 事件监听；零轮询 |
| `waking` | 唤醒事件 | 单调时钟重置、清空 median3/EMA/迟滞历史、驱动新鲜度门控失效、立即执行一轮完整采集，随后转入对应稳态 |
| `eventDriven` | 无可见 UI（常驻默认态） | 高频通道**完全暂停**；≥10 s 极低频保底 + IOKit 电源/电池事件即时唤醒；菜单栏仅事件触发更新 |
| `visibleActive` | 弹窗展开 / 主窗可见且用户活跃 | P0 250–500 ms、P1 1 s、P2 8–12 s；EC 新样本驱动输出 ≤2 Hz |
| `visibleIdle` | 窗口可见但 30 s 无输入 | P0 1000 ms、P1 2 s、P2 12 s；窗内图表继续低频更新 |
| `writeFollowUp` | 任意写入成功/失败 | 3–5 s 高频回读以确认策略生效，随后回落原状态 |

### 3.2 分层通道与调用预算

| 通道 | 内容 | `visibleActive` | `visibleIdle` | `eventDriven` | `suspended` |
|---|---|---|---|---|---|
| P0 高频功率 | `AppleSmartBattery` IORegistry 读 + `IOPS` 状态 + 仲裁 | 250–500 ms（EC ~1 Hz 新样本） | 1000 ms | ≥10 s + 事件 | 暂停 |
| P1 中频驱动 | `phx_pm_apu_mw`、`socket_mw`、`socket_mw_avg`、`core_mw_avg`、`vdd_mw`、`soc_mw`、`gfxclk`、`busy`、`gfx_temp`、`soc_temp`、`throttler`、`state`、`ms`、`updates` | 1000 ms | 2000 ms | ≥10 s | 暂停 |
| P2 低频静态 | `PowerLab` 48 键、Wi-Fi CoreWLAN、充电策略、文件探测、显示模式、健康体检 | 8–12 s | 12 s | 事件触发 / 30 s | 暂停 |
| P3 写入回读 | `ControlBridge` 白名单读回 + DRR/充电确认 | 写入后 3–5 s 突发 | 同 | 同 | 暂停 |

**调用量对比**：现状每 2 s 约 120+ 次 sysctl/文件/IORegistry/CoreWLAN 访问 ≈ **60 次/s**；新架构可见态约 27–35 次/s（下降约 2 倍），无界面可见态 ≤ 3 次/s（下降约 20 倍），睡眠态 0 次/s。

### 3.3 事件驱动唤醒与主线程解耦

- `IOServiceAddInterestNotification(kIOMainPortDefault, "AppleSmartBattery", kIOPropertyMatchKey, ...)` 注册属性变更回调，cb 仅向采样队列投递一次性唤醒信号，不直接读属性。
- `IOPMQueueAdd` + `IOPMPowerSource` 通知 `kIOPSNotifyPowerSource` / `kIOPSNotifyTimeRemaining` 监听供电切换与剩余时间变化。
- `NSWorkspace.shared.notificationCenter` 监听 `willSleepNotification`、`didWakeNotification`、`sessionDidBecomeActiveNotification`；`NSApplication.didBecomeActiveNotification` / `didResignActiveNotification` 与窗口 `isVisible` 联合判定可见性。
- 采样队列：`DispatchQueue(label: "local.xingyao.cc.sampler", qos: .utility, attributes: [.serial])`，使用 `DispatchSourceTimer` 带 `tolerance = 0.2`，队列内批量采集并组装 `TelemetrySnapshot`，仅一次 `DispatchQueue.main.async` 按域合并发布。
- 发布采用 `Combine` `CurrentValueSubject<Domain, Never>` + `.removeDuplicates()`，Equatable 域切片未变化时不触发任何 SwiftUI/AppKit 更新。
- 菜单栏 `StatusBarController.updateTitle` 沿用「先比较再赋值」策略：`button.title`、`imagePosition`、`toolTip` 三者均未变化则 **0 次 AppKit 重绘**。

---

## 4. macOS 26+ 独占 API 清单与用途

> 以下 API 均在 macOS 26.0+ 可用（SDK 26.5 已确认 NSGlassEffectView / NSGlassEffectContainerView 为 `API_AVAILABLE(macos(26.0))`）；工程内**不编写任何旧版本条件分支**。

| API | 类别 | 用途 |
|---|---|---|
| `NSGlassEffectView`（`Style.regular` / `.clear`、`cornerRadius`、`tintColor`） | AppKit · macOS 26 | 主窗侧栏容器、弹窗卡片、健康状态条的原生液态玻璃材质；单一主色 amber 通过 `tintColor` 注入 |
| `NSGlassEffectContainerView`（`spacing`） | AppKit · macOS 26 | 将同层级同类玻璃视图合入容器以合并渲染 pass，避免多层模糊叠加导致 120 Hz 掉帧 |
| `.glassEffect` / glassEffectUnion（SwiftUI · macOS 26） | SwiftUI | 仅用于保留的音频/权限子页中少量玻璃元素，与主壳材质语言一致 |
| `IOPMPowerSource` + `kIOPSNotifyPowerSource` / `kIOPSNotifyTimeRemaining` | IOKit.ps · macOS 26 | 供电来源与剩余时间变化的低开销事件源，驱动自适应状态机 |
| `IOServiceAddInterestNotification` | IOKit | `AppleSmartBattery` 属性变更事件订阅，替代盲目轮询 |
| `IORegistryEntryCreateCFProperties` + `AppleSmartBattery` | IOKit | 零 root 读取电压/带符号瞬时电流/ExternalConnected/IsCharging |
| `mach_absolute_time()` + `mach_timebase_info` | Darwin | 真实单调时钟 Δt，供 EMA 与采样节流 |
| `NSStatusItem` / `NSPopover` / `NSWindow` / `NSSplitViewController` | AppKit | 菜单栏常驻、弹窗、主窗分栏框架（导航栈采用自管理 `SectionCoordinator`，不使用隐式 NotificationCenter 广播） |
| `CAShapeLayer` + `CGPath` | CoreAnimation | 功率/温度曲线自绘，固定 Y 量程、阈值虚线、时间刻度；仅在新样本时更新 path |
| `NSFont.preferredFont(forTextStyle:)` / `monospacedDigitSystemFont` | AppKit | 6 档字号 Dynamic Type 映射与等宽数字 |
| `NSAccessibilityProtocol` | AppKit | 44pt 命中区、状态标签、`adjustable` 滑块语义 |
| `NSWorkspace.notificationCenter` | AppKit | 睡眠/唤醒/会话激活状态机驱动 |

**明确排除**：`@available(macOS 14.2, *)`、旧系统 fallback 视图、`Mac Catalyst`、`IOReport`、`AppleSMC PSTR` 主路径。

---

## 5. AppKit 主壳与 SwiftUI 保留页桥接

### 5.1 主壳结构

- `AppDelegate`（`NSApplicationDelegate`，`.accessory`）：构造 `AppShellCoordinator`、`SamplingEngine`、`CommandBus`；启动即进入 `eventDriven` 而非执行同步 `sound.poll()` + `refresh()`（消除 `main.swift` 首帧前阻塞）。
- `AppShellCoordinator`：持有 `NSStatusItem`、`NSPopover`、`NSWindow`、`NSSplitViewController`，实现 `SectionCoordinator` 显式路由 `enum Section { case overview, power, display, video, network, system, audio, health }`；弹窗→主窗通过 `navigate(.power, from: .popover)` 深链，窗口复用不重建 root。
- `OverviewViewController`（AppKit）：仅三读数（整机功率 / 温度 / 电量）+ 健康摘要 Pill + 3 个核心预设 + 域跳转；根据 `powerAuthority` 显示权威值或「估算」角标。
- `ChartLayerView`（`NSView` + `CAShapeLayer`）：单一可复用图表组件，固定 Y 量程（功率 0–30 W、温度 30–100 °C）、阈值虚线+文字标签、`−80s / −40s / 现在` 刻度、图例色块+文字；主窗与弹窗共享同一 `ChartSpec`，保证同色（amber）同格式（`%.1f W`）。

### 5.2 视觉规范映射（来自 `REDESIGN-RESEARCH.md` §4.2）

| 规范 | 落地 |
|---|---|
| 单一主色 | amber：浅 `#9A4F06` / 深 `#FFB454`；温度 sky `#1667C4` / `#6BB8FF`；电量 mint（仅充电态）；状态 ok/warn/error 使用指定色值，禁裸 `Color.orange` |
| 唯一色标 | 颜色只编码「指标类别」或「健康状态」之一，状态必配 SF Symbol 符号，禁 emoji |
| 唯一格式化器 | `%.1f W`、`%d °C`、`%d%%`、`±%.1f W`、`%d MHz`、`%d Hz`；三端共用 `UniqueFormatter` |
| 字号 | 6 档 Dynamic Type 映射（11→.caption2 … 40→.largeTitle），取消中文 `minimumScaleFactor` |
| 命中区 | 可点控件 ≥ 44×44 pt，视觉表面可为 32 pt 胶囊 + 透明命中区 |
| 对比度 | 文字三档 AA（≥4.5:1），`textTertiary` 从 2.6:1 提升至 ≥4.5:1 |
| 玻璃材质 | `NSGlassEffectContainerView` 合并同类视图，禁止多层 blur/glow |

### 5.3 与 SwiftUI 保留页的桥接

```mermaid
flowchart LR
    SNAP["TelemetrySnapshot<br/>DomainPublisher"] --> AVM["AudioBridgeViewModel<br/>(仅音频域)"]
    SNAP --> PVM["AdminBridgeViewModel<br/>(仅授权/写入域)"]
    AVM --> HOST1["NSHostingController<br/>SpeakerCard / AudioHAL 保留页"]
    PVM --> HOST2["NSHostingController<br/>权限/授权保留页"]
    HOST1 --> CMD["CommandBus<br/>串行 OperationQueue"]
    HOST2 --> CMD
    CMD --> ADMIN["LocalAdmin / ControlBridge / DRRConfirmation<br/>（内部实现不修改）"]
    CMD --> STATE["WriteState 发布<br/>idle/pending/authorizing/confirmed/failed"]
    STATE --> AVM & PVM
    STATE --> SHELL["AppKit 主壳统一进度/禁用/取消"]
```

- **单一数据契约**：`TelemetrySnapshot` 不可变值类型，按域切片（Power / Driver / Display / Video / Network / System / Health）由 `DomainPublisher` 定点发布；SwiftUI 保留页**只订阅自身域**，绝不持有旧 `TelemetryStore`。
- **零主线程同步 IPC**：将 `sound.poll()` 从 `Store.swift:143,147` 主线程移入专用 `.utility` 队列；`ControlBridge.runAdmin` 的 `DispatchQueue.main.sync` 改由 `CommandBus` 在异步授权工作项内调用原 `LocalAdmin` / `NSAppleScript` 链路，不阻塞采样队列。
- **写入状态机**：`CommandBus` 暴露 `submit(WriteCommand) -> Void` 与 `WriteState` 发布；`busy` 统一绑定按钮禁用、进度行与取消入口；DRR 轮询仍使用 `DRRConfirmation.check`，仅调度移出主线程。
- **窗口状态保持**：`NSHostingController` 在 `Section` 切换时复用，不反复重建；关闭主窗时释放 hosting 以停止观察。

---

## 6. 低耗电预算

| 项 | 预算 | 实现手段 |
|---|---|---|
| 无界面可见总 CPU | ≤ 1.5%（主线程 ≤ 0.3%） | `eventDriven` 高频通道暂停，≥10 s 保底 + IOKit 事件；菜单栏文本不变零重绘 |
| 窗口可见总 CPU | ≤ 3%（主线程 ≤ 1%） | P0/P1/P2 分层；按域去重发布；`CAShapeLayer` 仅新样本更新 path；无 display-link 常驻循环 |
| 睡眠态 | 0 轮询 | `suspended` 取消全部定时器，仅事件监听 |
| 附加整机功耗 | ≤ 0.15 W（无界面可见 30 min，对比退出进程） | 上述采样降频 + 合并 IORegistry 读取（一次 `IORegistryEntryCreateCFProperties` 解析全部电池字段，不逐字段查询） |
| 首帧前开销 | 无同步 `sound.poll()` / `refresh()` | `AppDelegate` 异步启动 `SamplingEngine`；主窗/弹窗打开时才构造对应视图 |
| 内存 | 30 min 增长 < 5 MB | 历史序列定长环形缓冲（80 点），快照值类型无闭包捕获泄漏，`popoverDidClose` 释放 hosting |
| 渲染 | 120 Hz 丢帧 < 5% | `NSGlassEffectContainerView` 合并玻璃视图；去除 AngularGradient/RadialGradient 叠加；主线程单次 block ≤ 8 ms |

---

## 7. 迁移步骤与风险

### 7.1 分阶段迁移（每阶段可独立验证）

| 阶段 | 内容 | 验证 |
|---|---|---|
| **Step 0 · 平台抬升** | `Package.swift` → `.macOS("26.0")`；`scripts/build.sh` `LSMinimumSystemVersion` → `26.0`；新增 XCTest target；审计并删除所有 14.2 兼容分支 | 编译通过；`Info.plist` 校验 |
| **Step 1 · 功率正确性（最高优先）** | 实现 `BatteryPowerCodec` / `RobustSmoother` / `SmuCalibrator` / `PowerAuthorityArbiter` 纯函数；改造 `Telemetry.liveWatts` 禁止接电回落 apuMw；新增 `powerAuthority` 与 `apuEstimateWatts` | L1 全绿；电池供电读数与 EC 真值误差 ≤ ±5% |
| **Step 2 · 自适应采样引擎** | 实现 `SamplingStateMachine` + IOKit/NSWorkspace 事件总线 + 分层通道 + 按域 `DomainPublisher`；移除 `Store.swift:145` 全局 2 s Timer 与主线程 `sound.poll()` | L3 采样频率/常驻功耗基线达标 |
| **Step 3 · AppKit 主壳** | `NSWindow` + `NSSplitViewController` + `NSGlassEffectView/ContainerView` + `CAShapeLayer` 图表 + 三层 IA + 显式路由 + `UniqueFormatter`/`XYThemeTokens` | L2 快照、对比度、命中区、AA |
| **Step 4 · 保留页桥接与写入状态机** | `NSHostingController` 承载音频/权限页；`CommandBus` 统一串行写入、`WriteState`、进行中/取消；DRR 确认轮询移出主线程 | 音频与管理员授权链路回归；零静默吞点击 |
| **Step 5 · 性能与工程收尾** | 10 次冷启动 P95、30 min CPU/内存曲线、清理 R54/R55 后缀命名、`XYDSP.mm` 桥接边界确认 | §6 预算全达标 |

### 7.2 风险与缓解

| 风险 | 等级 | 缓解 |
|---|---|---|
| 接电时 EC 无法分离系统负载与充电功率 | 高 | `powerAuthority` 显式区分四场景；充电功率与估算负载并列展示，标注「估算」；校准系数 k 附置信度 |
| EC 约 1 Hz 限制「高频」真实新样本 | 中 | 以「有效新样本频率」为指标，不伪造 250 ms 电池读数；250–500 ms 通道主要用于驱动分项与事件响应 |
| `NSGlassEffectView` 与 `NSGlassEffectContainerView` 叠加渲染开销 | 中 | 容器合并同类玻璃视图；禁止多层 blur/glow；L2 快照与 120 Hz 帧率回归 |
| SwiftUI 保留页与 AppKit 状态不同步 | 中 | 单一 `TelemetrySnapshot` 按域发布 + `removeDuplicates`；禁止保留页直接访问旧 Store |
| 保留的 `ControlBridge.runAdmin` 含主线程 `NSAppleScript` / `DispatchQueue.main.sync` | 中 | 仅改变调用队列边界，不改授权脚本与白名单；`CommandBus` 保证不阻塞采样队列与 UI 事件循环 |
| macOS 26 独占导致旧系统无法运行 | 已接受 | 用户明确要求；`Package.swift` 与 `Info.plist` 双处锁定 26.0，安装脚本给出系统版本提示 |
