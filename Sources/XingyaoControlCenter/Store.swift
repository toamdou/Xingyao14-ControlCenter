import Foundation
import SwiftUI
import AppKit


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
}

struct HealthItem: Identifiable {
    let id = UUID()
    let level: HealthLevel
    let text: String
}

func evaluateHealth(_ t: Telemetry) -> [HealthItem] {
    var items: [HealthItem] = []
    if t.hangKills > 0 || t.gcFaultHex != "0x0" || t.vmNoMem > 0 || t.vmNoRes > 0 {
        items.append(HealthItem(level: .error, text: "图形驱动记录到异常"))
    }
    if t.zcFaults > 0 || t.lab.zcOff {
        items.append(HealthItem(level: .warn, text: "零拷贝已停用，当前使用兼容送显"))
    }
    if t.vcnStuck > 0 || t.mmvmFault != "0x0" || t.lab.mediaGuard {
        items.append(HealthItem(level: .error, text: "视频加速需要检查"))
    }
    if t.lab.disabled || (t.lab.values["phxs0ix_sleeps", default: 0] > 0 && t.lab.values["phxs0ix_s0i3_last_us"] == 0) {
        items.append(HealthItem(level: .warn, text: t.lab.sleepState))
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
    @Published var healthItems: [HealthItem] = []
    @Published var worstLevel: HealthLevel = .ok
    @Published var style = StatusBarStyle(rawValue: UserDefaults.standard.string(forKey: "menuStyle") ?? "") ?? .powerBattery {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "menuStyle") }
    }
    @Published var toast: String = ""
    @Published var busy = false
    let sound = SpeakerController()

    private let collector = TelemetryCollector()
    private let pollQueue = DispatchQueue(label: "local.xingyao.cc.poll", qos: .utility)
    private var timer: Timer?
    private var toastWork: DispatchWorkItem?
    private var inFlight = false


    func start() {
        sound.poll()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.sound.poll()
            if CGDisplayIsAsleep(CGMainDisplayID()) == 0 { self.refresh() }
        }
        timer?.tolerance = 0.35
    }

    func stop() {
        gentle.setEnabled(false)
        sound.flush()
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
            DispatchQueue.main.async {
                self.inFlight = false
                self.telemetry = snap
                self.updateGentle()
                self.healthItems = items
                self.worstLevel = worst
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
        let message = enabling ? "电量达到 80% 后将暂停充电。" : "电池将可以充至 100%。"
        confirm(title, message) {
            self.run(enabling ? "已设置 80% 充电上限" : "已恢复 100% 充电") {
                try ControlBridge.applyChargeLimit(limit)
                self.collector.invalidateChargeCache()
            }
        }
    }

    func applyPreset(_ preset: String) {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.busy = false } }
            do {
                try ControlBridge.applyPreset(preset, from: nil)
                if let hz = ControlBridge.refreshRate(forPreset: preset) {
                    _ = ControlBridge.setRefreshRate(hz)
                }
                let label = ["eco": "节能", "balanced": "均衡", "perf": "性能", "original": "原厂"][preset] ?? preset
                self.say("已切换到\(label)模式")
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
