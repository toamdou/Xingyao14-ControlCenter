import SwiftUI
import AppKit

enum SidebarSection: String, CaseIterable, Identifiable {
    case dashboard = "总览仪表盘"
    case power = "电源与性能"
    case display = "显示与色彩"
    case network = "网络与无线"
    case media = "视频硬解"
    case audio = "Nahimic 音效"
    case health = "驱动体检"
    case settings = "设置与权限"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .power: return "bolt.fill"
        case .display: return "display"
        case .network: return "wifi"
        case .media: return "film.stack.fill"
        case .audio: return "waveform"
        case .health: return "heart.text.square.fill"
        case .settings: return "slider.horizontal.3"
        }
    }

    var tint: Color {
        switch self {
        case .dashboard: return XYTheme.amber
        case .power: return XYTheme.coral
        case .display: return XYTheme.sky
        case .network: return XYTheme.mint
        case .media: return XYTheme.violet
        case .audio: return XYTheme.amber
        case .health: return XYTheme.mint
        case .settings: return XYTheme.slate
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard: return "整机状态、功耗与关键读数一览"
        case .power: return "CLPC 调度、整机功耗、S0i3 驻留与电源策略"
        case .display: return "刷新率、色彩配置与送显模式"
        case .network: return "Wi-Fi 信号策略、AWDL 与网络修复"
        case .media: return "VCN 硬解能力、提交状态与工作模式"
        case .audio: return "E005 扬声器滤波 · 星耀原生 DSP"
        case .health: return "驱动、送显、网络与运行时的实时体检"
        case .settings: return "菜单栏样式、写入权限与维护工具"
        }
    }
}

// MARK: - Toast

private struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(XYTheme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(XYTheme.toastFill))
            .overlay(Capsule().strokeBorder(XYTheme.amber.opacity(0.35), lineWidth: 1))
            .shadow(color: XYTheme.toastShadow, radius: 12, y: 6)
    }
}

/// Isolated observer so main-window containers never re-render just to show a toast.
private struct ToastOverlay: View {
    @ObservedObject var store: TelemetryStore
    var bottomPadding: CGFloat = 18

    var body: some View {
        if !store.toast.isEmpty {
            ToastView(text: store.toast)
                .padding(.bottom, bottomPadding)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .animation(.easeInOut(duration: 0.16), value: store.toast)
        }
    }
}

// MARK: - Main window: left sidebar + scrollable detail

struct MainDashboardView: View {
    // Deliberately not observed: only leaf views observing specific sub-stores refresh.
    let store: TelemetryStore
    let statusBar: StatusBarController
    @State private var selection: SidebarSection

    init(store: TelemetryStore, statusBar: StatusBarController, initialSection: SidebarSection = .dashboard) {
        self.store = store
        self.statusBar = statusBar
        _selection = State(initialValue: initialSection)
    }

    var body: some View {
        ZStack {
            AppBackground()
            HStack(spacing: 0) {
                SidebarView(store: store, statusBar: statusBar, selection: $selection)
                    .frame(width: 226)
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .xingyaoSelectSection)) { out in
            if let id = out.object as? String, let s = SidebarSection(rawValue: id) { selection = s }
        }
    }

    private var detail: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.vertical, showsIndicators: true) {
                MainDashboardContent(store: store, statusBar: statusBar, selection: selection)
            }
            ToastOverlay(store: store)
        }
    }
}

/// Scrollable column contents, split out so the same layout can be used for offscreen previews.
struct MainDashboardContent: View {
    // Not observed itself: the active section's card owns the telemetry subscription.
    let store: TelemetryStore
    let statusBar: StatusBarController
    let selection: SidebarSection

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHeader(section: selection, store: store)
            switch selection {
            case .dashboard: DashboardView(store: store)
            case .power: Platform54(store: store); PowerLabCard(store: store); PowerCard(store: store)
            case .display: DisplayCard(store: store)
            case .network: ConnectivityCard(store: store)
            case .media: MediaCard(store: store)
            case .audio: SpeakerCard(store: store.sound)
            case .health: HealthCard(store: store)
            case .settings: SettingsCard(store: store, statusBar: statusBar)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 20)
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Page header

struct PageHeader: View {
    let section: SidebarSection
    @ObservedObject var store: TelemetryStore

    private var okCount: Int { store.healthItems.filter { $0.level == .ok }.count }

    private var healthText: String {
        store.healthItems.isEmpty ? "体检中" : "\(okCount)/\(store.healthItems.count) 正常"
    }
    private var healthIcon: String {
        store.healthItems.isEmpty ? "clock" : store.worstLevel.symbol
    }
    private var healthTint: Color {
        if store.healthItems.isEmpty { return XYTheme.slate }
        return store.worstLevel == .ok ? XYTheme.mint : store.worstLevel.color
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(LinearGradient(colors: [section.tint.opacity(0.30), section.tint.opacity(0.10)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(section.tint.opacity(0.35), lineWidth: 1)
                Image(systemName: section.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(section.tint)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(section.rawValue)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(XYTheme.textPrimary)
                Text(section.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                StatusPill(text: healthText, icon: healthIcon, tint: healthTint)
                StatusPill(text: "2 秒刷新", icon: "clock", tint: XYTheme.textSecondary)
            }
        }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    // Not observed: live values live in SidebarLiveCard / SidebarHealthDot so the
    // navigation tree is not rebuilt on every telemetry tick.
    let store: TelemetryStore
    let statusBar: StatusBarController
    @Binding var selection: SidebarSection

    private let monitoring: [SidebarSection] = [.dashboard, .power, .display, .network, .media, .audio]
    private let system: [SidebarSection] = [.health, .settings]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand
            HStack(spacing: 10) {
                BrandMark(size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("星耀 14")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(XYTheme.textPrimary)
                    Text("性能控制中心")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(XYTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 20)
            .padding(.bottom, 20)

            sidebarGroup("监控", items: monitoring)
            Spacer().frame(height: 16)
            sidebarGroup("系统", items: system)

            Spacer(minLength: 12)

            SidebarLiveCard(store: store, statusBar: statusBar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [XYTheme.sidebarFillTop, XYTheme.sidebarFillBottom],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(XYTheme.sidebarDivider)
                .frame(width: 1)
        }
    }

    @ViewBuilder
    private func sidebarGroup(_ title: String, items: [SidebarSection]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(XYTheme.textTertiary)
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
            ForEach(items) { sec in
                sidebarRow(sec)
            }
        }
        .padding(.horizontal, 10)
    }

    private func sidebarRow(_ sec: SidebarSection) -> some View {
        let active = selection == sec
        return Button {
            selection = sec
        } label: {
            HStack(spacing: 10) {
                Image(systemName: sec.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18)
                    .foregroundStyle(active ? sec.tint : XYTheme.textSecondary)
                Text(sec.rawValue)
                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? XYTheme.textPrimary : XYTheme.textSecondary)
                Spacer(minLength: 0)
                if sec == .health {
                    SidebarHealthDot(store: store)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(
                active ? AnyShapeStyle(LinearGradient(colors: [sec.tint.opacity(0.24), sec.tint.opacity(0.07)],
                                                      startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.clear),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .overlay(alignment: .leading) {
                if active {
                    Capsule()
                        .fill(sec.tint)
                        .frame(width: 3, height: 16)
                        .offset(x: 1)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(active ? sec.tint.opacity(0.32) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(TilePressStyle())
    }
}

/// Live telemetry block at the bottom of the sidebar; the only sidebar part that ticks every 2 s.
private struct SidebarLiveCard: View {
    @ObservedObject var store: TelemetryStore
    let statusBar: StatusBarController
    private var t: Telemetry { store.telemetry }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Circle()
                    .fill(store.worstLevel.color)
                    .frame(width: 6, height: 6)
                Text(t.battExternal ? "APU 功耗" : "整机功耗")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(XYTheme.textSecondary)
                Spacer()
                Text("\(t.battPct)%")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.1f", t.liveWatts))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme.textPrimary)
                Text("W")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(XYTheme.textSecondary)
            }
            if t.battExternal {
                Label(t.batteryFlow, systemImage: "battery.100.bolt").font(.caption.bold()).foregroundStyle(XYTheme.mint).monospacedDigit()
            }
            HStack(spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 9.5))
                Text("EPP \(t.epp >= 0 ? "\(t.epp)" : "—")")
                Text("·")
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 9.5))
                Text("\(Int(t.gfxTemp))°C")
            }
            .font(.system(size: 10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(XYTheme.textSecondary)
            HStack(spacing: 6) {
                ActionTile(icon: "minus.circle.fill", title: "收起", tint: XYTheme.sky) {
                    statusBar.closeMainWindow()
                }
                ActionTile(icon: "power", title: "退出", tint: XYTheme.coral) {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(12)
        .background(XYTheme.insetFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(XYTheme.insetStroke, lineWidth: 1)
        )
        .padding(12)
    }
}

private struct SidebarHealthDot: View {
    @ObservedObject var store: TelemetryStore

    var body: some View {
        if store.worstLevel != .ok {
            Circle()
                .fill(store.worstLevel.color)
                .frame(width: 6, height: 6)
        }
    }
}

// MARK: - Compact popover on left click

struct ControlCenterView: View {
    @ObservedObject var store: TelemetryStore
    let statusBar: StatusBarController
    private var t: Telemetry { store.telemetry }
    private func open(_ page: SidebarSection) {
        statusBar.openMainWindow()
        DispatchQueue.main.async { NotificationCenter.default.post(name: .xingyaoSelectSection, object: page.rawValue) }
    }
    var body: some View {
        VStack(spacing: 13) {
            HStack {
                BrandMark(size: 25)
                Text("星耀 14").font(.headline)
                Spacer()
                if t.battExternal { Text(t.batteryFlow).font(.callout.bold()).monospacedDigit().foregroundStyle(XYTheme.mint).lineLimit(1) }
                Label("\(t.battPct)%", systemImage: t.battExternal ? "bolt.fill" : "battery.75percent").monospacedDigit()
                Button { open(.settings) } label: { Image(systemName: "gearshape").frame(width: 24,height: 24) }.buttonStyle(.plain).help("设置")
            }
            VStack(alignment: .leading,spacing: 10) {
                HStack(alignment: .bottom) {
                    VStack(alignment:.leading,spacing: 3) {
                        Text(t.battExternal ? "APU 功耗" : "整机功耗").font(.caption).foregroundStyle(.secondary)
                        Text(String(format:"%.1f W",t.liveWatts)).font(.system(size:26,weight:.semibold,design:.rounded))
                    }
                    Sparkline(samples:store.powerHistory,tint:XYTheme.mint,maxValue:max(15,store.powerHistory.max() ?? 0)).frame(height:40)
                }
                Divider()
                HStack { Text("GPU  \(t.gfxClk) MHz"); Spacer(); Text("\(Int(t.gfxTemp)) °C"); Spacer(); Text("\(Int(t.displayHz.rounded())) Hz") }.font(.callout).monospacedDigit()
            }.padding(14).background(.background.opacity(0.7),in:RoundedRectangle(cornerRadius:16))
            HStack(spacing:8) {
                preset("eco","节能","leaf.fill",XYTheme.mint)
                preset("balanced","均衡","dial.medium.fill",XYTheme.sky)
                preset("perf","性能","flame.fill",XYTheme.coral)
            }.disabled(store.busy)
            VStack(spacing:0) {
                row(.power,"CPU 调度",t.lab.scheduler)
                Divider()
                row(.display,"动态刷新率",t.drrOn.map { $0 ? "已开启" : "已关闭" } ?? "未读取")
                Divider()
                row(.audio,"Nahimic 音效",SpeakerController.names[store.sound.mode+1])
                Divider()
                row(.network,"无线网络",t.wirelessSummary)
            }.padding(.horizontal,12).background(.background.opacity(0.7),in:RoundedRectangle(cornerRadius:16))
            Button { open(.dashboard) } label: {
                HStack { Text(store.toast.isEmpty ? "打开总览仪表盘" : store.toast).lineLimit(1); Spacer(); Image(systemName:"arrow.up.right") }.padding(.horizontal,6).contentShape(Rectangle())
            }.buttonStyle(.plain).font(.headline)
        }.padding(16).frame(width:364,height:454).background(.regularMaterial)
    }
    private func preset(_ key:String,_ title:String,_ icon:String,_ color:Color)->some View {
        Button { store.applyPreset(key) } label: {
            Label(title,systemImage:icon).font(.system(size:13,weight:.semibold)).frame(maxWidth:.infinity,minHeight:40).background(color.opacity(0.14),in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain)
    }
    private func row(_ page:SidebarSection,_ title:String,_ value:String)->some View {
        Button { open(page) } label: {
            HStack { Image(systemName:page.icon).foregroundStyle(page.tint).frame(width:20); Text(title); Spacer(); Text(value).font(.callout).foregroundStyle(.secondary).lineLimit(1); Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.tertiary) }.frame(height:40).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
