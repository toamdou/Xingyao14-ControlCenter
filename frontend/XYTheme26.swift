import AppKit
import SwiftUI

// MARK: - R38 / macOS 26+ Design Tokens
// Locks: docs/ui-spec.md §2 (色标与 AA 对比度), §3 (6 档 Dynamic Type / 圆角 / 间距).
// Single amber brand color; sky for temperature only; mint for charging only;
// ok/warn/error encode health status only and always pair with an SF Symbol + text.

enum XYFontToken {
    case caption2   // 11 pt · .caption2
    case caption1   // 12 pt · .caption1
    case footnote   // 13 pt · .footnote
    case callout    // 16 pt · .callout
    case title2     // 22 pt · .title2
    case largeTitle // 40 pt · .largeTitle (40pt baseline)

    var baseSize: CGFloat {
        switch self {
        case .caption2: return 11
        case .caption1: return 12
        case .footnote: return 13
        case .callout: return 16
        case .title2: return 22
        case .largeTitle: return 40
        }
    }

    var textStyle: NSFont.TextStyle {
        switch self {
        case .caption2: return .caption2
        case .caption1: return .caption1
        case .footnote: return .footnote
        case .callout: return .callout
        case .title2: return .title2
        case .largeTitle: return .largeTitle
        }
    }

    /// Dense readings/charts are capped at .extraLarge equivalent; body copy at .accessibilityMedium.
    var maxScale: CGFloat {
        switch self {
        case .caption2, .caption1, .footnote, .callout, .title2, .largeTitle: return 1.35
        }
    }
}

enum XYTheme26 {
    // MARK: Dynamic NSColor factory (Aqua / Dark Aqua)

    static func dynamic(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil, dynamicProvider: { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil, dynamicProvider: { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    // MARK: Locked palette (§2.1)

    /// Brand / whole-machine power: #9A4F06 light, #FFB454 dark.
    static let amber = dynamic(light: 0x9A4F06, dark: 0xFFB454)
    /// Temperature: #1667C4 light, #6BB8FF dark.
    static let sky = dynamic(light: 0x1667C4, dark: 0x6BB8FF)
    /// Battery / charge flow, charging state only: #0B6E5F light, #5EEAD4 dark.
    static let mint = dynamic(light: 0x0B6E5F, dark: 0x5EEAD4)
    /// Secondary accent for domain icons only (never encodes a metric).
    static let indigo = dynamic(light: 0x4B45B8, dark: 0xA79CFF)

    /// Health status encodings (never emoji, never color alone).
    static let ok = dynamic(light: 0x0B6E5F, dark: 0x5EEAD4)
    static let warn = dynamic(light: 0xB8440B, dark: 0xFF9A62)
    static let error = dynamic(light: 0xB4233B, dark: 0xFF7A85)

    static let textPrimary = dynamic(light: 0x161B26, dark: 0xFFFFFF, lightAlpha: 0.94, darkAlpha: 0.94)
    static let textSecondary = dynamic(light: 0x4A5568, dark: 0xA8B2C4)
    static let textTertiary = dynamic(light: 0x5C6678, dark: 0x8A94A8)

    /// Inner card fill: zero extra blur, hairline only.
    static let cardFill = dynamic(light: 0xFFFFFF, dark: 0x1C212D, lightAlpha: 0.72, darkAlpha: 0.64)
    static let cardFillStrong = dynamic(light: 0xFFFFFF, dark: 0x202632, lightAlpha: 0.88, darkAlpha: 0.82)
    static let insetFill = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.035, darkAlpha: 0.045)
    static let controlFill = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.06)
    static let controlFillStrong = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.09)
    static let track = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.11)

    static let hairline = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.10)
    static let hairlineStrong = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.16, darkAlpha: 0.18)
    static let grid = dynamic(light: 0x0F172A, dark: 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.075)

    /// NSGlassEffectView.tintColor dynamic value.
    static let glassTint = dynamic(light: 0xFFFFFF, dark: 0x1C2230, lightAlpha: 0.56, darkAlpha: 0.44)
    static let glassEdge = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.78, darkAlpha: 0.22)

    // Window / backdrop gradient endpoints (premium warm-to-cool canvas).
    static let canvasTop = dynamic(light: 0xF8F6F1, dark: 0x10131C)
    static let canvasBottom = dynamic(light: 0xE7ECF6, dark: 0x07090F)
    static let canvasWarmGlow = dynamic(light: 0xFFB454, dark: 0xFFB454, lightAlpha: 0.16, darkAlpha: 0.12)
    static let canvasCoolGlow = dynamic(light: 0x6BB8FF, dark: 0x6BB8FF, lightAlpha: 0.14, darkAlpha: 0.10)
    static let canvasMintGlow = dynamic(light: 0x5EEAD4, dark: 0x5EEAD4, lightAlpha: 0.09, darkAlpha: 0.06)
    static let sidebarFillTop = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.62, darkAlpha: 0.075)
    static let sidebarFillBottom = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.30, darkAlpha: 0.025)
    static let cardTop = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.86, darkAlpha: 0.095)
    static let cardBottom = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.58, darkAlpha: 0.040)
    static let cardHighlight = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.92, darkAlpha: 0.20)

    static let amberSoft = dynamic(light: 0x9A4F06, dark: 0xFFB454, lightAlpha: 0.10, darkAlpha: 0.13)
    static let amberLine = dynamic(light: 0x9A4F06, dark: 0xFFB454, lightAlpha: 0.26, darkAlpha: 0.32)
    static let skySoft = dynamic(light: 0x1667C4, dark: 0x6BB8FF, lightAlpha: 0.10, darkAlpha: 0.12)
    static let skyLine = dynamic(light: 0x1667C4, dark: 0x6BB8FF, lightAlpha: 0.24, darkAlpha: 0.30)
    static let mintSoft = dynamic(light: 0x0B6E5F, dark: 0x5EEAD4, lightAlpha: 0.10, darkAlpha: 0.12)
    static let mintLine = dynamic(light: 0x0B6E5F, dark: 0x5EEAD4, lightAlpha: 0.26, darkAlpha: 0.30)
    static let indigoSoft = dynamic(light: 0x4B45B8, dark: 0xA79CFF, lightAlpha: 0.10, darkAlpha: 0.12)
    static let indigoLine = dynamic(light: 0x4B45B8, dark: 0xA79CFF, lightAlpha: 0.26, darkAlpha: 0.30)
    static let okSoft = dynamic(light: 0x0B6E5F, dark: 0x5EEAD4, lightAlpha: 0.10, darkAlpha: 0.12)
    static let warnSoft = dynamic(light: 0xB8440B, dark: 0xFF9A62, lightAlpha: 0.11, darkAlpha: 0.13)
    static let errorSoft = dynamic(light: 0xB4233B, dark: 0xFF7A85, lightAlpha: 0.10, darkAlpha: 0.13)
    static let activeFill = dynamic(light: 0x9A4F06, dark: 0xFFB454, lightAlpha: 0.11, darkAlpha: 0.14)

    // MARK: Radii & spacing (§3.2)

    enum Radius {
        static let window: CGFloat = 22
        static let card: CGFloat = 22
        static let cardInner: CGFloat = 16
        static let popover: CGFloat = 20
        static let control: CGFloat = 12
        static let pill: CGFloat = 999
        static let hairline: CGFloat = 0.5
    }

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
    }

    /// Minimum hit target for every interactive control (§3.4).
    static let minHitSize: CGFloat = 44

    // MARK: 6-tier Dynamic Type font mapping (§3.1)

    static func font(_ token: XYFontToken, weight: NSFont.Weight = .regular, monospacedDigits: Bool = false) -> NSFont {
        let bodyScale = NSFont.preferredFont(forTextStyle: .body).pointSize / 13.0
        let scale = min(max(bodyScale, 0.85), token.maxScale)
        return NSFont.monospacedDigitSystemFont(ofSize: token.baseSize * scale, weight: weight)
    }

    static func preferredFont(forTextStyle style: NSFont.TextStyle, weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.preferredFont(forTextStyle: style).withWeight(weight)
    }

    /// SwiftUI twin of `font(_:weight:monospacedDigits:)` for the native Tahoe views.
    static func swiftFont(_ token: XYFontToken, weight: Font.Weight = .regular,
                          monospacedDigits: Bool = false, rounded: Bool = false,
                          scale: CGFloat = 1) -> Font {
        let bodyScale = NSFont.preferredFont(forTextStyle: .body).pointSize / 13.0
        let dynamic = min(max(bodyScale, 0.85), token.maxScale)
        let size = token.baseSize * dynamic * scale
        let base: Font = rounded
            ? .system(size: size, weight: weight, design: .rounded)
            : .system(size: size, weight: weight)
        return monospacedDigits ? base.monospacedDigit() : base
    }
}

// MARK: - SwiftUI color tokens (resolve dynamically with Aqua / Dark Aqua)

extension XYTheme26 {
    static var cAmber: Color { Color(nsColor: amber) }
    static var cSky: Color { Color(nsColor: sky) }
    static var cMint: Color { Color(nsColor: mint) }
    static var cIndigo: Color { Color(nsColor: indigo) }
    static var cOk: Color { Color(nsColor: ok) }
    static var cWarn: Color { Color(nsColor: warn) }
    static var cError: Color { Color(nsColor: error) }
    static var cTextPrimary: Color { Color(nsColor: textPrimary) }
    static var cTextSecondary: Color { Color(nsColor: textSecondary) }
    static var cTextTertiary: Color { Color(nsColor: textTertiary) }
    static var cHairline: Color { Color(nsColor: hairline) }
    static var cHairlineStrong: Color { Color(nsColor: hairlineStrong) }
    static var cControlFill: Color { Color(nsColor: controlFill) }
    static var cControlFillStrong: Color { Color(nsColor: controlFillStrong) }
    static var cInsetFill: Color { Color(nsColor: insetFill) }
    static var cTrack: Color { Color(nsColor: track) }
    static var cCardTop: Color { Color(nsColor: cardTop) }
    static var cCardBottom: Color { Color(nsColor: cardBottom) }
    static var cCardHighlight: Color { Color(nsColor: cardHighlight) }
    static var cAmberSoft: Color { Color(nsColor: amberSoft) }
    static var cAmberLine: Color { Color(nsColor: amberLine) }
    static var cSkySoft: Color { Color(nsColor: skySoft) }
    static var cSkyLine: Color { Color(nsColor: skyLine) }
    static var cMintSoft: Color { Color(nsColor: mintSoft) }
    static var cMintLine: Color { Color(nsColor: mintLine) }
    static var cIndigoSoft: Color { Color(nsColor: indigoSoft) }
    static var cIndigoLine: Color { Color(nsColor: indigoLine) }
    static var cOkSoft: Color { Color(nsColor: okSoft) }
    static var cWarnSoft: Color { Color(nsColor: warnSoft) }
    static var cErrorSoft: Color { Color(nsColor: errorSoft) }
    static var cCanvasTop: Color { Color(nsColor: canvasTop) }
    static var cCanvasBottom: Color { Color(nsColor: canvasBottom) }
    static var cCanvasWarmGlow: Color { Color(nsColor: canvasWarmGlow) }
    static var cCanvasCoolGlow: Color { Color(nsColor: canvasCoolGlow) }
    static var cCanvasMintGlow: Color { Color(nsColor: canvasMintGlow) }
    static var cSidebarFillTop: Color { Color(nsColor: sidebarFillTop) }
    static var cSidebarFillBottom: Color { Color(nsColor: sidebarFillBottom) }
}

// MARK: - NSColor hex helper

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    func withAlpha(_ alpha: CGFloat) -> NSColor {
        withAlphaComponent(alpha)
    }
}

extension NSFont {
    func withWeight(_ weight: NSFont.Weight) -> NSFont {
        NSFontManager.shared.convert(self, toHaveTrait: weight >= .bold ? .boldFontMask : .unboldFontMask)
    }
}

// MARK: - Health tone (SF Symbol + text, never emoji)

enum XYHealthTone {
    case ok, warn, error

    init(level: HealthLevel) {
        switch level {
        case .ok: self = .ok
        case .warn: self = .warn
        case .error: self = .error
        }
    }

    var color: NSColor {
        switch self {
        case .ok: return XYTheme26.ok
        case .warn: return XYTheme26.warn
        case .error: return XYTheme26.error
        }
    }

    var swiftColor: Color { Color(nsColor: color) }

    var softFill: NSColor {
        switch self {
        case .ok: return XYTheme26.okSoft
        case .warn: return XYTheme26.warnSoft
        case .error: return XYTheme26.errorSoft
        }
    }

    var swiftSoftFill: Color { Color(nsColor: softFill) }

    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    var label: String {
        switch self {
        case .ok: return "正常"
        case .warn: return "注意"
        case .error: return "异常"
        }
    }
}

// MARK: - Authoritative power presentation (§5.1)

enum XYPowerSourcePresentation {
    case authoritativeEC
    case batteryECSupplement
    case chargingEC
    case calibratedEstimate
    case unavailable

    init(authority: PowerAuthority, isEstimate: Bool) {
        switch authority {
        case .batteryEC: self = .authoritativeEC
        case .batteryECSupplement: self = .batteryECSupplement
        case .chargingEC: self = isEstimate ? .calibratedEstimate : .chargingEC
        case .calibratedSMU: self = .calibratedEstimate
        case .unavailable: self = .unavailable
        }
    }

    var badge: String {
        switch self {
        case .authoritativeEC: return "电池 EC · 实测"
        case .batteryECSupplement: return "接电 · 电池补电"
        case .chargingEC: return "接电 · 充电中"
        case .calibratedEstimate: return "校准估算 · 非权威"
        case .unavailable: return "EC 不可用 · 等待读数"
        }
    }

    var shortBadge: String {
        switch self {
        case .authoritativeEC: return "电池 EC"
        case .batteryECSupplement: return "补电"
        case .chargingEC: return "充电"
        case .calibratedEstimate: return "估算"
        case .unavailable: return "—"
        }
    }

    var note: String {
        switch self {
        case .authoritativeEC: return "电池供电 · EC 实测整机功率（AppleSmartBattery 权威值，误差 ≤ ±5%）"
        case .batteryECSupplement: return "适配器供电且电池仍在放电 · 整机负载仅知下限，不伪造整机值"
        case .chargingEC: return "适配器同时供系统与充电 · EC 实测电池充电功率，整机负载不可直接观测"
        case .calibratedEstimate: return "驱动 freshness 与置信度达标 · k × socket 估算，非权威读数"
        case .unavailable: return "EC 门控失败且校准不可用 · 不沿用旧值"
        }
    }

    var chartEmptyText: String? {
        switch self {
        case .authoritativeEC, .calibratedEstimate: return nil
        case .batteryECSupplement: return "整机负载仅知下限 · 不伪造权威曲线"
        case .chargingEC: return "整机负载不可观测 · 下方显示充电功率与 APU SMU 参考"
        case .unavailable: return "EC 不可用 · 暂无权威功率曲线"
        }
    }

    var isObservable: Bool {
        self == .authoritativeEC || self == .calibratedEstimate
    }

    var badgeColor: NSColor {
        switch self {
        case .authoritativeEC, .calibratedEstimate: return XYTheme26.amber
        case .batteryECSupplement: return XYTheme26.textSecondary
        case .chargingEC: return XYTheme26.mint
        case .unavailable: return XYTheme26.textTertiary
        }
    }

    var badgeFill: NSColor {
        switch self {
        case .authoritativeEC, .calibratedEstimate: return XYTheme26.amberSoft
        case .batteryECSupplement: return XYTheme26.controlFill
        case .chargingEC: return XYTheme26.mintSoft
        case .unavailable: return XYTheme26.controlFill
        }
    }
}

// MARK: - Reading presentation used by the SwiftUI frontend
// Honest hierarchy: whole-machine authority is never fabricated. When the adapter powers
// the machine while charging, the headline falls back to EC-measured charge power and the
// APU SMU reading is shown separately as an uncalibrated reference.

enum XYReadingTone {
    case amber, sky, mint, neutral

    var nsColor: NSColor {
        switch self {
        case .amber: return XYTheme26.amber
        case .sky: return XYTheme26.sky
        case .mint: return XYTheme26.mint
        case .neutral: return XYTheme26.textPrimary
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    var soft: Color {
        switch self {
        case .amber: return XYTheme26.cAmberSoft
        case .sky: return XYTheme26.cSkySoft
        case .mint: return XYTheme26.cMintSoft
        case .neutral: return XYTheme26.cControlFill
        }
    }

    var line: Color {
        switch self {
        case .amber: return XYTheme26.cAmberLine
        case .sky: return XYTheme26.cSkyLine
        case .mint: return XYTheme26.cMintLine
        case .neutral: return XYTheme26.cHairline
        }
    }
}

struct XYPowerReading {
    let headline: String
    let value: String
    let unit: String
    let badge: String
    let note: String
    let isEstimate: Bool
    let isObservable: Bool
    let isCharging: Bool
    let chartValue: Double?
    let tone: XYReadingTone
    let symbol: String

    var valueText: String { unit.isEmpty ? value : "\(value) \(unit)" }
    /// Menu bar headline: prefixes charge power so it can never be mistaken for
    /// whole-machine load while the adapter powers the system.
    var menuText: String {
        if headline == "电池充电功率" { return "充电 \(valueText)" }
        return valueText
    }
}

func XYPowerNumber(_ v: Double) -> String {
    String(format: "%.1f", v.isFinite ? v : 0)
}

// MARK: - Sampling state presentation (§5.2)

enum XYSamplingPresentation {
    case visibleActive, visibleIdle, eventDriven, suspended, waking, writeFollowUp

    init(state: SamplingState) {
        switch state {
        case .visibleActive: self = .visibleActive
        case .visibleIdle: self = .visibleIdle
        case .eventDriven: self = .eventDriven
        case .suspended: self = .suspended
        case .waking: self = .waking
        case .writeFollowUp: self = .writeFollowUp
        }
    }

    var title: String {
        switch self {
        case .visibleActive: return "活跃采样"
        case .visibleIdle: return "静置采样"
        case .eventDriven: return "事件驱动"
        case .suspended: return "已挂起"
        case .waking: return "唤醒复位中"
        case .writeFollowUp: return "写入回读中"
        }
    }

    var rawTitle: String {
        switch self {
        case .visibleActive: return "visibleActive"
        case .visibleIdle: return "visibleIdle"
        case .eventDriven: return "eventDriven"
        case .suspended: return "suspended"
        case .waking: return "waking"
        case .writeFollowUp: return "writeFollowUp"
        }
    }

    var dotColor: NSColor {
        switch self {
        case .visibleActive, .visibleIdle: return XYTheme26.amber
        case .eventDriven, .waking, .writeFollowUp: return XYTheme26.textSecondary
        case .suspended: return XYTheme26.error
        }
    }

    var color: Color { Color(nsColor: dotColor) }

    var summary: String {
        switch self {
        case .visibleActive: return "P0 250–500 ms / EC ≤1.0 Hz · P1 1 s / 4 Hz · P2 8–12 s · 输出 ≤2 Hz"
        case .visibleIdle: return "P0 1000 ms · P1 2 s / 2 Hz · P2 12 s（30 s 无输入降频）"
        case .eventDriven: return "高频暂停 · ≥10 s 保底 + IOKit 事件 · 菜单栏文本不变 0 重绘"
        case .suspended: return "0 Hz / 已取消 · 睡眠 / 屏灭 / 锁屏，仅保留事件监听"
        case .waking: return "复位单调时钟、median3/EMA 与驱动门控"
        case .writeFollowUp: return "写入后 3–5 s 回读确认策略生效"
        }
    }

    struct ChannelRow {
        let channel: String
        let content: String
        let interval: String
        let active: Bool
    }

    var channels: [ChannelRow] {
        switch self {
        case .visibleActive:
            return [
                ChannelRow(channel: "P0 高频功率", content: "AppleSmartBattery EC + 仲裁", interval: "250–500 ms", active: true),
                ChannelRow(channel: "P1 中频驱动", content: "debug.phx_pm_* SMU 分项", interval: "1 s", active: true),
                ChannelRow(channel: "P2 低频静态", content: "PowerLab / Wi-Fi / 显示 / 体检", interval: "8–12 s", active: true),
                ChannelRow(channel: "P3 写入回读", content: "ControlBridge 白名单回读", interval: "事件触发", active: false)
            ]
        case .visibleIdle:
            return [
                ChannelRow(channel: "P0 高频功率", content: "AppleSmartBattery EC + 仲裁", interval: "1000 ms", active: true),
                ChannelRow(channel: "P1 中频驱动", content: "debug.phx_pm_* SMU 分项", interval: "2 s", active: true),
                ChannelRow(channel: "P2 低频静态", content: "PowerLab / Wi-Fi / 显示 / 体检", interval: "12 s", active: true),
                ChannelRow(channel: "P3 写入回读", content: "ControlBridge 白名单回读", interval: "事件触发", active: false)
            ]
        case .eventDriven:
            return [
                ChannelRow(channel: "P0 高频功率", content: "AppleSmartBattery EC + 仲裁", interval: "≥10 s + IOKit", active: false),
                ChannelRow(channel: "P1 中频驱动", content: "debug.phx_pm_* SMU 分项", interval: "≥10 s + IOKit", active: false),
                ChannelRow(channel: "P2 低频静态", content: "PowerLab / Wi-Fi / 显示 / 体检", interval: "事件 / 30 s", active: false),
                ChannelRow(channel: "P3 写入回读", content: "ControlBridge 白名单回读", interval: "事件触发", active: false)
            ]
        case .suspended, .waking, .writeFollowUp:
            return [
                ChannelRow(channel: "P0 高频功率", content: "AppleSmartBattery EC + 仲裁", interval: self == .writeFollowUp ? "3–5 s 回读" : "暂停", active: self == .writeFollowUp),
                ChannelRow(channel: "P1 中频驱动", content: "debug.phx_pm_* SMU 分项", interval: self == .writeFollowUp ? "3–5 s 回读" : "暂停", active: self == .writeFollowUp),
                ChannelRow(channel: "P2 低频静态", content: "PowerLab / Wi-Fi / 显示 / 体检", interval: "暂停", active: false),
                ChannelRow(channel: "P3 写入回读", content: "ControlBridge 白名单回读", interval: self == .writeFollowUp ? "突发回读" : "暂停", active: self == .writeFollowUp)
            ]
        }
    }
}

// MARK: - Shared display strings (UniqueFormatter is the single source of truth)

enum XYDisplay {
    static func power(_ t: Telemetry) -> String { UniqueFormatter.powerText(t) }

    /// Menu bar headline: same authority rules, plus honest charge/floor fallback so the
    /// status item is never a bare "—" while EC charging data is available.
    static func menuPower(_ t: Telemetry) -> String { reading(t).menuText }

    static func numericPower(_ t: Telemetry) -> Double? {
        let text = power(t)
        guard text != "—" else { return nil }
        return Double(text.replacingOccurrences(of: " W", with: ""))
    }
    static func temperature(_ t: Telemetry) -> String {
        UniqueFormatter.celsius(t.gfxTemp > 0 ? t.gfxTemp : t.socTemp)
    }
    static func percent(_ t: Telemetry) -> String { UniqueFormatter.percent(t.battPct) }
    static func batteryFlow(_ t: Telemetry) -> String { UniqueFormatter.signedWatts(t.battWatts) }
    static func chargeFlow(_ t: Telemetry) -> String { UniqueFormatter.signedWatts(t.battChargeWatts) }
    static func apuEstimate(_ t: Telemetry) -> String {
        t.driverFresh ? UniqueFormatter.watts(t.apuEstimateWatts) : "驱动等待中"
    }

    static func source(_ t: Telemetry) -> XYPowerSourcePresentation {
        XYPowerSourcePresentation(authority: t.powerAuthority, isEstimate: t.powerIsEstimate)
    }

    /// Honest headline reading for the overview / popover / power page.
    static func reading(_ t: Telemetry) -> XYPowerReading {
        switch t.powerAuthority {
        case .batteryEC:
            let v = t.arbitratedLiveWatts
            return XYPowerReading(
                headline: "整机功率",
                value: XYPowerNumber(v), unit: "W",
                badge: "电池 EC · 实测",
                note: "电池供电 · EC 实测整机功率（AppleSmartBattery 权威值，误差 ≤ ±5%）",
                isEstimate: false, isObservable: true, isCharging: false,
                chartValue: v, tone: .amber, symbol: "bolt.fill")

        case .batteryECSupplement:
            let floor = max(0, max(-t.battPowerSmoothed, -t.battWatts))
            let hasFloor = floor > 0.05
            return XYPowerReading(
                headline: "整机负载下限",
                value: hasFloor ? "≥ \(XYPowerNumber(floor))" : "—", unit: hasFloor ? "W" : "",
                badge: "接电 · 电池补电",
                note: hasFloor
                    ? "适配器供电且电池仍在放电 · 整机负载 ≥ 电池放电 \(UniqueFormatter.watts(floor))（仅下限，不伪造整机值）"
                    : "适配器供电且电池仍在放电 · 整机负载仅知下限",
                isEstimate: false, isObservable: false, isCharging: false,
                chartValue: nil, tone: .neutral, symbol: "powerplug.fill")

        case .chargingEC where t.powerIsEstimate:
            let v = t.arbitratedLiveWatts
            return XYPowerReading(
                headline: "整机功率 · 校准估算",
                value: XYPowerNumber(v), unit: "W",
                badge: "接电充电 · 校准估算",
                note: "\(t.powerExplanation) · \(estimateDetail(t))",
                isEstimate: true, isObservable: true, isCharging: true,
                chartValue: v, tone: .sky, symbol: "bolt.badge.clock.fill")

        case .chargingEC:
            let charge = t.battChargeWatts > 0.05 ? t.battChargeWatts : max(0, t.battWatts)
            let valid = charge > 0.05
            return XYPowerReading(
                headline: "电池充电功率",
                value: valid ? XYPowerNumber(charge) : "—", unit: valid ? "W" : "",
                badge: "接电 · 充电中",
                note: valid
                    ? "适配器同时供系统与电池 · 整机负载不可直接观测；EC 实测电池充电功率（APU SMU 分项未校准）"
                    : "接电充电 · EC 等待有效充电读数",
                isEstimate: false, isObservable: false, isCharging: true,
                chartValue: nil, tone: .mint, symbol: "battery.100.bolt")

        case .calibratedSMU:
            let v = t.arbitratedLiveWatts
            return XYPowerReading(
                headline: "整机功率 · 校准估算",
                value: XYPowerNumber(v), unit: "W",
                badge: "校准估算 · 非权威",
                note: "\(t.powerExplanation) · \(estimateDetail(t))",
                isEstimate: true, isObservable: true, isCharging: t.battCharging,
                chartValue: v, tone: .sky, symbol: "bolt.badge.clock.fill")

        case .unavailable:
            let note = t.powerExplanation.isEmpty ? source(t).note : t.powerExplanation
            return XYPowerReading(
                headline: "整机功率",
                value: "—", unit: "",
                badge: "EC 不可用",
                note: note,
                isEstimate: false, isObservable: false, isCharging: false,
                chartValue: nil, tone: .neutral, symbol: "bolt.slash.fill")
        }
    }

    /// "估算 · 已校准 k=%.2f · 置信度 %.2f" or the insufficient-samples notice.
    static func estimateDetail(_ t: Telemetry) -> String {
        guard t.powerConfidence >= 0.3 else { return "样本不足 · 暂不输出校准估算" }
        return String(format: "已校准 k=%.2f · 置信度 %.2f", t.calibrationK, t.powerConfidence)
    }

    static func healthSummary(items: [HealthItem], worst: HealthLevel) -> String {
        guard !items.isEmpty else { return "体检中" }
        let ok = items.filter { $0.level == .ok }.count
        return worst == .ok ? "\(ok)/\(items.count) 项正常 · 体检通过" : "\(ok)/\(items.count) 项正常 · \(XYHealthTone(level: worst).label)"
    }

    static func audioStatus(_ sound: SpeakerController) -> (title: String, detail: String) {
        let title: String
        if sound.enginePaused { title = "引擎已暂停" }
        else if sound.mode < 0 { title = "原声旁通" }
        else if sound.available { title = "FIR 生效" }
        else { title = "FIR 未加载" }
        let scene = sound.mode >= 0 && sound.mode < SpeakerController.names.count
            ? SpeakerController.names[sound.mode] : "原声"
        let extra = sound.protection ?? sound.frontmostAppName ?? sound.message
        return (title, [scene, extra].filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
