import SwiftUI
import AppKit

// MARK: - Design tokens

/// Adaptive palette: every token resolves to a light value under Aqua and a deep-space
/// value under Dark Aqua. Colors are static gradients / hairline strokes only (no blur),
/// so switching the system appearance repaints cheaply on 780M.
enum XYTheme {
    // MARK: Adaptive helpers

    private static func ns(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha)
    }

    static func adaptiveNSColor(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    private static func adaptive(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: adaptiveNSColor(light: light, dark: dark))
    }

    private static func adaptive(light: UInt32, lightAlpha: CGFloat = 1,
                                 dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        adaptive(ns(light, alpha: lightAlpha), ns(dark, alpha: darkAlpha))
    }

    // MARK: Background

    static let bgTop = adaptive(light: 0xF7F8FC, dark: 0x0E1018)
    static let bgBottom = adaptive(light: 0xEAEDF6, dark: 0x07080C)
    static let glowAmber = adaptive(light: 0xB25F08, lightAlpha: 0.09, dark: 0xFFB454, darkAlpha: 0.13)
    static let glowSky = adaptive(light: 0x1667C4, lightAlpha: 0.07, dark: 0x6BB8FF, darkAlpha: 0.10)
    static let glowViolet = adaptive(light: 0x6042C0, lightAlpha: 0.05, dark: 0xB69CFF, darkAlpha: 0.06)

    // MARK: Text

    static let textPrimary = adaptive(light: 0x161B26, lightAlpha: 0.94, dark: 0xFFFFFF, darkAlpha: 0.94)
    static let textSecondary = adaptive(light: 0x2B3345, lightAlpha: 0.68, dark: 0xFFFFFF, darkAlpha: 0.60)
    static let textTertiary = adaptive(light: 0x3D465A, lightAlpha: 0.52, dark: 0xFFFFFF, darkAlpha: 0.38)

    // MARK: Accents (deepened in light appearance for contrast on pale glass)

    static let amber = adaptive(light: 0xB25F08, dark: 0xFFB454)
    static let gold = adaptive(light: 0xC78A12, dark: 0xFFD885)
    static let mint = adaptive(light: 0x0B7C6D, dark: 0x5EEAD4)
    static let sky = adaptive(light: 0x1667C4, dark: 0x6BB8FF)
    static let coral = adaptive(light: 0xC02A44, dark: 0xFF7A85)
    static let violet = adaptive(light: 0x6042C0, dark: 0xB69CFF)
    static let slate = adaptive(light: 0x2B3345, lightAlpha: 0.62, dark: 0xFFFFFF, darkAlpha: 0.62)

    // MARK: Glass surfaces (static gradients, no blur)

    static let cardFillTop = adaptive(light: 0xFFFFFF, lightAlpha: 0.86, dark: 0xFFFFFF, darkAlpha: 0.082)
    static let cardFillBottom = adaptive(light: 0xFFFFFF, lightAlpha: 0.58, dark: 0xFFFFFF, darkAlpha: 0.030)
    static let cardStrokeTop = adaptive(light: 0x0F172A, lightAlpha: 0.10, dark: 0xFFFFFF, darkAlpha: 0.17)
    static let cardStrokeBottom = adaptive(light: 0x0F172A, lightAlpha: 0.04, dark: 0xFFFFFF, darkAlpha: 0.05)

    static let controlFill = adaptive(light: 0x0F172A, lightAlpha: 0.045, dark: 0xFFFFFF, darkAlpha: 0.045)
    static let controlFillStrong = adaptive(light: 0x0F172A, lightAlpha: 0.055, dark: 0xFFFFFF, darkAlpha: 0.055)
    static let controlStroke = adaptive(light: 0x0F172A, lightAlpha: 0.10, dark: 0xFFFFFF, darkAlpha: 0.085)

    static let tileFillTop = adaptive(light: 0xFFFFFF, lightAlpha: 0.82, dark: 0xFFFFFF, darkAlpha: 0.065)
    static let tileFillBottom = adaptive(light: 0xFFFFFF, lightAlpha: 0.50, dark: 0xFFFFFF, darkAlpha: 0.025)
    static let tileFillTopActive = adaptive(light: 0xFFFFFF, lightAlpha: 0.96, dark: 0xFFFFFF, darkAlpha: 0.105)
    static let tileFillBottomActive = adaptive(light: 0xFFFFFF, lightAlpha: 0.66, dark: 0xFFFFFF, darkAlpha: 0.050)

    static let insetFill = adaptive(light: 0x0F172A, lightAlpha: 0.035, dark: 0xFFFFFF, darkAlpha: 0.035)
    static let insetStroke = adaptive(light: 0x0F172A, lightAlpha: 0.08, dark: 0xFFFFFF, darkAlpha: 0.065)

    static let chipFill = adaptive(light: 0x0F172A, lightAlpha: 0.05, dark: 0xFFFFFF, darkAlpha: 0.055)
    static let chipStroke = adaptive(light: 0x0F172A, lightAlpha: 0.08, dark: 0xFFFFFF, darkAlpha: 0.08)

    static let hairline = adaptive(light: 0x0F172A, lightAlpha: 0.075, dark: 0xFFFFFF, darkAlpha: 0.06)
    static let track = adaptive(light: 0x0F172A, lightAlpha: 0.085, dark: 0xFFFFFF, darkAlpha: 0.08)
    static let gridLine = adaptive(light: 0x0F172A, lightAlpha: 0.085, dark: 0xFFFFFF, darkAlpha: 0.055)

    static let sidebarFillTop = adaptive(light: 0xFFFFFF, lightAlpha: 0.58, dark: 0xFFFFFF, darkAlpha: 0.045)
    static let sidebarFillBottom = adaptive(light: 0xFFFFFF, lightAlpha: 0.22, dark: 0xFFFFFF, darkAlpha: 0.012)
    static let sidebarDivider = adaptive(light: 0x0F172A, lightAlpha: 0.075, dark: 0xFFFFFF, darkAlpha: 0.055)

    static let toastFill = adaptive(light: 0xFFFFFF, lightAlpha: 0.97, dark: 0x1A1F2B, darkAlpha: 0.97)
    static let toastShadow = adaptive(light: 0x0F172A, lightAlpha: 0.16, dark: 0x000000, darkAlpha: 0.35)

    /// Dynamic NSColor for the NSWindow so the opaque native title bar follows the system appearance.
    static let nsWindowBackground = adaptiveNSColor(light: ns(0xF1F3F9), dark: ns(0x0B0C12))
}

// MARK: - App background

/// Opaque-feel adaptive gradient with a few cheap radial glows. No blur/material compositing.
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [XYTheme.bgTop, XYTheme.bgBottom],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            GeometryReader { geo in
                ZStack {
                    RadialGradient(colors: [XYTheme.glowAmber, .clear],
                                   center: .topTrailing, startRadius: 0,
                                   endRadius: max(geo.size.width * 0.62, 320))
                    RadialGradient(colors: [XYTheme.glowSky, .clear],
                                   center: .bottomLeading, startRadius: 0,
                                   endRadius: max(geo.size.width * 0.55, 280))
                    RadialGradient(colors: [XYTheme.glowViolet, .clear],
                                   center: .center, startRadius: 0,
                                   endRadius: max(geo.size.width * 0.50, 260))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Brand

struct BrandMark: View {
    var size: CGFloat = 34

    var body: some View {
        Group {
            if let img = NSImage(named: "AppIcon") {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .fill(LinearGradient(colors: [XYTheme.gold, Color(red: 1.0, green: 0.42, blue: 0.18)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "bolt.fill")
                        .font(.system(size: size * 0.48, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.82))
                }
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Cards

/// Premium glass surface: soft tonal gradient, specular hairline and a quiet shadow.
struct SurfaceCard<Content: View>: View {
    let radius: CGFloat
    let padding: CGFloat
    let glow: Color?
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(radius: CGFloat = 22, padding: CGFloat = 18, glow: Color? = nil, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.padding = padding
        self.glow = glow
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [XYTheme.cardFillTop, XYTheme.cardFillBottom],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                    if let glow = glow {
                        shape.fill(RadialGradient(colors: [glow.opacity(colorScheme == .dark ? 0.16 : 0.10), .clear],
                                                  center: .topLeading, startRadius: 0, endRadius: 420))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [XYTheme.cardStrokeTop, XYTheme.cardStrokeBottom],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 1)
            }
            // No layer shadow here on purpose: large blurred shadows force offscreen
            // passes and drive WindowServer hard on the 780M software-ish compositor.
    }
}

/// Lightweight interactive surface (no shadow / no blur).
struct GlassTile<Content: View>: View {
    let active: Bool
    let tint: Color
    let radius: CGFloat
    @ViewBuilder var content: Content

    init(active: Bool = false, tint: Color = XYTheme.amber, radius: CGFloat = 11, @ViewBuilder content: () -> Content) {
        self.active = active
        self.tint = tint
        self.radius = radius
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background(active ? tint.opacity(0.18) : XYTheme.controlFill, in: shape)
            .overlay(shape.strokeBorder(active ? tint.opacity(0.55) : XYTheme.controlStroke, lineWidth: 1))
            .contentShape(shape)
    }
}

// MARK: - Typography helpers

struct CardHeader: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var status: String = ""
    var tint: Color = XYTheme.amber

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.16))
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(XYTheme.textPrimary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(XYTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(XYTheme.chipFill, in: Capsule())
                    .overlay(Capsule().strokeBorder(XYTheme.chipStroke, lineWidth: 0.8))
                    .lineLimit(1)
            }
        }
    }
}

struct StatusPill: View {
    let text: String
    var icon: String = ""
    var tint: Color = XYTheme.textSecondary

    var body: some View {
        HStack(spacing: 5) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(tint.opacity(0.11), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.8))
        .lineLimit(1)
    }
}

struct MetricCell: View {
    let label: String
    let value: String
    var tint: Color = XYTheme.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(XYTheme.textTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(XYTheme.insetFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(XYTheme.insetStroke, lineWidth: 0.8))
    }
}

struct ProgressBar: View {
    let value: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(XYTheme.track)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.6), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, value)))))
            }
        }
        .frame(height: height)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(XYTheme.hairline)
            .frame(height: 1)
    }
}

// MARK: - Gauge

/// Refined circular gauge with gradient arc, tabular value and a caption below.
struct ArcGauge: View {
    let value: Double
    let maxValue: Double
    let title: String
    let display: String
    var unit: String = ""
    var tint: Color = XYTheme.amber
    var size: CGFloat = 88

    private var fraction: Double {
        guard maxValue > 0 else { return 0 }
        return min(1, max(0, value / maxValue))
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(XYTheme.track, lineWidth: 7)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.004, fraction)))
                    .stroke(AngularGradient(gradient: Gradient(colors: [tint.opacity(0.42), tint, tint.opacity(0.82)]),
                                            center: .center, startAngle: .degrees(0), endAngle: .degrees(360)),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(display)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(XYTheme.textPrimary)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(XYTheme.textSecondary)
                    }
                }
            }
            .frame(width: size, height: size)
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(XYTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(width: size)
    }
}
