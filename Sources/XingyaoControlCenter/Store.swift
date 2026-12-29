import Foundation
import SwiftUI
import AppKit
import CoreAudio
import XYDSP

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
    if t.zcFaults > 0 {
        items.append(HealthItem(level: .error, text: "送显：零拷贝异常 \(t.zcFaults) 次（请检查是否已回退 SSE）"))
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
        let allowed = gentleEnabled && telemetry.battPresent && !telemetry.battExternal &&
            v["phxs0ix_clpc_ac"] == 0 && v["phxs0ix_clpc"] == 2 && v["phxs0ix_choose_cpu"] == 2 &&
            (v["phxs0ix_ecore_cnt"] ?? 0) > 0 && telemetry.lab.ready == "16"
        gentle.setEnabled(allowed)
        gentle.updatePowerSource(isExternal: telemetry.battExternal, battPresent: telemetry.battPresent)
        gentle.checkActiveMedia()
        gentleCount = gentle.cagedAppCount
    }
    @Published var telemetry = Telemetry()
    @Published var powerHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var tempHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var healthItems: [HealthItem] = []
    @Published var worstLevel: HealthLevel = .ok
    @Published var style: StatusBarStyle = .powerBattery
    @Published var toast: String = ""
    @Published var passwordlessHint: String = ""
    @Published var busy = false
    @Published var speakerMode = -1
    @Published var audioStatus = "原声"

    // MARK: Audio HAL params (plugin path preferred, XYDSP legacy fallback)
    //
    // Routing rule: the HAL plugin path is used whenever the plugin control
    // device is present; the legacy XYStart/XYStop/XYValid path runs ONLY
    // when the plugin device is absent (or its writes fail). The two engines
    // are mutually exclusive (XYStop() runs before either route starts).
    @Published var audioParams: AudioParams
    @Published var audioParamsIsFactory: Bool
    /// Mode whose factory preset the current params derive from (-1 = restored
    /// custom params with no identifiable factory base).
    @Published var audioParamsBaseMode: Int
    @Published var audioHALPresent = false
    @Published var audioLegacyReady = false
    @Published var audioRoute: AudioRoute = .none
    @Published var audioHALStatus: AudioHALStatus?
    /// True when the last save reached only the staging mirror because the
    /// ctl directory (755) rejected the direct write; a privileged install
    /// is then retried on the next params change (see persistAudioParams).
    @Published var audioParamsSavePendingPrivileged = false

    private var audioHALDeviceID: AudioObjectID = 0
    private var audioHALWasPresent = false
    private var audioHALLastFrames: Int64?
    private var audioHALLastPolls: Int64?
    private var audioHALLastProgress = Date()
    private var audioHALWatchdogTripped = false
    private var audioPushWork: DispatchWorkItem?
    private var audioSaveWork: DispatchWorkItem?
    private var lastPrivilegedSaveAttempt: AudioParams?

    init() {
        let initial = AudioParamsStore.loadInitial()
        audioParams = initial.params
        audioParamsIsFactory = initial.isFactory
        audioParamsBaseMode = initial.baseMode
    }

    private static let audioModeNames = ["原声", "音乐", "电影", "游戏", "通话"]
    private static let audioFactoryNames = ["音乐", "电影", "游戏", "通话"]

    func setSpeaker(_ mode: Int) {
        let target = min(3, max(-1, mode))
        audioPushWork?.cancel()
        audioPushWork = nil
        var fallbackNote = ""

        // Plugin-first path.
        if let device = AudioHALClient.findDevice() {
            audioHALDeviceID = device
            audioHALWasPresent = true
            audioHALPresent = true
            XYStop() // legacy engine must never run alongside the plugin
            if target < 0 {
                _ = AudioHALClient.setMode(-1, device: device)
                _ = AudioHALClient.setEnabled(false, device: device)
                speakerMode = -1
                audioRoute = .none
                audioHALStatus = nil
                audioHALLastFrames = nil
                audioHALWatchdogTripped = false
                audioStatus = "原声（HAL 透传）"
                return
            }
            // Untouched factory params follow the newly selected mode's
            // factory preset; user-customized params are preserved across
            // mode switches (use 恢复工厂值 to reload a preset explicitly).
            if audioParamsIsFactory {
                audioParams = AudioParams.factory(forMode: target)
                audioParamsBaseMode = target
                persistAudioParams(allowPrivileged: false)
            }
            let okEnabled = AudioHALClient.setEnabled(true, device: device)
            let okMode = AudioHALClient.setMode(target, device: device)
            let okParams = AudioHALClient.setParams(audioParams, device: device)
            if okEnabled && okMode && okParams {
                speakerMode = target
                audioRoute = .plugin
                audioHALWatchdogTripped = false
                audioHALLastFrames = nil
                audioHALLastProgress = Date()
                audioHALStatus = AudioHALClient.readStatus(device: device)
                audioStatus = audioHALStatus?.displayText ?? "HAL 处理中（等待状态）"
                return
            }
            // Plugin writes failed (device vanished mid-call): fall through
            // to the legacy path below and forget the stale device id.
            audioHALPresent = false
            audioHALWasPresent = false
            audioHALDeviceID = 0
            fallbackNote = "HAL 插件写入失败，已回退旧路径"
        } else {
            audioHALPresent = false
        }

        // Legacy XYDSP fallback (existing behaviour, unchanged).
        XYStop()
        speakerMode = -1
        audioRoute = .none
        audioHALStatus = nil
        audioStatus = fallbackNote.isEmpty ? "原声" : fallbackNote
        guard target >= 0, let file = Bundle.main.path(forResource: "P916F", ofType: "f32") else { return }
        let rc = XYStart(file, Int32(target))
        guard rc == 0 else {
            audioStatus = rc == -2 ? "请切换到内置扬声器" : "启动失败（\(rc)），请检查系统音频录制权限与 48 kHz 输出"
            return
        }
        speakerMode = target
        audioRoute = .legacy
        audioStatus = "等待音频"
    }

    /// Single entry point for every params slider/toggle in SpeakerCard.
    /// Clamps to ABI ranges, re-derives factory/user provenance, then pushes
    /// to the plugin debounced (~120 ms; smoothing is plugin-side) and
    /// persists debounced.
    func updateAudioParams(_ mutate: (inout AudioParams) -> Void) {
        var params = audioParams
        mutate(&params)
        params = params.clamped()
        guard params != audioParams else { return }
        audioParams = params
        if let mode = AudioParams.factoryMode(matching: params) {
            audioParamsIsFactory = true
            audioParamsBaseMode = mode
        } else {
            audioParamsIsFactory = false
        }
        scheduleAudioParamsPush()
        scheduleAudioParamsSave()
    }

    /// Reloads the factory preset for the current mode (or the params' base
    /// mode when sound is off) and clears the user customization.
    func resetAudioParamsToFactory() {
        let mode = speakerMode >= 0 ? speakerMode
            : (audioParamsBaseMode >= 0 ? audioParamsBaseMode : 0)
        audioPushWork?.cancel()
        audioPushWork = nil
        audioParams = AudioParamsStore.resetToFactory(mode: mode)
        audioParamsBaseMode = mode
        audioParamsIsFactory = true
        // Explicit user action: allow the one privileged install attempt
        // when ctl rejects the direct write.
        persistAudioParams(allowPrivileged: true)
        pushAudioParamsNow()
        say("已恢复\(Self.audioFactoryNames[min(3, max(0, mode))])工厂值")
    }

    private func scheduleAudioParamsPush() {
        audioPushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.pushAudioParamsNow() }
        audioPushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func pushAudioParamsNow() {
        guard let device = AudioHALClient.findDevice() else {
            audioHALPresent = false
            return
        }
        audioHALDeviceID = device
        audioHALPresent = true
        audioHALWasPresent = true
        _ = AudioHALClient.setParams(audioParams, device: device)
    }

    private func scheduleAudioParamsSave() {
        audioSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Factory values save silently (direct/staging only); user values
            // may use the privileged install, retried once per distinct value.
            self.persistAudioParams(allowPrivileged: !self.audioParamsIsFactory)
        }
        audioSaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// Saves to ctl directly when writable (passwordless 777); otherwise the
    /// staging mirror is updated and, with `allowPrivileged`, one admin-
    /// authorized install of the staged file is attempted per distinct value
    /// (existing runAdmin pattern in ControlBridge).
    private func persistAudioParams(allowPrivileged: Bool) {
        let snapshot = audioParams
        let outcome = AudioParamsStore.save(snapshot)
        if outcome == .ctlWritten {
            audioParamsSavePendingPrivileged = false
            lastPrivilegedSaveAttempt = nil
            return
        }
        audioParamsSavePendingPrivileged = true
        guard allowPrivileged, lastPrivilegedSaveAttempt != snapshot,
              let staged = AudioParamsStore.stageURL(for: snapshot) else { return }
        lastPrivilegedSaveAttempt = snapshot
        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {
                try ControlBridge.installAudioParamsFile(from: staged.path)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.audioParams == snapshot else { return }
                    self.audioParamsSavePendingPrivileged = false
                    self.lastPrivilegedSaveAttempt = nil
                }
            } catch {
                // Staging mirror still holds the params for app-side restore;
                // the ctl copy (read by the plugin at coreaudiod start) lags
                // until a later save succeeds. Flag stays set for the UI.
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.audioParams == snapshot else { return }
                    self.audioParamsSavePendingPrivileged = true
                }
            }
        }
    }

    /// Shared emergency-off path (manual button + watchdog): passthrough
    /// first, then the privileged marker write + coreaudiod restart.
    func disableAudioHAL(reason: String) {
        audioHALWatchdogTripped = true
        audioPushWork?.cancel()
        audioPushWork = nil
        if let device = AudioHALClient.findDevice() {
            audioHALDeviceID = device
            _ = AudioHALClient.setMode(-1, device: device)
            _ = AudioHALClient.setEnabled(false, device: device)
        }
        XYStop()
        speakerMode = -1
        audioRoute = .none
        audioHALStatus = nil
        audioHALLastFrames = nil
        audioHALLastPolls = nil
        audioStatus = reason
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try ControlBridge.disableAudioHALDriver()
            } catch {
                // Prompt cancelled / failed: local passthrough above still
                // applies, but the marker + coreaudiod restart did not run.
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.audioStatus = reason + "（停用标记未写入：\(error.localizedDescription)）"
                    self.say("音频驱动停用未完成：标记文件未能写入")
                }
            }
        }
    }

    /// Generalizes the old XYValid watchdog. Runs on the 2 s timer:
    /// plugin route -> xySt frame liveness (stall > 2 s, or the device
    /// disappearing while active, trips the shared disable path);
    /// legacy route -> the original XYValid check, unchanged.
    private func pollAudio() {
        let found = AudioHALClient.findDevice()
        let present = found != nil
        let wasPresent = audioHALWasPresent
        audioHALWasPresent = present
        audioHALPresent = present
        if let found { audioHALDeviceID = found }
        audioLegacyReady = AudioHALClient.legacySpeakerReady()

        if wasPresent && !present && audioRoute == .plugin {
            disableAudioHAL(reason: "HAL 插件设备消失，已停用驱动并恢复原声")
            return
        }
        guard speakerMode >= 0 else { return }

        if audioRoute == .plugin {
            guard present, let device = found else { return }
            guard let status = AudioHALClient.readStatus(device: device) else {
                if !audioHALWatchdogTripped, Date().timeIntervalSince(audioHALLastProgress) > 2.0 {
                    disableAudioHAL(reason: "HAL 状态读取失败（帧计数停滞），已停用驱动并恢复原声")
                }
                return
            }
            audioHALStatus = status
            audioStatus = status.displayText
            if let frames = status.frames { audioHALLastFrames = frames }
            // Liveness key = plugin `polls` counter (increments on every xySt
            // read). Frame-count stall alone must NOT trip: the tap IOProc
            // does not run during silence, so frames legitimately freeze
            // while paused (live-verified in the plugin spike). Read failure
            // (above) and device disappearance remain trip conditions.
            if let polls = status.polls {
                if polls != audioHALLastPolls {
                    audioHALLastPolls = polls
                    audioHALLastProgress = Date()
                } else if !audioHALWatchdogTripped,
                          Date().timeIntervalSince(audioHALLastProgress) > 2.0 {
                    disableAudioHAL(reason: "HAL 状态计数停滞，已停用驱动并恢复原声")
                    return
                }
            } else {
                // Old plugin build without polls: a successful read is the
                // liveness evidence instead.
                audioHALLastProgress = Date()
            }
        } else if audioRoute == .legacy {
            if XYValid() == 0 { setSpeaker(-1); audioStatus = "输出改变或音频格式不兼容，已恢复原声" }
            else { audioStatus = "已处理 \(XYFrames()) 帧（旧 XYDSP 路径）" }
        }
    }

    private let collector = TelemetryCollector()
    private let pollQueue = DispatchQueue(label: "local.xingyao.cc.poll", qos: .utility)
    private var timer: Timer?
    private var toastWork: DispatchWorkItem?
    private var inFlight = false

    var ctlWritable: Bool { ControlBridge.ctlIsWritable }

    func start() {
        pollAudio()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.pollAudio()
            if CGDisplayIsAsleep(CGMainDisplayID()) == 0 { self.refresh() }
        }
        timer?.tolerance = 0.35
        passwordlessHint = ctlWritable ? "免密写入已开启" : "当前写入需管理员授权"
    }

    func stop() {
        gentle.setEnabled(false)
        audioPushWork?.cancel()
        audioSaveWork?.cancel()
        // XYStop() only tears down the legacy in-process engine. An active
        // HAL plugin route intentionally survives app exit (processing lives
        // in coreaudiod by design; use 停用音频驱动 to turn it off).
        XYStop()
        timer?.invalidate()
        timer = nil
    }

    /// All sysctl / IOKit / file reads happen off the main thread.
    func refresh() {
        guard !inFlight else { return }
        inFlight = true
        pollQueue.async { [weak self] in
            guard let self = self else { return }
            let snap = self.collector.collect()
            let items = evaluateHealth(snap)
            let worst = items.map(\.level).max(by: { $0.rawValue < $1.rawValue }) ?? .ok
            let writable = ControlBridge.ctlIsWritable
            DispatchQueue.main.async {
                self.inFlight = false
                self.telemetry = snap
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

    @Published var drrRequest: Bool?
    func requestDRR(_ enabled: Bool) {
        guard drrRequest == nil else { return }
        drrRequest = enabled
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var message = "DRR 未确认，请检查电源管理服务"
            do {
                try ControlBridge.write("drr", enabled ? "1" : "0", from: nil)
                for _ in 0..<60 {
                    if sysctlInt("debug.phxfb_drr") == (enabled ? 1 : 0) && (!enabled || (sysctlInt("debug.phxfb_drr_auto") == 1 && sysctlInt("debug.phxfb_drr_hz") == 0)) {
                        message = enabled ? "DRR 自动调节已开启" : "DRR 已关闭"
                        break
                    }
                    Thread.sleep(forTimeInterval: 0.25)
                }
            } catch { message = error.localizedDescription }
            let result = message
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.telemetry.drrOn = sysctlInt("debug.phxfb_drr").map { $0 == 1 }
                self.drrRequest = nil
                self.say(result)
                self.refresh()
            }
        }
    }

    func write(_ name: String, _ value: String, _ label: String) {
        run("\(label) 已下发") { try ControlBridge.write(name, value, from: nil) }
    }

    func setChargeLimit(_ limit: Int) {
        guard limit == 0 || limit == 80 else { return }
        let enabling = limit == 80
        let title = enabling ? "开启 80% 充电上限" : "恢复 100% 充电"
        let message = enabling
            ? "将把 debug.xingyao_charge_limit 设为 80，让电池充电停在 80% 左右以减缓老化。需要管理员授权，驱动仅接受 0 或 80，写入后会回读校验；失败会尝试恢复原策略。"
            : "将把 debug.xingyao_charge_limit 设为 0，取消 80% 上限并允许充满。需要管理员授权，写入后会回读校验。"
        confirm(title, message) {
            self.run(enabling ? "已设置 80% 充电上限" : "已恢复 100% 充电") {
                try ControlBridge.applyChargeLimit(limit)
                self.collector.invalidateChargeCache()
            }
        }
    }

    func applyPreset(_ preset: String) {
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.busy = false } }
            do {
                try ControlBridge.applyPreset(preset, from: nil)
                if let hz = ControlBridge.refreshRate(forPreset: preset) {
                    _ = ControlBridge.setRefreshRate(hz)
                }
                let label = ["eco": "超级续航", "balanced": "智能均衡", "perf": "满血性能", "original": "原厂"][preset] ?? preset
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
