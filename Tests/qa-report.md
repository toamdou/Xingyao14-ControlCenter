# Phase 4 自动化测试与安全审查报告 · XingyaoControlCenter R38

- 审查人：QA / 安全审查（qa-agent）
- 审查时间：2026-12-31
- 项目根：`~/Desktop/780mmetal/XingyaoControlCenter`
- 测试环境：macOS 26.7.6 / SDK 26.5 / x86_64 / `MacBookPro16,2` SMBIOS + Ryzen 7 H 255 + Radeon 780M（非 Apple Silicon，无 `libIOReport.dylib`）
- 业务源码改动：**无**（仅新增 `tests/e2e/` 与本报告；发现缺陷均通过 team-lead 打回责任成员）

---

## 1. 结论摘要

| 验收项 | 结论 | 证据 |
|---|---|---|
| A. 平台独占性（macOS 26+） | **PASS** | `macos26-audit.sh` 8/8 |
| B. 功耗精度与仲裁（核心） | **PASS** | `power-accuracy.sh` 57/57；含真实 EC IORegistry 采样对比；阶段一发现的哨兵门控缺陷已由 backend-agent 修复并复测通过 |
| C. 低耗电与有效采样频率 | **PASS** | `macos26-audit.sh` [B]/[C] 共 29 项 |
| D. 前端规范与保留链路 | **PASS** | `macos26-audit.sh` [C]/[D] 共 31 项（含 WCAG AA 逐 token 计算） |
| E. 构建与运行时冒烟 | **PASS** | `build-and-ui-smoke.sh` 0 failed；48 张快照 PNG；`XY_SHOW_MAIN=1` 存活 3 s |

三段核心 E2E 脚本全部实测 PASS（退出码 0），且无致命错误或核心流程缺失。遗留 1 项 P3 级 UI 文案瑕疵（§2 BUG-003），不阻塞验收，建议下个迭代修复。

---

## 2. Bug 列表与严重程度

### BUG-001（已修复并复测）· 严重度：高（核心精度门控）
- **责任文件**：`backend/PowerCodec.swift:40-53`（修复前）、`backend/PowerCodec.swift:40-53`（修复后）
- **发现过程**：首轮 `tests/e2e/power-accuracy.sh`（14:44）实测 43 checks / 3 FAIL，其中：
  ```
  FAIL  saturation sentinel -> invalid
  FAIL  Int32.min -> invalid
  ```
- **根因**：`signedCurrentMa` 对 `UInt64.max` 与 `Int32.min` 正确返回 `nil`，但 `decode` 原第 41 行 `let current = signedCurrentMa(rawCurrent) ?? 0` 将哨兵静默兜底成 `0 mA`，使 `isValid` 通过、返回 `valid=true / currentMa=0 / signedMilliWatts=0`。EC 传感器饱和时仲裁误判为「接电静置 0 W」，跳过 `.unavailable` 回退，违反 PRD FR-01.2 与验收 B。
- **复现命令（修复前）**：`./tests/e2e/power-accuracy.sh`
- **修复验证**：backend-agent 于 14:48 改为 `let current = signedCurrentMa(props["InstantAmperage"]) ?? signedCurrentMa(props["Amperage"])` 且 `r.valid = current != nil && isValid(r)`。复测 `PASS saturation sentinel -> invalid`、`PASS Int32.min -> invalid`，57/57 PASS。
- **状态**：**CLOSED / VERIFIED**

### BUG-002（观察记录，非代码缺陷）· 环境限制
- **现象**：沙箱高负载期间出现孤立 `swift-build` / `python3` 残留进程，导致 `.build/.lock` 持有死 PID、`swift build` 阻塞；`screencapture -x` 返回 `could not create image from display`。
- **复现命令**：`screencapture -x /tmp/xy.png`；`cat .build/.lock`
- **处置**：清理孤立进程与陈旧 `.build/.lock` 后，`swift build -c release --disable-sandbox` 0.19 s 完成、0 error；`XY_SHOW_MAIN=1` 存活 3 s。快照渲染与构建均正常，此项属测试环境资源/会话限制，不计入代码缺陷。
- **状态**：**ENVIRONMENT / NOT A CODE BUG**

### BUG-003（遗留）· 严重度：低（P3，UI 文案）
- **责任文件**：`frontend/PowerDetailViewController.swift:168`
- **现象**：电池充放电卡片副标题字面量写成 `"AppleSmartBattery · 带符号 ±%.1f W"`，`%` 格式占位符不会被渲染，用户看到字面 `±%.1f W` 而非实际数值或纯单位说明。
- **复现命令**：`grep -n '带符号' frontend/PowerDetailViewController.swift`（第 168 行）；或 `XY_SHOW_MAIN=1` 打开主窗 → 电源页 → 「电池充 / 放电」卡片。
- **修改建议**：改为静态说明 `"AppleSmartBattery · 带符号 ±W（+ 充电 / − 放电）"`，动态数值由下方 `flowValue`（`XYDisplay.batteryFlow` → `UniqueFormatter.signedWatts`）统一呈现，避免在静态 subtitle 中残留格式占位符。
- **影响**：不影响仲裁、采样、写入或构建；不阻塞验收。
- **状态**：**OPEN / P3**

### 规格偏差记录（非 Bug）
- PRD §4.3 要求「新增 XCTest `testTarget`」；当前 `Package.swift` 未声明 `testTarget`，以 `tests/e2e/` 可执行 Swift/shell/Playwright 脚本替代覆盖 L1/L2/L3 静态与纯函数断言。若需严格符合 PRD，建议后续补 `testTarget`。
- `SnapshotRenderer` 渲染的是保留的 SwiftUI 页面（含旧「总览仪表盘」4 个 ArcGauge 与 12 格明细，见 `Sources/XingyaoControlCenter/Snapshot.swift:30-45`），而非新的 AppKit 前端壳（`frontend/AppShellCoordinator.swift`）。新 AppKit 总览已由静态审计 + `XY_SHOW_MAIN=1` 启动冒烟覆盖；`screencapture` 因 GUI 会话限制不可用，故未做新前端像素级视觉回归。

---

## 3. 安全审查

| 领域 | 结论 | 证据 |
|---|---|---|
| 命令注入 | **PASS** | `ControlBridge.swift:24-36` `allowedFiles`/`allowedValues` 双白名单；`ControlBridge.swift:52-53` 写前校验；`ControlBridge.swift:87-89` `policy()` 的 `choices` 白名单校验后才拼接命令；`LocalAdmin.swift:7` 单引号转义为 `'\''`；`ControlBridge.swift:187-190` AppleScript 反斜杠与双引号转义。 |
| 子进程执行 | **PASS** | `LocalAdmin.swift:32` 固定 `/usr/bin/open -b com.apple.Terminal`；`Maintenance.swift:14-15` 固定 `/usr/bin/kmutil showloaded`，无 shell 解释；`LocalAdmin.swift:26-31` 临时目录 0700、脚本 0700，终端脚本校验 `/dev/console` 属主一致，超时 300 s。 |
| 外部网络 / 遥测上报 | **PASS** | 全仓 `backend/ frontend/ Sources/` 无 `URLSession`/`URLRequest`/远端 `http(s)://` 上报（仅 plist DOCTYPE 声明），符合 PRD §6.2「全部数据本机处理」。 |
| 功耗输入门控 | **PASS** | `backend/PowerCodec.swift:29-107` 64 位二补码、饱和哨兵、6000–20000 mV、±30000 mA、300 W 上限、电池在位门控；BUG-001 修复后不再把哨兵当 0 mA。 |
| 写入状态机与取消 | **PASS** | `backend/CommandBus.swift:61-105,151-158,266-302` 单一串行 `OperationQueue`（maxConcurrentOperationCount=1），支持取消与统一 `WriteState` 发布，消除静默吞点击。 |
| ICC 覆盖保护 | **PASS** | `ControlBridge.swift:145-165` 已存在同名且内容不同的 ICC 时拒绝覆盖（`BridgeError.denied`）。 |
| 信息性提示 | **INFO** | `ControlBridge.swift:38-40,55-61` 当 `/Users/Shared/gpu/ctl` 可写时直接原子写入（免密写入设计，PRD FR-06 保留链路）。该目录为共享目录，若本机存在其他非授权用户账号需由系统管理员控制目录权限；属 pre-existing 设计，不在本次改动范围。 |

---

## 4. 逐项验收证据与命令输出摘要

### A. 平台独占性 · PASS
命令：`./tests/e2e/macos26-audit.sh`
```
PASS  Package.swift platforms: [.macOS("26.0")]
PASS  scripts/build.sh LSMinimumSystemVersion=26.0
PASS  No @available(macOS 14.2 / older availability guards
PASS  No Mac Catalyst / UIKit / iOS compatibility branches
PASS  NSGlassEffectView present
PASS  NSGlassEffectContainerView present
PASS  Top-level glass batching container used
PASS  No IOReport / AppleSMC PSTR main path
```
- `Package.swift:21` `platforms: [.macOS("26.0")]`；`scripts/build.sh:54` `<key>LSMinimumSystemVersion</key><string>26.0</string>`。
- `frontend/GlassCardView.swift:10,42` 使用 `NSGlassEffectContainerView`、`NSGlassEffectView`；`frontend/AppShellCoordinator.swift:503-507,954-957` 每窗/弹窗仅一个顶层容器。
- 全仓 `backend/ frontend/ Sources/` 无 `@available(macOS 14.2` 等旧系统兼容分支，无 Catalyst/UIKit。

### B. 功耗精度与仲裁 · PASS
命令：`./tests/e2e/power-accuracy.sh`（swiftc 编译 `backend/PowerCodec.swift` + 最小 `Telemetry` stub + `tests/e2e/PowerAccuracyHarness.swift`）
```
=== [A] Static audit: liveWatts / apuMw separation ===
Sources/XingyaoControlCenter/Telemetry.swift:228:    var liveWatts: Double { arbitratedLiveWatts }
Sources/XingyaoControlCenter/Telemetry.swift:583:        base.arbitratedLiveWatts = result.liveWatts
backend/PowerCodec.swift:374:    var liveWatts: Double = 0
backend/PowerCodec.swift:403:        let apuEstimate = Double(max(0, apuMw)) / 1000.0
PASS static audit: liveWatts is arbitration-only; apuMw confined to apuEstimateWatts
```
- **二补码解码**（数值说明：`2^64 - 18446744073709549827 = 1789`，故 `-1789 mA` 对应 `18446744073709549827`；任务书示例 `18446744073709548827` 的精确二补码为 `-2789 mA`，脚本对两者均断言）：
  ```
  PASS  NSNumber Q 2^64-1789 -> -1789 mA — got Optional(-1789)
  PASS  NSNumber Q 2^64-2789 -> -2789 mA — got Optional(-2789)
  PASS  decode negative discharge reading — valid=true, I=-1789 mA, P=-22085.205 mW
  PASS  decode signedMilliWatts == V*I/1000
  PASS  saturation sentinel -> invalid
  PASS  Int32.min -> invalid
  PASS  Voltage=0 / 5999 / 20001 -> invalid
  PASS  current=30001 mA / 400 W / BatteryInstalled=false -> invalid
  ```
- **五态真值表**（`PowerAuthorityArbiter.arbitrate`）：
  ```
  PASS  battery discharge -> .batteryEC ; liveWatts == |smoothed| (5.5 W) ; != 13.5 W apuMw
  PASS  batteryEC is authoritative, confidence 1.0 ; apuEstimateWatts keeps 13.5 W ; powerText -> 5.5 W
  PASS  AC + supplement -> .batteryECSupplement ; liveWatts == 0 ; powerText -> —
  PASS  AC + charging -> .chargingEC ; chargeWatts == 24.0 W ; calibrated estimate == 4.68 W
  PASS  chargingEC without calibration has liveWatts == 0
  PASS  EC invalid + calibrated -> .calibratedSMU ; liveWatts == 4.68 W (not 13.5 W apuMw)
  PASS  stale driver -> .unavailable, no calibrated estimate ; confidence < 0.30 -> .unavailable
  PASS  unavailable displays — ; calibratedSMU displays 4.7 W
  ```
- **真实机器 IORegistry 采样对比**（两次独立运行，覆盖电池放电与接电充电两种状态）：
  - 电池放电态（14:5x）：`V=11054 mV, I=-1724 mA, EC=-19.057 W, External=false`；`apuMw=20567→15072→10848 mW (20.6→15.1→10.8 W)`，`socket_mw_avg == apu_mw`，`pm_ms=250`，`pm_updates=26139→26147`（≈4 Hz）。仲裁 `authority=batteryEC, liveWatts=19.1 W == |EC|`，`apuEstimateWatts` 独立保留 20.6/15.1/10.8 W，未用 `apuMw` 冒充整机。
  - 接电充电态（最终复测）：`V=11640 mV, I=+1724 mA, EC=+20.067 W, External=true, Charging=true`；`apuMw=25115→21617→18842 mW (25.1→21.6→18.8 W)`。仲裁 `authority=chargingEC`，`liveWatts=9.0→7.8→6.8 W`（`isEstimate=true`，`k × socketMwAvg` 校准估算），`apuEstimateWatts=25.1→21.6→18.8 W` 仅分项显示。
  - 汇总：`Checks: 57, Failures: 0`、`PASS power accuracy harness`、`PASS tests/e2e/power-accuracy.sh`。
- 静态断言：`Telemetry.swift:228 var liveWatts: Double { arbitratedLiveWatts }`；`PowerCodec.swift:403` 是 `apuMw` 唯一进入 `apuEstimateWatts` 的位置；`apuMw` 其余出现仅限 P1 采集、分项诊断与保留诊断页。

### C. 低耗电与有效采样频率 · PASS
命令：`./tests/e2e/macos26-audit.sh`
```
PASS  Store.swift has no 2 s full-refresh Timer
PASS  main.swift starts sampling asynchronously after first frame
PASS  main.swift has no synchronous sound.poll()/refresh()
PASS  sound.poll() runs on background .utility queue
PASS  suspended cancels all timers
PASS  eventDriven >=10 s floor
PASS  writeFollowUp 3-5 s P3 window
PASS  IOKit battery interest notification registered
PASS  IOPMPowerSource notification registered
PASS  NSWorkspace sleep/wake notifications registered
PASS  IOKit/IOPS callbacks only signalWake (no property reads)
PASS  channel schedule P0/P1/P2 layered
PASS  No CADisplayLink anywhere
PASS  No NSVisualEffectView / multi-layer blur
PASS  Status item compares signature before redraw
PASS  Status item compares attributedTitle before assign
```
- `backend/SamplingEngine.swift:48-53` 六态 `ChannelSchedule`；`:338-346` suspended 取消定时器；`:377-379` eventDriven ≥10 s 保底；`:178-189` writeFollowUp 4 s；`:235-291` IOKit/IOPS/NSWorkspace 事件注册，`:246-258` 回调仅 `signalWake()`，不读属性。
- `Sources/XingyaoControlCenter/Store.swift:228-286` 旧 `@Published` 节流 ≤2 Hz，`sound.poll()` 走 `commandBus.scheduleBackground`（.utility）；`Sources/XingyaoControlCenter/main.swift:18` `DispatchQueue.main.async { s.start() }`。
- `frontend/AppShellCoordinator.swift:187-189,233-235` 文本/签名未变化零重绘。

### D. 前端规范与保留链路 · PASS
命令：`./tests/e2e/macos26-audit.sh`
```
PASS  Overview has 3 readings, no 12-cell grid / 4 ArcGauge
PASS  OverviewViewController has no ArcGauge
PASS  Single amber brand token
PASS  UniqueFormatter single source of truth
PASS  All UI power strings go through UniqueFormatter.powerText
PASS  44pt minimum hit size
PASS  Chart fixed Y 0-30 W / threshold 20 W
PASS  Chart fixed Y 30-100 C / threshold 80 C
PASS  Chart threshold dashed line
PASS  Retained SwiftUI pages hosted via NSHostingController
PASS  No emoji in compiled sources
INFO  WCAG contrast: primary=16.23:1; primary-dark=16.09:1; secondary=7.09:1; secondary-dark=7.53:1;
      tertiary=5.46:1; tertiary-dark=5.27:1; amber=5.66:1; amber-dark=9.13:1; sky=5.25:1; sky-dark=7.61:1;
      mint=5.80:1; mint-dark=10.88:1; ok=5.80:1; ok-dark=10.88:1; warn=5.11:1; warn-dark=7.70:1;
      error=6.10:1; error-dark=6.42:1
PASS  All locked tokens >= 4.5:1 AA
```
- 总览三层 IA：`frontend/OverviewViewController.swift:5-6,86-196` 仅三读数 + 健康 Pill + 3 预设 + 6 域跳转，无 12 格明细与 ArcGauge（`Sources/XingyaoControlCenter/Dashboard.swift:68-74` 的 4 个 ArcGauge 属保留 SwiftUI 诊断页，不在新 AppKit 总览链路）。
- 固定量程与阈值线：`frontend/ChartLayerView.swift:33-53,109-110`。
- 保留链路：`git diff --name-only` 对照 HEAD 显示 `LocalAdmin.swift`、`DRRConfirmation.swift`、`Sources/XYDSP/XYDSP.mm` 未改；`AudioHAL.swift`、`ControlBridge.swift`、`SpeakerController.swift` 相对旧 HEAD 有历史迭代（含 R55 音频 schema2 与面板策略），但核心不变量完好：`LocalAdmin.swift:7` 引号转义、`ControlBridge.swift:24-53` 白名单、`DRRConfirmation.swift` 判定、`XYDSP.mm:100` `XYStart` C 入口、`XYDSP.h` `extern "C"`、`SpeakerController.swift` pauseMarkerPath。SwiftUI 保留页经 `NSHostingController` 承载（`frontend/AppShellCoordinator.swift:755,828,848`）。
- 遗留 P3 文案瑕疵见 BUG-003。

### E. 构建与运行时冒烟 · PASS
命令：`./tests/e2e/build-and-ui-smoke.sh`
```
--- [1/4] Release build ---
        [0/1] Planning build
        Building for production...
        [0/2] Write swift-version--1AB21518FC5DEDBE.txt
        Build complete! (0.19s)
  PASS  swift build -c release --disable-sandbox (0 errors)
--- [2/4] Offline audio/DSP unit regression ---
        PASS rejected writes, mismatched readback, device loss, silence, DSP stall auto-bypass,
              coreaudiod restart restore, system volume, schema2 clamp/preset/facts, app profiles
  PASS  Tests/offline.sh
--- [3/4] SnapshotRenderer offscreen render (XY_SNAPSHOT_DIR, 25s timeout) ---
        EXIT=0
        STDOUT_LINES=48
        PNG_COUNT=48, PNG_UNDER_1K=0
  PASS  SnapshotRenderer rendered 48 non-empty PNGs (light/dark main+full+audio+popover)
  PASS  snapshot artifact light-popover.png / dark-popover.png / light-audio-0.png / dark-audio-0.png
--- [4/4] Runtime smoke ---
        baseline: ALIVE_3S
  PASS  daemon baseline stays alive 3s (no env)
        XY_SHOW_MAIN=1: ALIVE_3S
  PASS  XY_SHOW_MAIN=1 main window runtime alive 3s
  WARN  screencapture unavailable: could not create image from display (GUI session required)
=== Summary: 0 failed ===
PASS tests/e2e/build-and-ui-smoke.sh
```
- 说明：`swift build` 必须带 `--disable-sandbox`（不带会因环境 `sandbox_apply` 失败，属测试环境限制，非代码缺陷）。快照 48 张已通过 `sips -Z` 缩小后用 ViewImage 抽查（`light-main-总览仪表盘.png`、`light-popover.png`），浅/深两态渲染正常、无渲染异常；注意快照覆盖保留 SwiftUI 页面，新 AppKit 前端由静态审计 + 启动冒烟覆盖。

---

## 5. 自动化脚本清单与交付物

| 文件 | 类型 | 覆盖范围 | 最终实测 |
|---|---|---|---|
| `tests/e2e/power-accuracy.sh` | shell + swiftc | 静态 `liveWatts`/`apuMw` 隔离断言；`PowerCodec` 二补码/哨兵/越界解码；五态仲裁真值表；真实 `AppleSmartBattery` IORegistry 与 `debug.phx_pm_*` 采样对比 | **PASS**（57 checks / 0 fail，exit 0） |
| `tests/e2e/PowerAccuracyHarness.swift` | Swift harness | 上述 shell 调用的纯函数与 IORegistry 测试主体 | 随脚本编译运行 |
| `tests/e2e/macos26-audit.sh` | shell + system python3 | 平台锁、26+ API、无旧兼容/Catalyst、低耗电采样、前端 IA/色标/AA/44pt/图表、保留链路、emoji 扫描 | **PASS**（51 checks / 0 fail，exit 0） |
| `tests/e2e/build-and-ui-smoke.sh` | shell + system python3 | release 构建、`Tests/offline.sh`、`XY_SNAPSHOT_DIR` 48 张快照（25s 超时）、守护进程与 `XY_SHOW_MAIN=1` 启动冒烟 | **PASS**（0 failed，exit 0） |
| `tests/e2e/prototype-ui.spec.js` | Playwright (Node.js) | 补充：HTML 原型五态仲裁切换、统一写入状态机、外观切换/显式路由、44pt 命中/无 emoji/单层玻璃断言 | 语法 `node --check` 通过；本沙箱无 Playwright 浏览器二进制，未执行，不作为 gating 项。运行方式见文件头注释 |

所有脚本均使用 `/usr/bin/python3`（系统 Python 3.9.6）以避免沙箱 PATH 中 WorkBuddy Python shim 偶发挂起；每个脚本输出清晰 `PASS`/`FAIL` 与退出码。

---

## 6. 验证命令汇总（可复现）

```bash
cd ~/Desktop/780mmetal/XingyaoControlCenter
./tests/e2e/power-accuracy.sh       # 57 checks, 0 fail, exit 0
./tests/e2e/macos26-audit.sh        # 51 passed, 0 failed, exit 0
./tests/e2e/build-and-ui-smoke.sh   # 0 failed, exit 0
swift build -c release --disable-sandbox
bash Tests/offline.sh
XY_SNAPSHOT_DIR=/tmp/xy-snap .build/x86_64-apple-macosx/release/XingyaoControlCenter
XY_SHOW_MAIN=1 .build/x86_64-apple-macosx/release/XingyaoControlCenter
node --check tests/e2e/prototype-ui.spec.js
```

[测试结论: PASS]
