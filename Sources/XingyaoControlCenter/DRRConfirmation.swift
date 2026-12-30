import Foundation

struct DRRConfirmation {
    enum Phase: Equatable { case boot, waiting, confirmed, replaced, blocked, expired }
    let requested: Bool
    let started: TimeInterval
    private var readySince: TimeInterval?

    init(_ enabled: Bool, at now: TimeInterval) {
        requested = enabled
        started = now
    }

    mutating func check(now: TimeInterval, pending: Bool, disabled: Bool, saved: String?,
                        enabled: Int?, automatic: Int?, overrideHz: Int?) -> Phase {
        if let saved, saved != (requested ? "1" : "0") { return .replaced }
        if disabled { return .blocked }
        if pending || now < 90 {
            readySince = nil
            return now - started >= 300 ? .expired : .boot
        }
        if enabled == (requested ? 1 : 0) && (!requested || (automatic == 1 && overrideHz == 0)) {
            return .confirmed
        }
        if readySince == nil { readySince = now }
        return now - (readySince ?? now) >= 20 || now - started >= 300 ? .expired : .waiting
    }
}
