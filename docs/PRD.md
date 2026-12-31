# 星耀控制中心（XingyaoControlCenter）R38 产品需求文档

> 版本：R38 · Phase 1 交付物
> 目标平台：**macOS 26.0+ 独占**（不再兼容 macOS 14/15）
> 设计依据：`REDESIGN-RESEARCH.md` 全部结论；实测证据见 §2
> 实现路线：**方案 B · AppKit 主壳 + 自绘图表 + 保留已实测音频/权限链路**
> 关联文档：`docs/architecture.md`、`docs/api.yaml`

---

## 1. 产品定位与用户

### 1.1 产品定位

星耀专机（MacBookPro16,2 SMBIOS + AMD Ryzen 7 H 255 / Radeon 780M，非 Apple Silicon，配套 `PhxBringup.kext`）的常驻菜单栏控制中心。负责：整机功耗与健康的**可信读数**、电源/显示/视频/网络/平台策略配置、音频 DSP 控制与本机管理员授权写入。

### 1.2 目标用户

| 用户画像 | 核心诉求 | 关键场景 |
|---|---|---|
| 星耀专机主力使用者（技术型，关注续航与发热） | 知道「现在整机到底耗多少电」「读数可信吗」「为什么掉电快」 | 电池外出办公、接电高负载、对比预设前后的真实功耗 |
| 系统调优/排障者 | 查看 SMU/GFXOFF/S0i3/VCN 分项与驱动诊断，下发策略并确认生效 | 功耗异常定位、DRR 确认、充电上限、授权策略 |
| 音频使用者 | 扬声器/音效/FIR 引擎控制，要求现有已实测链路零回归 | 切换预设、调节音量、旁通/恢复引擎 |

### 1.3 本次重做的第一优先级

**解决运行时功耗读取接口「精度差、读取频率低、读数偏高且不准」的问题，并在避免持续刷新造成额外耗电的前提下提升有效采样频率与稳定性。**

---

## 2. 问题证据（实测与代码审计）

### 2.1 功耗读数偏高且不准——核心证据

| 证据 | 实测 / 代码位置 | 结论 |
|---|---|---|
| `apuMw == socketMwAvg ≈ 12–15 W` | `debug.phx_pm_apu_mw`、`debug.phx_pm_socket_mw_avg`；驱动 `PhxBringup.cpp:5713-5715` 对应 `AverageSocketPower` / `ApuPower` | SMU 报告的是 **APU/插槽级封装功率**，不含屏幕、SSD、Wi-Fi、风扇等整机负载 |
| 真实整机放电 ≈ 5 W | `AppleSmartBattery` 的 `Voltage × InstantAmperage`（64 位二补码有符号 mA） | EC 电流是唯一可直接观测的**整机**功率来源，偏差约 2–3 倍 |
| `socketMw` 瞬时值 9–30 W 剧烈毛刺 | `PhxBringup.cpp:5712` `m.CurrentSocketPower` → `debug.phx_pm_socket_mw` | 不可作为显示主值，仅可作诊断瞬时量 |
| `Telemetry.liveWatts` 接电时回落到 SMU | `Telemetry.swift:204-208`：仅当 `!battExternal` 且电池功率 ≥0.5 W 才用电池，否则 `return Double(apuMw > 0 ? apuMw : socketMw) / 1000.0` | **直接把 APU 估算当整机 liveWatts 显示**，是「偏高且不准」的代码根因 |
| 电池电流符号处理已有基础但缺完整校验 | `Telemetry.swift:502-505` 用 `int32Value` 处理二补码、`batteryFlow` 有 `abs(battWatts)<300` 门限；但 `battPowerSmoothed` 仅简单 EMA 0.55/0.45、无 Δt、无中值/去抖/饱和校验、接电时清零 | 需升级为完整仲裁与精度模型 |

### 2.2 采样频率低、刷新粗暴

| 证据 | 代码位置 | 结论 |
|---|---|---|
| 全局 2 s Timer 全量刷新 | `Store.swift:145-150`，`Timer.scheduledTimer(withTimeInterval: 2.0)` | 有效采样频率被钉死在 0.5 Hz，与驱动 `gPmMs=250` 的能力不匹配 |
| 主线程同步 `sound.poll()` | `Store.swift:143,147` | 每 2 s 在主线程枚举音频设备、逐设备属性读取与文件探测（数十次 IPC） |
| 15 个 `@Published` 全量广播 | `Store.swift:103-138,175-197` | 所有视图同频重算，菜单栏、弹窗、主窗无按域订阅 |
| 每次 `collect()` 约 120+ 次内核/文件/IORegistry 访问 | `Telemetry.swift:252-429`、`PowerLab.swift:14-33`（48 sysctlInt + 6 sysctlString + 5 文件读） | 后台常驻功耗与主线程卡顿双重隐患 |
| 驱动真实能力 | `PhxBringup.cpp:270,5817-5845`：`gPmMs=250`，GFXOFF 空闲且 `busy==0` 时自动降为 `500 ms`；`debug.phx_pm_updates` 单调递增计数 | 驱动侧高频数据**已经存在**，瓶颈在控制中心的读取策略 |
| 电池 EC 更新节奏 | `AppleSmartBattery` Voltage / InstantAmperage / ExternalConnected / IsCharging 约 1 Hz；IORegistry 读取零 root、低开销 | 高频功率通道上限约 1 Hz 真实新样本，需以「新样本到达」而非「定时盲读」驱动 |

### 2.3 视觉与体验问题

沿用 `REDESIGN-RESEARCH.md` §1 P0-1..P0-7、P1-1..P1-9、P2-1..P2-2 全部结论：首屏信息堆叠、IA 归属混乱、三端同指标格式化/色标不统一、反馈渠道分裂、单巨型 Store 全量扇出、主线程同步 IO、隐式导航、双视觉体系与 AA 对比度不达标、图表纵轴静默伸缩、44pt 命中区不足、无 XCTest 覆盖。

---

## 3. 用户需求（Functional Requirements）

### FR-01 权威整机功率与数据源仲裁（P0）

1. 电池供电时，整机实时功率以 `AppleSmartBattery` 的 `Voltage × 带符号 InstantAmperage` 为**权威源**，单位 mW→W，遵循唯一格式化器 `%.1f W`。
2. 必须完成：64 位二补码有符号解析（`int32Value`/`int64Value`，正确处理 `18446744073709548xxx` 形态）、电压/电流合理区间校验、`abs(P) > 300 W` 丢弃、饱和值/哨兵值拒绝、充放电方向判定、基于真实单调时钟 Δt 的平滑与异常值抑制。
3. 驱动 SMU 指标（`debug.phx_pm_apu_mw`、`socket_mw_avg`、`core_mw_avg`、`vdd_mw`、`soc_mw`、`socket_mw`）**仅作为 APU/SoC/GPU 分项趋势与诊断**，界面标注「估算」；**禁止把 `apuMw` 直接作为整机 `liveWatts` 显示**。
4. 提供 `powerAuthority` 仲裁与回退策略，分别处理电池供电、接电充电、接电未充电但电池补电、接电电池静置四种场景；接电时明确区分「电池充电功率」与「系统负载」，无直接测量能力时提供经校准的估算或明确标注不可观测，不得伪造权威值。
5. 采用 `debug.phx_pm_updates` 单调计数与 `debug.phx_pm_ms` 做驱动新鲜度门控，驱动停更/睡眠恢复后立即失效旧值。

### FR-02 低耗电自适应采样引擎（P0，核心创新）

1. **分层采样**：高频功率通道（250–500 ms，仅窗口可见/弹窗展开时激活，并受 EC 约 1 Hz 真实新样本约束）；中频驱动分项（1–2 s）；低频静态诊断（8–12 s 或事件驱动）。
2. **事件驱动唤醒**：`IOServiceAddInterestNotification(AppleSmartBattery)`、`IOPMPowerSource` 通知（`kIOPSNotifyPowerSource` / `kIOPSNotifyTimeRemaining`）、`NSWorkspace` 睡眠/唤醒、窗口可见性与活跃屏状态；无界面可见时降为「事件驱动 + ≥10 s 极低频」或完全暂停高频采样。
3. **采样与主线程彻底解耦**：专用低优先级串行队列，批量采集后按域合并发布，去除 2 s 全量 `@Published` 扇出；菜单栏文本不变时 **零 AppKit 重绘**。
4. 睡眠/唤醒、`gPmMs` 动态变化、驱动 `pmPaused` 均需在状态机中显式处理，避免唤醒后沿用旧样本。

### FR-03 macOS 26+ 全新 AppKit 主壳与自绘图表（P0）

1. `NSWindow` + `NSSplitViewController` + `NSGlassEffectView` / `NSGlassEffectContainerView` + `CAShapeLayer` 自绘图表；SwiftUI 仅承载保留的音频与权限子页。
2. **仅面向 macOS 26+**：`Package.swift` `platforms: [.macOS("26.0")]`、`scripts/build.sh` 生成 `Info.plist` 的 `LSMinimumSystemVersion = 26.0`；代码中不保留 `@available(macOS 14.2, *)` 或任何旧系统降级分支。
3. 遵循调研报告锁定视觉规范：三层 IA 去重、单一主色 amber、唯一格式化器、AA 对比度、44pt 命中区、无 emoji 状态（SF Symbol + 文案）、图表固定 Y 量程与阈值线。

### FR-04 三层 IA 与显式路由（P0）

- 总览仅回答「整机状态 + 我要去哪」：三读数（整机功率 / 温度 / 电量）+ 健康摘要 Pill + 3 个核心预设 + 域跳转；移除 12 格明细与重复 ArcGauge。
- 子页按域归属：功率/GFXOFF/电池 → 电源；AUX 亮度/零拷贝 → 显示；VCN → 视频硬解；Wi-Fi → 网络；体检/授权/菜单栏样式/诊断归档 → 系统；域内固定「读数区在上、策略配置区在下」。
- Coordinator + `enum Section` 显式路由；弹窗→主窗深链；窗口复用不重建 root，保留导航状态。

### FR-05 统一写入状态机（P0）

- 所有写入统一串行 `OperationQueue` + 显式状态机 `idle / pending / authorizing / confirmed / failed`；全局绑定 `busy` 到按钮禁用与进度。
- 授权/DRR 最长 300 s 等待期 UI 全可交互并提供取消入口；统一内联状态行，仅高风险确认保留 `NSAlert`；零静默吞点击。

### FR-06 保留链路边界（P0，禁止重写）

| 链路 | 保留文件 | 仅允许 |
|---|---|---|
| 音频 HAL / DSP | `SpeakerController.swift`、`AudioHAL.swift`、`Sources/XYDSP/XYDSP.mm` | 接口适配、后台队列解耦（把 `sound.poll()` 移出主线程） |
| 管理员授权 | `LocalAdmin.swift`、`ControlBridge.swift` | 接口适配、状态机对接；不改 `.command` 授权与白名单校验逻辑 |
| DRR 确认 | `DRRConfirmation.swift`、`Store.swift:241-289` | 状态机对接、轮询移出主线程 |

### FR-07 图表与三端一致性（P1）

- 图表组件统一：固定 Y 量程、阈值虚线+文字标签、`−80s / −40s / 现在` 时间刻度、图例色块+文字；主窗与弹窗同指标同色（功率 amber）、同单位（`%.1f W`）、同精度。
- 菜单栏 22pt/11pt 等宽数字 + 状态圆点符号；弹窗功率卡上方独立可点击健康状态条（44pt 命中）；音频行双行显示引擎状态。

### FR-08 无障碍与动态类型（P1）

- Dynamic Type 6 档字号映射、标签 `numberOfLines = 0`、取消中文 `minimumScaleFactor` 压缩、所有可点控件命中区 ≥ 44×44 pt、状态禁止仅靠颜色、滑块具备 adjustable/label 语义、多屏 HUD 跟随活动屏。

---

## 4. 非功能需求与量化指标

### 4.1 功耗精度与采样指标（本次验收核心）

| 指标 | 现状 | 目标 |
|---|---|---|
| 电池供电整机功率误差（对比 EC 真值与 `powermetrics` 交叉验证） | 用 SMU 时偏高 2–3 倍 | 稳态 **≤ ±5%**（或 ≤ ±0.3 W 取大者），禁止把 apuMw 当整机 |
| 接电整机负载 | apuMw 直接冒充，偏高约 2–3 倍 | 明确 `powerAuthority`；无直接测量时必须标注「估算/不可观测」，校准估算稳态误差 ≤ ±20% |
| 有效采样频率（窗口可见） | 0.5 Hz（2 s 全量） | 功率通道目标 **2–4 Hz 有效新样本**（受 EC ~1 Hz 与驱动 250/500 ms 约束，去抖后输出 ≤2 Hz 稳健值）；驱动分项 0.5–1 Hz；静态诊断 0.08–0.125 Hz |
| 有效采样频率（无界面可见） | 0.5 Hz 恒定全量 | **≤ 0.1 Hz**（≥10 s）或纯事件驱动；高频通道完全暂停 |
| 菜单栏重绘次数 | 每 2 s 潜在重绘 | 文本/布局/toolTip 未变化时 **0 次 AppKit 重绘** |
| 状态翻转抖动 | 无迟滞 | 充放电/接电状态翻转需连续 N 样本 + 迟滞门限，≥ 2 s 稳定 |

### 4.2 性能预算（780M / 120Hz 内屏，冷启动 10 次 P95）

| 指标 | 预算 |
|---|---|
| 首屏可见 | ≤ 500 ms |
| 主线程单次 block | ≤ 8 ms，无 > 50 ms 卡顿 |
| 进程 CPU（无界面可见，稳态 30 min） | 总 CPU ≤ **1.5%**，主线程 ≤ **0.3%** |
| 进程 CPU（窗口可见，分层采样） | 总 CPU ≤ **3%**，主线程 ≤ **1%** |
| 30 min 内存增长 | < 5 MB |
| 滚动 / 切页 / 滑块 | ≥ 60 fps（120 Hz 丢帧 < 5%） |

### 4.3 平台与工程约束

- 仅 macOS 26.0+；`Package.swift` 与 `Info.plist LSMinimumSystemVersion` 同步为 `26.0`。
- 无 `IOReport` / `AppleSMC PSTR` 主路径（本机无 `libIOReport.dylib`）；数据源以协议化抽象预留扩展，主机实现限定为 `AppleSmartBattery + IOKit 电源通知 + phx 驱动 sysctl`。
- 新增 XCTest `testTarget`，覆盖 L1/L2/L3 验收。

---

## 5. 验收标准

### L1 · 格式化与仲裁纯函数测试

- `BatteryPowerCodec` 逐字断言：二补码 `18446744073709548000` 类输入 → 负电流；`abs(P)>300 W` 丢弃；`Voltage=0` / `InstantAmperage=Int32.min` / 饱和哨兵丢弃；正负号与充放电方向判定。
- `PowerAuthorityArbiter` 表驱动断言：电池放电、接电充电、接电电池补电、接电电池静置、EC 失效、驱动停更（`phx_pm_updates` 不增长）六种场景的仲裁结果与回退顺序。
- `UniqueFormatter` 逐字断言：菜单栏 title/tooltip、弹窗、主窗的 `%.1f W`、`%d °C`、`%d%%`、`±%.1f W`、`%d MHz`、`%d Hz` 完全一致；状态标志无 emoji。

### L2 · 快照与视觉规范测试

- 扩展 `SnapshotRenderer` 覆盖主窗/弹窗/音频浅深两态截图。
- 断言文字对比度 ≥ 4.5:1（AA）；所有可点控件命中区 ≥ 44×44 pt；图表 Y 量程固定且含阈值线；主窗与弹窗同指标同色同格式。
- macOS 26 glass 材质渲染回退检查（窗口与弹窗不出现渲染异常或过度模糊层叠）。

### L3 · 采样功耗与精度基线

- 在真实星耀专机上用 `powermetrics` 与电池电流做交叉验证：电池供电稳态 30 min，退出控制中心进程前后对比，确认控制中心自身附加功耗 ≤ 0.15 W（无界面可见时）。
- 采样日志断言：窗口可见时高频通道运行且 EC 新样本命中率、驱动新鲜度、无界面可见时高频通道暂停、睡眠/唤醒后状态机正确复位。
- `powermetrics`/电池电流 vs UI 显示值误差满足 §4.1；SMU 分项与整机功率严格分离标注。

### 性能回归

按 §4.2 预算采集 10 次冷启动 P95 与 30 min 常驻曲线，主线程 block 采样无 > 50 ms 尖峰。

---

## 6. 范围边界与 macOS 26+ 独占声明

### 6.1 独占声明

**本产品 R38 起仅支持 macOS 26.0 及以上版本，明确不兼容 macOS 14 / 15。**
- `Package.swift`: `platforms: [.macOS("26.0")]`
- `scripts/build.sh` 生成的 `Info.plist`: `<key>LSMinimumSystemVersion</key><string>26.0</string>`
- 全量使用 macOS 26 新 API（`NSGlassEffectView`、`NSGlassEffectContainerView`、`IOPMPowerSource` 等），不保留 `@available(macOS 14.2, *)` 或任何旧系统降级路径。

### 6.2 不做的事（Out of Scope）

- 不重写音频 HAL / `XYDSP.mm` / `SpeakerController` 内部逻辑，不重写 `LocalAdmin` / `ControlBridge` 授权与白名单机制，不重写 `DRRConfirmation` 判定算法。
- 不引入 Mac Catalyst / UIKit。
- 不引入 `IOReport` / `AppleSMC PSTR` 作为主路径（本机无 `libIOReport.dylib`；仅保留协议化扩展点）。
- 不修改 `PhxBringup.kext` 驱动源码；供电仲裁完全在用户态完成。
- 不新增云端、账号、遥测上报；全部数据本机处理。

---

## 7. 依赖与风险

| 风险 | 影响 | 缓解 |
|---|---|---|
| 接电时 EC 无法直接测得整机负载 | 接电场景无法给出权威整机瓦数 | 明确 `powerAuthority` 与「估算」标识；用电池放电稳态窗口拟合校准系数 k，并标注置信度 |
| EC 电流约 1 Hz 更新，无法真正达到 250 ms 新样本 | 高频通道存在重复样本 | 以单调 Δt + `InstantAmperage` 变化检测判定「有效新样本」，输出去抖曲线而非伪造高频 |
| 自适应采样状态机与窗口/弹窗可见性耦合出错 | 界面隐藏时仍高频采样，违背低耗电目标 | 事件驱动 + 状态机单测 + L3 常驻功耗基线回归 |
| SwiftUI 保留页与 AppKit 主壳状态双向同步 | 重复刷新或状态撕裂 | 单一 `TelemetrySnapshot` 值类型按域发布，SwiftUI 页只订阅所属域 |
| `NSGlassEffectView` 多层叠加渲染开销 | 120 Hz 内屏掉帧 | 用 `NSGlassEffectContainerView` 合并同类玻璃视图，禁止多层 blur/glow |
