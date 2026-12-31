import Foundation
import Darwin

// MARK: - 权威功率仲裁：数据源语义

/// 整机功率权威仲裁结果（见 docs/architecture.md §2.4 / docs/api.yaml PowerAuthority）。
enum PowerAuthority: String {
    case batteryEC           /// 电池放电，EC 为整机功率权威源
    case batteryECSupplement /// 接电但电池补电，EC 仅知整机负载下限
    case chargingEC          /// 接电充电，EC 仅测得充电功率
    case calibratedSMU       /// 经 k 校准的 SMU 估算（必须标注「估算」与置信度）
    case unavailable         /// 无可用权威/估算值，UI 显示「—」
}

/// AppleSmartBattery 单次合并 IORegistry 读解码结果。
struct BatteryReading {
    var voltageMv: Int = 0
    var currentMa: Int32 = 0
    var external: Bool = false
    var charging: Bool = false
    var present: Bool = false
    var valid: Bool = false
    /// V_mV * I_mA / 1000（mW）；+ 充电，− 放电。
    var signedMilliWatts: Double = 0
}

// MARK: - BatteryPowerCodec（纯函数门控）

enum BatteryPowerCodec {
    static let minVoltageMv = 6000
    static let maxVoltageMv = 20000
    static let maxCurrentMa: Int64 = 30000
    static let maxPowerMw: Double = 300000
    static let idleCurrentMa: Int32 = 150

    /// 单次合并 IORegistry 属性字典解码；禁止 intValue 无符号截断。
    static func decode(_ props: [String: Any]) -> BatteryReading {
        let present = boolValue(props["BatteryInstalled"]) ?? false
        let voltage = (props["Voltage"] as? NSNumber)?.intValue ?? 0
        // 饱和哨兵 / 缺失电流不是 0 mA；InstantAmperage 失效时允许回退 Amperage。
        let current = signedCurrentMa(props["InstantAmperage"]) ?? signedCurrentMa(props["Amperage"])
        let external = boolValue(props["ExternalConnected"]) ?? false
        let charging = boolValue(props["IsCharging"]) ?? false
        var r = BatteryReading(
            voltageMv: voltage,
            currentMa: current ?? 0,
            external: external,
            charging: charging,
            present: present,
            valid: false,
            signedMilliWatts: current.map { Double(voltage) * Double($0) / 1000.0 } ?? 0
        )
        r.valid = current != nil && isValid(r)
        return r
    }

    /// 有效性门控：电池在位 / 电压区间 / 饱和哨兵 / 电流量程 / 300 W 上限。
    static func isValid(_ r: BatteryReading) -> Bool {
        guard r.present,
              r.voltageMv >= minVoltageMv, r.voltageMv <= maxVoltageMv,
              r.currentMa != Int32.min,
              abs(Int64(r.currentMa)) <= maxCurrentMa,
              r.signedMilliWatts.isFinite,
              abs(r.signedMilliWatts) <= maxPowerMw else { return false }
        return true
    }

    /// 解析带符号 mA：64 位二补码（18446744073709548xxx）按 int32Value / Int64(bitPattern:) 还原为负值。
    static func signedCurrentMa(_ raw: Any?) -> Int32? {
        guard let raw else { return nil }
        if let n = raw as? NSNumber {
            let objType = String(cString: n.objCType)
            if objType == "Q" || objType == "q" {
                let u = n.uint64Value
                if u == UInt64.max { return nil }             // 0xFFFFFFFFFFFFFFFF 饱和哨兵
                let v = Int32(truncatingIfNeeded: Int64(bitPattern: u))
                return v == Int32.min ? nil : v
            }
            let v = n.int32Value
            return v == Int32.min ? nil : v
        }
        if let u = raw as? UInt64 {
            if u == UInt64.max { return nil }
            let v = Int32(truncatingIfNeeded: Int64(bitPattern: u))
            return v == Int32.min ? nil : v
        }
        if let i = raw as? Int64 {
            if i == Int64.min { return nil }
            let v = Int32(truncatingIfNeeded: i)
            return v == Int32.min ? nil : v
        }
        if let i = raw as? Int {
            let v = Int32(truncatingIfNeeded: i)
            return v == Int32.min ? nil : v
        }
        if let i = raw as? Int32 {
            return i == Int32.min ? nil : i
        }
        return nil
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        return nil
    }
}

// MARK: - RobustSmoother（median3 + 尖峰丢弃 + 真实 Δt EMA + 迟滞）

/// 电池功率稳健平滑器。所有时间参数为 mach_absolute_time() 转换后的秒。
struct RobustSmoother {
    var tauVisible: Double = 0.8
    var tauHidden: Double = 2.0
    private(set) var smoothedWatts: Double = 0
    private(set) var lastMonotonic: Double = 0
    private var rawWindow: [Double] = []
    private var hasSample = false

    /// 迟滞提交后的状态。
    private(set) var external: Bool = false
    private(set) var charging: Bool = false
    /// -1 放电 / +1 充电 / 0 静置。
    private(set) var direction: Int = 0
    private var candidate: (external: Bool, charging: Bool, direction: Int)?
    private var candidateCount = 0
    private var lastFlipTime: Double = 0

    mutating func reset() {
        rawWindow.removeAll()
        smoothedWatts = 0
        lastMonotonic = 0
        hasSample = false
        candidate = nil
        candidateCount = 0
        lastFlipTime = 0
    }

    /// 仅重置滤波历史，保留已持久化的校准状态由调用方决定。
    mutating func resetWindow() {
        rawWindow.removeAll()
        hasSample = false
    }

    /// 输入带符号功率（W）与单调时间（s），返回平滑后的带符号功率；门控/尖峰时返回 nil。
    @discardableResult
    mutating func update(signedWatts: Double, now: Double, visible: Bool = true) -> Double? {
        guard signedWatts.isFinite, abs(signedWatts) <= 300 else { return nil }
        if lastMonotonic > 0 {
            let gap = now - lastMonotonic
            if gap < 0.08 || gap > 5.0 {
                // 睡眠/唤醒或异常节奏：重置滤波器与迟滞候选，重新建立基线
                reset()
                lastMonotonic = now
                rawWindow = [signedWatts]
                smoothedWatts = signedWatts
                hasSample = true
                return smoothedWatts
            }
        }
        rawWindow.append(signedWatts)
        if rawWindow.count > 3 { rawWindow.removeFirst(rawWindow.count - 3) }
        let med = Self.median3(rawWindow)
        if rawWindow.count == 3 && abs(signedWatts - med) > max(1.5, 0.4 * abs(med)) {
            // 尖峰：丢弃该原始样本，不污染中值窗口
            rawWindow.removeLast()
            return nil
        }
        let dt = lastMonotonic > 0 ? max(0.08, now - lastMonotonic) : 0.08
        let tau = visible ? tauVisible : tauHidden
        let alpha = 1.0 - exp(-dt / tau)
        smoothedWatts = hasSample ? ((1.0 - alpha) * smoothedWatts + alpha * med) : med
        hasSample = true
        lastMonotonic = now
        return smoothedWatts
    }

    /// 连续 3 个有效样本 + |P|≥0.5 W + ≥2.0 s 驻留，防止 0 W 附近状态抖动。
    mutating func applyHysteresis(external: Bool, charging: Bool, signedWatts: Double, now: Double)
        -> (external: Bool, charging: Bool, direction: Int) {
        let dir: Int
        if signedWatts >= 0.5 { dir = 1 }
        else if signedWatts <= -0.5 { dir = -1 }
        else { dir = direction }
        let target = (external, charging, dir)
        if target == (self.external, self.charging, self.direction) {
            candidate = nil
            candidateCount = 0
        } else {
            if candidate == nil || candidate! != target {
                candidate = target
                candidateCount = 1
            } else {
                candidateCount += 1
            }
            let dwellOK = (now - lastFlipTime) >= 2.0
            let powerOK = abs(signedWatts) >= 0.5
            if candidateCount >= 3 && dwellOK && powerOK {
                self.external = target.0
                self.charging = target.1
                self.direction = target.2
                lastFlipTime = now
                candidate = nil
                candidateCount = 0
            }
        }
        return (self.external, self.charging, self.direction)
    }

    private static func median3(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        return s[s.count / 2]
    }
}

// MARK: - SmuCalibrator（放电稳态窗口拟合 k + UserDefaults 持久化）

struct SmuCalibrator {
    struct State {
        var k: Double = 1.0
        var confidence: Double = 0
        var validWindowCount: Int = 0
        var persistent: Bool = false
    }

    static let defaultsKey = "xySmuCalibration"
    static let minK = 0.20
    static let maxK = 1.50
    static let minConfidence = 0.30
    static let windowSeconds = 8.0
    static let maxSlopeWPerSec = 0.5
    static let maxWindows = 20

    var k: Double = 1.0
    var confidence: Double = 0
    var ratios: [Double] = []
    var state: State { State(k: k, confidence: confidence, validWindowCount: ratios.count, persistent: true) }
    var isValidForEstimate: Bool {
        confidence >= Self.minConfidence && k >= Self.minK && k <= Self.maxK
    }

    // 稳态窗口累加器
    private var windowDuration: Double = 0
    private var sumDischarge: Double = 0
    private var sumSocket: Double = 0
    private var windowSamples = 0
    private var maxSlope: Double = 0
    private var lastDischarge: Double = 0
    private var lastTime: Double = 0
    private var lastDisplayHz: Double = -1
    private var lastGfxBusy: Int = -1

    init() {
        let ud = UserDefaults.standard
        if let savedK = ud.object(forKey: Self.defaultsKey + ".k") as? Double {
            k = min(Self.maxK, max(Self.minK, savedK))
        }
        if let savedConf = ud.object(forKey: Self.defaultsKey + ".confidence") as? Double {
            confidence = min(1.0, max(0.0, savedConf))
        }
        if let savedRatios = ud.array(forKey: Self.defaultsKey + ".ratios") as? [Double] {
            ratios = Array(savedRatios.suffix(Self.maxWindows))
        }
    }

    func save() {
        let ud = UserDefaults.standard
        ud.set(k, forKey: Self.defaultsKey + ".k")
        ud.set(confidence, forKey: Self.defaultsKey + ".confidence")
        ud.set(Array(ratios.suffix(Self.maxWindows)), forKey: Self.defaultsKey + ".ratios")
    }

    /// 睡眠/唤醒后仅清空瞬态窗口，不丢弃持久化校准系数。
    mutating func resetWindow() {
        windowDuration = 0
        sumDischarge = 0
        sumSocket = 0
        windowSamples = 0
        maxSlope = 0
        lastTime = 0
        lastDischarge = 0
        lastDisplayHz = -1
        lastGfxBusy = -1
    }

    mutating func clear() {
        ratios.removeAll()
        k = 1.0
        confidence = 0
        resetWindow()
        save()
    }

    /// 观测一次电池放电样本；满足稳态窗口条件时提交一个 k_i 并返回 true。
    @discardableResult
    mutating func observe(
        dischargeWatts: Double,
        socketAvgWatts: Double,
        now: Double,
        external: Bool,
        charging: Bool,
        driverFresh: Bool,
        displayHz: Double,
        gfxBusy: Int
    ) -> Bool {
        guard !external, !charging, driverFresh,
              dischargeWatts >= 0.5, socketAvgWatts >= 0.5,
              dischargeWatts.isFinite, socketAvgWatts.isFinite else {
            resetWindow()
            return false
        }
        if lastTime > 0 {
            let dt = now - lastTime
            if dt <= 0 || dt > 5.0 {
                resetWindow()
                lastTime = now
                lastDischarge = dischargeWatts
                return false
            }
            let slope = abs(dischargeWatts - lastDischarge) / dt
            if slope >= Self.maxSlopeWPerSec {
                resetWindow()
                lastTime = now
                lastDischarge = dischargeWatts
                return false
            }
            if lastDisplayHz >= 0 && abs(displayHz - lastDisplayHz) > 1.0 {
                resetWindow()
            }
            if lastGfxBusy >= 0 && abs(gfxBusy - lastGfxBusy) > 15 {
                resetWindow()
            }
            maxSlope = max(maxSlope, slope)
            windowDuration += dt
        }
        lastTime = now
        lastDischarge = dischargeWatts
        lastDisplayHz = displayHz
        lastGfxBusy = gfxBusy
        sumDischarge += dischargeWatts
        sumSocket += socketAvgWatts
        windowSamples += 1

        guard windowDuration >= Self.windowSeconds, windowSamples >= 4, maxSlope < Self.maxSlopeWPerSec else {
            return false
        }
        let meanDischarge = sumDischarge / Double(windowSamples)
        let meanSocket = sumSocket / Double(windowSamples)
        let ratio = meanDischarge / meanSocket
        resetWindow()
        guard ratio >= 0.05, ratio <= 3.0 else { return false }
        ratios.append(ratio)
        if ratios.count > Self.maxWindows { ratios.removeFirst(ratios.count - Self.maxWindows) }
        let fitted = min(Self.maxK, max(Self.minK, Self.median(ratios)))
        // EWMA 持久化，避免单次异常窗口造成跳变；冷启动时直接采用拟合值
        k = confidence >= Self.minConfidence ? (0.7 * k + 0.3 * fitted) : fitted
        confidence = min(1.0, Double(ratios.count) / Double(Self.maxWindows))
        save()
        return true
    }

    private static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        guard !s.isEmpty else { return 1.0 }
        return s.count % 2 == 0 ? (s[s.count / 2 - 1] + s[s.count / 2]) / 2.0 : s[s.count / 2]
    }
}

// MARK: - PowerArbitration & PowerAuthorityArbiter

struct PowerArbitration {
    var authority: PowerAuthority = .unavailable
    var liveWatts: Double = 0
    var isEstimate: Bool = false
    var confidence: Double = 0
    var calibrationK: Double = 1
    var batteryWatts: Double = 0
    var chargeWatts: Double = 0
    var apuEstimateWatts: Double = 0
    var explanation: String = ""

    /// liveWatts 是否可直接作为整机读数显示（false 时 UI 显示「—」）。
    var isObservable: Bool {
        liveWatts > 0 && (authority == .batteryEC || authority == .calibratedSMU
            || (authority == .chargingEC && isEstimate))
    }
}

enum PowerAuthorityArbiter {
    static let idleCurrentMa: Int32 = 150

    /// 权威仲裁主入口。apuMw 仅计算 apuEstimateWatts，绝不进入 liveWatts。
    static func arbitrate(
        battery: BatteryReading,
        smoothedBatteryWatts: Double,
        socketMwAvg: Int,
        apuMw: Int,
        driverFresh: Bool,
        calibrationK: Double,
        calibrationConfidence: Double
    ) -> PowerArbitration {
        let apuEstimate = Double(max(0, apuMw)) / 1000.0
        let socketWatts = Double(max(0, socketMwAvg)) / 1000.0
        let calibrated = driverFresh && socketWatts > 0.5
            && calibrationConfidence >= SmuCalibrator.minConfidence
            && calibrationK >= SmuCalibrator.minK && calibrationK <= SmuCalibrator.maxK
        let estimateWatts = calibrated ? min(300.0, calibrationK * socketWatts) : 0

        var a = PowerArbitration(
            authority: .unavailable,
            liveWatts: 0,
            isEstimate: false,
            confidence: 0,
            calibrationK: calibrationK,
            batteryWatts: 0,
            chargeWatts: 0,
            apuEstimateWatts: apuEstimate,
            explanation: ""
        )

        guard battery.valid, battery.present else {
            a.authority = calibrated ? .calibratedSMU : .unavailable
            a.liveWatts = estimateWatts
            a.isEstimate = calibrated
            a.confidence = calibrated ? calibrationConfidence : 0
            a.explanation = calibrated
                ? "EC 不可用 · 校准估算（置信度 \(Int(calibrationConfidence * 100))%）"
                : "电池数据不可观测 · 暂无权威整机功率"
            return a
        }

        let smoothed = smoothedBatteryWatts.isFinite
            ? smoothedBatteryWatts
            : battery.signedMilliWatts / 1000.0
        a.batteryWatts = smoothed
        a.chargeWatts = max(0, smoothed)
        let current = battery.currentMa

        if !battery.external && current < -idleCurrentMa {
            a.authority = .batteryEC
            a.liveWatts = max(0, -smoothed)
            a.isEstimate = false
            a.confidence = 1.0
            a.explanation = "电池供电 · EC 实测"
            return a
        }

        if battery.external && current < -idleCurrentMa {
            a.authority = .batteryECSupplement
            a.liveWatts = 0
            a.isEstimate = false
            a.confidence = 1.0
            a.explanation = "接电但电池补电 · 整机负载 ≥ \(UniqueFormatter.watts(max(0, -smoothed)))（下限）"
            return a
        }

        if battery.external && current > idleCurrentMa {
            a.authority = .chargingEC
            a.liveWatts = estimateWatts
            a.isEstimate = calibrated
            a.confidence = calibrated ? calibrationConfidence : 0
            a.explanation = calibrated
                ? "接电充电 · 系统负载校准估算（充电 \(UniqueFormatter.watts(a.chargeWatts))）"
                : "接电充电 \(UniqueFormatter.watts(a.chargeWatts)) · 系统负载不可直接观测"
            return a
        }

        a.authority = calibrated ? .calibratedSMU : .unavailable
        a.liveWatts = estimateWatts
        a.isEstimate = calibrated
        a.confidence = calibrated ? calibrationConfidence : 0
        a.explanation = calibrated
            ? "接电未充电 · 校准估算（置信度 \(Int(calibrationConfidence * 100))%）"
            : "接电未充电 · 整机负载不可直接观测"
        return a
    }

    /// docs/api.yaml `PowerAuthorityArbiter.resolve(_:)` 兼容别名。
    static func resolve(
        battery: BatteryReading,
        smoothedBatteryWatts: Double,
        socketMwAvg: Int,
        apuMw: Int,
        driverFresh: Bool,
        calibrationK: Double,
        calibrationConfidence: Double
    ) -> PowerArbitration {
        arbitrate(
            battery: battery,
            smoothedBatteryWatts: smoothedBatteryWatts,
            socketMwAvg: socketMwAvg,
            apuMw: apuMw,
            driverFresh: driverFresh,
            calibrationK: calibrationK,
            calibrationConfidence: calibrationConfidence
        )
    }
}

// MARK: - UniqueFormatter（三端唯一格式化器）

enum UniqueFormatter {
    static func watts(_ v: Double) -> String {
        String(format: "%.1f W", v.isFinite ? v : 0)
    }
    static func celsius(_ v: Double) -> String {
        String(format: "%d °C", Int(v.rounded()))
    }
    static func percent(_ v: Int) -> String {
        String(format: "%d%%", v)
    }
    static func signedWatts(_ v: Double) -> String {
        String(format: "%+.1f W", v.isFinite ? v : 0)
    }
    static func mhz(_ v: Int) -> String {
        String(format: "%d MHz", v)
    }
    static func hz(_ v: Double) -> String {
        String(format: "%d Hz", Int(v.rounded()))
    }
    /// 菜单栏/总览主数字：不可观测时返回「—」；估算角标由 UI 依据 powerIsEstimate 渲染。
    static func powerText(_ t: Telemetry) -> String {
        guard t.powerAuthority == .batteryEC || t.powerAuthority == .calibratedSMU
                || (t.powerAuthority == .chargingEC && t.powerIsEstimate),
              t.arbitratedLiveWatts > 0 else { return "—" }
        return watts(t.arbitratedLiveWatts)
    }
}
