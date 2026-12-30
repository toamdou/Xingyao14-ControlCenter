import Foundation
import CoreAudio

final class SpeakerController: ObservableObject {
    static let names = ["原声", "音乐", "电影", "游戏", "通话"]
    @Published private(set) var mode = -1
    @Published private(set) var params = AudioParams.factory(forMode: 0)
    @Published private(set) var available = false
    @Published private(set) var message = "正在连接扬声器…"
    @Published private(set) var failure: String?
    private var pending: DispatchWorkItem?
    private var device: AudioObjectID?
    private var confirmed = AudioParams.factory(forMode: 0)
    private var lastFrames: Int64?
    private var lastEngine: Int64?
    private var stalled = 0
    private var initialized = false

    init(preview: Bool = false) {
        if preview {
            available = true
            mode = 0
            message = "内置扬声器"
        }
    }

    func poll() {
        guard let id = AudioHALClient.findDevice(), let status = AudioHALClient.readStatus(device: id) else {
            available = false
            message = "音效驱动未连接"
            device = nil
            pending?.cancel(); pending = nil
            params = confirmed
            return
        }
        let changed = device != id
        device = id
        available = status.ready && AudioHALClient.speakerReady()
        guard available else {
            message = "请使用 48 kHz 内置扬声器"
            pending?.cancel(); pending = nil
            params = confirmed
            return
        }
        let live = status.enabled == true ? (status.mode ?? -1) : -1
        if !initialized {
            initialized = true
            if live == -1, let saved = UserDefaults.standard.object(forKey: "speaker.mode") as? Int,
               (0...3).contains(saved) { select(saved); return }
        }
        if changed || live != mode {
            pending?.cancel(); pending = nil
            mode = (0...3).contains(live) ? live : -1
            if mode >= 0 {
                confirmed = AudioHALClient.readParams(device: id) ?? .factory(forMode: mode)
                params = confirmed
            }
            stalled = 0
        }
        if mode >= 0, let frames = status.frames, let engine = status.engineFrames,
           let previous = lastFrames, let processed = lastEngine, frames > previous, engine == processed {
            stalled += 1
        } else { stalled = 0 }
        lastFrames = status.frames
        lastEngine = status.engineFrames
        message = mode < 0 ? "原声" : (stalled >= 2 || status.route != "processing" ? "音效未生效" : "内置扬声器")
    }

    func select(_ target: Int) {
        guard (-1...3).contains(target), available, let id = device else { return }
        flush()
        let next = target < 0 ? confirmed : AudioParamsStore.profile(target)
        guard apply(target, next, id) else {
            if !apply(mode, confirmed, id) { _ = AudioHALClient.setEnabled(false, device: id) }
            initialized = true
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
}
