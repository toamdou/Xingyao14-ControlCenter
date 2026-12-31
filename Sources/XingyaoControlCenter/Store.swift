import Foundation
import SwiftUI
import AppKit
import CoreAudio
import Combine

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
func evaluateHealth(_ t: Telemetry) -> [HealthItem] {
    var items: [HealthItem] = []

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

/// 兼容门面：保留全部既有 @Published 属性与方法签名，内部由 SamplingEngine /
/// DomainPublisher / CommandBus 驱动；主线程不再执行 sound.poll() 或 2 s 全量刷新。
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

    // MARK: R38 后端组件（供新旧前端直接调用）
    let collector = TelemetryCollector()
    let engine: SamplingEngine
    let commandBus = CommandBus()
    let domainPublisher = DomainPublisher()

    private var toastWork: DispatchWorkItem?
    private let legacyLock = NSLock()
    private var lastLegacyPublish = 0.0
    private var pendingSnap: Telemetry?
    private let soundLock = NSLock()
    private var lastSoundPoll = 0.0

    var ctlWritable: Bool { ControlBridge.ctlIsWritable }

    init() {
        self.engine = SamplingEngine(collector: self.collector)
        wireEngine()
        wireCommandBus()
    }

    private func wireEngine() {
        engine.onSnapshot = { [weak self] snap in
            guard let self else { return }
            self.domainPublisher.publish(snap)
            self.scheduleLegacyPublish(snap)
        }
        engine.onStateChange = { [weak self] state in
            guard let self else { return }
            var snap = self.domainPublisher.latest
            snap.samplingState = state
            self.domainPublisher.publish(snap)
        }
    }

    private func wireCommandBus() {
        commandBus.onStateChange = { [weak self] state, text in
            guard let self else { return }
            DispatchQueue.main.async {
                self.busy = (state == .pending || state == .authorizing)
                if state == .confirmed || state == .failed {
                    if state == .failed { self.drrRequest = nil; self.drrProgress = "" }
                    if !text.isEmpty { self.say(text) }
                }
            }
        }
        commandBus.onWriteSettled = { [weak self] in
            self?.engine.wakeForWrite()
        }
        commandBus.onInvalidateChargeCache = { [weak self] in
            self?.collector.invalidateChargeCache()
        }
        commandBus.onDRRStateChange = { [weak self] request, progress in
            DispatchQueue.main.async {
                self?.drrRequest = request
                self?.drrProgress = progress
            }
        }
    }

    // MARK: 对外可见性 / 活跃度 / 写入回读接口

    func setVisible(_ visible: Bool) { engine.setVisible(visible) }
    func setUserActive(_ active: Bool) { engine.setUserActive(active) }
    func wakeForWrite() { engine.wakeForWrite() }
    func invalidateChargeCache() {
        collector.invalidateChargeCache()
        engine.wakeNow()
    }

    func start() {
        engine.start()
        scheduleSoundPoll()
        passwordlessHint = ctlWritable ? "免密写入已开启" : "当前写入需管理员授权"
    }

    func stop() {
        gentle.setEnabled(false)
        care54.update(board54,telemetry,stop:true)
        sound.flush()
        engine.stop()
    }

    /// 兼容入口：唤醒采样引擎；所有 sysctl / IOKit / 文件读取均在 .utility 串行队列。
    func refresh() {
        guard Thread.isMainThread else { DispatchQueue.main.async { [weak self] in self?.refresh() }; return }
        engine.wakeNow()
    }

    /// 将旧 @Published 扇出节流至 <= 2 Hz，同时立即按域发布给新 AppKit 前端。
    private func scheduleLegacyPublish(_ snap: Telemetry) {
        legacyLock.lock()
        pendingSnap = snap
        let now = MonotonicClock.nowSeconds()
        let due = now - lastLegacyPublish >= 0.45
        if due { lastLegacyPublish = now }
        legacyLock.unlock()
        guard due else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.legacyLock.lock()
            let latest = self.pendingSnap ?? snap
            self.pendingSnap = nil
            self.legacyLock.unlock()
            self.applyLegacySnapshot(latest)
        }
    }

    private func applyLegacySnapshot(_ snap: Telemetry) {
        prior54.update(snap)
        let board=prior54
        let items = evaluateHealth(snap)
        let worst = items.map(\.level).max(by: { $0.rawValue < $1.rawValue }) ?? .ok
        let writable = ControlBridge.ctlIsWritable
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
        // 不可观测时沿用上一点，避免图表把「—」误画为 0 W
        if snap.arbitratedLiveWatts > 0 { self.powerHistory.append(snap.liveWatts) }
        else if let last = self.powerHistory.last { self.powerHistory.append(last) }
        if self.powerHistory.count > 40 { self.powerHistory.removeFirst(self.powerHistory.count - 40) }
        self.tempHistory.append(snap.gfxTemp)
        if self.tempHistory.count > 40 { self.tempHistory.removeFirst(self.tempHistory.count - 40) }
        scheduleSoundPoll()
    }

    /// sound.poll() 必须在 .utility 队列执行而非主线程。
    private func scheduleSoundPoll() {
        soundLock.lock()
        let now = MonotonicClock.nowSeconds()
        let due = now - lastSoundPoll >= 2.0
        if due { lastSoundPoll = now }
        soundLock.unlock()
        guard due else { return }
        commandBus.scheduleBackground { [weak self] in self?.sound.poll() }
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
        commandBus.submit(WriteCommand(kind: .policy, key: "legacy", label: label, body: body))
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
        commandBus.submit(WriteCommand(
            kind: .drr, key: "drr", value: enabled ? "1" : "0",
            label: enabled ? "DRR 自动调节已开启" : "DRR 已关闭"
        ))
    }

    func write(_ name: String, _ value: String, _ label: String) {
        commandBus.submit(WriteCommand(kind: .ctlWrite, key: name, value: value, label: label))
    }

    func setChargeLimit(_ limit: Int) {
        guard limit==0 || (50...99).contains(limit) else{return}
        commandBus.submit(WriteCommand(
            kind: .chargeLimit, key: "limit", value: String(limit),
            label: limit==0 ? "已恢复不限充" : "上限已回读 \(limit)%"
        ))
    }

    func applyPreset(_ preset: String) {
        if telemetry.lab.power.hasPrefix("epp ") {say("请先退出手动 EPP");return}
        let label = ["quiet":"安静","adaptive":"自适应","eco": "超级续航", "balanced": "智能均衡", "perf": "满血性能", "original": "原厂"][preset] ?? preset
        commandBus.submit(WriteCommand(kind: .preset, key: preset, label: "已保存\(label)预设"))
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
