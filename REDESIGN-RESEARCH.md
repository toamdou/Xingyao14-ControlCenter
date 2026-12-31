# 星耀控制中心前端 · 重做前调研报告

> 调研对象：`~/Desktop/780mmetal/XingyaoControlCenter`（R37，SwiftUI + SwiftPM，24 个 Swift 文件约 7039 行，含 `XYDSP.mm`）
> 调研方式：视觉设计 / 体验设计 / 前端工程三阶段只读代码审计；**未修改任何代码**
> 用户目标：高性能、原生 Swift/UIKit 架构、美观高级

---

## 0. 结论摘要

现有控制中心功能覆盖完整，但前端呈现典型的「能力不断叠加、界面未同步重构」状态：**首屏把总览做成了全部子页的明细堆叠**，视觉权重与指标语义失焦；**一套全局 Store 每 2 秒全量广播 + 主线程同步采集/IPC**，在 780M/120Hz 内屏上存在渲染与响应隐患；**两代组件体系与 R54/R55 版本后缀混编**，可维护性持续下降。

技术选型需先澄清：这是 macOS 14.2 菜单栏程序（`Package.swift:6`、`main.swift:1` AppKit/NSApplication、`scripts/build.sh:55` LSUIElement=true）。用户所说「原生 Swift/UIKit」在 macOS 上应落地为 **AppKit + Swift**（NSWindow / NSSplitViewController / NSCollectionView Diffable / CAShapeLayer）；Mac Catalyst 对 NSStatusItem、IORegistry、`dlopen` 私有框架与原生无障碍支持差，不建议。

**核心建议**：以「三层 IA 去重 + 单一视觉规范 + 采集与状态分层 + 显式导航」为重做主线，架构上优先 **方案 B（混合过渡：AppKit 主窗与自绘图表 + 保留已实测音频/权限链路）**，若预算充足且明确追求性能与视觉上限则直接选 **方案 C（全量 AppKit + MVVM）**。

---

## 1. 问题清单（按严重程度 × 影响范围）

标记：`[视]` 视觉 / `[体]` 体验 / `[工]` 工程；影响范围：首屏、全应用、菜单栏、弹窗、特定页。

### P0 · 阻断重做质量，必须优先解决

| # | 问题与具体表现 | 证据 | 影响范围 |
|---|---|---|---|
| P0-1 `[视][体]` | **首屏信息堆叠、无主次收敛**：Hero 卡内同时塞入 44pt 主数字、电量条、4 个 88pt ArcGauge；紧接 2 张曲线卡、12 格读数、8 个快捷块；7 种强调色、6 处大数值同时争夺焦点 | `Dashboard.swift:28-79,95-118,122-147,151-180`；`Theme.swift:338-383` | 首屏 |
| P0-2 `[体]` | **IA 归属混乱、模块边界不清**：侧栏 8 页，总览「关键读数」12 格却横跨功率/温度/GPU/电池、显示、VCN、Wi-Fi 共 5 个域；快捷操作再给 4 个页面入口，与侧栏重复且漏掉 video/network/settings，用户无法判断该看哪一页 | `ControlCenterView.swift:4-12`；`Dashboard.swift:130-143,166-176` | 首屏 / 全应用 |
| P0-3 `[视][体]` | **三端同指标语义、单位、色标、格式化器不统一**：`liveWatts` 出现 6 次（弹窗 mint vs 主窗 amber）；`gfxTemp` 出现 4 次且 `°C`/`°` 混用；功率 `W`/`mW` 混用；菜单栏 `%.1fW`、`M`、`°` 与 tooltip `%.1f W`、`MHz`、`°C` 不一致；告警仅 ⛔/⚠️ emoji；弹窗音效取枚举下标 `names[mode+1]`，未体现引擎暂停/自动旁通 | `Dashboard.swift:14,17,40,68,71,130-132`；`Cards.swift:327,332`；`ControlCenterView.swift:338,416,418,433`；`StatusBarController.swift:70-96`；`SpeakerController.swift:162-178` | 菜单栏 / 弹窗 / 首屏 |
| P0-4 `[体][工]` | **反馈渠道分裂 + 异步等待不可理解 + 静默吞点击**：3.2s 自动消失 Toast、模态 NSAlert、confirmationDialog 并存；管理员授权走 `.command` 终端轮询最长 300s、DRR 确认最长 300s，期间无进行中态与取消入口；`busy` / `drrRequest` 置位后直接 `return`，相关按钮未 disabled、无进度提示 | `Store.swift:132,201-209,212,241-277,305,324-332`；`ControlBridge.swift:167-185`；`LocalAdmin.swift:35-43`；`DRRConfirmation.swift:20,26`；`Cards.swift:220-263,539-562` | 全应用 |
| P0-5 `[工]` | **单巨型 Store + 全量 `@Published` 扇出**：15 个 `@Published`，每 2s 在主线程一次写入 telemetry/board54/powerHistory/tempHistory/healthItems/worstLevel 等并旁路改写 features55/history54/care54；所有 `@ObservedObject var store` 视图全量重算，无 Equatable 分区与按域订阅 | `Store.swift:103-138,145-150,175-197`；`Cards.swift:180,348,497,578,638,684`；`Dashboard.swift:5` | 全应用 |
| P0-6 `[工]` | **主线程同步采集、CoreAudio IPC 与文件 IO**：`sound.poll()` 每 2s 直接在主线程执行，内部枚举全部音频设备并逐设备属性读取（数十次 IPC + `fileExists`）；`followPanel()` 主线程调 `CGDisplayCopyDisplayMode` 与文件探测；视图 `body` 内同步读盘；授权路径含主线程 `NSAppleScript` 同步弹窗与 `DispatchQueue.main.sync` | `Store.swift:143,147,230-238`；`SpeakerController.swift:109-180`；`AudioHAL.swift:815-864`；`Cards.swift:186-188,437-440`；`Control55.swift:127`；`ControlBridge.swift:167-185` | 全应用 / 交互响应 |
| P0-7 `[体][工]` | **隐式导航 + 窗口重建丢状态**：Dashboard 通过 NotificationCenter 广播 `.xingyaoSelectSection`，弹窗再经 `DispatchQueue.main.async` 转发，无路由归属/深链/返回；每次 `openMainWindow` 新建 `NSHostingController` root，`@State selection` 回到 `.dashboard` | `Dashboard.swift:169,175`；`ControlCenterView.swift:96-100,112-114,398-401`；`StatusBarController.swift:151-152,177-183` | 全应用 / 弹窗→主窗 |

### P1 · 显著影响观感、可读性与长期演进

| # | 问题与具体表现 | 证据 | 影响范围 |
|---|---|---|---|
| P1-1 `[视][工]` | **两套并行视觉语言 + 版本后缀技术债**：`SurfaceCard`（静态渐变 + 渐变描边、刻意无阴影）与 `AudioSurfaceCard`（`.controlBackgroundColor` + 0.5pt 发丝线 + 轻阴影，更接近 System Settings）并存；`Board54/Features55/History54/PanelCare54/Platform54/Control55/Extras55` 混编；`SpeakerCard` 1427 / `AudioHAL` 1132 / `Cards` 776 行，无 ViewModel 分层 | `Theme.swift:150-186`；`SpeakerCard.swift:3-30`；`Platform54.swift:4,32,57`；`Control55.swift:6,29` | 全应用 |
| P1-2 `[视]` | **文字对比度不达 AA、双模式边界弱**：`textTertiary` 浅色约 2.6:1、深色约 3.5:1，却承载 10–10.5pt 标签；浅色卡片白@0.86 叠近白底、描边 0.10→0.04；`AudioThinSlider` 白色旋钮浅色下仅靠阴影区分 | `Theme.swift:46,60-63,238,291`；`Dashboard.swift:105-106`；`SpeakerCard.swift:154` | 全应用 |
| P1-3 `[视][体]` | **图表缺刻度与可比性、指标重复且精度丢失**：Sparkline 无 Y 轴、阈值线、时间轴；`ceiling = max(25, max×1.12)` 纵轴静默伸缩使趋势不可比；副标题「最近 80 秒」未绑定图形；同功率序列主窗 amber、弹窗 mint；AUX 亮度整数除法丢精度 | `Charts.swift:10-21,24-59`；`Dashboard.swift:13,16,138`；`ControlCenterView.swift:418`；`Platform54.swift:72-75` | 首屏 / 电源页 / 显示页 |
| P1-4 `[工]` | **渲染开销集中在渐变与全量重算**：首屏 4 个 ArcGauge 的 AngularGradient+trim+rotationEffect、3 层 RadialGradient 背景、每 tick 重算 40 个 CGPoint + 3 Path + 2 Gradient；12 格 `LazyVGrid` 无懒加载收益；`minimumScaleFactor` 多处压缩中文；`combineLatest` 每 tick 触发后靠字符串去重兜底 | `Charts.swift:10-59`；`Theme.swift:103-115,338-383`；`Dashboard.swift:129`；`Cards.swift:40,71,122,129`；`StatusBarController.swift:56-64,92-97` | 首屏 / 菜单栏 |
| P1-5 `[体]` | **2 秒全量刷新 + 隐性自动切刷新率**：全量 `@Published` 使所有读数同频跳动、叠加文字缩放易误读误点；`followPanel()` 按「5 秒内有输入」自动切 120/60Hz，与手动 60/120Hz 冲突且无解释 | `Store.swift:145-150,187-196,230-238`；`Cards.swift:377-382` | 全应用 |
| P1-6 `[体]` | **入口分散、命名不一致**：性能预设 4 处入口且名称各异（节能/均衡/性能、超级续航/智能均衡/满血性能、基础策略、续航/安静/均衡/性能/自适应）；「退出」3 处、「隐藏主界面」2 处；网络状态按钮重复且只弹 toast | `ControlCenterView.swift:424-426`；`Dashboard.swift:157-164`；`Cards.swift:201-208,566,715,721`；`Platform54.swift:66-68`；`StatusBarController.swift:27` | 首屏 / 弹窗 / 电源 / 平台 |
| P1-7 `[体]` | **固定尺寸挤压与长文本截断**：主窗 1040×700（最小 940×600）、侧栏 226、弹窗 364×454 均固定，内容无最大宽度；窄屏 7 个 32pt 音频页签靠 `minimumScaleFactor(0.75)` 压缩；PageHeader 副标题 `lineLimit(1)` | `StatusBarController.swift:155-167`；`ControlCenterView.swift:107,151,192-195,440`；`SpeakerCard.swift:258-268` | 主窗 / 弹窗 / 音频页 |
| P1-8 `[体]` | **高风险操作确认策略不一致 + 诊断信息过载**：音效恢复默认/暂停引擎有确认，但「清除全部映射」「退出控制中心」无确认；CLPC 退出手动 EPP 仅写在副标题；PowerCard 配置与实时曲线同卡，PowerLabCard 单卡 20+ 行 sysctl 原始读数与策略 Chip 混排 | `SpeakerCard.swift:312-314,1028-1032,1145`；`ControlCenterView.swift:365`；`PowerLab.swift:72,71-112`；`Cards.swift:322-334`；`Platform54.swift:64-94` | 音频 / 电源 / 平台 |
| P1-9 `[工]` | **启动与轮询成本偏高**：`main.swift` 首帧前同步构造 Store（4 个 NSWorkspace 观察器、dlopen 私有框架）并立即 `sound.poll()` + `refresh()`；打开弹窗/主窗又各触发一次；每 2s 后台 `collect()` 约 120+ 次内核/文件/IORegistry/CoreWLAN 访问（PowerLab 48 sysctlInt + 6 sysctlString + 5 文件读；Telemetry 42 sysctlInt + 10 sysctlString + 6 `ControlBridge.read` + IORegistry + getifaddrs×2） | `main.swift:11-15`；`PanelCare54.swift:14`；`StatusBarController.swift:124,172`；`PowerLab.swift:14-33`；`Telemetry.swift:252-429,454-525` | 首屏加载 / 后台 CPU |

### P2 · 体验打磨与工程规范

| # | 问题与具体表现 | 证据 | 影响范围 |
|---|---|---|---|
| P2-1 `[体]` | **无障碍与键盘可用性不足**：硬编码 9.5–12.5pt 不响应 Dynamic Type；侧栏行 38pt、Chip 32pt、页签 32pt 低于 44pt 热区；`AudioThinSlider` 仅设 accessibilityValue，无 adjustable/label 增量语义；状态仅靠颜色；右键菜单无 keyEquivalent；HUD 固定 `NSScreen.main`，多显示器不跟随活动屏 | `Cards.swift:40,71,168`；`SpeakerCard.swift:137-175,263-264`；`Cards.swift:452-456`；`StatusBarController.swift:23`；`Control55.swift:37,43` | 全应用 / 音频 / 多屏 |
| P2-2 `[工]` | **测试与桥接边界薄弱**：`Package.swift` 仅一个 executableTarget、无 XCTest；`Tests/{DRR,Offline,Speaker}/main.swift` 为独立 precondition 桩验证，未覆盖 Store 并发/视图/性能；`XYDSP.mm` 未纳入 Package.swift、`AudioHAL.swift:759` 已标注 legacy；`BrandMark` 每次 body 调 `NSImage(named:)`；AppIcon.icns 1.1MB | `Package.swift:10-17`；`Tests/Offline/main.swift:3-19`；`Sources/XYDSP/XYDSP.mm`；`Theme.swift:128` | 全应用 / 可维护性 |

---

## 2. 「信息堆叠 / 边界不清 / 体验杂乱」的具体归因

1. **信息堆叠**：总览承担了「整机健康 + 功率/温度/充电 + GPU/GFXOFF + 显示送显 + 视频硬解 + Wi-Fi + 场景操作」七类信息，且同一 `liveWatts` 以 44pt 主数字、ArcGauge、曲线右上当前值、12 格读数、侧栏、弹窗六种形态重复出现；`gfxTemp` 同样在主数字、ArcGauge、曲线、读数格重复。
2. **模块边界不清**：12 格「关键读数」与 8 个子页的读数区没有归属关系；电源域内「预设配置」与「实时曲线」同卡（`Cards.swift:322-334`）；平台页单页叠加档位、风扇 Canvas、键盘灯、静态保护、Extras55、容量历史、PCIe（`Platform54.swift:64-94`）。
3. **体验杂乱**：两个视觉组件体系、20 档字号、12 种圆角、7 种强调色、4 处预设入口、3 处退出入口；navigation 靠 NotificationCenter 隐式广播、反馈靠 Toast/Alert/终端轮询三条链路，导致「点了没反应」「不知道在等什么」「不知道去哪看」。

---

## 3. 重做目标

| 维度 | 目标 |
|---|---|
| 信息架构 | 三层去重：总览只回答「整机状态 + 我要去哪」，子页按域收敛「读数在上、配置在下」 |
| 视觉 | 单一主色 + 中性层级、原生材质基线、6 档字号、唯一色标与格式化器、浅/深 AA 达标、美观高级且克制 |
| 交互 | 显式路由 + 统一写入状态机（idle/pending/authorizing/confirmed/failed），零静默吞点击，44pt 热区与 Dynamic Type |
| 性能 | 采集与主线程解耦、按域定点订阅、图表 CAShapeLayer 自绘、首屏 ≤500ms、交互 ≥60fps |
| 工程 | 单一组件基线、MVVM + 协议化采集、XCTest 与三端一致性快照/性能基线 |

---

## 4. 关键改进方向（可直接作为设计/工程约束）

### 4.1 信息架构三层去重
- **总览**：仅保留「整机三读数（功率 / 温度 / 电量）+ 健康摘要 Pill + 3 个核心预设 + 域跳转」；删除 12 格明细与重复 ArcGauge。
- **子页按域归属**：功率 / GFXOFF / 电池 → 电源；AUX 亮度 / 零拷贝 → 显示；VCN → 视频硬解；Wi-Fi → 网络；体检 / 授权 / 菜单栏样式 / 诊断归档 → 系统。域内固定「读数区在上、策略配置区在下」。
- **导航**：主窗 `NSSplitViewController`（侧栏 + 详情 `NSNavigationController` 语义），弹窗为独立精简快速操作页；以 Coordinator + `enum Section` 显式路由替代 NotificationCenter，窗口复用不重建 root。

### 4.2 视觉规范锁定（Phase 1 × Phase 2 联合基线）
- **原则 1–4**：单一主色 + 中性层级；统一到 `AudioSurfaceCard` 基线（`.controlBackgroundColor` + 0.5pt 发丝线 + 轻阴影，radius 19 / padding 20），去除主窗静态渐变与三色 glow；字号收敛为 6 档；一数一主表达。
- **原则 5｜跨端同指标同语义**：颜色只编码「指标类别」或「健康状态」之一，状态必配符号。
- **唯一色标**：品牌/功率 = amber（浅 `#9A4F06` / 深 `#FFB454`）；温度 = sky（`#1667C4` / `#6BB8FF`，从 coral 改以避开 error 撞色）；电量 = mint（仅充电态）；频率/EPP = 中性；状态 ok `#0B6E5F/#5EEAD4`、warn `#B8440B/#FF9A62`、error `#B4233B/#FF7A85`（禁裸 `Color.orange`）。文字三档 AA：`#161B26@0.94` / `#4A5568` / `#5C6678`；深色 `#FFFFFF@0.94` / `#A8B2C4` / `#8A94A8`。
- **唯一格式化器**：功率 `%.1f W`（mW 先换算）、温度 `%d °C`、电量 `%d%%`、电流 `±%.1f W`、频率 `%d MHz`、刷新率 `%d Hz`；健康＝SF Symbol＋文案（禁 emoji）。
- **字号 → Dynamic Type 映射**：11→.caption2、12→.caption1、13→.footnote、16→.callout、22→.title2、40→.largeTitle(40pt 基准)；密集读数/图表上限 .extraLarge、正文块上限 .accessibilityMedium；标签 `numberOfLines=0`，取消中文 `minimumScaleFactor` 压缩；所有可点控件命中区 ≥44×44pt（视觉表面可保持 32pt 胶囊 + 透明命中区）。
- **三端组件**：菜单栏 22pt/11pt 等宽数字 + 状态圆点符号；弹窗原生材质 + radius14 + 12pt + 0.5pt 发丝线 + 功率改 amber，健康入口改为**功率卡上方独立可点击状态条**（44pt 命中、radius10、tint@0.08 + 0.5pt hairline + 状态圆点 + `worstLevel.symbol` +「体检中／x/y 正常」+ chevron，点击跳 `.health`，不塞进 364pt 首行 header）；音频行改双行显示「引擎已暂停 / 原声旁通 / FIR 生效 / FIR 未加载」。
- **图表**：固定 Y 量程与阈值线（虚线＋文字标签）、补 −80s/−40s/现在时间刻度、图例色块＋文字，抽为单一可复用图表组件。

### 4.3 交互与状态管理
- 单一采集层 + 按域拆分的 Observable/ViewModel（整机摘要、电源、显示、音频、网络、系统），定点订阅替代全量 `@Published`。
- 所有写入统一串行 `OperationQueue` + 显式状态机，全局绑定 `busy` 到按钮禁用与进度；成功/失败统一为可撤销内联状态行，保留 NSAlert 仅用于高风险确认；授权/DRR 等待期 UI 全可交互并提供取消。
- 隐性 `followPanel()` 改为可见策略开关或明确提示；多屏 HUD 跟随活动屏。

### 4.4 分层测试与验收
- **L1**：共享 formatter 纯函数逐字断言（覆盖菜单栏 title/tooltip、弹窗与主窗；NSStatusItem 属 AppKit，无法被 ImageRenderer 截图）。
- **L2**：扩展 `SnapshotRenderer` 覆盖主窗/弹窗/音频浅深两态截图，并断言文字对比度 ≥4.5:1、命中区 ≥44pt。
- **性能基线**（780M/120Hz 内屏，冷启动 10 次 P95）：首屏可见 ≤500ms；主线程单次 block ≤8ms、无 >50ms 卡顿；2s 轮询主线程 CPU ≤2%、后台 ≤3%、总 CPU ≤5%、30min 内存增长 <5MB；滚动/切页/滑块 ≥60fps（120Hz 丢帧 <5%）；菜单栏文本不变时 0 次 AppKit 重绘。

---

## 5. 可选方案对比与优先级建议

### 5.1 三方案五维对比

| 维度 | A · SwiftUI 分层重构 | B · 混合架构（推荐过渡） | C · 全量原生 AppKit + Swift |
|---|---|---|---|
| 做法 | 保留 SwiftUI，拆分 Store、统一组件与图表 | AppKit 主窗框架 + CAShapeLayer 自绘首屏/图表，保留已实测音频/权限 SwiftUI 页 | NSWindow / NSSplitViewController / NSCollectionView Diffable / CAShapeLayer 全量重写，MVVM + 协议化采集 |
| 性能 | 中：仍受 SwiftUI diff / GeometryReader 约束 | 高：首屏与图表自绘，主线程 IO 解耦 | 最高：定点订阅、diffable、主线程绘制 <3ms |
| 开发成本 | 低（约 2–3 周） | 中（约 4–6 周） | 高（约 8–12 周，SpeakerCard 1427 行需重写） |
| 迁移风险 | 低 | 中（需明确 SwiftUI/AppKit 桥接与状态统一） | 高（音频 HAL、管理员授权、DRR 链路需完整回归） |
| 视觉上限 | 中高（可执行锁定规范） | 高（原生控件 + 自绘图表） | 最高（hairline/阴影/44pt 命中精确可控） |
| 可维护性 | 好 | 中（依赖边界约束） | 最好（MVVM + 协议化采集） |

> 注：Mac Catalyst 虽能用 UIKit，但对 `NSStatusItem`、IORegistry、`dlopen` 私有框架、原生外观与无障碍支持差，合成与体积开销更高，**不推荐**。三者均兼容上述视觉与体验锁定规范；需避免引入多层模糊/发光（`Theme.swift:7-8,184-185` 已针对 780M 规避）。

**推荐**：若希望「低风险快速改善观感」选 A；若希望兼顾性能、交付节奏与音频/权限链路稳定，选 **B**；若明确以「高性能 + 原生架构 + 美观高级」为长期目标且预算充足，直接选 **C**（本次用户目标下与 C 最契合，B 为稳妥落地路径）。

### 5.2 优先级路线

- **P0（基础，不可跳过）**：采集与主线程解耦、按域拆分 Observable/定点订阅、显式导航与窗口状态保持、写入状态机消除静默吞点击、三端格式化器与唯一色标落地。
- **P1（体验与观感）**：总览三层去重与 12 格读数按域迁移、统一组件基线与 6 档字号、固定 Y 量程自绘图表、44pt 命中区与 Dynamic Type、预设/退出入口收敛、高风险操作统一确认。
- **P2（工程与打磨）**：补 XCTest 与 L1/L2 三层一致性验收、清理 R54/R55 后缀与 `XYDSP.mm` 桥接边界、响应式尺寸类与多屏 HUD、性能基线回归。
