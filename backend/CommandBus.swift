import Foundation
import AppKit
import CoreGraphics
import Combine

// MARK: - 统一写入状态机

enum WriteState: String {
    case idle
    case pending
    case authorizing
    case confirmed
    case failed
    case canceled
}

enum WriteKind: String {
    case ctlWrite
    case policy
    case preset
    case chargeLimit
    case drr
    case refreshRate
    case audio
    case hardwareGamma
    case powerAction
    case icc
}

struct WriteCommand {
    var kind: WriteKind = .ctlWrite
    /// ControlBridge.allowedFiles 白名单键或策略键
    var key: String = ""
    var value: String = ""
    var displayId: CGDirectDisplayID? = nil
    /// 由 ControlBridge.ctlIsWritable 决定，不信任客户端
    var requiresAdmin: Bool = false
    var label: String = ""
    /// 兼容 Store.run / 音频链路的闭包执行体；不修改保留链路内部实现
    var body: (() throws -> Void)? = nil
    var temporaryRefreshRate: Bool = true
}

struct CommandReceipt {
    let commandId: UUID
    let state: WriteState
}

struct CommandStatus {
    var commandId: UUID? = nil
    var state: WriteState = .idle
    var progressText: String = ""
    var cancellable: Bool = false
    var errorText: String = ""
}

// MARK: - CommandBus

/// 单一串行 OperationQueue：调用现有 ControlBridge / LocalAdmin / DRRConfirmation，
/// 发布 WriteState 与进度文案，支持取消，消除静默吞点击。主线程零同步 IO。
final class CommandBus {
    private let queue = OperationQueue()
    /// 音频 sound.poll / DRR 轮询等后台工作统一使用此 .utility 队列
    let utilityQueue = DispatchQueue(label: "local.xingyao.cc.command.utility", qos: .utility)
    private let lock = NSLock()
    private let statusSubject = CurrentValueSubject<CommandStatus, Never>(CommandStatus())
    private var states: [UUID: WriteState] = [:]
    private var currentId: UUID?
    private var canceledIds: Set<UUID> = []

    var statusPublisher: AnyPublisher<CommandStatus, Never> {
        statusSubject.eraseToAnyPublisher()
    }
    var status: CommandStatus { statusSubject.value }
    var state: WriteState { statusSubject.value.state }
    var isBusy: Bool { state == .pending || state == .authorizing }

    /// (状态, 进度文案) 回调，在主线程使用由调用方决定
    var onStateChange: ((WriteState, String) -> Void)?
    /// 写入结束后触发 P3 高频回读
    var onWriteSettled: (() -> Void)?
    var onInvalidateChargeCache: (() -> Void)?
    /// 兼容既有 Store.drrRequest / drrProgress
    var onDRRStateChange: ((Bool?, String) -> Void)?

    init() {
        queue.name = "local.xingyao.cc.command.bus"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
    }

    /// 提交命令，立即进入 pending 状态；返回受理凭据。
    @discardableResult
    func submit(_ command: WriteCommand) -> CommandReceipt {
        let id = UUID()
        lock.lock()
        states[id] = .pending
        currentId = id
        lock.unlock()
        publish(.pending, command.label.isEmpty ? "正在写入…" : command.label, id: id, cancellable: true)

        let op = WriteOperation(bus: self, id: id, command: command)
        queue.addOperation(op)
        return CommandReceipt(commandId: id, state: .pending)
    }

    func state(for commandId: UUID) -> WriteState {
        lock.lock()
        let s = states[commandId] ?? .idle
        lock.unlock()
        return s
    }

    /// 取消等待中的授权或 DRR 确认；已发出的终端授权窗口仍按原链路由用户取消。
    func cancel(_ commandId: UUID? = nil) {
        lock.lock()
        let target = commandId ?? currentId
        if let target, let cur = currentId, target == cur {
            canceledIds.insert(target)
        }
        let isCurrent = (target != nil && target == currentId)
        lock.unlock()
        if isCurrent, let target {
            states[target] = .canceled
            publish(.canceled, "已取消", id: target, cancellable: false)
            onDRRStateChange?(nil, "")
        }
    }

    /// 将不涉及写入的后台轮询/音频读取移出主线程。
    func scheduleBackground(_ work: @escaping () -> Void) {
        utilityQueue.async(execute: work)
    }

    // MARK: 内部状态与执行

    private func isCanceled(_ id: UUID) -> Bool {
        lock.lock()
        let canceled = canceledIds.contains(id) || currentId != id
        lock.unlock()
        return canceled
    }

    private func publish(_ state: WriteState, _ text: String, id: UUID?, cancellable: Bool = false, error: String = "") {
        let status = CommandStatus(commandId: id, state: state, progressText: text,
                                   cancellable: cancellable, errorText: error)
        statusSubject.send(status)
        onStateChange?(state, text)
    }

    private func finish(_ id: UUID, _ state: WriteState, _ text: String) {
        lock.lock()
        states[id] = state
        if currentId == id { currentId = nil }
        canceledIds.remove(id)
        lock.unlock()
        publish(state, text, id: id, cancellable: false, error: state == .failed ? text : "")
    }

    private func needsAuthorization(_ command: WriteCommand) -> Bool {
        if command.requiresAdmin || !ControlBridge.ctlIsWritable { return true }
        switch command.kind {
        case .policy, .preset, .chargeLimit, .drr, .hardwareGamma, .powerAction:
            return true
        case .ctlWrite, .refreshRate, .audio, .icc:
            return false
        }
    }

    private func perform(_ command: WriteCommand, id: UUID) throws {
        if let body = command.body {
            if needsAuthorization(command) && Thread.isMainThread == false {
                publish(.authorizing, "正在等待管理员授权…", id: id, cancellable: true)
            }
            try body()
            return
        }
        let authorized = needsAuthorization(command)
        if authorized {
            publish(.authorizing, "正在等待管理员授权…", id: id, cancellable: true)
        }
        switch command.kind {
        case .ctlWrite:
            try ControlBridge.write(command.key, command.value, from: nil)

        case .policy:
            try ControlBridge.policy(command.key, command.value)

        case .preset:
            try ControlBridge.applyPreset(command.key, from: nil)
            if sysctlInt("debug.phxfb_drr") == 0, let hz = ControlBridge.refreshRate(forPreset: command.key) {
                if !ControlBridge.setRefreshRate(hz) {
                    throw BridgeError.failed("已保存电源策略，刷新率切换未确认")
                }
            }

        case .chargeLimit:
            let limit = Int(command.value) ?? -1
            try ControlBridge.applyChargeLimit(limit)
            onInvalidateChargeCache?()

        case .refreshRate:
            let hz = Double(command.value) ?? 0
            guard ControlBridge.setRefreshRate(hz, display: command.displayId,
                                               temporary: command.temporaryRefreshRate) else {
                throw BridgeError.failed("当前分辨率无法切换指定刷新率")
            }

        case .drr:
            try performDRR(enabled: command.value == "1", id: id)

        case .hardwareGamma:
            try ControlBridge.hardwareGamma(command.value == "1")

        case .powerAction:
            try ControlBridge.powerAction(command.key, command.value)

        case .icc:
            try ControlBridge.setICC(command.value == "1")

        case .audio:
            throw BridgeError.invalidValue("音频命令缺少执行体")
        }
    }

    /// DRR 确认轮询完全在后台串行队列执行，支持取消，不修改 DRRConfirmation 内部实现。
    private func performDRR(enabled: Bool, id: UUID) throws {
        let initialText = "正在保存 DRR 设置…"
        onDRRStateChange?(enabled, initialText)
        try ControlBridge.write("drr", enabled ? "1" : "0", from: nil)
        var confirmation = DRRConfirmation(enabled, at: ProcessInfo.processInfo.systemUptime)
        let fm = FileManager.default
        while !isCanceled(id) {
            let pending = fm.fileExists(atPath: "/var/db/phxboot.pending")
                || fm.fileExists(atPath: "/var/db/vcnboot.pending")
            let disabled = fm.fileExists(atPath: "/Users/Shared/gpu/phxboot-off")
                || fm.fileExists(atPath: "/Users/Shared/gpu/cppc-off")
            let phase = confirmation.check(
                now: ProcessInfo.processInfo.systemUptime,
                pending: pending,
                disabled: disabled,
                saved: ControlBridge.read("drr"),
                enabled: sysctlInt("debug.phxfb_drr"),
                automatic: sysctlInt("debug.phxfb_drr_auto"),
                overrideHz: sysctlInt("debug.phxfb_drr_hz")
            )
            switch phase {
            case .confirmed:
                onDRRStateChange?(nil, "")
                return
            case .replaced:
                throw BridgeError.failed("DRR 设置已被其他操作更改")
            case .blocked:
                throw BridgeError.failed("设置已保存，图形或电源服务已停用")
            case .expired:
                throw BridgeError.failed("设置已保存，驱动尚未确认，请检查启动保护和电源服务")
            case .boot, .waiting:
                let text = phase == .boot ? "设置已保存，启动保护结束后自动应用" : "设置已保存，正在等待驱动确认…"
                onDRRStateChange?(enabled, text)
                publish(.authorizing, text, id: id, cancellable: true)
                Thread.sleep(forTimeInterval: phase == .boot ? 3.0 : 1.0)
            }
        }
    }

    private final class WriteOperation: Operation, @unchecked Sendable {
        private weak var bus: CommandBus?
        private let id: UUID
        private let command: WriteCommand

        init(bus: CommandBus, id: UUID, command: WriteCommand) {
            self.bus = bus
            self.id = id
            self.command = command
        }

        override func main() {
            guard let bus else { return }
            if bus.isCanceled(id) {
                bus.finish(id, .canceled, "已取消")
                return
            }
            let label = command.label.isEmpty ? "操作" : command.label
            do {
                try bus.perform(command, id: id)
                if bus.isCanceled(id) {
                    bus.finish(id, .canceled, "已取消")
                    return
                }
                bus.finish(id, .confirmed, "\(label) 已下发")
                bus.onWriteSettled?()
            } catch {
                if bus.isCanceled(id) {
                    bus.finish(id, .canceled, "已取消")
                } else {
                    let msg = error.localizedDescription
                    bus.finish(id, .failed, msg)
                    bus.onWriteSettled?()
                }
            }
        }
    }
}
