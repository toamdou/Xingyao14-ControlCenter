import Foundation
import Darwin
import IOKit

// MARK: - Minimal Telemetry stub for standalone swiftc compilation of backend/PowerCodec.swift
// The production Telemetry type lives in Sources/XingyaoControlCenter/Telemetry.swift and
// depends on AppKit/CoreWLAN; only powerAuthority and arbitratedLiveWatts are used by
// UniqueFormatter.powerText(_:), so this stub isolates the pure-function codec/arbiter.

private var failures = 0
private var checks = 0

func check(_ condition: Bool, _ label: String, _ detail: String = "") {
    checks += 1
    if condition {
        print("  PASS  \(label)\(detail.isEmpty ? "" : " — \(detail)")")
    } else {
        failures += 1
        print("  FAIL  \(label)\(detail.isEmpty ? "" : " — \(detail)")")
    }
}

func near(_ a: Double, _ b: Double, tol: Double = 1e-6) -> Bool {
    abs(a - b) <= tol
}

func sysctlIntHarness(_ name: String) -> Int? {
    var i32: Int32 = 0
    var size = MemoryLayout<Int32>.size
    if sysctlbyname(name, &i32, &size, nil, 0) == 0 { return Int(i32) }
    var i64: Int64 = 0
    var size64 = MemoryLayout<Int64>.size
    if sysctlbyname(name, &i64, &size64, nil, 0) == 0 { return Int(i64) }
    return nil
}

func readBatteryProps() -> [String: Any] {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return [:] }
    defer { IOObjectRelease(service) }
    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let d = props?.takeRetainedValue() as? [String: Any] else { return [:] }
    return d
}

func batteryProps(voltage: Int, current: Any, external: Bool = false,
                  charging: Bool = false, present: Bool = true) -> [String: Any] {
    return [
        "BatteryInstalled": present,
        "Voltage": voltage,
        "InstantAmperage": current,
        "ExternalConnected": external,
        "IsCharging": charging
    ]
}

print("=== [1/4] BatteryPowerCodec.signedCurrentMa / decode 64-bit two's complement ===")

// 18446744073709549827 == 2^64 - 1789  -> -1789 mA
// 18446744073709548827 == 2^64 - 2789  -> -2789 mA (exact two's complement arithmetic)
let neg1789 = UInt64(18446744073709549827)
let neg2789 = UInt64(18446744073709548827)
check(BatteryPowerCodec.signedCurrentMa(NSNumber(value: neg1789)) == -1789,
      "NSNumber Q 2^64-1789 -> -1789 mA",
      "got \(String(describing: BatteryPowerCodec.signedCurrentMa(NSNumber(value: neg1789))))")
check(BatteryPowerCodec.signedCurrentMa(NSNumber(value: neg2789)) == -2789,
      "NSNumber Q 2^64-2789 -> -2789 mA",
      "got \(String(describing: BatteryPowerCodec.signedCurrentMa(NSNumber(value: neg2789))))")
check(BatteryPowerCodec.signedCurrentMa(NSNumber(value: UInt64.max)) == nil,
      "UInt64.max saturation sentinel -> nil")
check(BatteryPowerCodec.signedCurrentMa(NSNumber(value: Int32.min)) == nil,
      "Int32.min sentinel -> nil")
check(BatteryPowerCodec.signedCurrentMa(nil) == nil, "nil raw -> nil")

let dis = BatteryPowerCodec.decode(batteryProps(voltage: 12345, current: NSNumber(value: neg1789)))
check(dis.valid && dis.currentMa == -1789 && dis.signedMilliWatts < 0,
      "decode negative discharge reading",
      "valid=\(dis.valid), I=\(dis.currentMa) mA, P=\(dis.signedMilliWatts) mW")
check(near(dis.signedMilliWatts, 12345.0 * (-1789.0) / 1000.0),
      "decode signedMilliWatts == V*I/1000",
      "\(dis.signedMilliWatts) vs \(12345.0 * (-1789.0) / 1000.0)")

let chg = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: NSNumber(value: 2000),
                                                external: true, charging: true))
check(chg.valid && chg.currentMa == 2000 && near(chg.signedMilliWatts, 24000.0),
      "decode positive charging reading", "P=\(chg.signedMilliWatts) mW")

let sat = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: NSNumber(value: UInt64.max)))
check(!sat.valid, "saturation sentinel -> invalid")
let min32 = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: NSNumber(value: Int32.min)))
check(!min32.valid, "Int32.min -> invalid")
let zeroV = BatteryPowerCodec.decode(batteryProps(voltage: 0, current: NSNumber(value: -1000)))
check(!zeroV.valid, "Voltage=0 -> invalid")
let lowV = BatteryPowerCodec.decode(batteryProps(voltage: 5999, current: NSNumber(value: -1000)))
check(!lowV.valid, "Voltage=5999 (<6000) -> invalid")
let highV = BatteryPowerCodec.decode(batteryProps(voltage: 20001, current: NSNumber(value: -1000)))
check(!highV.valid, "Voltage=20001 (>20000) -> invalid")
let bigI = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: NSNumber(value: 30001)))
check(!bigI.valid, "current=30001 mA (>30000) -> invalid")
let bigP = BatteryPowerCodec.decode(batteryProps(voltage: 20000, current: NSNumber(value: 20000)))
check(!bigP.valid, "400 W (>300 W cap) -> invalid")
let absent = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: -1000, present: false))
check(!absent.valid, "BatteryInstalled=false -> invalid")

print("=== [2/4] PowerAuthorityArbiter five-state truth table ===")

func arbitrate(_ battery: BatteryReading, smoothed: Double, socketMw: Int = 13000,
               apuMw: Int = 13500, fresh: Bool = true, k: Double = 0.36,
               confidence: Double = 0.60) -> PowerArbitration {
    PowerAuthorityArbiter.arbitrate(
        battery: battery, smoothedBatteryWatts: smoothed, socketMwAvg: socketMw,
        apuMw: apuMw, driverFresh: fresh, calibrationK: k, calibrationConfidence: confidence
    )
}

// State 1: batteryEC (authoritative whole-machine)
let bDis = BatteryPowerCodec.decode(batteryProps(voltage: 11000, current: NSNumber(value: -500)))
let a1 = arbitrate(bDis, smoothed: -5.5)
check(a1.authority == .batteryEC, "battery discharge -> .batteryEC", "got \(a1.authority.rawValue)")
check(near(a1.liveWatts, abs(-5.5)), "liveWatts == |smoothed| (5.5 W)", "got \(a1.liveWatts) W")
check(!near(a1.liveWatts, 13.5), "liveWatts != apuMw/1000 (13.5 W)")
check(!a1.isEstimate && a1.confidence == 1.0, "batteryEC is authoritative, confidence 1.0")
check(near(a1.apuEstimateWatts, 13.5), "apuEstimateWatts keeps separate APU 13.5 W")
check(UniqueFormatter.powerText(makeTelemetry(a1)) == "5.5 W", "UniqueFormatter.powerText -> 5.5 W")

// State 2: batteryECSupplement (AC + battery discharge)
let bSupp = BatteryPowerCodec.decode(batteryProps(voltage: 11000, current: NSNumber(value: -500), external: true))
let a2 = arbitrate(bSupp, smoothed: -5.5)
check(a2.authority == .batteryECSupplement, "AC + supplement -> .batteryECSupplement", "got \(a2.authority.rawValue)")
check(a2.liveWatts == 0 && !a2.isEstimate, "batteryECSupplement liveWatts == 0 (no fabricated whole-machine)")
check(UniqueFormatter.powerText(makeTelemetry(a2)) == "—", "batteryECSupplement displays —")

// State 3: chargingEC
let bChg = BatteryPowerCodec.decode(batteryProps(voltage: 12000, current: 2000, external: true, charging: true))
let a3 = arbitrate(bChg, smoothed: 24.0)
check(a3.authority == .chargingEC, "AC + charging -> .chargingEC", "got \(a3.authority.rawValue)")
check(near(a3.chargeWatts, 24.0), "chargingEC chargeWatts == 24.0 W", "got \(a3.chargeWatts) W")
check(a3.isEstimate && near(a3.liveWatts, 0.36 * 13.0),
      "chargingEC calibrated system-load estimate == k*socketMwAvg (4.68 W)",
      "got \(a3.liveWatts) W, isEstimate=\(a3.isEstimate)")
let a3Raw = arbitrate(bChg, smoothed: 24.0, fresh: false, confidence: 0.0)
check(a3Raw.authority == .chargingEC && a3Raw.liveWatts == 0 && !a3Raw.isEstimate,
      "chargingEC without calibration has liveWatts == 0")

// State 4: calibratedSMU (EC unavailable / AC idle + fresh driver + confidence >= 0.3)
let bInvalid = BatteryPowerCodec.decode(batteryProps(voltage: 0, current: NSNumber(value: UInt64.max)))
let a4 = arbitrate(bInvalid, smoothed: 0)
check(a4.authority == .calibratedSMU, "EC invalid + calibrated -> .calibratedSMU", "got \(a4.authority.rawValue)")
check(near(a4.liveWatts, 4.68) && a4.isEstimate,
      "calibratedSMU liveWatts == k*socketAvg == 4.68 W (not 13.5 W apuMw)", "got \(a4.liveWatts) W")
check(a4.liveWatts > 0 && !near(a4.liveWatts, 13.5), "calibratedSMU never returns apuMw directly")

// State 5: unavailable / stale driver
let a5 = arbitrate(bInvalid, smoothed: 0, fresh: false)
check(a5.authority == .unavailable && a5.liveWatts == 0 && !a5.isEstimate,
      "stale driver -> .unavailable, no calibrated estimate", "got \(a5.authority.rawValue), \(a5.liveWatts) W")
let a5LowConf = arbitrate(bInvalid, smoothed: 0, confidence: 0.29)
check(a5LowConf.authority == .unavailable && a5LowConf.liveWatts == 0,
      "confidence < 0.30 -> .unavailable")
check(UniqueFormatter.powerText(makeTelemetry(a5)) == "—", "unavailable displays —")
check(UniqueFormatter.powerText(makeTelemetry(a4)) == "4.7 W", "calibratedSMU displays 4.7 W")

print("=== [3/4] Real AppleSmartBattery IORegistry + driver sysctl cross-check (3 samples) ===")
var batterySamples: [BatteryReading] = []
for i in 0..<3 {
    if i > 0 { Thread.sleep(forTimeInterval: 1.0) }
    let props = readBatteryProps()
    check(!props.isEmpty, "sample \(i+1): AppleSmartBattery IORegistry properties readable")
    let real = BatteryPowerCodec.decode(props)
    batterySamples.append(real)
    let apuMw = sysctlIntHarness("debug.phx_pm_apu_mw") ?? 0
    let socketMwAvg = sysctlIntHarness("debug.phx_pm_socket_mw_avg") ?? 0
    let pmMs = sysctlIntHarness("debug.phx_pm_ms") ?? 0
    let pmUpdates = sysctlIntHarness("debug.phx_pm_updates") ?? 0
    print("  INFO  [\(i+1)] V=\(real.voltageMv) mV, I=\(real.currentMa) mA, "
        + "EC=\(real.signedMilliWatts / 1000.0) W, External=\(real.external), Charging=\(real.charging), "
        + "apuMw=\(apuMw) mW (\(Double(apuMw)/1000.0) W), socketAvg=\(socketMwAvg) mW, "
        + "pm_ms=\(pmMs), pm_updates=\(pmUpdates)")
    check(real.valid, "sample \(i+1): real EC battery reading passes codec gates")
    check(real.voltageMv >= 6000 && real.voltageMv <= 20000, "sample \(i+1): voltage within 6000–20000 mV")
    check(abs(real.signedMilliWatts) <= 300000, "sample \(i+1): power within 300 W gate")

    let realArb = arbitrate(real, smoothed: real.signedMilliWatts / 1000.0,
                            socketMw: socketMwAvg, apuMw: apuMw, fresh: true)
    print("  INFO  [\(i+1)] authority=\(realArb.authority.rawValue), "
        + "liveWatts=\(UniqueFormatter.watts(realArb.liveWatts)), "
        + "apuEstimateWatts=\(UniqueFormatter.watts(realArb.apuEstimateWatts)), "
        + "batteryWatts=\(UniqueFormatter.signedWatts(realArb.batteryWatts))")
    check(near(realArb.apuEstimateWatts, Double(max(0, apuMw)) / 1000.0),
          "sample \(i+1): apuEstimateWatts == apuMw/1000 (diagnostic only)")
    if realArb.authority == .batteryEC {
        check(near(realArb.liveWatts, abs(real.signedMilliWatts / 1000.0)),
              "sample \(i+1): batteryEC liveWatts == |EC| whole-machine truth",
              "EC=\(abs(real.signedMilliWatts / 1000.0)) W vs apu=\(Double(apuMw)/1000.0) W")
        check(!near(realArb.liveWatts, Double(apuMw) / 1000.0, tol: 0.05)
              || near(abs(real.signedMilliWatts / 1000.0), Double(apuMw) / 1000.0, tol: 0.05),
              "sample \(i+1): liveWatts never substitutes apuMw for EC")
    } else {
        check(realArb.authority != .batteryEC,
              "sample \(i+1): AC/charging authority is not batteryEC (\(realArb.authority.rawValue))")
        check(realArb.liveWatts == 0 || realArb.isEstimate,
              "sample \(i+1): AC/charging liveWatts is either 0 or explicitly labelled estimate")
    }
}
let dischargeSamples = batterySamples.filter { !$0.external && $0.currentMa < -150 }
print("  INFO  battery discharge samples=\(dischargeSamples.count)/3, "
    + "EC range=\(dischargeSamples.map { String(format: "%.1f", abs($0.signedMilliWatts/1000.0)) }.joined(separator: ", ")) W")

print("=== [4/4] Summary ===")
print("Checks: \(checks), Failures: \(failures)")
if failures > 0 {
    print("FAIL power accuracy harness: \(failures) assertion(s) failed")
    exit(1)
}
print("PASS power accuracy harness")
exit(0)

func makeTelemetry(_ a: PowerArbitration) -> Telemetry {
    var t = Telemetry()
    t.powerAuthority = a.authority
    t.arbitratedLiveWatts = a.liveWatts
    t.powerIsEstimate = a.isEstimate
    return t
}
