import Foundation
import Darwin
import CoreGraphics
import AppKit
import IOKit
import IOKit.ps

// MARK: - 单调时钟

enum MonotonicClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    /// mach_absolute_time() 转换为秒（Double）。
    static func nowSeconds() -> Double {
        let ticks = mach_absolute_time()
        return Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1e9
    }

    /// 相对 from 的单调经过秒数（恒非负）。
    static func delta(from: Double) -> Double {
        max(0.0, nowSeconds() - from)
    }
}

// MARK: - 六态采样状态机

enum SamplingState: String {
    case suspended
    case eventDriven
    case visibleActive
    case visibleIdle
    case waking
    case writeFollowUp
}

/// 分层通道周期（毫秒）；nil 表示该通道暂停。
struct ChannelSchedule {
    var p0Ms: Int?
    var p1Ms: Int?
    var p2Ms: Int?
    var p3Ms: Int?
    var effectiveSampleHz: Double = 0

    static let suspended = ChannelSchedule(p0Ms: nil, p1Ms: nil, p2Ms: nil, p3Ms: nil, effectiveSampleHz: 0)
    static let waking = ChannelSchedule(p0Ms: 250, p1Ms: 250, p2Ms: 250, p3Ms: nil, effectiveSampleHz: 2.0)
    static let eventDriven = ChannelSchedule(p0Ms: 10000, p1Ms: 10000, p2Ms: 30000, p3Ms: nil, effectiveSampleHz: 0.1)
    static let visibleActive = ChannelSchedule(p0Ms: 400, p1Ms: 1000, p2Ms: 10000, p3Ms: nil, effectiveSampleHz: 2.0)
    static let visibleIdle = ChannelSchedule(p0Ms: 1000, p1Ms: 2000, p2Ms: 12000, p3Ms: nil, effectiveSampleHz: 1.0)
    static let writeFollowUp = ChannelSchedule(p0Ms: 500, p1Ms: 1000, p2Ms: nil, p3Ms: 500, effectiveSampleHz: 2.0)

    func forState(_ state: SamplingState) -> ChannelSchedule {
        switch state {
        case .suspended: return .suspended
        case .eventDriven: return .eventDriven
        case .visibleActive: return .visibleActive
        case .visibleIdle: return .visibleIdle
        case .waking: return .waking
        case .writeFollowUp: return .writeFollowUp
        }
    }

    var minimumIntervalMs: Int? {
        [p0Ms, p1Ms, p2Ms, p3Ms].compactMap { $0 }.min()
    }
}

// MARK: - SamplingEngine

/// 自适应采样引擎：专用 .utility 串行队列 + DispatchSourceTimer + IOKit/NSWorkspace 事件驱动。
/// 事件回调只投递一次性唤醒信号，绝不在回调中读取 IORegistry/sysctl。
final class SamplingEngine {
    private let collector: TelemetryCollector
    private let queue = DispatchQueue(label: "local.xingyao.cc.sampler", qos: .utility)
    private let lock = NSLock()
    private var wakeSource: DispatchSourceUserDataAdd?
    private var timer: DispatchSourceTimer?
    private var notificationPort: IONotificationPortRef?
    private var runLoopSource: CFRunLoopSource?
    private var batteryInterest: io_object_t = 0
    private var powerSourceRunLoopSource: CFRunLoopSource?
    private var workspaceTokens: [NSObjectProtocol] = []
    private var appTokens: [NSObjectProtocol] = []
    private var started = false
    private var visible = false
    private var userActive = true
    private var lastUserActivity = MonotonicClock.nowSeconds()
    private var writeFollowUpUntil: Double = 0
    private var wakingUntil: Double = 0
    private var lastRun: (p0: Double, p1: Double, p2: Double, p3: Double) = (0, 0, 0, 0)
    private var suspendedForSystem = false

    private var _state: SamplingState = .eventDriven
    var state: SamplingState {
        lock.lock()
        let s = _state
        lock.unlock()
        return s
    }

    var onSnapshot: ((Telemetry) -> Void)?
    var onStateChange: ((SamplingState) -> Void)?

    init(collector: TelemetryCollector) {
        self.collector = collector
    }

    deinit { stop() }

    // MARK: 公共控制接口

    func start() {
        lock.lock()
        if started { lock.unlock(); return }
        started = true
        let initial: SamplingState = suspendedForSystem ? .suspended : (visible ? .visibleActive : .eventDriven)
        lock.unlock()

        installEventSources()
        transition(to: initial)
        installTimer()
        // 启动首轮采集在后台完成，绝不阻塞主线程首帧
        queue.async { [weak self] in self?.runChannels(force: true) }
    }

    func stop() {
        lock.lock()
        let wasStarted = started
        started = false
        lock.unlock()
        guard wasStarted else { return }
        removeEventSources()
        cancelTimer()
        transition(to: .suspended)
    }

    func setVisible(_ visible: Bool) {
        lock.lock()
        let changed = self.visible != visible
        self.visible = visible
        if visible {
            self.userActive = true
            self.lastUserActivity = MonotonicClock.nowSeconds()
        }
        let systemSuspended = self.suspendedForSystem
        lock.unlock()
        collector.setVisible(visible)
        guard changed, !systemSuspended else { return }
        queue.async { [weak self] in
            guard let self else { return }
            if visible {
                self.transition(to: .visibleActive)
                self.runChannels(force: true)
            } else if self.state != .writeFollowUp {
                self.transition(to: .eventDriven)
            }
        }
    }

    func setUserActive(_ active: Bool) {
        lock.lock()
        self.userActive = active
        if active { self.lastUserActivity = MonotonicClock.nowSeconds() }
        let isVisible = self.visible
        lock.unlock()
        if active, isVisible {
            queue.async { [weak self] in
                guard let self else { return }
                if self.state == .visibleIdle { self.transition(to: .visibleActive) }
            }
        }
    }

    /// 写入后进入 3–5 s 高频回读确认（P3），随后回落稳态。
    func wakeForWrite() {
        lock.lock()
        writeFollowUpUntil = MonotonicClock.nowSeconds() + 4.0
        let blocked = suspendedForSystem
        lock.unlock()
        guard !blocked else { return }
        queue.async { [weak self] in
            guard let self else { return }
            self.transition(to: .writeFollowUp)
            self.runChannels(force: true)
        }
    }

    /// 主动唤醒采样；未 start 时执行一轮完整采集（离线快照兼容）。
    func wakeNow() {
        let isRunning: Bool = {
            lock.lock()
            let v = started
            lock.unlock()
            return v
        }()
        if !isRunning {
            queue.async { [weak self] in self?.runChannels(force: true) }
            return
        }
        signalWake()
    }

    /// 睡眠/唤醒、gPmMs 变化或驱动停顿后使驱动新鲜度门控失效。
    func invalidateDriverGate() {
        queue.async { [weak self] in
            guard let self else { return }
            self.collector.invalidateDriverGate()
            self.collector.resetFilters()
        }
    }

    // MARK: 事件源（仅投递一次性唤醒信号）

    private func signalWake() {
        wakeSource?.add(data: 1)
    }

    private func installEventSources() {
        installWakeSource()
        installBatteryInterest()
        installPowerSourceNotifications()
        installWorkspaceNotifications()
    }

    private func installWakeSource() {
        let src = DispatchSource.makeUserDataAddSource(queue: queue)
        src.setEventHandler { [weak self] in self?.handleWake() }
        src.resume()
        wakeSource = src
    }

    private func installBatteryInterest() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        if let rlSource = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), rlSource, .defaultMode)
            runLoopSource = rlSource
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let status = IOServiceAddInterestNotification(port, service, kIOGeneralInterest, { _, _, _, refcon in
            guard let refcon else { return }
            let engine = Unmanaged<SamplingEngine>.fromOpaque(refcon).takeUnretainedValue()
            engine.signalWake()
        }, refcon, &batteryInterest)
        if status != KERN_SUCCESS { batteryInterest = 0 }
    }

    /// 无捕获的 C 函数指针回调，仅通过 context 路由到采样引擎唤醒信号，不读任何属性。
    private static let iopsCallback: IOPowerSourceCallbackType = { context in
        guard let context else { return }
        Unmanaged<SamplingEngine>.fromOpaque(context).takeUnretainedValue().signalWake()
    }

    private func installPowerSourceNotifications() {
        // IOPMPowerSource 通知（kIOPSNotifyPowerSource / kIOPSNotifyTimeRemaining）经 RunLoopSource
        // 投递；回调仅 signal 唤醒源，不读任何属性。
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource(Self.iopsCallback, context)?.takeRetainedValue()
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSourceRunLoopSource = source
        }
    }

    private func installWorkspaceNotifications() {
        let nc = NSWorkspace.shared.notificationCenter
        let add: (Notification.Name, @escaping () -> Void) -> Void = { [weak self] name, action in
            let token = nc.addObserver(forName: name, object: nil, queue: nil) { _ in action() }
            self?.workspaceTokens.append(token)
        }
        add(NSWorkspace.willSleepNotification) { [weak self] in self?.handleWillSleep() }
        add(NSWorkspace.didWakeNotification) { [weak self] in self?.handleDidWake() }
        add(NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.handleDidWake() }
        add(NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.handleWillSleep() }
        add(NSWorkspace.screensDidSleepNotification) { [weak self] in self?.handleWillSleep() }
        add(NSWorkspace.screensDidWakeNotification) { [weak self] in self?.handleDidWake() }

        let appNC = NotificationCenter.default
        let appAdd: (Notification.Name, @escaping () -> Void) -> Void = { [weak self] name, action in
            let token = appNC.addObserver(forName: name, object: nil, queue: nil) { _ in action() }
            self?.appTokens.append(token)
        }
        appAdd(NSApplication.didBecomeActiveNotification) { [weak self] in self?.setUserActive(true) }
        appAdd(NSApplication.didResignActiveNotification) { [weak self] in self?.setUserActive(false) }
    }

    private func removeEventSources() {
        for token in workspaceTokens { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        workspaceTokens.removeAll()
        for token in appTokens { NotificationCenter.default.removeObserver(token) }
        appTokens.removeAll()
        if let psSource = powerSourceRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), psSource, .defaultMode)
            powerSourceRunLoopSource = nil
        }
        if batteryInterest != 0 { IOObjectRelease(batteryInterest); batteryInterest = 0 }
        if let rl = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), rl, .defaultMode); runLoopSource = nil }
        if let port = notificationPort { IONotificationPortDestroy(port); notificationPort = nil }
        wakeSource?.cancel()
        wakeSource = nil
    }

    // MARK: 定时器

    private func installTimer() {
        cancelTimer()
        let src = DispatchSource.makeTimerSource(queue: queue)
        src.schedule(deadline: DispatchTime.now() + .milliseconds(50),
                     repeating: .milliseconds(200), leeway: .milliseconds(200))
        src.setEventHandler { [weak self] in self?.onTick() }
        src.resume()
        timer = src
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        let src = DispatchSource.makeTimerSource(queue: queue)
        src.schedule(deadline: DispatchTime.now() + .milliseconds(200),
                     repeating: .milliseconds(200), leeway: .milliseconds(200))
        src.setEventHandler { [weak self] in self?.onTick() }
        src.resume()
        timer = src
    }

    // MARK: 状态推进与通道调度

    private func transition(to next: SamplingState) {
        lock.lock()
        let old = _state
        guard old != next else { lock.unlock(); return }
        _state = next
        lock.unlock()
        if next == .suspended { cancelTimer() } else { ensureTimer() }
        onStateChange?(next)
    }

    private func handleWillSleep() {
        lock.lock()
        suspendedForSystem = true
        lock.unlock()
        collector.invalidateDriverGate()
        transition(to: .suspended)
    }

    private func handleDidWake() {
        lock.lock()
        suspendedForSystem = false
        wakingUntil = MonotonicClock.nowSeconds() + 0.35
        lock.unlock()
        collector.invalidateDriverGate()
        collector.resetFilters()
        transition(to: .waking)
        signalWake()
    }

    private func handleWake() {
        let current = state
        if current == .suspended {
            // 睡眠态仅保留事件监听，零轮询；由 didWake / 屏亮 / 会话激活显式恢复
            return
        }
        lock.lock()
        let p0Last = lastRun.p0
        lock.unlock()
        // 事件驱动高频暂停，保底 >=10 s；可见态即时唤醒采集
        if current == .eventDriven {
            guard MonotonicClock.delta(from: p0Last) >= 10.0 else { return }
        }
        runChannels(force: current == .waking)
    }

    private func onTick() {
        let now = MonotonicClock.nowSeconds()
        lock.lock()
        let current = _state
        let writeUntil = writeFollowUpUntil
        let wakingUntil = wakingUntil
        let userActive = self.userActive
        let isVisible = self.visible
        let lastActivity = lastUserActivity
        lock.unlock()

        if current == .suspended { return }
        if current == .waking && now >= wakingUntil {
            transition(to: isVisible ? .visibleActive : .eventDriven)
        } else if current == .writeFollowUp && now >= writeUntil {
            transition(to: isVisible ? (userActive ? .visibleActive : .visibleIdle) : .eventDriven)
        } else if isVisible && current == .visibleActive && !userActive && (now - lastActivity) >= 30.0 {
            transition(to: .visibleIdle)
        } else if current == .eventDriven && isVisible {
            transition(to: .visibleActive)
        }

        runChannels(force: false)
    }

    private func runChannels(force: Bool) {
        let now = MonotonicClock.nowSeconds()
        let current = state
        guard current != .suspended else { return }
        let sched = ChannelSchedule().forState(current)

        lock.lock()
        let p0Due = force || sched.p0Ms.map { now - lastRun.p0 >= Double($0) / 1000.0 } ?? false
        let p1Due = force || sched.p1Ms.map { now - lastRun.p1 >= Double($0) / 1000.0 } ?? false
        let p2Due = force || sched.p2Ms.map { now - lastRun.p2 >= Double($0) / 1000.0 } ?? false
        let p3Due = force || sched.p3Ms.map { now - lastRun.p3 >= Double($0) / 1000.0 } ?? false
        guard p0Due || p1Due || p2Due || p3Due else { lock.unlock(); return }
        if p0Due { lastRun.p0 = now }
        if p1Due || p3Due { lastRun.p1 = now }
        if p2Due { lastRun.p2 = now }
        if p3Due { lastRun.p3 = now }
        lock.unlock()

        var snap: Telemetry
        if p2Due {
            snap = collector.collectP2()
        } else if p1Due || p3Due {
            snap = collector.collectP1()
        } else {
            snap = collector.collectP0()
        }
        snap.samplingState = current
        snap.effectiveSampleHz = sched.effectiveSampleHz
        onSnapshot?(snap)
    }
}
