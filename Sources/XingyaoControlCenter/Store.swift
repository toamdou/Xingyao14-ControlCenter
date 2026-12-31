import Foundation
import SwiftUI
import AppKit
import CoreAudio

enum StatusBarStyle: String, CaseIterable, Identifiable {
    case powerBattery = "功率 + 电量"
    case powerTemp = "功率 + 温度"
    case powerGpu = "功率 + 频率"
    case powerOnly = "仅功率"
    case iconOnly = "仅图标"
    var id: String { rawValue }
}

enum HealthLevel: Int {
    case ok = 0, warn = 1, error = 2
    var color: Color {
        switch self {
        case .ok: return XYTheme.mint
        case .warn: return XYTheme.amber
        case .error: return XYTheme.coral
        }
    }
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

struct HealthItem: Identifiable {
    let id = UUID()
    let level: HealthLevel
    let text: String
}

/// Tailored to Xingyao 14 R10 / R10.1: no fake S0i3 green light, no RADV check.
private let launchEnvironment: [HealthItem] = {
    let fm = FileManager.default
    let tool = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Runtime/bin/python3.13")
    let p = Process()
    p.executableURL = tool
    p.arguments = ["-ISB", "-c", "import fcntl, tempfile, subprocess, math, pathlib"]
    var ready = false
    do { try p.run(); p.waitUntilExit(); ready = p.terminationStatus == 0 } catch {}
    let dependencies = [("调度服务", "/Users/Shared/gpu/r20-policy.py"), ("音效 HAL", "/Library/Audio/Plug-Ins/HAL/XingyaoAudio.driver"), ("电池桥", "/Library/PrivilegedHelperTools/local.xingyao.battery"), ("指纹服务", "/usr/local/libexec/ntidd"), ("780M 驱动", "/Library/Extensions/PhxAccel.kext")]
    var result = [HealthItem(level:ready ? .ok : .warn, text:ready ? "内置调度环境可用" : "内置调度环境缺失，请恢复完整控制中心")]
    for (name, path) in dependencies {
        let found = fm.fileExists(atPath:path)
        result.append(HealthItem(level:found ? .ok : .warn,text:name + (found ? " · 已安装" : " · 未安装，对应功能不可用")))
    }
    return result
}()

func evaluateHealth(_ t: Telemetry) -> [HealthItem] {
    var items: [HealthItem] = launchEnvironment

    if t.hangKills > 0 || t.gcFaultHex != "0x0" || t.vmNoMem > 0 || t.vmNoRes > 0 {
        items.append(HealthItem(level: .error,
            text: "GPU 内核：卡死恢复 \(t.hangKills) · Fault \(t.gcFaultHex) · 显存异常 \(t.vmNoMem + t.vmNoRes)"))
    } else {
        items.append(HealthItem(level: .ok, text: "GPU 内核稳定：0 卡死 · 0 VM Fault"))
    }

    if t.lab.values["phxs0ix_sleeps",default:0]>0 && t.lab.values["phxs0ix_s0i3_last_us"]==0 {
        items.append(HealthItem(level:.warn,text:"上次睡眠无 S0i3 驻留 · \(t.lab.blockers)"))
    }
    let policyRequested = (t.lab.values["phx_pm_mode"] ?? 0) != 0
    items.append(HealthItem(level: !t.dpmValid || (policyRequested && !t.rangeApplied) ? .warn : .ok,
                            text: "GPU 调频 · " + t.gpuPolicy + " · 已下发上限 " + t.gpuLimit))
    if t.zcFaults > 0 {
        items.append(HealthItem(level: .error, text: "送显：零拷贝异常 \(t.zcFaults) 次（请检查是否已回退 SSE）"))
    } else if t.lab.zcOff && t.zcEnabled == 0 {
        items.append(HealthItem(level: .warn, text: t.zcSummary))
    } else if t.iopOk > 0 {
        items.append(HealthItem(level: .ok, text: "送显累计 \(t.iopOk) 帧 · \(t.zcMode)"))
    } else {
        items.append(HealthItem(level: .warn, text: "送显：尚未收到 FrameBuffer 送显计数"))
    }

    if t.vcnUp == 0 {
        items.append(HealthItem(level: .error, text: t.lab.mediaGuard ? "VCN 受保护停用，检查唤醒队列记录" : "VCN 硬解未拉起"))
    } else if t.vcnStuck > 0 || t.mmvmFault != "0x0" {
        items.append(HealthItem(level: .error, text: "VCN 异常：卡死 \(t.vcnStuck) · MMHUB \(t.mmvmFault)"))
    } else if t.vcnAv1Cap == 0 {
        items.append(HealthItem(level: .warn, text: "VCN 已起，但 AV1 能力未开放"))
    } else {
        items.append(HealthItem(level: .ok,
            text: "VCN 就绪 · AV1/H.264/HEVC/VP9 · 提交 \(t.vcnSubmits) 次"))
    }

    if t.cppcSupported == 1 && t.epp >= 0 {
        items.append(HealthItem(level: .ok,
            text: "\(t.lab.scheduler) · 就绪 \(t.lab.ready)/16\(t.lowPowerMode ? "（低功耗模式）" : "")"))
    } else {
        items.append(HealthItem(level: .warn, text: "CPPC 不可用或读回失败"))
    }

    if !t.wifiUp {
        items.append(HealthItem(level: .warn, text: "Wi-Fi (en0) 未开启"))
    } else if t.awdlUp {
        items.append(HealthItem(level: .ok, text: "Wi-Fi 正常 · AirDrop/awdl0 已开"))
    } else if t.xyWifi == "speed" || t.awdlPolicy == "off" {
        items.append(HealthItem(level: .ok, text: "Wi-Fi 正常 · AWDL 按 \(t.xyWifi == "speed" ? "speed" : "off") 策略关闭"))
    } else {
        items.append(HealthItem(level: .warn, text: "Wi-Fi 正常 · awdl0 未激活"))
    }

    if t.s0ixReady == 1 {
        items.append(HealthItem(level: t.lab.disabled || t.lab.masks != t.lab.expected ? .warn : .ok,
            text: "运行时空闲 C-state=\(t.idleCstate) · C3 \(Int(t.c3Pct))% · \(t.lab.sleepState)"))
    } else {
        items.append(HealthItem(level: .warn, text: "PhxS0ix 运行时空闲未就绪"))
    }
    return items
}

final class TelemetryStore: ObservableObject {
    private let gentle = BackgroundECoreCage(initialEnabled: false)
    @Published var gentleCount = 0
    @Published var gentleEnabled = UserDefaults.standard.bool(forKey: "xyGentle") {
        didSet { UserDefaults.standard.set(gentleEnabled, forKey: "xyGentle"); updateGentle() }
    }
    private func updateGentle() {
        let v = telemetry.lab.values
        let allowed = ProcessInfo.processInfo.environment["XY_SNAPSHOT_DIR"] == nil && gentleEnabled && telemetry.battPresent && !telemetry.battExternal &&
            v["phxs0ix_clpc_ac"] == 0 && v["phxs0ix_clpc"] == 2 && v["phxs0ix_choose_cpu"] == 2 &&
            (v["phxs0ix_ecore_cnt"] ?? 0) > 0 && telemetry.lab.ready == "16"
        gentle.setEnabled(allowed)
        gentle.updatePowerSource(isExternal: telemetry.battExternal, battPresent: telemetry.battPresent)
        gentle.checkActiveMedia()
        gentleCount = gentle.cagedAppCount
    }
    @Published var telemetry = Telemetry()
    @Published var board54=Board54()
    let features55=Features55()
    let history54=History54()
    let care54=PanelCare54()
    private var prior54=Board54()
    @Published var powerHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var tempHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var healthItems: [HealthItem] = []
    @Published var worstLevel: HealthLevel = .ok
    @Published var style = StatusBarStyle(rawValue: UserDefaults.standard.string(forKey:"xyMenuStyle") ?? "") ?? .powerBattery { didSet { UserDefaults.standard.set(style.rawValue, forKey:"xyMenuStyle") } }
    @Published var toast: String = ""
    @Published var passwordlessHint: String = ""
    @Published var busy = false
    let sound = SpeakerController(preview: ProcessInfo.processInfo.environment["XY_SNAPSHOT_DIR"] != nil)
    private let collector = TelemetryCollector()
    private let pollQueue = DispatchQueue(label: "local.xingyao.cc.poll", qos: .utility)
    private var timer: Timer?
    private var toastWork: DispatchWorkItem?
    private var inFlight = false

    var ctlWritable: Bool { ControlBridge.ctlIsWritable }

    func start() {
        sound.poll()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.sound.poll()
            if CGDisplayIsAsleep(CGMainDisplayID()) == 0 { self.refresh() }
        }
        timer?.tolerance = 0.35
        passwordlessHint = ctlWritable ? "免密写入已开启" : "当前写入需管理员授权"
    }

    func stop() {
        gentle.setEnabled(false)
        care54.update(board54,telemetry,stop:true)
        sound.flush()
        timer?.invalidate()
        timer = nil
    }

    /// All sysctl / IOKit / file reads happen off the main thread.
    func refresh() {
        guard Thread.isMainThread else { DispatchQueue.main.async { [weak self] in self?.refresh() }; return }
        guard !inFlight else { return }
        inFlight = true
        pollQueue.async { [weak self] in
            guard let self = self else { return }
            let snap = self.collector.collect()
            self.prior54.update(snap)
            let board=self.prior54
            let items = evaluateHealth(snap)
            let worst = items.map(\.level).max(by: { $0.rawValue < $1.rawValue }) ?? .ok
            let writable = ControlBridge.ctlIsWritable
            DispatchQueue.main.async {
                self.inFlight = false
                let old=self.board54
                self.board54=board
                self.features55.update(snap,board)
                self.history54.accept(board,snap)
                self.care54.update(board,snap)
                if UserDefaults.standard.bool(forKey:"showKeys54"),old.fresh,board.fresh,old.cycle==board.cycle {
                    if old.mode != board.mode {self.features55.present("Fn+X · "+board.mode)}
                    if old.fields["kb"] != board.fields["kb"] {self.features55.present("键盘灯 · "+board.text("kb"))}
                    if old.fields["kbfn"] != board.fields["kbfn"] {self.features55.present("Fn 锁 · "+board.bit("kbfn"))}
                }
                self.telemetry = snap
                self.followPanel()
                self.updateGentle()
                self.healthItems = items
                self.worstLevel = worst
                self.passwordlessHint = writable ? "免密写入已开启" : "当前写入需管理员授权"
                self.powerHistory.append(snap.liveWatts)
                if self.powerHistory.count > 40 { self.powerHistory.removeFirst(self.powerHistory.count - 40) }
                self.tempHistory.append(snap.gfxTemp)
                if self.tempHistory.count > 40 { self.tempHistory.removeFirst(self.tempHistory.count - 40) }
            }
        }
    }

    func say(_ msg: String) {
        DispatchQueue.main.async { [weak self] in
            self?.toast = msg
            self?.toastWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.toast = "" }
            self?.toastWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
        }
    }

    func run(_ label: String, _ body: @escaping () throws -> Void) {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            defer { DispatchQueue.main.async { self?.busy = false } }
            do {
                try body()
                self?.say(label)
                self?.refresh()
            } catch {
                self?.say(error.localizedDescription)
            }
        }
    }

    @Published var panelPolicy = PanelPolicy(rawValue: UserDefaults.standard.string(forKey:"xyPanelPolicy") ?? "") ?? .manual {
        didSet { UserDefaults.standard.set(panelPolicy.rawValue,forKey:"xyPanelPolicy"); lastPanelTarget = 0 }
    }
    private var lastPanelTarget = 0.0
    private func followPanel() {
        guard panelPolicy != .manual, drrRequest == nil, telemetry.drrOn == false, telemetry.battPresent,
              let id = Screens.panel, CGDisplayIsActive(id) != 0, CGDisplayIsAsleep(id) == 0,
              let current = CGDisplayCopyDisplayMode(id), !FileManager.default.fileExists(atPath:"/var/db/phxboot.pending"), !FileManager.default.fileExists(atPath:"/var/db/vcnboot.pending") else { lastPanelTarget=0;return }
        let busy = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:CGEventType(rawValue: UInt32.max) ?? .keyDown) < 5
        let hz = (panelPolicy == .supply ? telemetry.battExternal : busy) ? 120.0 : 60.0
        guard hz != lastPanelTarget else { return }; lastPanelTarget=hz
        if abs(current.refreshRate-hz)>1 && !ControlBridge.setRefreshRate(hz,display:id,temporary:true) { say("当前分辨率无法切换指定刷新率") }
    }
    @Published var drrRequest: Bool?
    @Published var drrProgress = ""
    func requestDRR(_ enabled: Bool) {
        guard drrRequest == nil else { return }
        if enabled { panelPolicy = .manual }
        drrProgress = "正在保存 DRR 设置…"
        drrRequest = enabled
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try ControlBridge.write("drr", enabled ? "1" : "0", from: nil)
                self?.confirmDRR(DRRConfirmation(enabled, at: ProcessInfo.processInfo.systemUptime))
            } catch { self?.finishDRR(error.localizedDescription) }
        }
    }

    private func confirmDRR(_ request: DRRConfirmation) {
        var next = request
        let fm = FileManager.default
        let pending = fm.fileExists(atPath: "/var/db/phxboot.pending") || fm.fileExists(atPath: "/var/db/vcnboot.pending")
        let phase = next.check(now: ProcessInfo.processInfo.systemUptime, pending: pending,
            disabled: fm.fileExists(atPath: "/Users/Shared/gpu/phxboot-off") || fm.fileExists(atPath: "/Users/Shared/gpu/cppc-off"),
            saved: ControlBridge.read("drr"), enabled: sysctlInt("debug.phxfb_drr"),
            automatic: sysctlInt("debug.phxfb_drr_auto"), overrideHz: sysctlInt("debug.phxfb_drr_hz"))
        switch phase {
        case .boot, .waiting:
            let text = phase == .boot ? "设置已保存，启动保护结束后自动应用" : "设置已保存，正在等待驱动确认…"
            DispatchQueue.main.async { [weak self] in
                if self?.drrProgress != text { self?.drrProgress = text }
            }
            let snapshot = next
            pollQueue.asyncAfter(deadline: .now() + (phase == .boot ? 3.0 : 1.0)) { [weak self] in
                self?.confirmDRR(snapshot)
            }
        case .confirmed: finishDRR(request.requested ? "DRR 自动调节已开启" : "DRR 已关闭")
        case .replaced: finishDRR("DRR 设置已被其他操作更改")
        case .blocked: finishDRR("设置已保存，图形或电源服务已停用")
        case .expired: finishDRR("设置已保存，驱动尚未确认，请检查启动保护和电源服务")
        }
    }

    private func finishDRR(_ message: String) {
        let actual = sysctlInt("debug.phxfb_drr").map { $0 == 1 }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.telemetry.drrOn = actual
            self.drrRequest = nil
            self.drrProgress = ""
            self.say(message)
            self.refresh()
        }
    }

    func write(_ name: String, _ value: String, _ label: String) {
        run("\(label) 已下发") { try ControlBridge.write(name, value, from: nil) }
    }

    func setChargeLimit(_ limit: Int) {
        guard limit==0 || (50...99).contains(limit) else{return}
        run(limit==0 ? "已恢复不限充":"上限已回读 \(limit)%") {
            defer {self.collector.invalidateChargeCache()}
            try ControlBridge.applyChargeLimit(limit)
        }
    }

    func applyPreset(_ preset: String) {
        if telemetry.lab.power.hasPrefix("epp ") {say("请先退出手动 EPP");return}
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.busy = false } }
            do {
                try ControlBridge.applyPreset(preset, from: nil)
                if sysctlInt("debug.phxfb_drr") == 0, let hz = ControlBridge.refreshRate(forPreset: preset) {
                    if !ControlBridge.setRefreshRate(hz) { self.say("已保存电源策略，刷新率切换未确认"); self.refresh(); return }
                }
                let label = ["quiet":"安静","adaptive":"自适应","eco": "超级续航", "balanced": "智能均衡", "perf": "满血性能", "original": "原厂"][preset] ?? preset
                self.say("已保存\(label)预设，等待实际读数")
                self.refresh()
            } catch {
                self.say(error.localizedDescription)
            }
        }
    }

    func confirm(_ title: String, _ message: String, action: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "继续")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn { action() }
    }
}
