import Foundation
import CoreAudio
import AppKit

final class SpeakerController: ObservableObject {
    static let names = ["原声", "音乐", "电影", "游戏", "通话"]
    @Published private(set) var mode = -1
    @Published private(set) var params = AudioParams.factory(forMode: 0)
    @Published private(set) var available = false
    @Published private(set) var message = "正在连接扬声器…"
    @Published private(set) var failure: String?
    @Published private(set) var hal: AudioHALStatus?
    @Published private(set) var protection: String?
    @Published private(set) var outputAvailable = false
    @Published private(set) var outputVolume: Double?
    @Published private(set) var outputMuted: Bool?
    @Published private(set) var enginePaused = false
    @Published private(set) var frontmostBundleID: String?
    @Published private(set) var frontmostAppName: String?
    @Published private(set) var mappedModeForFrontmost: Int?
    @Published private(set) var appProfileAuto = AppProfileStore.autoSwitchEnabled
    @Published private(set) var appProfileCount = AppProfileStore.count
    static let pauseMarkerPath = "/Users/Shared/gpu/audio-hal-off"
    private var pending: DispatchWorkItem?
    private var volumePending: DispatchWorkItem?
    private var device: AudioObjectID?
    private var confirmed = AudioParams.factory(forMode: 0)
    private var lastFrames: Int64?
    private var lastEngine: Int64?
    private var stalled = 0
    private var restorePending = true
    private var workspaceObserver: NSObjectProtocol?
    private var lastActiveBundleID: String?
    private var pendingAppMode: Int?

    init(preview: Bool = false) {
        if preview {
            available = true
            mode = 0
            message = "内置扬声器"
            hal = AudioHALStatus(route: "processing", frames: 0, sampleRate: 48000, version: "1.3",
                                 mode: 0, enabled: true, engineFrames: 0, tapActive: true,
                                 badFormat: false, firLoaded: true, firActive: true,
                                 tapFormat: "48000Hz ch=2 bits=32", paramsClamped: false,
                                 paramsSchema: 2, captureEngine: true, captureRoute: false)
            outputAvailable = true
            outputVolume = 0.65
            outputMuted = false
            frontmostAppName = "预览"
        } else {
            workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                self?.handleActiveApp(app?.bundleIdentifier, name: app?.localizedName)
            }
            refreshFrontmostApp()
        }
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
    }

    private func refreshOutput() {
        enginePaused = FileManager.default.fileExists(atPath: Self.pauseMarkerPath)
        guard let state = AudioHALClient.readSpeakerOutput() else {
            outputAvailable = false
            return
        }
        outputAvailable = true
        if volumePending == nil, let volume = state.volume { outputVolume = volume }
        if let muted = state.muted { outputMuted = muted }
    }

    func setOutputVolume(_ value: Double) {
        guard outputAvailable else { return }
        let clamped = min(1, max(0, value.isFinite ? value : 0))
        outputVolume = clamped
        volumePending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushOutputVolume() }
        volumePending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    func flushOutputVolume() {
        guard volumePending != nil else { return }
        volumePending?.cancel(); volumePending = nil
        guard outputAvailable, let requested = outputVolume else { return }
        if let actual = AudioHALClient.setSpeakerOutputVolume(requested) {
            outputVolume = actual
        } else {
            if let state = AudioHALClient.readSpeakerOutput(), let volume = state.volume { outputVolume = volume }
        }
    }

    func setOutputMuted(_ muted: Bool) {
        guard outputAvailable else { return }
        outputMuted = muted
        if let actual = AudioHALClient.setSpeakerOutputMuted(muted) {
            outputMuted = actual
        } else if let state = AudioHALClient.readSpeakerOutput(), let actual = state.muted {
            outputMuted = actual
        }
    }

    func poll() {
        refreshOutput()
        guard let id = AudioHALClient.findDevice(), let status = AudioHALClient.readStatus(device: id) else {
            available = false
            hal = nil
            message = "音效驱动未连接"
            restorePending = true
            device = nil
            pending?.cancel(); pending = nil
            params = confirmed
            return
        }
        let changed = device != id
        device = id
        hal = status
        let speakerOK = AudioHALClient.speakerReady()
        available = status.ready && speakerOK
        guard available else {
            message = speakerOK ? "音频链路未就绪（\(status.route ?? "未知")）" : "请使用 48 kHz 内置扬声器"
            restorePending = true
            pending?.cancel(); pending = nil
            params = confirmed
            return
        }
        let live = status.enabled == true ? (status.mode ?? -1) : -1
        if live >= 0 { restorePending = false }
        if changed && live == -1 { restorePending = true }
        if live == -1, restorePending {
            restorePending = false
            if let saved = UserDefaults.standard.object(forKey: "speaker.mode") as? Int,
               (0...3).contains(saved) {
                select(saved)
                return
            }
        }
        if changed || live != mode {
            pending?.cancel(); pending = nil
            mode = (0...3).contains(live) ? live : -1
            if mode >= 0 {
                confirmed = AudioHALClient.readParams(device: id) ?? .factory(forMode: mode)
                params = confirmed
                protection = nil
            }
            stalled = 0
        }
        if mode >= 0, let frames = status.frames, let engine = status.engineFrames,
           let previous = lastFrames, let processed = lastEngine, frames > previous, engine == processed {
            stalled += 1
            if stalled >= 3 {
                // Processing thread stopped advancing while IO frames continue:
                // fall back to bit-exact bypass instead of leaving the user with
                // a silently unprocessed/stalled chain. Re-select a mode to retry.
                _ = AudioHALClient.setEnabled(false, device: id)
                protection = "驱动引擎计数停滞，已自动切回原声。请重新选择模式重试。"
                stalled = 0
                pending?.cancel(); pending = nil
                mode = -1
                params = confirmed
                lastFrames = nil
                lastEngine = nil
                message = "已自动旁通原声"
                return
            }
        } else {
            stalled = 0
        }
        lastFrames = status.frames
        lastEngine = status.engineFrames
        message = mode < 0 ? (protection != nil ? "已自动旁通原声" : "原声")
                           : (stalled >= 2 || status.route != "processing" ? "音效未生效" : "内置扬声器")
        tryApplyPendingAppProfile()
    }

    func select(_ target: Int) {
        guard (-1...3).contains(target), available, let id = device else { return }
        flush()
        protection = nil
        restorePending = false
        let next = target < 0 ? confirmed : AudioParamsStore.profile(target)
        guard apply(target, next, id) else {
            if !apply(mode, confirmed, id) { _ = AudioHALClient.setEnabled(false, device: id) }
            failure = "驱动未确认切换，请检查扬声器输出。"
            poll()
            return
        }
        mode = target
        confirmed = next
        params = next
        failure = nil
        stalled = 0
        lastFrames = nil; lastEngine = nil
        UserDefaults.standard.set(target, forKey: "speaker.mode")
        message = target < 0 ? "原声" : "内置扬声器"
    }

    private func apply(_ target: Int, _ p: AudioParams, _ id: AudioObjectID) -> Bool {
        if target < 0 {
            guard AudioHALClient.setEnabled(false, device: id), AudioHALClient.setMode(-1, device: id) else { return false }
        } else {
            guard AudioHALClient.setMode(target, device: id), AudioHALClient.setParams(p, device: id),
                  AudioHALClient.readParams(device: id) == p, AudioHALClient.setEnabled(true, device: id) else { return false }
        }
        guard let s = AudioHALClient.readStatus(device: id) else { return false }
        return s.mode == target && s.enabled == (target >= 0) && (target < 0 || (s.ready && s.route == "processing"))
    }

    func edit(_ change: (inout AudioParams) -> Void) {
        guard available, mode >= 0 else { return }
        var next = params
        change(&next)
        params = next.clamped()
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055, execute: work)
    }

    func flush() {
        guard pending != nil else { return }
        pending?.cancel(); pending = nil
        guard mode >= 0, available, let id = device,
              let status = AudioHALClient.readStatus(device: id), status.enabled == true, status.mode == mode,
              status.ready, AudioHALClient.setParams(params, device: id), AudioHALClient.readParams(device: id) == params else {
            params = confirmed
            failure = "参数未获驱动确认，请重试。"
            return
        }
        confirmed = params
        AudioParamsStore.save(params, forMode: mode)
        failure = nil
    }

    func reset() {
        edit { $0 = .factory(forMode: mode) }
        flush()
    }

    // MARK: Per-application / dynamic profile

    func refreshFrontmostApp() {
        let app = NSWorkspace.shared.frontmostApplication
        frontmostBundleID = app?.bundleIdentifier
        frontmostAppName = app?.localizedName
        mappedModeForFrontmost = frontmostBundleID.flatMap { AppProfileStore.mode(forBundleID: $0) }
        appProfileAuto = AppProfileStore.autoSwitchEnabled
        appProfileCount = AppProfileStore.count
    }

    /// Called from the NSWorkspace activation observer (and testable directly).
    /// Applies the mapped mode only when the frontmost application changes, so
    /// a manual mode selection in the same app is not forcibly reverted.
    func handleActiveApp(_ bundleID: String?, name: String? = nil) {
        if let name { frontmostAppName = name }
        if let bundleID { frontmostBundleID = bundleID }
        mappedModeForFrontmost = bundleID.flatMap { AppProfileStore.mode(forBundleID: $0) }
        appProfileAuto = AppProfileStore.autoSwitchEnabled
        appProfileCount = AppProfileStore.count
        guard bundleID != lastActiveBundleID else { return }
        lastActiveBundleID = bundleID
        guard AppProfileStore.autoSwitchEnabled,
              let bundleID,
              let target = AppProfileStore.mode(forBundleID: bundleID),
              (0...3).contains(target) else { return }
        pendingAppMode = target
        tryApplyPendingAppProfile()
    }

    private func tryApplyPendingAppProfile() {
        guard let target = pendingAppMode, available, device != nil else { return }
        pendingAppMode = nil
        if mode != target { select(target) }
    }

    func setAppProfileAuto(_ enabled: Bool) {
        AppProfileStore.autoSwitchEnabled = enabled
        appProfileAuto = enabled
        lastActiveBundleID = nil
        if enabled { handleActiveApp(frontmostBundleID, name: frontmostAppName) }
    }

    func setFrontmostAppMode(_ target: Int?) {
        guard let bundleID = frontmostBundleID, !bundleID.isEmpty else { return }
        AppProfileStore.setMode(target, forBundleID: bundleID)
        mappedModeForFrontmost = target
        appProfileCount = AppProfileStore.count
    }

    func clearAppProfiles() {
        AppProfileStore.clear()
        appProfileCount = 0
        mappedModeForFrontmost = nil
    }
}
