# 星耀控制中心 R38 · UI 设计规范与 AppKit 组件映射

> 版本：R38 · Phase 2 交付物
> 高保真可交互原型：`docs/prototype/index.html`（单文件自包含，无外部依赖，打开即可评审）
> 关联：`docs/PRD.md`、`docs/architecture.md`、`docs/api.yaml`、`REDESIGN-RESEARCH.md` §2/§3/§4.1/§4.2/§4.3
> 目标平台：**macOS 26.0+ 独占**

---

## 1. 设计原则与 macOS 26+ 独占声明

### 1.1 平台独占

**R38 起仅支持 macOS 26.0+（Tahoe），明确不兼容 macOS 14 / 15。** 全量使用 macOS 26 Liquid Glass API，不存在 `@available(macOS 14.2, *)`、降级视图或「兼容旧系统」提示。

| API | 平台 | 用途 |
|---|---|---|
| `NSGlassEffectView`（`Style.regular` / `.clear`、`cornerRadius`、`tintColor`） | AppKit · macOS 26 | 主窗、弹窗、侧栏、健康状态条的清透折射材质；按当前外观注入动态 tint |
| `NSGlassEffectContainerView`（`spacing`） | AppKit · macOS 26 | 将同层级同类玻璃视图合并进单一渲染容器（弹窗内全部玻璃元素、主窗侧栏 + 标题栏），避免多层模糊叠加 |
| `.glassEffect` / `.glassEffectUnion` | SwiftUI · macOS 26 | 仅用于 SwiftUI 保留页（音频/权限）内少量玻璃元素，与主壳材质语言一致 |
| `IOPMPowerSource` / `IOServiceAddInterestNotification` | IOKit | 事件驱动采样状态机（非 UI，但决定 UI 刷新节奏） |

### 1.2 五条设计原则

1. **单一主色 + 中性层级**：amber 是唯一品牌/功率主色；温度固定 sky；电量 mint 仅充电态；频率/EPP 中性；状态色只编码健康等级。彻底去除 R54/R55 双视觉体系、七色争抢焦点、3 层 RadialGradient 与三色 glow。
2. **三层 IA 去重**：总览只回答「整机状态 + 我要去哪」——三读数（功率 / 温度 / 电量）+ 健康摘要 Pill + 3 核心预设 + 域跳转；删除现有 12 格明细与 4 个 ArcGauge。子页按域归属，固定「读数区在上、策略配置区在下」。
3. **一数一主表达**：同一 `liveWatts` 在菜单栏、弹窗、主窗使用同一 `UniqueFormatter`、同一 amber 色标、同一权威来源角标，不再出现 6 处重复形态。
4. **颜色只编码一个维度**：颜色只编码「指标类别」或「健康状态」之一；所有状态必配 SF Symbol 风格矢量图标 + 文案，禁 emoji，禁止仅靠颜色传达状态。
5. **可信优先于好看**：接电无法测得整机负载时显示 `—` 并说明「仅知下限 / 不可观测」，校准估算必须带「估算」角标与置信度；绝不把 `apuMw` 冒充整机 `liveWatts`。

### 1.3 性能与材质约束（780M / 120 Hz 内屏）

| 约束 | 落地 |
|---|---|
| 玻璃材质合并 | 仅顶层玻璃容器执行**一次** `backdrop-filter: blur(30px) saturate(180%)`（对应 `NSGlassEffectContainerView`）；内层卡片使用半透明实色 + 0.5pt hairline，**零附加模糊 / 零 glow / 零阴影叠加** |
| 静态渐变 | 仅允许一层低对比静态渐变作为辅助（如权威主读数卡 tint@0.10 → transparent），不使用 AngularGradient / RadialGradient 叠加 |
| 图表绘制 | `CAShapeLayer` + `CGPath`，路径仅在数据发布时更新，无 display-link 常驻循环 |
| 菜单栏重绘 | `button.title` / `imagePosition` / `toolTip` 三者均未变化时 **0 次 AppKit 重绘** |
| 主线程 | 单次 block ≤ 8 ms；无 > 50 ms 卡顿；采样与 CoreAudio IPC 全在 `.utility` 串行队列 |
| 资源预算 | 无界面可见 CPU ≤ 1.5%（主线程 ≤ 0.3%）；窗口可见 CPU ≤ 3%（主线程 ≤ 1%）；30 min 内存增长 < 5 MB |

---

## 2. 色彩规范（HEX + 对比度计算表）

### 2.1 色标锁定

| 语义 | 浅色 Aqua HEX | 深色 Aqua HEX | 使用场景 |
|---|---|---|---|
| 品牌 / 功率 | `#9A4F06` | `#FFB454` | 整机功率主数字、功率曲线、菜单栏星耀图标、选中态 |
| 温度 | `#1667C4` | `#6BB8FF` | 温度读数、温度曲线（从 coral 改 sky，避开 error 撞色） |
| 电量（充电态限定） | `#0B6E5F` | `#5EEAD4` | **仅**充电/接电电池功率；电池供电电量使用中性主文字色 |
| 状态 ok | `#0B6E5F` | `#5EEAD4` | `checkmark.circle.fill` + 「正常」 |
| 状态 warn | `#B8440B` | `#FF9A62` | `exclamationmark.triangle.fill` + 「注意」 |
| 状态 error | `#B4233B` | `#FF7A85` | `xmark.octagon.fill` + 「异常」 |
| 主文字 | `#161B26` @0.94 | `#FFFFFF` @0.94 | 标题、主读数 |
| 次文字 | `#4A5568` | `#A8B2C4` | 说明、副标题 |
| 三级文字 | `#5C6678` | `#8A94A8` | 刻度、图例、分组标签（由旧 2.6:1 提升至 ≥4.5:1） |
| 卡片填充 | `#FFFFFF` @0.72 | `#1C212D` @0.64 | 内层卡片（无模糊） |
| 发丝线 hairline | `rgba(15,23,42,0.10)` | `rgba(255,255,255,0.10)` | 0.5pt 边线与分隔 |
| 玻璃 tint | `rgba(255,255,255,0.56)` | `rgba(28,34,48,0.44)` | `NSGlassEffectView.tintColor` 动态值 |
| 玻璃高光边 | `rgba(255,255,255,0.78)` | `rgba(255,255,255,0.22)` | 折射白色高光 |

**禁用**：裸 `Color.orange`、coral 作为温度色、violet 作为第 7 强调色、任何 emoji 状态符号。

### 2.2 对比度计算表（WCAG 2.1，基准表面：浅 `#F7F8FC` / 深 `#1C212D`）

| 文字色 | 浅色对比度 | 深色对比度 | AA 4.5:1 |
|---|---|---|---|
| 主文字 `#161B26` / `#FFFFFF` | 16.23:1 | 16.09:1 | 通过 |
| 次文字 `#4A5568` / `#A8B2C4` | 7.09:1 | 7.53:1 | 通过 |
| 三级文字 `#5C6678` / `#8A94A8` | 5.46:1 | 5.27:1 | 通过 |
| amber `#9A4F06` / `#FFB454` | 5.66:1 | 9.13:1 | 通过 |
| sky `#1667C4` / `#6BB8FF` | 5.25:1 | 7.61:1 | 通过 |
| mint / ok `#0B6E5F` / `#5EEAD4` | 5.80:1 | 10.88:1 | 通过 |
| warn `#B8440B` / `#FF9A62` | 5.11:1 | 7.70:1 | 通过 |
| error `#B4233B` / `#FF7A85` | 6.10:1 | 6.42:1 | 通过 |

> 注：文字透明度仅用于主文字（0.94），其余全部使用不透明 HEX，避免叠在半透明玻璃上跌破 4.5:1。快照测试 `SnapshotRenderer` 需逐 token 断言。

---

## 3. 字体层级、间距与圆角

### 3.1 6 档字号 → Dynamic Type 映射

| 档位 | 字号 | AppKit `NSFont.TextStyle` | 用途 |
|---|---|---|---|
| 1 | 11 pt | `.caption2` | 图表刻度、角标、分组标签、菜单栏辅助 |
| 2 | 12 pt | `.caption1` | 说明、次级读数、弹窗状态条 |
| 3 | 13 pt | `.footnote` | 正文、按钮、侧栏行、卡片标题 |
| 4 | 16 pt | `.callout` | 弹窗主数字单位、强调数值 |
| 5 | 22 pt | `.title2` | 菜单栏等宽数字、页面标题、侧栏实时值 |
| 6 | 40 pt | `.largeTitle`（40pt 基准） | 整机功率主数字（权威值 / 估算值 / `—`） |

- 所有数值统一 `monospacedDigitSystemFont(ofSize:weight:)` / `font-variant-numeric: tabular-nums`。
- 标签 `numberOfLines = 0`，**取消中文 `minimumScaleFactor` 压缩**；密集读数/图表上限 `.extraLarge`，正文块上限 `.accessibilityMedium`。
- 状态图标使用 SF Symbol 风格矢量路径（`checkmark.circle.fill` / `exclamationmark.triangle.fill` / `xmark.octagon.fill`），与文案同行。

### 3.2 间距与圆角

| 令牌 | 值 | 用途 |
|---|---|---|
| 间距栅格 | 4 / 8 / 12 / 16 / 20 / 24 pt | 卡片内边距 20、卡片间距 14–16、控件间距 8–10 |
| 主窗圆角 | 20 pt | `NSWindow.contentView` 连续圆角 |
| 卡片圆角 | 19 pt | 统一 `AudioSurfaceCard` 基线 |
| 弹窗圆角 | 16 pt | `NSPopover` 内容 |
| 控件圆角 | 12 pt | 按钮、预设、读数块 |
| 胶囊 | 999 pt | 状态 Pill、角标 |
| 发丝线 | 0.5 pt | 所有边线、分隔线、图表网格 |

### 3.3 唯一格式化器（三端逐字一致）

| 指标 | 格式 | 示例 |
|---|---|---|
| 整机 / APU / 估算功率 | `%.1f W` | `5.0 W`、`13.8 W`、`—` |
| 温度 | `%d °C` | `44 °C` |
| 电量 | `%d%%` | `79%` |
| 电池充 / 放电 | `±%.1f W` | `+28.4 W`、`-5.0 W` |
| GPU 频率 | `%d MHz` | `2200 MHz` |
| 刷新率 | `%d Hz` | `120 Hz` |

### 3.4 命中区

- **所有可点控件命中区 ≥ 44 × 44 pt**；视觉表面可保持 32 pt 胶囊 + 透明命中区扩展（`NSView.hitTest` / `contentShape` + `padding`）。
- 弹窗健康状态条 44 pt 命中、radius 10；侧栏行 44 pt；预设按钮 44 pt；快捷域行 44 pt；表格行 44 pt；开关 44 pt hit（视觉 46×26）。

---

## 4. 三端信息架构与视觉规范

### 4.1 菜单栏（NSStatusItem）

- 图标：星耀闪电矢量 + 等宽数字 + 状态圆点符号；默认 `5.0 W  79%` + 绿点。
- 提供 5 种可由用户切换的样式（系统页 / 评审控制台）：
  1. `功率 + 电量`：`5.0 W  79% ●`
  2. `功率 + 状态`：`5.0 W  79% · 正常`
  3. `图标 + 状态点`：极简（保留 44pt 命中）
  4. `功率 + 电池`：`5.0 W` + 电池矢量图标
  5. `EC 角标`：带 `EC` / `估算` 微型角标，明确来源
- 状态点颜色：`ok` / `warn` / `error` + `toolTip` 文案，不单独依赖颜色；`unavailable` 时功率位显示 `—`。
- 文本 / 布局 / toolTip 均未变化时不赋值，0 次 AppKit 重绘。

### 4.2 弹窗（NSPopover · 380 pt）

自上而下固定顺序（对应原型 `#popover`）：

1. 品牌头部（星耀图标 + 机型 + 仲裁短标签）
2. **健康状态条**：位于功率卡**上方**独立可点击 44 pt 命中条，`tint@0.08` + 0.5pt hairline + 状态圆点 + `worstLevel.symbol` + 「12/12 项正常 · 体检通过」+ chevron，点击直达 `.health`
3. **功率主卡**：`5.0 W` 40pt amber + 「电池 EC · 实测」来源角标 + 采样频率角标 + 固定 0–30 W 迷你曲线（与功率/温度同色标跨端一致）+ 温度 `44 °C` / 电量 `79%` / 电池 `-5.0 W`
4. **3 个核心预设**：超级续航 / 智能均衡 / 满血性能（44 pt 命中，经写入状态机确认）
5. **快捷域入口**：电源 / 显示 / 音效 / 网络；音频行双行显示「引擎已暂停 / 原声旁通 / FIR 生效 / FIR 未加载」+ 场景副行
6. **打开主界面**：显式深链，关闭弹窗并按入口 Section 路由主窗

### 4.3 主窗（NSWindow + NSSplitViewController）

- 尺寸：建议 980 × 680 pt（最小 860 × 600 pt），内容区最大宽度约束，不固定挤压。
- 左玻璃侧栏 212 pt：8 个 Section，显式路由 `enum Section`，切换仅隐藏/显示详情面板，**不重建 root 与 NSHostingController**。
  - 监控：总览 `overview` / 电源 `power` / 显示 `display` / 视频硬解 `video` / 网络 `network` / 音频 `audio`
  - 系统：系统 `system` / 驱动体检 `health`
- 详情顶部常驻**统一写入状态机内联行**（idle / pending / authorizing / confirmed / failed），等待期 UI 全可交互 + 取消入口；禁止 3.2s Toast 作为唯一反馈。
- 页面头：22pt 标题 + 域归属副标题 + 来源/采样状态 Pill。
- 域内固定「读数区在上、策略配置区在下」：
  - 总览：仅三读数 + 健康摘要 Pill + 3 核心预设 + 域跳转（无 12 格、无 ArcGauge）
  - 电源：权威整机功率主卡 + 固定量程曲线 / APU 封装估算 / 电池充放电 / `powerAuthority` 五态 / 自适应采样表
  - 显示：刷新率、DRR、AUX mNits 精度、零拷贝 / 显示策略
  - 视频硬解：VCN 提交 / 卡死 / AV1 / MMVM / 工作模式
  - 网络：Wi-Fi 速率 / RSSI / 信道 / AWDL / 网络修复
  - 音频：SwiftUI 保留页玻璃容器（详见 §6）
  - 系统：菜单栏 5 样式、浅/深外观、授权状态、写入状态机、诊断归档
  - 驱动体检：驱动新鲜度 + 12 项状态列表（SF Symbol + 文案）

---

## 5. `powerAuthority` 五态与采样状态的 UI 表达规则

### 5.1 五态表达（对应 `docs/api.yaml` `PowerAuthority`）

| `powerAuthority` | 主数字（40 pt） | 来源角标 | 并列展示 | 图表行为 | 仲裁说明 |
|---|---|---|---|---|---|
| `batteryEC` | `5.0 W`（amber，权威） | `电池 EC · 实测` | APU 封装估算 `13.8 W`（估算 · 已校准 k=0.36）；电池 `-5.0 W` | 0–30 W 实线 | EC 为整机功率唯一精确权威源，误差 ≤ ±5% |
| `batteryECSupplement` | `—`（中性三级文字） | `接电 · 电池补电` | 电池补电 `-6.2 W`（EC 权威）；APU 估算 `15.6 W` | 灰显 + 「整机负载仅知下限 ≥ 6.2 W」 | `liveWatts = nil`，不伪造全量 |
| `chargingEC` | `—` | `接电 · 充电中` | 电池充电 `+28.4 W`（mint，EC 权威）；APU 估算 `16.1 W` | 灰显 + 「整机负载不可观测」 | 适配器同时供系统与充电，EC 无法分离 |
| `calibratedSMU` | `5.6 W`（amber + **估算角标**） | `接电静置 · 校准估算` | APU 封装估算 `15.6 W`；电池 `+0.2 W` | 0–30 W 实线 + 图例注明「校准估算 · 非权威」 | `k × socketMwAvg/1000`，须同时满足 `confidence ≥ 0.3` 与驱动新鲜 |
| `unavailable` | `—` | `EC 不可用 · 不可观测` | APU 显示「驱动等待中」，分项冻结灰显 | 灰显 + 无数据 | EC 门控失败且校准不可用；禁止沿用旧值 |

**估算标注规范**：
- 凡 `isEstimate == true`，主数字旁强制显示「估算」角标与 `k=0.36 · 置信度 0.85`，并在说明行写明「校准估算 · 非权威」，图例同步标注。
- `apuEstimateWatts` / `apuMw` **只允许**出现在「APU 封装估算」分项行，带 `估算` 角标；任何情况下不得进入 `liveWatts`。
- 下拉/角标文案模板：`估算 · 已校准 k=%.2f · 置信度 %.2f`；`confidence < 0.3` 时显示「样本不足 · 暂不输出估算」。

### 5.2 自适应采样状态表达（对应 `SamplerState`）

| 状态 | 标题 Pill | 通道节奏展示 | 说明文案要点 |
|---|---|---|---|
| `visibleActive` | amber 点 + 名称 | P0 250–500 ms / EC ≤1.0 Hz · P1 1 s / 4 Hz · P2 8–12 s · 输出 ≤2 Hz | 受 EC ~1 Hz 真实新样本约束，不伪造高频 |
| `visibleIdle` | amber 点 + 名称 | P0 1000 ms · P1 2 s / 2 Hz · P2 12 s | 30 s 无输入降频，CPU ≤3% |
| `eventDriven` | 中性点 + 名称 | 高频暂停 · ≥10 s + IOKit 事件 | 常驻默认态，菜单栏文本不变 0 重绘，CPU ≤1.5% |
| `suspended` | error 点 + 名称 | 0 Hz / 已取消 | 睡眠 / 屏灭 / 锁屏，仅保留事件监听，零轮询 |
| `waking` / `writeFollowUp`（内部态） | 不单独展示主 Pill | 以「唤醒复位中」「写入回读确认中」内联行表达 | 复位单调时钟、median3/EMA、驱动门控；写入后 3–5 s 回读 |

驱动新鲜度门控：`driverFresh = pmState==1 && pmMs>0 && pmUpdates` 在 `max(2*pmMs, 1500) ms` 内增长；失效时 SMU 分项冻结灰显并显示「驱动等待中」，不沿用旧值。

---

## 6. AppKit 组件映射表与 SwiftUI 保留页桥接边界

| 设计元素 | AppKit / SwiftUI 落地 | 关键属性与约束 |
|---|---|---|
| 主窗 | `NSWindow` + `NSGlassEffectContainerView` | `.titled` 自定义标题栏、`.movableByWindowBackground`、`appearance` 动态跟随；`LSMinimumSystemVersion = 26.0` |
| 分栏壳 | `NSSplitViewController` | 左 `NSSplitViewItem(sidebarWithViewController:)` 212pt，右 detail `NSViewController`；显式 `SectionCoordinator`，**复用不重建** |
| 玻璃材质 | `NSGlassEffectView` / `NSGlassEffectContainerView` | `style = .regular`、`.cornerRadius = 19/16`、`tintColor` 注入 amber/动态外观；同层同类视图合并进 `ContainerView(spacing: 12)` |
| 菜单栏 | `NSStatusItem`, `NSButton` | `monospacedDigitSystemFont` 22pt/11pt；先比较再赋值实现 0 重绘 |
| 弹窗 | `NSPopover` + `NSGlassEffectView` | 380pt 宽，健康条 44pt 命中；`popoverDidClose` 释放 hosting |
| 侧栏 / 预设 / 按钮 | `NSButton`, `NSTextField`, `NSStackView` | `bezelStyle = .accessoryBarAction` 或自绘 44pt hitTest；`font = .preferredFont(forTextStyle:)` |
| 健康条 / 内联写入进度 | `NSGlassEffectView` + `NSProgressIndicator` + `NSButton` | `tintColor` 按 `worstLevel` / `WriteState` 切换；取消按钮在 `authorizing` 期常驻可点 |
| 图表 | `NSView` + `CAShapeLayer` | 曲线/阈值虚线/网格/末端点各一层，仅快照发布时改 `path`；无 display-link 循环 |
| 开关 / 滑块 | `NSSwitch` / `NSSlider` | `accessibilityRole = .switch / .slider`，`accessibilityValue` 动态 |
| 列表 / 体检项 | `NSStackView` 或 `NSTableView` | 行高 44pt，`numberOfLines = 0` |
| 无障碍 | `NSAccessibilityProtocol` | 44pt 命中区、状态标签、滑块 `adjustable` 语义、状态符号 + 文案 |
| 保留页桥接 | `NSHostingController` | 仅音频与权限子页；`.glassEffect` 少量使用，与 AppKit 材质语言一致 |

**桥接边界（严格）**：
- 单一数据契约 `TelemetrySnapshot` 不可变值类型，按域切片由 `DomainPublisher` 定点发布（`Equatable + removeDuplicates`）。SwiftUI 保留页**只订阅自身域**，绝不持有旧 `TelemetryStore`。
- 保留页：`SpeakerController.swift`、`AudioHAL.swift`、`Sources/XYDSP/XYDSP.mm`、`LocalAdmin.swift`、`ControlBridge.swift`、`DRRConfirmation.swift` —— **内部逻辑不修改**，仅做 `AudioBridgeViewModel` / `AdminBridgeViewModel` 适配与队列边界调整（`sound.poll()` 移出主线程）。
- 所有写入经 `CommandBus`（串行 `OperationQueue`）发布 `WriteState`，由 AppKit 主壳统一渲染进度、禁用与取消；`NSHostingController` 在 Section 切换时复用，关闭主窗时释放观察。

---

## 7. 图表规格（`ChartLayerView` / `ChartSpec`）

| 项 | 规格 |
|---|---|
| 组件复用 | 单一 `ChartSpec` 供主窗与弹窗共享，保证同指标同色同格式 |
| 固定 Y 量程 | 功率 **0–30 W**；温度 **30–100 °C**；**禁止纵轴静默伸缩**（取代 `ceiling = max(25, max×1.12)`） |
| 阈值线 | 功率 20 W 虚线 + 文字标签「阈值 20 W」；温度 80 °C 虚线 + 文字标签「阈值 80 °C」；虚线 `4 4` |
| 时间刻度 | `−80s` / `−40s` / `现在` 三点，对应 40 样本 / 2 s 间隔 |
| 图例 | 色块 + 文字；功率 amber `整机功率 · %.1f W`，温度 sky `GPU 温度 · %d °C`；估算态追加「估算 · 非权威」 |
| 色标跨端 | 功率 amber（浅 `#9A4F06` / 深 `#FFB454`），温度 sky（浅 `#1667C4` / 深 `#6BB8FF`），弹窗与主窗完全一致 |
| 数据密度 | 定长环形缓冲 80 点（显示最近 40 点 / 80 s），弹窗迷你图显示最近 20 点 |
| 更新节流 | 仅 `DomainPublisher` 新样本到达时更新 `CGPath`；显示输出 ≤ 2 Hz；`unavailable` 时显示空态说明而非伪造曲线 |
| 渲染成本 | 实色低透明度面积/折线，无 blur、无 glow、无 AngularGradient |

---

## 8. 交互状态与可访问性验收清单

### 8.1 写入状态机（统一内联行，取代 Toast / Alert / 静默吞点击）

| 状态 | 视觉 | busy 绑定 | 取消 / 恢复 |
|---|---|---|---|
| `idle` | 绿勾 + 「写入已同步」 | 预设可点 | — |
| `pending` | 进度条 + 「已受理，等待串行队列」 | 全量写入按钮禁用 | 44pt「取消」 |
| `authorizing` | 进度条 + 「等待管理员授权 · 最长 300 s · UI 全可交互」 | 全量写入按钮禁用 | 44pt「取消」常驻 |
| `confirmed` | 绿底 + 「已生效，驱动回读一致」 | 恢复可点 | 自动归 `idle` |
| `failed` | 红底 + 错误码（如 `E_ADMIN_DENIED`）+ 中文说明 | 恢复可点 | 44pt「重试」 |

仅高风险确认保留 `NSAlert`；任何按钮点击必须在 100 ms 内进入可观察状态，零静默吞点击。

### 8.2 可访问性验收清单（L2 快照 + 人工）

- [ ] 全部文字对比度 ≥ 4.5:1（浅/深两态逐 token 断言，见 §2.2）
- [ ] 所有可点控件命中区 ≥ 44×44 pt（侧栏行、预设、健康条、快捷域行、开关、滑块、图标按钮、取消/重试）
- [ ] 6 档字号响应 Dynamic Type；标签 `numberOfLines = 0`，中文无 `minimumScaleFactor` 压缩
- [ ] 所有数值使用等宽数字，三端格式逐字一致（`%.1f W`、`%d °C`、`%d%%`、`±%.1f W`、`%d MHz`、`%d Hz`）
- [ ] 状态一律 SF Symbol 风格矢量图标 + 文案；无 emoji；不依赖颜色单独表达状态
- [ ] 滑块具备 `adjustable` / `label` / `value` 语义；开关具备 `.switch` 语义
- [ ] 键盘可达：Tab 焦点可见，返回/取消有明确 `keyEquivalent`；多屏 HUD 跟随活动屏
- [ ] 浅色 Aqua / 深色 Aqua 快照一致，玻璃无渲染异常或过度模糊层叠
- [ ] 图表 Y 量程固定，含阈值虚线 + 标签、时间刻度、图例，纵轴不随数据伸缩
- [ ] `powerAuthority` 五态切换时，菜单栏 / 弹窗 / 主窗三端来源角标与主数字同步；估算必带「估算」角标
- [ ] 写入状态机五态可演示；`pending`/`authorizing` 期按钮禁用、UI 全可交互、取消入口可见
- [ ] 主窗侧栏切换不重建 root，弹窗→主窗深链保留导航状态
- [ ] 菜单栏文本 / 布局 / toolTip 未变化时 0 次 AppKit 重绘

---

## 9. 可复用样式片段（CSS 基线 → Tailwind / AppKit 对照）

原型 `docs/prototype/index.html` 为离线自包含单文件，以下为前端与 AppKit 实现可直接复用的关键片段。

### 9.1 Liquid Glass 容器（一次模糊 + 0.5pt 发丝线）

```css
.glass {
  background: var(--glass-tint);                    /* 浅 rgba(255,255,255,.56) / 深 rgba(28,34,48,.44) */
  backdrop-filter: blur(30px) saturate(180%);       /* 仅顶层容器，对应 NSGlassEffectContainerView */
  border: 0.5px solid var(--glass-edge);
  box-shadow: 0 22px 60px rgba(24,32,54,.18), inset 0 0.5px 0 var(--glass-edge);
}
.card {                                             /* 内层卡片：零附加模糊 */
  background: var(--card-fill);
  border: 0.5px solid var(--hairline);
  border-radius: 19px;
  padding: 20px;
}
```
Tailwind 对照：`backdrop-blur-[30px] backdrop-saturate-[180%] border-[0.5px] border-white/70 rounded-[19px] shadow-[0_22px_60px_rgba(24,32,54,.18)]`；内层卡片仅 `bg-white/72 dark:bg-[#1C212D]/64 border-[0.5px] border-black/10 dark:border-white/10`。

### 9.2 44pt 命中区与等宽数字

```css
.hit { min-height: 44px; min-width: 44px; display: inline-flex; align-items: center; gap: 8px; border-radius: 12px; }
.num { font-variant-numeric: tabular-nums; font-feature-settings: "tnum" 1; }
```
Tailwind 对照：`min-h-[44px] min-w-[44px] inline-flex items-center gap-2 rounded-xl tabular-nums`。

### 9.3 唯一色标与字号变量

```css
:root {
  --amber: #9A4F06; --sky: #1667C4; --mint: #0B6E5F;
  --ok: #0B6E5F; --warn: #B8440B; --error: #B4233B;
  --text-primary: rgba(22,27,38,.94); --text-secondary: #4A5568; --text-tertiary: #5C6678;
  --t-caption2: 11px; --t-caption1: 12px; --t-footnote: 13px;
  --t-callout: 16px; --t-title2: 22px; --t-large: 40px;
}
[data-appearance="dark"] {
  --amber: #FFB454; --sky: #6BB8FF; --mint: #5EEAD4;
  --ok: #5EEAD4; --warn: #FF9A62; --error: #FF7A85;
  --text-primary: rgba(255,255,255,.94); --text-secondary: #A8B2C4; --text-tertiary: #8A94A8;
}
```

### 9.4 内联写入进度行

```css
.write-row { min-height: 44px; display: flex; align-items: center; gap: 10px;
  padding: 6px 12px; border-radius: 11px; background: var(--card-fill);
  border: 0.5px solid var(--hairline); }
.write-row.authorizing { border-color: var(--amber-line); background: var(--amber-soft); }
.write-row.confirmed   { border-color: rgba(11,110,95,.28); background: var(--ok-soft); }
.write-row.failed      { border-color: rgba(180,35,59,.28); background: var(--error-soft); }
```
