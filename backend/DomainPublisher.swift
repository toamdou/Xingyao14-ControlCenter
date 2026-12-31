import Foundation
import Combine

// MARK: - Equatable 域切片（按域定点订阅，未变化零发布）

struct PowerDomain: Equatable {
    var authority: PowerAuthority = .unavailable
    var liveWatts: Double = 0
    var powerText: String = "—"
    var isEstimate: Bool = false
    var confidence: Double = 0
    var calibrationK: Double = 1
    var batteryWatts: Double = 0
    var chargeWatts: Double = 0
    var apuEstimateWatts: Double = 0
    var battPct: Int = 0
    var battExternal: Bool = false
    var battCharging: Bool = false
    var explanation: String = ""
}

struct DriverDomain: Equatable {
    var pmState: Int = 0
    var pmMs: Int = 0
    var pmUpdates: Int = 0
    var driverFresh: Bool = false
    var apuMw: Int = 0
    var socketMw: Int = 0
    var socketMwAvg: Int = 0
    var coreMwAvg: Int = 0
    var vddMw: Int = 0
    var socMw: Int = 0
    var gfxClk: Int = 0
    var gfxBusy: Int = 0
    var gfxTempC: Double = 0
    var socTempC: Double = 0
    var throttler: Int = 0
    var dpmMin: Int = 0
    var dpmMax: Int = 0
    var hardMin: Int = 0
    var softMax: Int = 0
}

struct DisplayDomain: Equatable {
    var displayW: Int = 0
    var displayH: Int = 0
    var displayHz: Double = 0
    var drrOn: Bool?
    var drrDetail: String = ""
    var gammaReady: Bool = false
    var gammaDetail: String = ""
    var zcEnabled: Int = -1
    var zcWaiting: Bool = false
    var zcPermanent: Bool = false
    var zcFlips: Int = 0
    var zcFaults: Int = 0
    var auxBrightnessMNits: Int = 0
    var panelEDID: Bool = false
}

struct VideoDomain: Equatable {
    var vcnUp: Int = 0
    var mmvm: Int = 0
    var vcnAv1Cap: Int = 0
    var vcnHevcBoardId: Int = 0
    var vcnSubmits: Int = 0
    var vcnStuck: Int = 0
    var vcnLostFences: Int = 0
    var mmvmFault: String = "0x0"
}

struct NetworkDomain: Equatable {
    var wifiUp: Bool = false
    var awdlUp: Bool = false
    var wifiTxMbps: Int = 0
    var wifiRssi: Int = 0
    var wifiChannel: Int = 0
    var wirelessSummary: String = "未连接"
}

struct SystemDomain: Equatable {
    var samplingState: SamplingState = .eventDriven
    var effectiveSampleHz: Double = 0
    var ecSampleHz: Double = 0
    var driverSampleHz: Double = 0
    var powerExplanation: String = ""
    var daemonState: String = ""
    var chargeStatusAvailable: Bool = false
    var chargeLimitWritable: Bool = false
    var chargeLimit: Int = -2
    var lowPowerMode: Bool = false
    var xyProfile: String = "balanced"
    var bootCanary: Bool = false
}

struct HealthSummary: Equatable {
    var level: Int = 0
    var text: String = ""
    var symbol: String = ""
}

struct HealthDomain: Equatable {
    var items: [HealthSummary] = []
    var worstLevel: Int = 0
}

struct SummaryDomain: Equatable {
    var powerText: String = "—"
    var tempText: String = "—"
    var percentText: String = "—"
    var authority: PowerAuthority = .unavailable
    var isEstimate: Bool = false
    var worstLevel: Int = 0
    var samplingState: SamplingState = .eventDriven
}

// MARK: - DomainPublisher

/// 按域 Combine 发布，取代全局 @Published 全量扇出。
/// 内部先做 Equatable 比较，再叠加 .removeDuplicates()，相同切片零通知。
final class DomainPublisher {
    private protocol AnyBox {
        func publish(_ t: Telemetry)
    }

    private final class Box<Domain: Equatable>: AnyBox {
        let subject: CurrentValueSubject<Domain, Never>
        let slice: (Telemetry) -> Domain
        init(initial: Domain, slice: @escaping (Telemetry) -> Domain) {
            self.subject = CurrentValueSubject<Domain, Never>(initial)
            self.slice = slice
        }
        func publish(_ t: Telemetry) {
            let next = slice(t)
            if next != subject.value { subject.send(next) }
        }
        func publisher() -> AnyPublisher<Domain, Never> {
            subject.removeDuplicates().eraseToAnyPublisher()
        }
    }

    private let boxes: [String: AnyBox]
    private let latestSubject = CurrentValueSubject<Telemetry, Never>(Telemetry())
    var latest: Telemetry { latestSubject.value }

    init() {
        boxes = [
            String(describing: PowerDomain.self): Box<PowerDomain>(initial: PowerDomain()) { t in
                PowerDomain(
                    authority: t.powerAuthority, liveWatts: t.arbitratedLiveWatts,
                    powerText: UniqueFormatter.powerText(t), isEstimate: t.powerIsEstimate,
                    confidence: t.powerConfidence, calibrationK: t.calibrationK,
                    batteryWatts: t.battWatts, chargeWatts: t.battChargeWatts,
                    apuEstimateWatts: t.apuEstimateWatts, battPct: t.battPct,
                    battExternal: t.battExternal, battCharging: t.battCharging,
                    explanation: t.powerExplanation
                )
            },
            String(describing: DriverDomain.self): Box<DriverDomain>(initial: DriverDomain()) { t in
                DriverDomain(
                    pmState: t.pmState, pmMs: t.pmMs, pmUpdates: t.pmUpdates,
                    driverFresh: t.driverFresh, apuMw: t.apuMw, socketMw: t.socketMw,
                    socketMwAvg: t.socketMwAvg, coreMwAvg: t.coreMwAvg, vddMw: t.vddMw,
                    socMw: t.socMw, gfxClk: t.gfxClk, gfxBusy: t.gfxBusy,
                    gfxTempC: t.gfxTempC, socTempC: t.socTempC, throttler: t.throttler,
                    dpmMin: t.dpmMin, dpmMax: t.dpmMax, hardMin: t.hardMin, softMax: t.softMax
                )
            },
            String(describing: DisplayDomain.self): Box<DisplayDomain>(initial: DisplayDomain()) { t in
                DisplayDomain(
                    displayW: t.displayW, displayH: t.displayH, displayHz: t.displayHz,
                    drrOn: t.drrOn, drrDetail: t.drrDetail, gammaReady: t.gammaReady,
                    gammaDetail: t.gammaDetail, zcEnabled: t.zcEnabled, zcWaiting: t.zcWaiting,
                    zcPermanent: t.zcPermanent, zcFlips: t.zcFlips, zcFaults: t.zcFaults,
                    auxBrightnessMNits: t.auxBrightnessMNits, panelEDID: t.panelEDID
                )
            },
            String(describing: VideoDomain.self): Box<VideoDomain>(initial: VideoDomain()) { t in
                VideoDomain(
                    vcnUp: t.vcnUp, mmvm: t.mmvm, vcnAv1Cap: t.vcnAv1Cap,
                    vcnHevcBoardId: t.vcnHevcBoardId, vcnSubmits: t.vcnSubmits,
                    vcnStuck: t.vcnStuck, vcnLostFences: t.vcnLostFences, mmvmFault: t.mmvmFault
                )
            },
            String(describing: NetworkDomain.self): Box<NetworkDomain>(initial: NetworkDomain()) { t in
                NetworkDomain(
                    wifiUp: t.wifiUp, awdlUp: t.awdlUp, wifiTxMbps: t.wifiTxMbps,
                    wifiRssi: t.wifiRssi, wifiChannel: t.wifiChannel,
                    wirelessSummary: t.wirelessSummary
                )
            },
            String(describing: SystemDomain.self): Box<SystemDomain>(initial: SystemDomain()) { t in
                SystemDomain(
                    samplingState: t.samplingState, effectiveSampleHz: t.effectiveSampleHz,
                    ecSampleHz: t.ecSampleHz, driverSampleHz: t.driverSampleHz,
                    powerExplanation: t.powerExplanation, daemonState: t.daemonState,
                    chargeStatusAvailable: t.chargeStatusAvailable,
                    chargeLimitWritable: t.chargeLimitWritable, chargeLimit: t.chargeLimit,
                    lowPowerMode: t.lowPowerMode, xyProfile: t.xyProfile, bootCanary: t.bootCanary
                )
            },
            String(describing: HealthDomain.self): Box<HealthDomain>(initial: HealthDomain()) { t in
                let items = evaluateHealth(t)
                return HealthDomain(
                    items: items.map {
                        HealthSummary(level: $0.level.rawValue, text: $0.text, symbol: $0.level.symbol)
                    },
                    worstLevel: items.map(\.level.rawValue).max() ?? 0
                )
            },
            String(describing: SummaryDomain.self): Box<SummaryDomain>(initial: SummaryDomain()) { t in
                let worst = evaluateHealth(t).map(\.level.rawValue).max() ?? 0
                return SummaryDomain(
                    powerText: UniqueFormatter.powerText(t),
                    tempText: UniqueFormatter.celsius(t.gfxTemp),
                    percentText: UniqueFormatter.percent(t.battPct),
                    authority: t.powerAuthority, isEstimate: t.powerIsEstimate,
                    worstLevel: worst, samplingState: t.samplingState
                )
            }
        ]
    }

    /// 发布一轮快照到全部域；仅变化的域触发下游订阅。
    func publish(_ t: Telemetry) {
        latestSubject.send(t)
        for box in boxes.values { box.publish(t) }
    }

    /// 定点订阅某个 Equatable 域切片。
    func sink<Domain: Equatable>(
        _ domain: Domain.Type,
        receive: @escaping (Domain) -> Void
    ) -> AnyCancellable {
        guard let box = boxes[String(describing: Domain.self)] as? Box<Domain> else {
            return AnyCancellable {}
        }
        return box.publisher().sink(receiveValue: receive)
    }

    /// 直接获取某个域的发布者（可叠加 .receive(on: DispatchQueue.main)）。
    func publisher<Domain: Equatable>(_ domain: Domain.Type) -> AnyPublisher<Domain, Never> {
        guard let box = boxes[String(describing: Domain.self)] as? Box<Domain> else {
            return Empty().eraseToAnyPublisher()
        }
        return box.publisher()
    }

    var latestPublisher: AnyPublisher<Telemetry, Never> {
        latestSubject.eraseToAnyPublisher()
    }
}
