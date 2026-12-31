import Foundation
import Darwin
import CoreGraphics
import IOKit
import IOKit.ps
import CoreWLAN

// MARK: - Low level sysctl / IOKit readers (no subprocess in the polling loop)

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
    /// 带符号电池功率，统一使用唯一格式化器（+ 充电，− 放电）。
    var batteryFlow: String {
        guard battPresent, currentAvailable, battVoltage > 0, abs(battWatts) < 300 else {
            return battCharging ? "充电功率 —" : "电池功率 —"
        }
        if battCurrentMa == 0 && battExternal && !battCharging { return "接电未充电" }
        return UniqueFormatter.signedWatts(battWatts)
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

    // MARK: R38 权威功率仲裁与分层采样新增字段
    /// 仲裁后的整机功率 W；不可观测时为 0，由 powerAuthority 与 powerIsEstimate 表达语义。
    var arbitratedLiveWatts: Double = 0
    var powerAuthority: PowerAuthority = .unavailable
    var powerIsEstimate = false
    var powerConfidence: Double = 0
    var calibrationK: Double = 1
    /// SMU APU 封装估算 W；仅分项诊断，绝不进入 liveWatts。
    var apuEstimateWatts: Double = 0
    /// 电池充电功率 W（+ 充电）。
    var battChargeWatts: Double = 0
    var driverFresh = false
    var pmUpdates = 0
    var pmMs = 0
    var vddMw = 0
    var ecSampleHz: Double = 0
    var driverSampleHz: Double = 0
    var samplingState: SamplingState = .eventDriven
    var effectiveSampleHz: Double = 0
    var powerExplanation = ""

    /// 兼容字段：只读仲裁结果，绝对禁止接电时回落 apuMw。
    var liveWatts: Double { arbitratedLiveWatts }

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

// MARK: - TelemetryCollector（分层通道 P0/P1/P2 + 合并 IORegistry 读 + 权威仲裁）

final class TelemetryCollector {
    private let wifiQueue = DispatchQueue(label: "local.xingyao.cc.wifi", qos: .utility)
    private let wifiLock = NSLock()
    private var lastWifiPoll: Date = .distantPast
    private var wifiInfo: (tx: Int, rssi: Int, channel: Int) = (0, 0, 0)
    private var pollingWifi = false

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

    /// 采样状态串行化；SamplingEngine 仅在专用队列调用，collect() 兼容旧同步入口。
    private let stateLock = NSLock()
    private var base = Telemetry()
    private var smoother = RobustSmoother()
    private var calibrator = SmuCalibrator()
    private var lastReading = BatteryReading()
    private var lastEcCurrent: Int32? = nil
    private var ecChangeTimes: [Double] = []
    private var lastPmUpdates: Int = 0
    private var lastPmUpdatesChangeTime: Double = 0
    private var gateInitialized = false
    private var lastDriverRateTime: Double = 0
    private var lastDriverRateUpdates: Int = 0
    private var samplerVisible = false

    func setVisible(_ visible: Bool) {
        stateLock.lock()
        samplerVisible = visible
        stateLock.unlock()
    }

    func invalidateChargeCache() {
        chargeLock.lock()
        lastChargePoll = .distantPast
        chargeLock.unlock()
    }

    /// 睡眠/唤醒、gPmMs 变化后使驱动新鲜度门控失效，等待下一次 phx_pm_updates 增长。
    func invalidateDriverGate() {
        stateLock.lock()
        gateInitialized = false
        lastPmUpdates = 0
        lastPmUpdatesChangeTime = 0
        base.driverFresh = false
        stateLock.unlock()
    }

    /// 唤醒后重置单调时钟相关的滤波与频率统计历史。
    func resetFilters() {
        stateLock.lock()
        smoother.reset()
        calibrator.resetWindow()
        ecChangeTimes.removeAll()
        lastEcCurrent = nil
        lastDriverRateTime = 0
        lastDriverRateUpdates = 0
        stateLock.unlock()
    }

    /// 兼容入口：一次完整分层采集（P0 + P1 + P2），用于离线快照与显式刷新。
    func collect() -> Telemetry {
        _ = collectP0()
        _ = collectP1()
        return collectP2()
    }

    // MARK: P0 高频功率（单次合并 IORegistry 读 + 仲裁）

    func collectP0() -> Telemetry {
        let now = MonotonicClock.nowSeconds()
        stateLock.lock()
        defer { stateLock.unlock() }
        let props = Self.readBatteryProperties()
        let reading = BatteryPowerCodec.decode(props)
        let hasCurrent = props["InstantAmperage"] != nil || props["Amperage"] != nil
        lastReading = reading

        // 电池兼容字段（单次合并读已包含全部字段）
        base.battPresent = reading.present
        base.currentAvailable = hasCurrent && reading.valid
        base.battVoltage = reading.voltageMv
        base.battCurrentMa = Int64(reading.currentMa)
        base.battWatts = reading.signedMilliWatts / 1000.0
        applyBatteryFields(props, into: &base)

        // 驱动新鲜度轻量门控（3 个 sysctl，P0 周期内保持门控不过期）
        let pmState = sysctlInt("debug.phx_pm_state") ?? 0
        let pmMs = sysctlInt("debug.phx_pm_ms") ?? 0
        let pmUpdates = sysctlInt("debug.phx_pm_updates") ?? 0
        base.pmState = pmState
        base.pmMs = pmMs
        base.pmUpdates = pmUpdates
        updateDriverFresh(pmState: pmState, pmMs: pmMs, pmUpdates: pmUpdates, now: now)
        updateDriverSampleHz(pmUpdates: pmUpdates, now: now)

        if reading.valid {
            let signedWatts = reading.signedMilliWatts / 1000.0
            let smoothed = smoother.update(signedWatts: signedWatts, now: now, visible: samplerVisible)
                ?? (base.battPowerSmoothed != 0 ? base.battPowerSmoothed : signedWatts)
            base.battPowerSmoothed = smoothed
            let hyst = smoother.applyHysteresis(
                external: reading.external, charging: reading.charging,
                signedWatts: signedWatts, now: now
            )
            base.battExternal = hyst.external
            base.battCharging = hyst.charging
            if lastEcCurrent == nil || lastEcCurrent != reading.currentMa {
                ecChangeTimes.append(now)
                lastEcCurrent = reading.currentMa
            }
        } else {
            base.currentAvailable = false
        }
        ecChangeTimes.removeAll { now - $0 > 5.0 }
        base.ecSampleHz = Double(ecChangeTimes.count) / 5.0

        // 放电稳态窗口拟合 k
        if reading.valid, !base.battExternal, !base.battCharging, base.driverFresh {
            calibrator.observe(
                dischargeWatts: max(0, -base.battPowerSmoothed),
                socketAvgWatts: Double(max(0, base.socketMwAvg)) / 1000.0,
                now: now, external: base.battExternal, charging: base.battCharging,
                driverFresh: base.driverFresh, displayHz: base.displayHz, gfxBusy: base.gfxBusy
            )
        }
        applyArbitration()
        return base
    }

    // MARK: P1 中频驱动分项（SMU sysctl）

    func collectP1() -> Telemetry {
        let now = MonotonicClock.nowSeconds()
        stateLock.lock()
        defer { stateLock.unlock() }
        let pmState = sysctlInt("debug.phx_pm_state") ?? 0
        let pmMs = sysctlInt("debug.phx_pm_ms") ?? 0
        let pmUpdates = sysctlInt("debug.phx_pm_updates") ?? 0
        base.pmState = pmState
        base.pmMs = pmMs
        base.pmUpdates = pmUpdates
        base.apuMw = sysctlInt("debug.phx_pm_apu_mw") ?? 0
        base.socketMw = sysctlInt("debug.phx_pm_socket_mw") ?? 0
        base.socketMwAvg = sysctlInt("debug.phx_pm_socket_mw_avg") ?? 0
        base.coreMwAvg = sysctlInt("debug.phx_pm_core_mw_avg") ?? 0
        base.vddMw = sysctlInt("debug.phx_pm_vdd_mw") ?? 0
        base.socMw = sysctlInt("debug.phx_pm_soc_mw") ?? 0
        base.gfxClk = sysctlInt("debug.phx_pm_gfxclk") ?? 0
        base.dpmMin = sysctlInt("debug.phx_pm_dpm_min") ?? 0
        base.dpmMax = sysctlInt("debug.phx_pm_dpm_max") ?? 0
        base.hardMin = sysctlInt("debug.phx_pm_hardmin") ?? 0
        base.softMax = sysctlInt("debug.phx_pm_softmax") ?? 0
        base.boosts = sysctlInt("debug.phx_pm_race_boosts")
        base.drops = sysctlInt("debug.phx_pm_race_drops")
        base.gfxMax = sysctlInt("debug.phx_pm_gfx_max") ?? 0
        base.gfxBusy = sysctlInt("debug.phx_pm_busy") ?? 0
        base.gfxTempC = Double(sysctlInt("debug.phx_pm_gfx_temp") ?? 0)
        base.socTempC = Double(sysctlInt("debug.phx_pm_soc_temp") ?? 0)
        base.throttler = sysctlInt("debug.phx_pm_throttler") ?? 0
        base.gfxoff = sysctlInt("debug.phx_pm_gfxoff") ?? 0
        base.gfxoffState = sysctlInt("debug.phx_pm_gfxoff_state") ?? 0
        base.gfxAllows = sysctlInt("debug.phx_pm_gfx_allows") ?? 0
        base.pmMode = sysctlInt("debug.phx_pm_mode") ?? 0
        base.cppcSupported = sysctlInt("debug.phx_cppc_supported") ?? 0
        base.cppcEnable = sysctlInt("debug.phx_cppc_enable") ?? 0
        base.epp = sysctlInt("debug.phx_cppc_epp") ?? -1
        base.cppcBoost = sysctlInt("debug.phx_cppc_boost") ?? 1
        base.iopOk = sysctlInt("debug.nvaccel_iop_ok") ?? 0

        updateDriverFresh(pmState: pmState, pmMs: pmMs, pmUpdates: pmUpdates, now: now)
        updateDriverSampleHz(pmUpdates: pmUpdates, now: now)
        applyArbitration()
        return base
    }

    // MARK: P2 低频静态诊断（PowerLab 48 键仅在此通道调用）

    func collectP2() -> Telemetry {
        let fm = FileManager.default
        stateLock.lock()
        defer { stateLock.unlock() }

        base.lab = PowerLab.collect()
        base.usb4 = MachineAudit.count("OpenUSB4")
        base.tbControllers = MachineAudit.count("IOThunderboltController")

        if let stat = sysctlString("debug.phxfb_drr_stat"), let enabled = extractIntAfter(stat, "en=") {
            base.drrOn = enabled == 1
            let hz = (extractIntAfter(stat, "eff_mhz=") ?? 0) / 1000
            let idle = extractIntAfter(stat, "idle_hz=") ?? 48
            let drops = extractIntAfter(stat, "drops=") ?? 0
            let pending = ControlBridge.read("drr").map { $0 != String(enabled) } ?? false
            base.drrDetail = "驱动 \(hz) Hz · 空闲目标 \(idle) Hz · 降频 \(drops) 次" + (pending ? " · 等待应用" : "")
        } else {
            base.drrOn = sysctlInt("debug.phxfb_drr").map { $0 == 1 }
        }
        if let gamma = sysctlString("debug.phxfb_gamma_stat") {
            var oid = [Int32](repeating: 0, count: 24)
            var count = oid.count
            base.gammaReady = sysctlnametomib("debug.xy_gamma_lut", &oid, &count) == 0 && gamma.contains("en=1 nogamma=0")
            base.gammaDetail = !base.gammaReady ? "等待新版显示驱动加载" : (gamma.contains("active=1 bypass=0 mode=2 ") ? "硬件曲线已生效" : "当前为旁路或等待应用")
        }
        base.zcEnabled = sysctlInt("debug.phxfb_zerocopy") ?? -1
        base.zcWaiting = base.zcEnabled == 0 && !fm.fileExists(atPath: "/var/run/xy101.ready") && !fm.fileExists(atPath: "/Users/Shared/gpu/zcperm-disable") && !fm.fileExists(atPath: "/Users/Shared/gpu/phxboot-off")
        base.zcFlips = sysctlInt("debug.phxfb_zc_flips") ?? 0
        base.zcFaults = sysctlInt("debug.phxfb_zc_faults") ?? 0
        if let st = try? String(contentsOfFile: "/Users/Shared/gpu/zcperm-status", encoding: .utf8) {
            base.zcPermanent = st.hasPrefix("on") && base.zcEnabled == 1
        }

        if let hang = sysctlString("debug.phx_hang_stat") {
            base.hangKills = extractIntAfter(hang, "kills=") ?? 0
        } else {
            base.hangKills = sysctlInt("debug.phx_hang_kills") ?? 0
        }
        if let gc = sysctlString("debug.phx_gcfault_stat"),
           let hex = extractHexAfter(gc, "STATUS ") {
            let clean = hex.lowercased().hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
            base.gcFaultHex = UInt64(clean, radix: 16) == 0 ? "0x0" : hex
        }
        if let vm = sysctlString("debug.phx_vm_diag") {
            base.vmNoMem = extractIntAfter(vm, "bo_nomem=") ?? 0
            base.vmNoRes = extractIntAfter(vm, "bo_nores=") ?? 0
        }

        base.vcnUp = sysctlInt("debug.phxvcn") ?? 0
        base.mmvm = sysctlInt("debug.phxmmvm") ?? 0
        base.vcnAv1Cap = sysctlInt("debug.phx_av1_cap") ?? 0
        base.vcnHevcBoardId = sysctlInt("debug.phx_hevc_boardid") ?? 0
        if let vcn = sysctlString("debug.phxvcn_stat") {
            base.vcnSubmits = extractIntAfter(vcn, "submits ") ?? 0
            base.vcnStuck = extractIntAfter(vcn, "stuck ") ?? 0
            base.vcnLostFences = extractIntAfter(vcn, "lost fences ") ?? 0
        }
        if let mm = sysctlString("debug.phxmmvm_stat"),
           let hex = extractHexAfter(mm, "fault status ") {
            let clean = hex.lowercased().hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
            base.mmvmFault = UInt64(clean, radix: 16) == 0 ? "0x0" : hex
        }

        base.s0ixReady = sysctlInt("debug.phxs0ix_ready") ?? 0
        base.idleCstate = sysctlInt("debug.phxs0ix_idle_cstate") ?? 0
        base.s0i3TotalUs = sysctlInt("debug.phxs0ix_s0i3_total_us") ?? 0
        base.ecReady = sysctlInt("debug.phxs0ix_ec_ready") ?? 0
        if let idle = sysctlString("debug.phxs0ix_idle_stat"),
           let pct = extractIntAfter(idle, "c3_pct=") {
            base.c3Pct = Double(pct)
        }

        base.wifiUp = CWWiFiClient.shared().interface()?.interfaceName.map(interfaceIsUp) ?? false
        base.awdlUp = interfaceIsUp("awdl0")
        let now = Date()
        wifiLock.lock()
        let shouldPollWifi = now.timeIntervalSince(lastWifiPoll) > 12 && !pollingWifi
        if shouldPollWifi {
            pollingWifi = true
            lastWifiPoll = now
        }
        let wifi = wifiInfo
        wifiLock.unlock()
        base.wifiTxMbps = wifi.tx
        base.wifiRssi = wifi.rssi
        base.wifiChannel = wifi.channel
        if shouldPollWifi {
            wifiQueue.async { [weak self] in
                let info = Self.readCoreWLAN()
                guard let self else { return }
                self.wifiLock.lock()
                self.wifiInfo = info
                self.pollingWifi = false
                self.wifiLock.unlock()
            }
        }

        base.bootCanary = fm.fileExists(atPath: "/var/db/phxboot.pending")
        if let state = try? String(contentsOfFile: "/Users/Shared/gpu/daemon-state", encoding: .utf8) {
            base.daemonState = state.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        base.xyProfile = ControlBridge.read("xy101-profile") ?? "balanced"
        base.xyWifi = ControlBridge.read("xy101-wifi") ?? "speed"
        base.awdlPolicy = ControlBridge.read("awdl") ?? "auto"
        base.cppcMode = ControlBridge.read("cppc-mode") ?? "auto"
        base.gpuCap = ControlBridge.read("gpu-cap") ?? ""
        base.vcnMode = (base.vcnAv1Cap == 0) ? "off" : "full"
        base.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

        Self.readDisplay(into: &base)
        Self.readPanel(into: &base)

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
        base.chargeStatusAvailable = charge.statusAvailable
        base.chargeLimitWritable = charge.writable
        base.chargeLimit = charge.limit
        base.chargeEnabled = charge.enabled
        base.chargeBelow = charge.below
        base.chargeDischargeAbove = charge.above
        base.chargeStatusRaw = charge.raw
        return base
    }

    // MARK: 内部仲裁与门控

    private func applyArbitration() {
        let result = PowerAuthorityArbiter.arbitrate(
            battery: lastReading,
            smoothedBatteryWatts: base.battPowerSmoothed,
            socketMwAvg: base.socketMwAvg,
            apuMw: base.apuMw,
            driverFresh: base.driverFresh,
            calibrationK: calibrator.k,
            calibrationConfidence: calibrator.confidence
        )
        base.arbitratedLiveWatts = result.liveWatts
        base.powerAuthority = result.authority
        base.powerIsEstimate = result.isEstimate
        base.powerConfidence = result.confidence
        base.calibrationK = result.calibrationK
        base.apuEstimateWatts = result.apuEstimateWatts
        base.battChargeWatts = result.chargeWatts
        base.powerExplanation = result.explanation
    }

    private func updateDriverFresh(pmState: Int, pmMs: Int, pmUpdates: Int, now: Double) {
        guard pmState == 1, pmMs > 0, pmUpdates > 0 else {
            base.driverFresh = false
            return
        }
        if !gateInitialized {
            gateInitialized = true
            lastPmUpdates = pmUpdates
            lastPmUpdatesChangeTime = now
            base.driverFresh = true
            return
        }
        if pmUpdates > lastPmUpdates {
            lastPmUpdates = pmUpdates
            lastPmUpdatesChangeTime = now
        }
        let window = max(Double(pmMs) * 2.0, 1500.0) / 1000.0
        base.driverFresh = (now - lastPmUpdatesChangeTime) <= window
    }

    /// phx_pm_updates 真实每秒增量；250 ms 周期 ≈ 4 Hz，GFXOFF 空闲 500 ms ≈ 2 Hz。
    private func updateDriverSampleHz(pmUpdates: Int, now: Double) {
        if lastDriverRateTime > 0 {
            let dt = now - lastDriverRateTime
            let du = pmUpdates - lastDriverRateUpdates
            if dt >= 0.3, du >= 0 {
                base.driverSampleHz = min(20.0, Double(du) / dt)
            }
        }
        lastDriverRateTime = now
        lastDriverRateUpdates = pmUpdates
    }

    private static func readBatteryProperties() -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return [:] }
        return d
    }

    private func applyBatteryFields(_ d: [String: Any], into t: inout Telemetry) {
        if let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(snap)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                if let desc = IOPSGetPowerSourceDescription(snap, ps)?.takeUnretainedValue() as? [String: Any],
                   (desc[kIOPSTypeKey as String] as? String) == (kIOPSInternalBatteryType as String) {
                    t.battSysPct = batteryPercent(desc[kIOPSCurrentCapacityKey as String], desc[kIOPSMaxCapacityKey as String])
                    if let state = desc[kIOPSPowerSourceStateKey as String] as? String {
                        t.battExternal = (state == (kIOPSACPowerValue as String))
                    }
                    t.battCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
                    if !t.battExternal, let rem = desc[kIOPSTimeToEmptyKey as String] as? Int, rem > 0, rem < 65535 {
                        t.battRemainingMin = rem
                    } else if t.battCharging, let full = desc[kIOPSTimeToFullChargeKey as String] as? Int, full > 0, full < 65535 {
                        t.battRemainingMin = full
                    } else {
                        t.battRemainingMin = -1
                    }
                    break
                }
            }
        }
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
    }

    private func batteryPercent(_ current: Any?, _ max: Any?) -> Int {
        guard let cur = current as? Int, let cap = max as? Int, cap > 0 else { return 0 }
        return min(100, Swift.max(0, Int(round(Double(cur) * 100.0 / Double(cap)))))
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

    private static func readDisplay(into t: inout Telemetry) {
        let did = CGMainDisplayID()
        guard let mode = CGDisplayCopyDisplayMode(did) else { return }
        t.displayW = mode.width
        t.displayH = mode.height
        t.displayHz = mode.refreshRate
    }

    private static func readPanel(into t: inout Telemetry) {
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
