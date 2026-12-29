# 星耀 14 控制中心（SwiftUI 原生控制中心）

面向本机 **星耀 14 P916F-HPT-R + Ryzen 7 H 255 + Radeon 780M + macOS 26.7.6 (25G5511c) + R10.1 / R11** 的原生菜单栏控制中心。不是无界 WujieBar 的直接移植：菜单项、体检项与风险边界全部按实机接口重写。

## 界面

- **Finder 栏实时监控**：常驻应用图标 + 实时功率 / 电量 / 温度 / GPU 频率（5 种样式可切换），异常自动加角标，2 秒刷新；遥测直读 sysctl / IOKit，不在轮询中频繁起子进程。
- **左键单击**：展开 344×408 控制面板（随系统明/暗外观自动切换），含 4 个性能预设、零拷贝验证（永久零拷贝已停用）、整机功率与电池曲线，底部为「打开主界面」「免密写入」「退出」。
- **右键单击**：弹出菜单，仅含「打开主界面」「退出控制中心」。
- **主界面**：1040×700 可缩放窗口，采用原生**不透明**标题栏（`titlebarAppearsTransparent=false`、`titleVisibility=.visible`、`isOpaque=true`），不强制外观、不使用 `NSVisualEffectView` 或透明标题栏；标题栏底色与内容随系统明/暗外观实时切换。**左侧分栏**切换 8 个板块，右侧为可滚动内容区：
  - 总览仪表盘：功率 / 温度 / GPU 频率 / CPPC EPP 四个环形仪表、功率与温度渐变曲线、12 项关键读数、8 个快捷操作。
  - 电源与性能、显示与零拷贝、网络与无线、视频硬解、Nahimic 音效、驱动体检、设置与权限。
- **视觉系统（明暗自适应）**：`Theme.swift` 以动态 `NSColor` 定义 `XYTheme` 双外观色板：深色为深空渐变配克制径向辉光，浅色为冷白渐变配轻量着色光晕；背景、文字、强调色、玻璃卡片、描边、分隔线与阴影均成对定义，并让浅色强调色适度加深以保证对比度。主窗口、弹窗与标题栏底色随系统外观切换实时重绘，无需重启；`AppBackground` / `SurfaceCard` 统一卡片标题、状态胶囊、分段按钮与快捷磁贴层级。
- **应用图标**：`Assets/AppIcon.icns`（深色圆角玻璃底 + 琥珀色闪电/芯片引脚），写入 `Info.plist` 的 `CFBundleIconFile`，Finder 栏、应用包与关于卡片均使用同一图标。
- **性能取舍**：所有“玻璃质感”均由静态渐变、细描边与低透明度填充实现，**不使用多层 `glassEffect`、`NSVisualEffectView`、`ultraThinMaterial` 实时模糊，也不给卡片加实时阴影**（大面积模糊阴影会迫使 780M 的合成器做离屏通道，实测会让 WindowServer 和功耗明显升高）。遥测采样在后台串行队列完成；主界面容器不订阅遥测，只有当前板块的卡片和侧栏实时状态小卡按 2 秒刷新，菜单栏文字不变时不重复写回，弹窗与主窗口关闭即释放视图。Wi-Fi 速率/信道直接调用 CoreWLAN，低电量模式读 `ProcessInfo`，不再周期性启动 `osascript`/`pmset` 子进程；充电状态 8 秒探测一次。实测主窗口打开时应用 CPU 约占单核 1.4%，仅菜单栏常驻时约 0.1%。

### 文案约定

- 零拷贝单次验证统一称 **「零拷贝验证」**，副文案「单次最长 90 秒」，确认框标题「启动零拷贝验证」，toast「零拷贝验证已启动（最长 90 秒）」，状态称「限时验证」。
- 界面中不再使用「试用」字样；底层 `service.sh` 的 90 秒限制保持不变。

## 能改（全部白名单，由后台 `local.phxcppcd` 与本包校验）

| 卡片 | 控制项 | 写入目标 |
|---|---|---|
| 电源与性能 | 超级续航 / 智能均衡 / 满血性能 / 恢复原厂 | `service.sh` + `cppc-mode` / `cppc-boost` / `gpu-cap` / `gfxoff` + 刷新率 |
| 电源与性能 | 手动 EPP（自动/0/128/192/224）、睿频、GFXOFF、GPU 上限（自动/1200/800/2700 MHz）、空闲 C-state | `/Users/Shared/gpu/ctl/*` |
| 电源与性能 | 电池充电上限 80% / 恢复 100%（仅当 boot-args 含 `-xychargeprobe -xychargewrite` 时可用） | `sysctl -w debug.xingyao_charge_limit=80\|0`（管理员授权 + 回读校验） |
| 显示与零拷贝 | 120/60 Hz、SDR 参考 ICC 安装/移除、90 秒零拷贝验证、立即回退 SSE（**永久零拷贝已停用**） | CoreGraphics / `~/Library/ColorSync/Profiles` / `service.sh trial,off` / 固定 SSE 默认 |
| 网络与无线 | `xy101-wifi`（speed/sharing/auto）、底层 `awdl`（auto/on/off）、Wi-Fi 测速、修复 Wi-Fi | `ctl/*` + 现有 `WiFi-Test.command` |
| 视频硬解 | VCN `full` / `decode` / `off` | `ctl/vcn` |
| Nahimic 音效 | 原声 / 音乐 / 电影 / 游戏 / 通话（仅内置 Speaker (Analog)、48 kHz） | 应用内 `XYDSP` CoreAudio Process Tap + 私有聚合设备，不写系统文件或内核驱动 |

**零拷贝现状与永久零拷贝停用说明**：R11 上强制永久零拷贝后出现画面卡死，因此已退回 SSE 并停用永久模式：已移除 `/Library/LaunchDaemons/local.xingyao.zcperm.plist`、停止 `zcperm`、删除 `/var/run/xy101.trial`，恢复 R11 原始 `phxcppcd.sh` / `zcperm.sh`，并保持 `debug.phxfb_zerocopy=0`、`ctl/zerocopy=0`、`zerocopy-off` 与 `zcperm-disable` 标记，开机由 `xy-display.sh` 的 90 秒 SSE 保护直接进入 SSE 送显。控制中心中的「永久零拷贝」入口已停用（`ControlBridge.setPersistentZeroCopy(true)` 与 `zcperm-ctl.sh enable` 均会拒绝，直接写 SSE），仅保留应急停止旧守护进程的 `zcperm-ctl.sh disable`。此前为永久模式做的 `phxcppcd.sh` 无回退补丁仅作为存档保留在 `scripts/patches/phxcppcd-r11-zerocopy-permanent.patch`，未在现网启用。单次最长 90 秒的「零拷贝验证」仍需手动确认并会自动回退 SSE。

**Nahimic 音效说明**：Nahimic 由本机原生 `XYDSP` 实现（`Sources/XYDSP/XYDSP.mm` + `P916F.f32` 滤波系数 + `SpeakerCard`），不使用 `PhxMediaExtensions.app`（它只提供 AV1/VCN 视频解码扩展），也不替换 VoodooHDA。仅当默认输出是 VoodooHDA 的 `Speaker (Analog)` 且 48 kHz 双声道时工作；首次开启会请求系统音频录制权限，音频只在内存中处理。本机因 `amfi=0x80` 导致 `tccd` 对 `kTCCServiceAudioCapture` 返回 `Policy disallows prompt`，不会弹出授权窗口；已在用户 TCC 数据库中为 `local.xingyao.controlcenter` 写入该服务的允许记录（`auth_value=2`，`auth_reason=1`）作为本机变通。由于应用为 ad-hoc 签名，每次重建后 `cdhash` 都会改变，`scripts/build.sh` 会在签名后自动调用 `scripts/refresh-audio-tcc.sh` 刷新用户 TCC 中该应用的 `csreq`，避免重建后音频捕获被拒。支持原声 / 音乐 / 电影 / 游戏 / 通话；均衡、立体声扩展和压缩由本机近似实现，不是官方 Nahimic 驱动，听感可能与 Windows 不同。选择原声或退出控制中心即停止处理。

**充电上限说明**：PanelBridge 1.5.0 已内置 `ChargeControl`，但 `charge::start()` 只有在 boot-args 含 `-xychargeprobe` 时才注册 `debug.xingyao_charge_status`，且只有再含 `-xychargewrite` 时才注册可写 `debug.xingyao_charge_limit`。当前启动参数未包含这两项，所以「电源与性能 → 电池充电上限」卡片显示“未启用”并说明原因，不自动改写 NVRAM。本机 OpenCore 在 `NVRAM->Delete` 中清除 `boot-args`，因此要持久生效需把这两个参数追加到 OpenCore `config.plist` 的 `NVRAM->Add` `boot-args`（并保持其余参数不变），经 `ocvalidate` 校验后重启一次；接口只接受 `0` 或 `80`，写入需管理员授权，随后读取 `debug.xingyao_charge_limit` 与 `debug.xingyao_charge_status` 回读校验，失败时尝试恢复原 0/80 策略。

**当前刻意不提供**：整机 S0i3 开关、风扇曲线/TDP、USB4 控制、官方 Nahimic 驱动替换、RADV 切换、强杀进程/全盘图标缓存修复。

## 能显示

顶栏与卡片实时显示：整机/电池功率、APU/Socket 功率、电池百分比/容量/循环/剩余时间、CPPC EPP 与低功耗模式、GPU/SoC 温度、GFX 频率与上限、Busy%、送显帧数与 SSE/零拷贝状态、AUX 亮度与 EDID 挂接、GPU 卡死/VM Fault/MMHUB、VCN 提交与 AV1/HEVC 能力、空闲 C-state 占比、en0 协商速率/RSSI/信道、awdl0 状态、充电策略原始状态（启用后）、Nahimic 音效处理状态与已处理帧数、6 项星耀定制体检，并可调用现有 `Health.command` / `WiFi-Test.command`。

**功率读数口径**：Dashboard/弹窗里的“实时整机功耗”在电池供电时取电池 `InstantAmperage × Voltage` 并做低通平滑，是包含屏幕、内存、SSD、Wi-Fi 与损耗在内的整机电池侧功耗（EC 读数更新较慢，可能几十秒不变，并不代表卡死）；插电时改为显示 SMU 的 APU 功耗。卡片里的“APU 功率 / Socket 平均”来自 `debug.phx_pm_*`，与电池侧数值不是同一口径。

## 权限模型

本机 `/Users/Shared/gpu/ctl` 默认 `root:wheel 755`，用户态 App 不能直接写：

- 默认（755）：单条策略写入通过 macOS 管理员授权（AppleScript `do shell script ... with administrator privileges`），命令中的路径和值全部来自白名单，无拼接注入；性能预设以**一次管理员授权**完成 `service.sh` 与各 `ctl` 文件写入。
- 可选免密（777）：底部「开启免密写入」执行 `chmod 777 /Users/Shared/gpu/ctl`（与无界上游安装器一致），之后手动切换单条策略可直接写入。注意 `service.sh` 的安全校验要求 `ctl` 不能组/其他可写（`trusted` 检查 `& 022 == 0`），因此应用性能预设时会先临时恢复 `755`，`service.sh` 与全部写入成功后再还原 `777`；任一步失败则保持安全的 `755`。可随时一键恢复 `755`。`xy101-profile` 和零拷贝验证始终经哈希校验的 `service.sh` 执行，不修改 `phxcppcd.sh` 与 R10.1 manifest 哈希。

## 视觉 QA

应用内置离屏快照渲染器，仅在设置环境变量后启用，便于无屏幕录制权限时检查 8 个页面（1040×700 / 1040×1400）与 344×408 弹窗在浅色 / 深色两种外观下的效果（文件名前缀 `light-` / `dark-`，共 34 张）：

```bash
cd ~/Desktop/780mmetal/XingyaoControlCenter
XY_SNAPSHOT_DIR="$TMPDIR/opencode/shots" .build/release/XingyaoControlCenter
XY_SHOW_MAIN=1 open -a XingyaoControlCenter   # 启动即打开主界面
```

## 构建与安装

本机若未安装 Swift 工具链，先执行 `xcode-select --install`（会弹出安装窗口，等后台装完再继续）：

```bash
cd ~/Desktop/780mmetal/XingyaoControlCenter
bash scripts/build.sh --install
```

- `bash scripts/build.sh`：只编译组装到 `/Applications/XingyaoControlCenter.app`，并在 ad-hoc 签名后刷新用户 TCC 的 `kTCCServiceAudioCapture` 允许记录（`scripts/refresh-audio-tcc.sh`）
- `bash scripts/build.sh --install`：组装 + 安装登录自启 LaunchAgent（`~/Library/LaunchAgents/local.xingyao.controlcenter.plist`）+ 立即启动
- `bash scripts/build.sh --uninstall`：停止、移除 LaunchAgent 和 App
- 手动刷新 Nahimic 音频授权行：`bash scripts/refresh-audio-tcc.sh /Applications/XingyaoControlCenter.app`

## 来源与边界

基于 `~/Desktop/780mmetal/R10.1` 与无界仓库 `6c87fb6` 中 `apps/WujieBar/WujieBar.swift` 的遥测读取思路重写；不直接依赖 11-21 旧归档中的二进制或过时驱动假设。旧归档中与当前 R10/R10.1 兼容的接口（如电源、面板）需经实机核验后再决定是否纳入。
