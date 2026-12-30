import Foundation
import Darwin
import CoreGraphics
import IOKit
import IOKit.ps
import CoreWLAN

// MARK: - Low level sysctl / IOKit readers (no subprocess in the 2 s polling loop)

@inline(__always)
func sysctlInt(_ name: String) -> Int? {
    var i32: Int32 = 0
    var size = MemoryLayout<Int32>.size
    if sysctlbyname(name, &i32, &size, nil, 0) == 0 { return Int(i32) }
    var i64: Int64 = 0
    var size64 = MemoryLayout<Int64>.size
    if sysctlbyname(name, &i64, &size64, nil, 0) == 0 { return Int(i64) }
    return nil
}

@inline(__always)
func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0, size <= 65536 else { return nil }
    var buf = [CChar](repeating: 0, count: size + 64)
    var len = buf.count
    guard sysctlbyname(name, &buf, &len, nil, 0) == 0 else { return nil }
    buf[min(len, buf.count - 1)] = 0
    return String(cString: buf)
}

func extractIntAfter(_ text: String, _ prefix: String) -> Int? {
    guard let r = text.range(of: prefix) else { return nil }
    var digits = ""
    for ch in text[r.upperBound...] {
        if ch.isNumber || (digits.isEmpty && ch == "-") { digits.append(ch) } else { break }
    }
    return Int(digits)
}

func extractHexAfter(_ text: String, _ prefix: String) -> String? {
    guard let r = text.range(of: prefix) else { return nil }
    var hex = ""
    for ch in text[r.upperBound...] {
        if ch.isHexDigit || ch == "x" || ch == "X" { hex.append(ch) } else { break }
    }
    return hex.isEmpty ? nil : hex
}

func interfaceIsUp(_ name: String) -> Bool {
    var addrs: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&addrs) == 0, let first = addrs else { return false }
    defer { freeifaddrs(addrs) }
    var cur: UnsafeMutablePointer<ifaddrs>? = first
    while let p = cur {
        if String(cString: p.pointee.ifa_name) == name {
            let flags = Int32(p.pointee.ifa_flags)
            if (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0 { return true }
        }
        cur = p.pointee.ifa_next
    }
    return false
}

// MARK: - Snapshot

struct Telemetry {
    // SMU / GPU power
    var pmState = 0
    var apuMw = 0
    var socketMw = 0
    var socketMwAvg = 0
    var coreMwAvg = 0
    var socMw = 0
    var gfxClk = 0
    var gfxMax = 0
    var gfxBusy = 0
    var gfxTempC: Double = 0
    var socTempC: Double = 0
    var throttler = 0
    var gfxoff = 0
    var gfxoffState = 0
    var gfxAllows = 0
    var pmMode = 0

    // CPPC
    var cppcSupported = 0
    var cppcEnable = 0
    var epp = -1
    var cppcBoost = 1
    var lowPowerMode = false

    // Battery
    var battPresent = false
    var battPct = 0
    var battSysPct = 0
    var battExternal = false
    var battCharging = false
    var battWatts: Double = 0
    var currentAvailable = false
    var batteryFlow: String {
        guard battPresent, currentAvailable, battVoltage > 0, abs(battWatts) < 300 else { return battCharging ? "充电功率 —" : "电池功率 —" }
        if battCurrentMa == 0 && battExternal && !battCharging { return "接电未充电" }
        let direction = battCurrentMa > 0 || (battCurrentMa == 0 && battCharging) ? "充电" : "放电"
        return direction + String(format: " %.1f W", abs(battWatts))
    }
    /// Smoothed battery draw for display; EC current readings are coarse and spiky.
    var battPowerSmoothed: Double = 0
    var battVoltage = 0
    var battCurrentMa: Int64 = 0
    var battRemainingMin = -1
    var battCycle = 0
    var battFullMah = 0
    var battDesignMah = 0

    // Display / scanout
    var displayW = 0
    var displayH = 0
    var displayHz: Double = 0
    var iopOk = 0
    var drrOn: Bool?
    var drrDetail = ""
    var gammaReady = false
    var gammaDetail = "等待驱动"
    var zcEnabled = -1
    var zcWaiting = false
    var zcMode: String {
        if zcEnabled < 0 { return "等待读取驱动" }
        if zcEnabled == 1 { return zcPermanent ? "持续零拷贝" : "零拷贝已开启" }
        if lab.zcOff { return "SSE · 保护停用" }
        return zcWaiting ? "启动保护中" : "SSE 送显"
    }
    var zcSummary: String {
        if zcEnabled < 0 { return "当前无法读取送显状态" }
        if zcEnabled == 1 { return "本次启动累计翻页 \(zcFlips) 次 · 故障 \(zcFaults) 次" }
        if lab.zcOff { return "持续零拷贝已被保护标记停用，当前通过 SSE 复制画面。" }
        if zcWaiting { return "桌面启动保护中，当前使用 SSE" }
        return "零拷贝已关闭 · 累计送显 \(iopOk) 帧"
    }
    var zcPermanent = false
    var zcFlips = 0
    var zcFaults = 0
    var auxBrightnessMNits = 0
    var panelEDID = false

    // Stability
    var hangKills = 0
    var gcFaultHex = "0x0"
    var vmNoMem = 0
    var vmNoRes = 0

    // VCN
    var vcnUp = 0
    var mmvm = 0
    var vcnAv1Cap = 0
    var vcnHevcBoardId = 0
    var vcnSubmits = 0
    var vcnStuck = 0
    var vcnLostFences = 0
    var mmvmFault = "0x0"

    // Idle (read current OS hint and residency)
    var s0ixReady = 0
    var lab = PowerLab()
    var usb4 = 0, tbControllers = 0
    var idleCstate = 0
    var c3Pct: Double = 0
    var s0i3TotalUs = 0
    var ecReady = 0

    // Network
    var wirelessSummary: String {
        guard wifiUp else { return "未连接" }
        var parts = [String]()
        if wifiTxMbps > 0 { parts.append("\(wifiTxMbps) Mbps") }
        if wifiRssi < 0 { parts.append("\(wifiRssi) dBm") }
        return parts.isEmpty ? "已连接" : parts.joined(separator:" · ")
    }
    var wifiUp = false
    var awdlUp = false
    var wifiTxMbps = 0
    var wifiRssi = 0
    var wifiChannel = 0

    // Misc
    var bootCanary = false
    var daemonState = ""
    var xyProfile = "balanced"
    var xyWifi = "speed"
    var awdlPolicy = "auto"
    var cppcMode = "auto"
    var gpuCap = ""
    var vcnMode = "full"

    // Charge limit (PanelBridge PMC2 interface, only registered when boot-args enable it)
    var chargeStatusAvailable = false
    var chargeLimitWritable = false
    var chargeLimit = -2          // 0 off, 80 limit, -1 unknown enabled policy, -2 unavailable
    var chargeEnabled = 0
    var chargeBelow = 0
    var chargeDischargeAbove = 0
    var chargeStatusRaw = ""

    var liveWatts: Double {
        if !battExternal && battPowerSmoothed >= 0.5 { return battPowerSmoothed }
        if !battExternal && abs(battWatts) >= 0.5 { return abs(battWatts) }
        return Double(apuMw > 0 ? apuMw : socketMw) / 1000.0
    }

    var gfxTemp: Double { Double(gfxTempC) / 100.0 }
    var socTemp: Double { Double(socTempC) / 100.0 }
    var dpmMin = 0, dpmMax = 0, softMax = 0, hardMin = 0
    var boosts: Int?, drops: Int?
    var dpmValid: Bool { dpmMin >= 100 && dpmMax > dpmMin && dpmMax <= 4000 }
    var rangeApplied: Bool { dpmValid && hardMin >= dpmMin && hardMin <= softMax && softMax <= dpmMax }
    var gpuLimit: String { rangeApplied ? "\(softMax) MHz" : (dpmValid ? "未下发" : "范围未就绪") }
    var gpuPolicy: String {
        let request = gfxMax > 0 ? "\(gfxMax) MHz" : "固件默认"
        let range = dpmValid ? "\(dpmMin)–\(dpmMax) MHz" : "未取得，跳过驱动调频"
        return "请求上限 \(request) · 固件范围 \(range)"
    }
}

final class TelemetryCollector {
    private let wifiQueue = DispatchQueue(label: "local.xingyao.cc.wifi", qos: .utility)
    private let wifiLock = NSLock()
    private var lastWifiPoll: Date = .distantPast
    private var wifiInfo: (tx: Int, rssi: Int, channel: Int) = (0, 0, 0)
    private var pollingWifi = false
    private var smoothedBattPower: Double = 0
    private var smoothedOnBattery = false

    struct ChargeProbe {
        var statusAvailable = false
        var writable = false
        var limit = -2
        var enabled = 0
        var below = 0
        var above = 0
        var raw = ""
    }
    private let chargeLock = NSLock()
    private var chargeCache = ChargeProbe()
    private var lastChargePoll: Date = .distantPast

    func invalidateChargeCache() {
        chargeLock.lock()
        lastChargePoll = .distantPast
        chargeLock.unlock()
    }

    func collect() -> Telemetry {
        var t = Telemetry()
        t.lab = PowerLab.collect()
        t.usb4 = MachineAudit.count("OpenUSB4")
        t.tbControllers = MachineAudit.count("IOThunderboltController")

        t.pmState = sysctlInt("debug.phx_pm_state") ?? 0
        t.apuMw = sysctlInt("debug.phx_pm_apu_mw") ?? 0
        t.socketMw = sysctlInt("debug.phx_pm_socket_mw") ?? 0
        t.socketMwAvg = sysctlInt("debug.phx_pm_socket_mw_avg") ?? 0
        t.coreMwAvg = sysctlInt("debug.phx_pm_core_mw_avg") ?? 0
        t.socMw = sysctlInt("debug.phx_pm_soc_mw") ?? 0
        t.gfxClk = sysctlInt("debug.phx_pm_gfxclk") ?? 0
        t.dpmMin = sysctlInt("debug.phx_pm_dpm_min") ?? 0
        t.dpmMax = sysctlInt("debug.phx_pm_dpm_max") ?? 0
        t.hardMin = sysctlInt("debug.phx_pm_hardmin") ?? 0
        t.softMax = sysctlInt("debug.phx_pm_softmax") ?? 0
        t.boosts = sysctlInt("debug.phx_pm_race_boosts")
        t.drops = sysctlInt("debug.phx_pm_race_drops")
        t.gfxMax = sysctlInt("debug.phx_pm_gfx_max") ?? 0
        t.gfxBusy = sysctlInt("debug.phx_pm_busy") ?? 0
        t.gfxTempC = Double(sysctlInt("debug.phx_pm_gfx_temp") ?? 0)
        t.socTempC = Double(sysctlInt("debug.phx_pm_soc_temp") ?? 0)
        t.throttler = sysctlInt("debug.phx_pm_throttler") ?? 0
        t.gfxoff = sysctlInt("debug.phx_pm_gfxoff") ?? 0
        t.gfxoffState = sysctlInt("debug.phx_pm_gfxoff_state") ?? 0
        t.gfxAllows = sysctlInt("debug.phx_pm_gfx_allows") ?? 0
        t.pmMode = sysctlInt("debug.phx_pm_mode") ?? 0

        t.cppcSupported = sysctlInt("debug.phx_cppc_supported") ?? 0
        t.cppcEnable = sysctlInt("debug.phx_cppc_enable") ?? 0
        t.epp = sysctlInt("debug.phx_cppc_epp") ?? -1
        t.cppcBoost = sysctlInt("debug.phx_cppc_boost") ?? 1

        t.iopOk = sysctlInt("debug.nvaccel_iop_ok") ?? 0
        t.drrOn = sysctlInt("debug.phxfb_drr").map { $0 == 1 }
        if let stat = sysctlString("debug.phxfb_drr_stat"), let enabled = extractIntAfter(stat, "en=") {
            t.drrOn = enabled == 1
            let hz = (extractIntAfter(stat, "eff_mhz=") ?? 0) / 1000
            let idle = extractIntAfter(stat, "idle_hz=") ?? 48
            let drops = extractIntAfter(stat, "drops=") ?? 0
            let pending = ControlBridge.read("drr").map { $0 != String(enabled) } ?? false
            t.drrDetail = "驱动 \(hz) Hz · 空闲目标 \(idle) Hz · 降频 \(drops) 次" + (pending ? " · 等待应用" : "")
        }
        if let gamma = sysctlString("debug.phxfb_gamma_stat") {
            var oid = [Int32](repeating: 0, count: 24)
            var count = oid.count
            t.gammaReady = sysctlnametomib("debug.xy_gamma_lut", &oid, &count) == 0 && gamma.contains("en=1 nogamma=0")
            t.gammaDetail = !t.gammaReady ? "等待新版显示驱动加载" : (gamma.contains("active=1 bypass=0 mode=2 ") ? "硬件曲线已生效" : "当前为旁路或等待应用")
        }
        t.zcEnabled = sysctlInt("debug.phxfb_zerocopy") ?? -1
        let fm = FileManager.default
        t.zcWaiting = t.zcEnabled == 0 && !fm.fileExists(atPath: "/var/run/xy101.ready") && !fm.fileExists(atPath: "/Users/Shared/gpu/zcperm-disable") && !fm.fileExists(atPath: "/Users/Shared/gpu/phxboot-off")
        t.zcFlips = sysctlInt("debug.phxfb_zc_flips") ?? 0
        t.zcFaults = sysctlInt("debug.phxfb_zc_faults") ?? 0
        if let st = try? String(contentsOfFile: "/Users/Shared/gpu/zcperm-status", encoding: .utf8) {
            t.zcPermanent = st.hasPrefix("on") && t.zcEnabled == 1
        }

        if let hang = sysctlString("debug.phx_hang_stat") {
            t.hangKills = extractIntAfter(hang, "kills=") ?? 0
        } else {
            t.hangKills = sysctlInt("debug.phx_hang_kills") ?? 0
        }
        if let gc = sysctlString("debug.phx_gcfault_stat"),
           let hex = extractHexAfter(gc, "STATUS ") {
            let clean = hex.lowercased().hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
            t.gcFaultHex = UInt64(clean, radix: 16) == 0 ? "0x0" : hex
        }
        if let vm = sysctlString("debug.phx_vm_diag") {
            t.vmNoMem = extractIntAfter(vm, "bo_nomem=") ?? 0
            t.vmNoRes = extractIntAfter(vm, "bo_nores=") ?? 0
        }

        t.vcnUp = sysctlInt("debug.phxvcn") ?? 0
        t.mmvm = sysctlInt("debug.phxmmvm") ?? 0
        t.vcnAv1Cap = sysctlInt("debug.phx_av1_cap") ?? 0
        t.vcnHevcBoardId = sysctlInt("debug.phx_hevc_boardid") ?? 0
        if let vcn = sysctlString("debug.phxvcn_stat") {
            t.vcnSubmits = extractIntAfter(vcn, "submits ") ?? 0
            t.vcnStuck = extractIntAfter(vcn, "stuck ") ?? 0
            t.vcnLostFences = extractIntAfter(vcn, "lost fences ") ?? 0
        }
        if let mm = sysctlString("debug.phxmmvm_stat"),
           let hex = extractHexAfter(mm, "fault status ") {
            let clean = hex.lowercased().hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
            t.mmvmFault = UInt64(clean, radix: 16) == 0 ? "0x0" : hex
        }

        t.s0ixReady = sysctlInt("debug.phxs0ix_ready") ?? 0
        t.idleCstate = sysctlInt("debug.phxs0ix_idle_cstate") ?? 0
        t.s0i3TotalUs = sysctlInt("debug.phxs0ix_s0i3_total_us") ?? 0
        t.ecReady = sysctlInt("debug.phxs0ix_ec_ready") ?? 0
        if let idle = sysctlString("debug.phxs0ix_idle_stat"),
           let pct = extractIntAfter(idle, "c3_pct=") {
            t.c3Pct = Double(pct)
        }

        t.wifiUp = CWWiFiClient.shared().interface()?.interfaceName.map(interfaceIsUp) ?? false
        t.awdlUp = interfaceIsUp("awdl0")
        let now = Date()
        wifiLock.lock()
        let shouldPollWifi = now.timeIntervalSince(lastWifiPoll) > 12 && !pollingWifi
        if shouldPollWifi {
            pollingWifi = true
            lastWifiPoll = now
        }
        let wifi = wifiInfo
        wifiLock.unlock()
        t.wifiTxMbps = wifi.tx
        t.wifiRssi = wifi.rssi
        t.wifiChannel = wifi.channel
        if shouldPollWifi {
            wifiQueue.async { [weak self] in
                // CoreWLAN directly in-process: avoids spawning osascript/JXA every 12 s.
                let info = Self.readCoreWLAN()
                guard let self = self else { return }
                self.wifiLock.lock()
                self.wifiInfo = info
                self.pollingWifi = false
                self.wifiLock.unlock()
            }
        }

        t.bootCanary = FileManager.default.fileExists(atPath: "/var/db/phxboot.pending")
        if let state = try? String(contentsOfFile: "/Users/Shared/gpu/daemon-state", encoding: .utf8) {
            t.daemonState = state.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        t.xyProfile = ControlBridge.read("xy101-profile") ?? "balanced"
        t.xyWifi = ControlBridge.read("xy101-wifi") ?? "speed"
        t.awdlPolicy = ControlBridge.read("awdl") ?? "auto"
        t.cppcMode = ControlBridge.read("cppc-mode") ?? "auto"
        t.gpuCap = ControlBridge.read("gpu-cap") ?? ""
        t.vcnMode = (t.vcnAv1Cap == 0) ? "off" : "full"
        t.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        readBattery(into: &t)
        if !t.battExternal {
            let raw = abs(t.battWatts)
            if !smoothedOnBattery || smoothedBattPower < 0.5 {
                smoothedBattPower = raw
            } else if raw >= 0.5 {
                smoothedBattPower = smoothedBattPower * 0.55 + raw * 0.45
            }
            t.battPowerSmoothed = smoothedBattPower
            smoothedOnBattery = true
        } else {
            smoothedOnBattery = false
            smoothedBattPower = 0
            t.battPowerSmoothed = 0
        }
        readDisplay(into: &t)
        readPanel(into: &t)

        // EC-backed charge policy is read at most every 8 s (or right after a write).
        chargeLock.lock()
        let shouldPollCharge = now.timeIntervalSince(lastChargePoll) > 8
        if shouldPollCharge { lastChargePoll = now }
        let cachedCharge = chargeCache
        chargeLock.unlock()
        let charge: ChargeProbe
        if shouldPollCharge {
            let probed = Self.readChargeProbe()
            chargeLock.lock()
            chargeCache = probed
            chargeLock.unlock()
            charge = probed
        } else {
            charge = cachedCharge
        }
        t.chargeStatusAvailable = charge.statusAvailable
        t.chargeLimitWritable = charge.writable
        t.chargeLimit = charge.limit
        t.chargeEnabled = charge.enabled
        t.chargeBelow = charge.below
        t.chargeDischargeAbove = charge.above
        t.chargeStatusRaw = charge.raw
        return t
    }

    private static func readChargeProbe() -> ChargeProbe {
        var p = ChargeProbe()
        guard let st = sysctlString("debug.xingyao_charge_status") else { return p }
        p.statusAvailable = true
        p.raw = st.trimmingCharacters(in: .whitespacesAndNewlines)
        p.enabled = extractIntAfter(p.raw, "enabled=") ?? 0
        p.below = extractIntAfter(p.raw, "charge_below=") ?? 0
        p.above = extractIntAfter(p.raw, "discharge_above=") ?? 0
        if let lim = sysctlInt("debug.xingyao_charge_limit") {
            p.writable = true
            p.limit = lim
        }
        return p
    }

    private static func readCoreWLAN() -> (tx: Int, rssi: Int, channel: Int) {
        guard let iface = CWWiFiClient.shared().interface() else { return (0, 0, 0) }
        return (Int(iface.transmitRate()),
                iface.rssiValue(),
                iface.wlanChannel()?.channelNumber ?? 0)
    }

    private func readBattery(into t: inout Telemetry) {
        if let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                if let d = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
                   (d[kIOPSTypeKey as String] as? String) == (kIOPSInternalBatteryType as String) {
                    t.battPresent = (d[kIOPSIsPresentKey as String] as? Bool) ?? true
                    if let cur = d[kIOPSCurrentCapacityKey as String] as? Int,
                       let maxCap = d[kIOPSMaxCapacityKey as String] as? Int, maxCap > 0 {
                        t.battSysPct = min(100, Swift.max(0, Int(round(Double(cur) * 100.0 / Double(maxCap)))))
                    }
                    if let state = d[kIOPSPowerSourceStateKey as String] as? String {
                        t.battExternal = (state == (kIOPSACPowerValue as String))
                    }
                    t.battCharging = (d[kIOPSIsChargingKey as String] as? Bool) ?? false
                    if !t.battExternal, let rem = d[kIOPSTimeToEmptyKey as String] as? Int, rem > 0, rem < 65535 {
                        t.battRemainingMin = rem
                    } else if t.battCharging, let full = d[kIOPSTimeToFullChargeKey as String] as? Int, full > 0, full < 65535 {
                        t.battRemainingMin = full
                    }
                    break
                }
            }
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { t.battPct = t.battSysPct; return }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else {
            t.battPct = t.battSysPct
            return
        }
        t.battPresent = (d["BatteryInstalled"] as? Bool) ?? t.battPresent
        if let cur = d["CurrentCapacity"] as? Int, let maxCap = d["MaxCapacity"] as? Int, maxCap > 0 {
            t.battPct = min(100, Swift.max(0, Int(round(Double(cur) * 100.0 / Double(maxCap)))))
            t.battFullMah = maxCap
        } else if let cur = d["AppleRawCurrentCapacity"] as? Int, let maxCap = d["AppleRawMaxCapacity"] as? Int, maxCap > 0 {
            t.battPct = min(100, Swift.max(0, Int(round(Double(cur) * 100.0 / Double(maxCap)))))
            t.battFullMah = maxCap
        } else {
            t.battPct = t.battSysPct
        }
        t.battDesignMah = d["DesignCapacity"] as? Int ?? 0
        t.battCycle = d["CycleCount"] as? Int ?? 0
        t.battVoltage = (d["Voltage"] as? NSNumber)?.intValue ?? 0
        t.battExternal = (d["ExternalConnected"] as? Bool) ?? t.battExternal
        t.battCharging = (d["IsCharging"] as? Bool) ?? t.battCharging
        let current = (d["InstantAmperage"] as? NSNumber) ?? (d["Amperage"] as? NSNumber)
        t.currentAvailable = current != nil
        t.battCurrentMa = Int64(current?.int32Value ?? 0)
        t.battWatts = Double(t.battVoltage) * Double(t.battCurrentMa) / 1_000_000.0
    }

    private func readDisplay(into t: inout Telemetry) {
        let did = CGMainDisplayID()
        guard let mode = CGDisplayCopyDisplayMode(did) else { return }
        t.displayW = mode.width
        t.displayH = mode.height
        t.displayHz = mode.refreshRate
    }

    private func readPanel(into t: inout Telemetry) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("PhxAMDFB"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return }
        t.panelEDID = (d["XingyaoPanelBridgeEDID"] as? String) == "Yes"
        t.auxBrightnessMNits = (d["XingyaoAUXBrightnessRequestedMilliNits"] as? NSNumber)?.intValue ?? 0
    }
}
