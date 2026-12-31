import AppKit
import SwiftUI

// MARK: - macOS 26+ Liquid Glass bridge + SwiftUI design system
//
// The frontend is native SwiftUI (`.glassEffect` / `GlassEffectContainer` on macOS 26).
// This file keeps the AppKit NSGlassEffectView / NSGlassEffectContainerView bridge used
// by the window/popover host and provides the shared SwiftUI surface vocabulary.
//
// Rendering contract: every glass surface always sits on top of a SwiftUI gradient
// fallback, and glass is attached to the backdrop shape only — content is never inside
// the glass effect layer, so layout and legibility never depend on compositor passes.

/// Batching container for AppKit-hosted glass descendants (main window / popover root).
final class XYGlassContainerView: NSView {
    private let container = NSGlassEffectContainerView()

    init(spacing: CGFloat = 12, content: NSView) {
        self.container.spacing = spacing
        super.init(frame: .zero)
        container.translatesAutoresizingMaskIntoConstraints = false
        addSubview(container)
        container.contentView = content
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: topAnchor),
            container.leadingAnchor.constraint(equalTo: leadingAnchor),
            container.trailingAnchor.constraint(equalTo: trailingAnchor),
            container.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.topAnchor.constraint(equalTo: container.topAnchor),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var spacing: CGFloat {
        get { container.spacing }
        set { container.spacing = newValue }
    }
}

/// Single NSGlassEffectView wrapper for AppKit chrome that is not hosted in SwiftUI.
final class XYGlassView: NSView {
    private let glass = NSGlassEffectView()
    let contentView = NSView()

    init(style: NSGlassEffectView.Style = .regular,
         cornerRadius: CGFloat = XYTheme26.Radius.card,
         tintColor: NSColor = XYTheme26.glassTint) {
        super.init(frame: .zero)
        glass.style = style
        glass.cornerRadius = cornerRadius
        glass.tintColor = tintColor
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        contentView.translatesAutoresizingMaskIntoConstraints = false
        glass.contentView = contentView
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            contentView.topAnchor.constraint(equalTo: glass.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: glass.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

// MARK: - Canvas background (static gradient + soft radial glows; no blur layers)

struct XYCanvasBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [XYTheme26.cCanvasTop, XYTheme26.cCanvasBottom],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [XYTheme26.cCanvasWarmGlow, .clear],
                               center: .topTrailing, startRadius: 0,
                               endRadius: max(geo.size.width * 0.58, 360))
                RadialGradient(colors: [XYTheme26.cCanvasCoolGlow, .clear],
                               center: .bottomLeading, startRadius: 0,
                               endRadius: max(geo.size.width * 0.55, 320))
                RadialGradient(colors: [XYTheme26.cCanvasMintGlow, .clear],
                               center: UnitPoint(x: 0.55, y: 0.45), startRadius: 0,
                               endRadius: max(geo.size.width * 0.42, 260))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Glass surface cards

/// Premium macOS 26 surface: gradient fallback + backdrop glass + specular hairline.
struct XYCard<Content: View>: View {
    var radius: CGFloat = XYTheme26.Radius.card
    var padding: CGFloat = XYTheme26.Space.s5
    var tint: Color? = nil
    var strong: Bool = false
    @ViewBuilder var content: () -> Content

    init(radius: CGFloat = XYTheme26.Radius.card, padding: CGFloat = XYTheme26.Space.s5,
         tint: Color? = nil, strong: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.radius = radius
        self.padding = padding
        self.tint = tint
        self.strong = strong
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(LinearGradient(
                        colors: strong
                            ? [XYTheme26.cCardTop.opacity(1), XYTheme26.cCardBottom.opacity(1)]
                            : [XYTheme26.cCardTop, XYTheme26.cCardBottom],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    if let tint {
                        shape.fill(RadialGradient(colors: [tint.opacity(0.16), .clear],
                                                  center: .topLeading, startRadius: 0, endRadius: 420))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [XYTheme26.cCardHighlight, XYTheme26.cHairline],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.8)
            }
    }
}

/// Inset reading block: subtle neutral fill + hairline, no glass layer.
struct XYInset<Content: View>: View {
    var radius: CGFloat = XYTheme26.Radius.cardInner
    var padding: CGFloat = XYTheme26.Space.s3
    var tint: Color? = nil
    var fill: Color? = nil
    @ViewBuilder var content: () -> Content

    init(radius: CGFloat = XYTheme26.Radius.cardInner, padding: CGFloat = XYTheme26.Space.s3,
         tint: Color? = nil, fill: Color? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.radius = radius
        self.padding = padding
        self.tint = tint
        self.fill = fill
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(fill ?? (tint?.opacity(0.09) ?? XYTheme26.cInsetFill))
                    if let tint {
                        shape.fill(LinearGradient(colors: [tint.opacity(0.10), .clear],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(tint?.opacity(0.24) ?? XYTheme26.cHairline, lineWidth: 0.8)
            }
    }
}

// MARK: - Pills, icon tiles, headers

struct XYPill: View {
    let text: String
    var symbol: String? = nil
    var dot: Color? = nil
    var tint: Color = XYTheme26.cTextSecondary
    var fill: Color? = nil
    var stroke: Color? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let dot {
                Circle().fill(dot).frame(width: 6, height: 6)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(XYTheme26.swiftFont(.caption2, weight: .semibold, monospacedDigits: true))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background((fill ?? tint.opacity(0.11)), in: Capsule())
        .overlay(Capsule().strokeBorder(stroke ?? tint.opacity(0.24), lineWidth: 0.8))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}

/// Small SF Symbol tile (28 / 32 / 40pt) used in headers and domain tiles.
struct XYIconTile: View {
    let symbol: String
    var tint: Color = XYTheme26.cAmber
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.20), tint.opacity(0.08)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct XYCardHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var tint: Color = XYTheme26.cAmber
    @ViewBuilder var trailing: () -> Trailing

    init(icon: String, title: String, subtitle: String = "", tint: Color = XYTheme26.cAmber,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.tint = tint
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            XYIconTile(symbol: icon, tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(XYTheme26.swiftFont(.footnote, weight: .semibold))
                    .foregroundStyle(XYTheme26.cTextPrimary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(XYTheme26.swiftFont(.caption2))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

extension XYCardHeader where Trailing == EmptyView {
    init(icon: String, title: String, subtitle: String = "", tint: Color = XYTheme26.cAmber) {
        self.init(icon: icon, title: title, subtitle: subtitle, tint: tint) { EmptyView() }
    }
}

/// Section label used between groups in the sidebar / popover.
struct XYSidebarSectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.4)
            .foregroundStyle(XYTheme26.cTextTertiary)
            .padding(.horizontal, 12)
            .padding(.bottom, 2)
    }
}

// MARK: - Hover-aware tile button style

/// Button style with a quiet hover lift + press feedback, 44pt minimum hit area.
struct XYTileButtonStyle: ButtonStyle {
    var active: Bool = false
    var tint: Color = XYTheme26.cAmber
    var radius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct XYHoverBackground: ViewModifier {
    let active: Bool
    let tint: Color
    let radius: CGFloat
    var baseFill: Color? = nil
    @State private var hovering = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    if active {
                        shape.fill(LinearGradient(colors: [tint.opacity(0.20), tint.opacity(0.08)],
                                                  startPoint: .leading, endPoint: .trailing))
                    } else {
                        if let baseFill { shape.fill(baseFill) }
                        if hovering { shape.fill(XYTheme26.cControlFill) }
                    }
                }
            }
            .overlay {
                shape.strokeBorder(active ? tint.opacity(0.42) : (hovering ? XYTheme26.cHairlineStrong : Color.clear),
                                   lineWidth: 0.8)
            }
            .contentShape(shape)
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }
    }
}

extension View {
    func xyHoverSurface(active: Bool, tint: Color = XYTheme26.cAmber, radius: CGFloat = 14,
                        baseFill: Color? = nil) -> some View {
        modifier(XYHoverBackground(active: active, tint: tint, radius: radius, baseFill: baseFill))
    }
}

// MARK: - Unified inline write state machine (§8.1)

enum XYWritePhase: String {
    case idle, pending, authorizing, confirmed, failed, canceled

    var title: String {
        switch self {
        case .idle: return "写入已同步"
        case .pending: return "已受理，等待串行队列"
        case .authorizing: return "等待管理员授权 · 最长 300 s"
        case .confirmed: return "已生效，驱动回读一致"
        case .failed: return "写入失败"
        case .canceled: return "已取消写入"
        }
    }

    var symbol: String {
        switch self {
        case .idle, .confirmed: return "checkmark.circle.fill"
        case .pending, .authorizing: return "clock.badge.progress"
        case .failed: return "xmark.octagon.fill"
        case .canceled: return "minus.circle.fill"
        }
    }

    var color: NSColor {
        switch self {
        case .idle, .confirmed: return XYTheme26.ok
        case .pending, .authorizing: return XYTheme26.amber
        case .failed: return XYTheme26.error
        case .canceled: return XYTheme26.textSecondary
        }
    }

    var swiftColor: Color { Color(nsColor: color) }

    var fill: NSColor {
        switch self {
        case .idle, .confirmed: return XYTheme26.okSoft
        case .pending, .authorizing: return XYTheme26.amberSoft
        case .failed: return XYTheme26.errorSoft
        case .canceled: return XYTheme26.controlFill
        }
    }

    var swiftFill: Color { Color(nsColor: fill) }

    var stroke: NSColor {
        switch self {
        case .idle, .confirmed: return XYTheme26.ok.withAlpha(0.28)
        case .pending, .authorizing: return XYTheme26.amberLine
        case .failed: return XYTheme26.error.withAlpha(0.28)
        case .canceled: return XYTheme26.hairline
        }
    }

    var swiftStroke: Color { Color(nsColor: stroke) }

    var isBusy: Bool { self == .pending || self == .authorizing }
    var showsProgress: Bool { isBusy }
    var showsCancel: Bool { isBusy }
    var showsRetry: Bool { self == .failed || self == .canceled }
}

/// Snapshot published by AppShellCoordinator from CommandBus.statusPublisher.
struct XYWriteState: Equatable {
    var phase: XYWritePhase = .idle
    var detail: String = "所有策略与驱动回读一致"
    var commandId: UUID? = nil
}

/// Persistent inline row shown under the page header (and in the popover while busy).
struct XYWriteBanner: View {
    let state: XYWriteState
    var compact: Bool = false
    var onCancel: (() -> Void)? = nil
    var onRetry: (() -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: state.phase.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(state.phase.swiftColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.phase.title)
                    .font(XYTheme26.swiftFont(.caption1, weight: .semibold))
                    .foregroundStyle(state.phase.swiftColor)
                if !compact {
                    Text(state.detail)
                        .font(XYTheme26.swiftFont(.caption2))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if state.phase.showsProgress {
                ProgressView().controlSize(.small).scaleEffect(0.8)
            }
            if state.phase.showsCancel, let onCancel {
                Button("取消", action: onCancel)
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
            if state.phase.showsRetry, let onRetry {
                Button("重试", action: onRetry)
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 8 : 9)
        .background(state.phase.swiftFill, in: shape)
        .overlay(shape.strokeBorder(state.phase.swiftStroke, lineWidth: 0.8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(state.phase.title) \(state.detail)")
    }
}
