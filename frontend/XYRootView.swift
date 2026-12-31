import SwiftUI
import AppKit

// MARK: - Navigation model & weak action proxy

/// Shared observable state between the AppKit shell and SwiftUI pages.
final class AppNavigationModel: ObservableObject {
    @Published var section: AppSection = .overview
    @Published var write = XYWriteState()
}

/// Breaks the coordinator <-> window <-> hosting view retain cycle.
final class XYActionProxy {
    weak var coordinator: AppShellCoordinator?

    init(_ coordinator: AppShellCoordinator) { self.coordinator = coordinator }

    func navigate(_ section: AppSection, from source: NavigationSource = .sidebar) {
        coordinator?.navigate(section, from: source)
    }
    func submitPreset(_ key: String) { coordinator?.submitPreset(key) }
    func cancelWrite() { coordinator?.cancelWrite() }
    func retryWrite() { coordinator?.retryLastWrite() }
    func openMain() { coordinator?.openMainWindow() }
    var isWriteBusy: Bool { coordinator?.isWriteBusy ?? false }
    var compatibilityBar: StatusBarController? { coordinator?.compatibilityBar }
}

// MARK: - Static preview environment (ImageRenderer cannot rasterize ScrollView content)

private struct XYStaticPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var xyStaticPreview: Bool {
        get { self[XYStaticPreviewKey.self] }
        set { self[XYStaticPreviewKey.self] = newValue }
    }
}

// MARK: - AppSection presentation (native macOS 26 palette)

extension AppSection: Identifiable {
    var id: String { rawValue }

    /// Restrained per-domain tint: amber brand / sky display / indigo video / mint network.
    var tint: Color {
        switch self {
        case .overview, .power, .audio: return XYTheme26.cAmber
        case .display, .video: return XYTheme26.cSky
        case .network: return XYTheme26.cMint
        case .system, .health: return XYTheme26.cTextSecondary
        }
    }
}

// MARK: - Main window root (native SwiftUI inside an AppKit NSWindow)

struct XYRootView: View {
    @ObservedObject var store: TelemetryStore
    @ObservedObject var model: AppNavigationModel
    let actions: XYActionProxy

    var body: some View {
        ZStack(alignment: .topLeading) {
            XYCanvasBackground()
            HStack(alignment: .top, spacing: 0) {
                XYSidebarView(store: store, model: model, actions: actions)
                    .frame(width: 244)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                XYDetailView(store: store, model: model, actions: actions)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .frame(minWidth: 960, minHeight: 640)
    }
}

// MARK: - Sidebar

struct XYSidebarView: View {
    @ObservedObject var store: TelemetryStore
    @ObservedObject var model: AppNavigationModel
    let actions: XYActionProxy
    @Environment(\.xyStaticPreview) private var staticPreview

    private let monitoring: [AppSection] = [.overview, .power, .display, .video, .network, .audio]
    private let system: [AppSection] = [.health, .system]

    private var navList: some View {
        VStack(alignment: .leading, spacing: 4) {
            XYSidebarSectionLabel(text: "监控")
            ForEach(monitoring) { section in row(section) }
            Spacer().frame(height: 14)
            XYSidebarSectionLabel(text: "系统")
            ForEach(system) { section in row(section) }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.horizontal, 16)
                .padding(.top, 54)
                .padding(.bottom, 18)

            if staticPreview {
                navList
            } else {
                ScrollView(.vertical, showsIndicators: false) { navList }
            }

            Spacer(minLength: 8)

            XYSidebarFooter(store: store)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [XYTheme26.cSidebarFillTop, XYTheme26.cSidebarFillBottom],
                                          startPoint: .top, endPoint: .bottom))
                shape.fill(Color.clear).glassEffect(.regular, in: shape)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(LinearGradient(colors: [XYTheme26.cCardHighlight, XYTheme26.cHairline],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(10)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            BrandMark(size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("星耀 14")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(XYTheme26.cTextPrimary)
                Text("性能控制中心 · macOS 26")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func row(_ section: AppSection) -> some View {
        let active = model.section == section
        let tint = section.tint
        return Button {
            actions.navigate(section, from: .sidebar)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 20)
                    .foregroundStyle(active ? tint : XYTheme26.cTextSecondary)
                Text(section.title)
                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? XYTheme26.cTextPrimary : XYTheme26.cTextSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if section == .health {
                    SidebarHealthBadge(store: store)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .xyHoverSurface(active: active, tint: tint, radius: 12)
            .overlay(alignment: .leading) {
                if active {
                    Capsule().fill(tint).frame(width: 3, height: 16).offset(x: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(section.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct SidebarHealthBadge: View {
    @ObservedObject var store: TelemetryStore

    var body: some View {
        let total = store.healthItems.count
        let ok = store.healthItems.filter { $0.level == .ok }.count
        let tone = XYHealthTone(level: store.worstLevel)
        if total > 0 {
            HStack(spacing: 4) {
                Circle().fill(tone.swiftColor).frame(width: 5, height: 5)
                Text("\(ok)/\(total)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(tone.swiftColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tone.swiftSoftFill, in: Capsule())
        }
    }
}

private struct XYSidebarFooter: View {
    @ObservedObject var store: TelemetryStore

    var body: some View {
        let t = store.telemetry
        let reading = XYDisplay.reading(t)
        let source = XYDisplay.source(t)
        let sampling = XYSamplingPresentation(state: t.samplingState)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle().fill(reading.tone.color).frame(width: 6, height: 6)
                Text(reading.headline)
                    .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(source.shortBadge)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(source.badgeColor == XYTheme26.textSecondary || source.badgeColor == XYTheme26.textTertiary
                                     ? XYTheme26.cTextSecondary : Color(nsColor: source.badgeColor))
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(reading.value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(reading.tone == .neutral ? XYTheme26.cTextPrimary : reading.tone.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if !reading.unit.isEmpty {
                    Text(reading.unit)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(reading.tone.color)
                }
            }
            Text(reading.isCharging && !reading.isObservable
                 ? "整机负载不可观测 · EC 实测电池充电功率"
                 : reading.note)
                .font(.system(size: 10.5))
                .foregroundStyle(XYTheme26.cTextSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(XYTheme26.cHairline).frame(height: 0.6)
            HStack(spacing: 10) {
                Label(XYDisplay.temperature(t), systemImage: "thermometer.medium")
                    .foregroundStyle(XYTheme26.cSky)
                Label(XYDisplay.percent(t), systemImage: t.battCharging ? "bolt.fill" : "battery.75percent")
                    .foregroundStyle(t.battCharging ? XYTheme26.cMint : XYTheme26.cTextSecondary)
                Spacer(minLength: 0)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            HStack(spacing: 6) {
                Circle().fill(sampling.color).frame(width: 5, height: 5)
                Text("\(sampling.title) · ≤2 Hz")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(XYTheme26.cTextTertiary)
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background {
            ZStack {
                shape.fill(XYTheme26.cControlFill)
                shape.fill(Color.clear).glassEffect(.regular, in: shape)
            }
        }
        .overlay(shape.strokeBorder(XYTheme26.cHairline, lineWidth: 0.8))
    }
}

// MARK: - Detail container: fixed header + write banner + scrollable native page

struct XYDetailView: View {
    @ObservedObject var store: TelemetryStore
    @ObservedObject var model: AppNavigationModel
    let actions: XYActionProxy
    @Environment(\.xyStaticPreview) private var staticPreview

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            XYPageHeader(store: store, section: model.section, actions: actions)
                .padding(.horizontal, 26)
                .padding(.top, 20)
                .padding(.bottom, 12)

            if model.write.phase != .idle {
                XYWriteBanner(state: model.write,
                              onCancel: { actions.cancelWrite() },
                              onRetry: { actions.retryWrite() })
                    .padding(.horizontal, 26)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }

            if staticPreview {
                VStack(alignment: .leading, spacing: 0) {
                    page
                        .padding(.horizontal, 26)
                        .padding(.top, 4)
                        .padding(.bottom, 34)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    page
                        .padding(.horizontal, 26)
                        .padding(.top, 4)
                        .padding(.bottom, 34)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.easeInOut(duration: 0.16), value: model.write.phase)
    }

    @ViewBuilder private var page: some View {
        switch model.section {
        case .overview:
            XYOverviewPage(store: store, actions: actions)
        case .power:
            XYPowerPage(store: store, actions: actions)
        case .display:
            DisplayCard(store: store)
        case .video:
            MediaCard(store: store)
        case .network:
            ConnectivityCard(store: store)
        case .audio:
            SpeakerCard(store: store.sound)
        case .health:
            HealthCard(store: store)
        case .system:
            SettingsCard(store: store, statusBar: actions.compatibilityBar)
        }
    }
}

struct XYPageHeader: View {
    @ObservedObject var store: TelemetryStore
    let section: AppSection
    let actions: XYActionProxy

    var body: some View {
        let t = store.telemetry
        let source = XYDisplay.source(t)
        let sampling = XYSamplingPresentation(state: t.samplingState)
        let tone = XYHealthTone(level: store.worstLevel)
        let healthText: String = store.healthItems.isEmpty
            ? "体检中"
            : "\(store.healthItems.filter { $0.level == .ok }.count)/\(store.healthItems.count) 项正常"

        HStack(alignment: .center, spacing: 12) {
            XYIconTile(symbol: section.icon, tint: section.tint, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(XYTheme26.cTextPrimary)
                    .lineLimit(1)
                Text(section.subtitle)
                    .font(XYTheme26.swiftFont(.caption1))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .layoutPriority(-1)
            Spacer(minLength: 10)
            HStack(spacing: 8) {
                XYPill(text: source.shortBadge, dot: Color(nsColor: source.badgeColor),
                       tint: Color(nsColor: source.badgeColor),
                       fill: Color(nsColor: source.badgeFill),
                       stroke: Color(nsColor: source.badgeColor).opacity(0.26))
                XYPill(text: sampling.title, dot: sampling.color, tint: sampling.color,
                       fill: sampling.color.opacity(0.10), stroke: sampling.color.opacity(0.26))
                Button {
                    actions.navigate(.health, from: .sidebar)
                } label: {
                    XYPill(text: healthText, symbol: tone.symbol, tint: tone.swiftColor,
                           fill: tone.swiftSoftFill, stroke: tone.swiftColor.opacity(0.24))
                }
                .buttonStyle(.plain)
                .help("打开驱动体检")
            }
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Menu bar popover (Liquid Glass, native SwiftUI)

struct XYPopoverView: View {
    @ObservedObject var store: TelemetryStore
    @ObservedObject var model: AppNavigationModel
    let actions: XYActionProxy
    var opaquePreviewBackground: Bool = false

    private var t: Telemetry { store.telemetry }

    var body: some View {
        let reading = XYDisplay.reading(t)
        let source = XYDisplay.source(t)
        let tone = XYHealthTone(level: store.worstLevel)
        let busy = store.commandBus.isBusy || store.busy

        VStack(alignment: .leading, spacing: 9) {
            header(source: source)
            healthBar(tone: tone)
            powerCard(reading: reading, source: source)
            if model.write.phase != .idle {
                XYWriteBanner(state: model.write, compact: true,
                              onCancel: { actions.cancelWrite() },
                              onRetry: { actions.retryWrite() })
            }
            presetsRow(busy: busy)
            domainsCard(reading: reading)
            openMainButton
        }
        .padding(14)
        .frame(width: 384)
        .background {
            if opaquePreviewBackground {
                ZStack {
                    XYCanvasBackground()
                    Color(nsColor: .windowBackgroundColor).opacity(0.25)
                }
            }
        }
    }

    private func header(source: XYPowerSourcePresentation) -> some View {
        HStack(spacing: 9) {
            BrandMark(size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("星耀控制中心")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(XYTheme26.cTextPrimary)
                Text("MacBookPro16,2 · Ryzen 7 H 255")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(XYTheme26.cTextTertiary)
            }
            Spacer(minLength: 6)
            XYPill(text: source.shortBadge, dot: Color(nsColor: source.badgeColor),
                   tint: Color(nsColor: source.badgeColor), fill: Color(nsColor: source.badgeFill),
                   stroke: Color(nsColor: source.badgeColor).opacity(0.26))
            Label(XYDisplay.percent(t), systemImage: t.battCharging ? "bolt.fill" : "battery.75percent")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(t.battCharging ? XYTheme26.cMint : XYTheme26.cTextSecondary)
                .labelStyle(.titleAndIcon)
        }
    }

    private func healthBar(tone: XYHealthTone) -> some View {
        let summary = XYDisplay.healthSummary(items: store.healthItems, worst: store.worstLevel)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            actions.navigate(.health, from: .popover)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tone.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tone.swiftColor)
                Text(summary)
                    .font(XYTheme26.swiftFont(.caption1, weight: .semibold))
                    .foregroundStyle(tone.swiftColor)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(XYTheme26.cTextTertiary)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(shape.fill(tone.swiftSoftFill))
            .overlay(shape.strokeBorder(tone.swiftColor.opacity(0.26), lineWidth: 0.8))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private func powerCard(reading: XYPowerReading, source: XYPowerSourcePresentation) -> some View {
        XYCard(radius: 18, padding: 14, tint: reading.tone == .neutral ? nil : reading.tone.color) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(reading.headline)
                        .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                    Spacer(minLength: 4)
                    XYPill(text: reading.badge,
                           dot: reading.tone == .neutral ? nil : reading.tone.color,
                           tint: reading.tone == .neutral ? XYTheme26.cTextSecondary : reading.tone.color,
                           fill: reading.tone.soft, stroke: reading.tone.line)
                    if reading.isEstimate {
                        XYPill(text: "估算", tint: XYTheme26.cSky,
                               fill: XYTheme26.cSkySoft, stroke: XYTheme26.cSkyLine)
                    }
                }
                HStack(alignment: .center, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(reading.value)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(reading.tone.color)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        if !reading.unit.isEmpty {
                            Text(reading.unit)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(reading.tone.color)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 6)
                    if reading.isObservable {
                        XYChartView(spec: .power.compactVersion(maxPoints: 20),
                                    samples: store.powerHistory, current: reading.chartValue,
                                    isObservable: true,
                                    estimateNote: reading.isEstimate ? "估算" : nil)
                            .frame(width: 158, height: 48)
                            .accessibilityHidden(true)
                    } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("APU 封装 · SMU")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(XYTheme26.cTextTertiary)
                            Text(XYDisplay.apuEstimate(t))
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(t.driverFresh ? XYTheme26.cSky : XYTheme26.cTextTertiary)
                            Text("未校准参考")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(XYTheme26.cTextTertiary)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(reading.note)
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(XYTheme26.cHairline).frame(height: 0.6)
                HStack(spacing: 10) {
                    Label(XYDisplay.temperature(t), systemImage: "thermometer.medium")
                        .foregroundStyle(XYTheme26.cSky)
                    Label(XYDisplay.percent(t), systemImage: t.battCharging ? "bolt.fill" : "battery.75percent")
                        .foregroundStyle(t.battCharging ? XYTheme26.cMint : XYTheme26.cTextSecondary)
                    Label(XYDisplay.batteryFlow(t), systemImage: "minus.plus.batteryblock")
                        .foregroundStyle(XYTheme26.cTextSecondary)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
            }
        }
    }

    private func presetsRow(busy: Bool) -> some View {
        let profile = t.xyProfile
        let presets: [(String, String, String, Color)] = [
            ("eco", "超级续航", "leaf.fill", XYTheme26.cMint),
            ("balanced", "智能均衡", "dial.medium.fill", XYTheme26.cAmber),
            ("perf", "满血性能", "flame.fill", XYTheme26.cError)
        ]
        return HStack(spacing: 8) {
            ForEach(presets, id: \.0) { item in
                let active = profile == item.0
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                Button {
                    actions.submitPreset(item.0)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.2)
                            .font(.system(size: 11, weight: .semibold))
                        Text(item.1)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(active ? item.3 : XYTheme26.cTextPrimary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(shape.fill(active ? item.3.opacity(0.15) : XYTheme26.cControlFill))
                    .overlay(shape.strokeBorder(active ? item.3.opacity(0.42) : XYTheme26.cHairline, lineWidth: 0.8))
                    .contentShape(shape)
                }
                .buttonStyle(XYTileButtonStyle(active: active, tint: item.3, radius: 12))
                .disabled(busy)
                .opacity(busy && !active ? 0.6 : 1)
                .accessibilityLabel("\(item.1)预设")
            }
        }
    }

    private func domainsCard(reading: XYPowerReading) -> some View {
        let audio = XYDisplay.audioStatus(store.sound)
        let hz = UniqueFormatter.hz(t.displayHz)
        let drr = t.drrOn.map { $0 ? "DRR 开" : "DRR 关" } ?? "DRR —"
        let wifi = t.wifiUp ? "\(t.wifiTxMbps) Mbps · \(t.wifiRssi) dBm" : "未连接"
        let rows: [(AppSection, String, String)] = [
            (.power, "电源", "\(reading.valueText) · \(XYDisplay.apuEstimate(t))"),
            (.display, "显示", "\(hz) · \(drr)"),
            (.audio, "星耀音效", "\(audio.title) · \(audio.detail)"),
            (.network, "网络", wifi)
        ]
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { idx, item in
                Button {
                    actions.navigate(item.0, from: .popover)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.0.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(item.0.tint)
                            .frame(width: 18)
                        Text(item.1)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(XYTheme26.cTextPrimary)
                        Spacer(minLength: 6)
                        Text(item.2)
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme26.cTextSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(XYTheme26.cTextTertiary)
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if idx < rows.count - 1 {
                    Rectangle().fill(XYTheme26.cHairline).frame(height: 0.6).padding(.leading, 36)
                }
            }
        }
        .background(shape.fill(XYTheme26.cControlFill.opacity(0.7)))
        .overlay(shape.strokeBorder(XYTheme26.cHairline, lineWidth: 0.8))
    }

    private var openMainButton: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return Button {
            actions.navigate(.overview, from: .popover)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "macwindow")
                    .font(.system(size: 12, weight: .semibold))
                Text("打开主界面")
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(XYTheme26.cAmber)
            .padding(.horizontal, 13)
            .frame(height: 40)
            .background(shape.fill(XYTheme26.cAmberSoft))
            .overlay(shape.strokeBorder(XYTheme26.cAmberLine, lineWidth: 0.8))
            .contentShape(shape)
        }
        .buttonStyle(XYTileButtonStyle(active: true, tint: XYTheme26.cAmber, radius: 13))
    }
}
