import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case power = "电源与电池", display = "显示器", sound = "扬声器", network = "无线连接", general = "通用"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .power: return "battery.75percent"
        case .display: return "display"
        case .sound: return "speaker.wave.2"
        case .network: return "wifi"
        case .general: return "gearshape"
        }
    }
}

struct MainDashboardView: View {
    @ObservedObject var store: TelemetryStore
    @State var selection: Pane? = .power
    var previewSound: SpeakerController? = nil
    @AppStorage(LocalAdmin.key) private var terminalAuth = true
    @State private var advanced = false
    private var t: Telemetry { store.telemetry }
    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(Pane.allCases) { pane in
                    Label(pane.rawValue, systemImage: pane.symbol).tag(pane)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 155, ideal: 182, max: 235)
            .navigationTitle("星耀 14")
        } detail: {
            Form {
                switch selection ?? .power {
                case .power: power
                case .display: display
                case .sound: SpeakerSettings(sound: previewSound ?? store.sound)
                case .network: network
                case .general: general
                }
            }
            .formStyle(.grouped)
            .disabled(store.busy)
            .id(selection)
            .navigationTitle((selection ?? .power).rawValue)
            .safeAreaInset(edge: .bottom) {
                if store.busy || !store.toast.isEmpty {
                    HStack {
                        if store.busy { ProgressView().controlSize(.small) }
                        Text(store.toast.isEmpty ? "正在应用更改…" : store.toast).font(.callout)
                    }.padding(10).frame(maxWidth: .infinity).background(.bar)
                }
            }
        }
    }

    @ViewBuilder private var power: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: t.battCharging ? "battery.100percent.bolt" : "battery.75percent")
                    .font(.largeTitle).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.battPresent ? "电量 \(t.battPct)%" : "电池").font(.headline)
                    Text(t.battExternal ? (t.battCharging ? "正在充电" : "已接电源") : "使用电池").foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "%.1f W", t.liveWatts)).monospacedDigit().foregroundStyle(.secondary)
            }
            if t.chargeLimitWritable && [0,80].contains(t.chargeLimit) {
                Toggle("充电上限为 80%", isOn: Binding(get: { t.chargeLimit == 80 }, set: { store.setChargeLimit($0 ? 80 : 0) }))
            }
        }
        Section("性能") {
            EnergyPicker(store: store)
            Toggle("使用电池时降低后台应用优先级", isOn: $store.gentleEnabled)
        }
        Section {
            DisclosureGroup("高级电源设置", isExpanded: $advanced) {
                Picker("虚拟能效核", selection: Binding(get: { t.lab.ecore }, set: { value in
                    store.run("调度策略已保存") { try ControlBridge.policy("ecore", value) }
                })) {
                    Text("自动").tag("auto"); Text("关闭").tag("0"); Text("1 核").tag("1"); Text("2 核").tag("2"); Text("2 核节能").tag("2-eco")
                }
                Picker("图形性能", selection: Binding(get: { t.gpuCap.isEmpty ? "auto" : t.gpuCap }, set: { store.write("gpu-cap", $0, "图形策略") })) {
                    Text("自动").tag("auto"); Text("静音 · 800 MHz").tag("silent"); Text("节能 · 1200 MHz").tag("eco")
                    Text("动态 · 允许电池满频").tag("race-max"); Text("最高性能").tag("max")
                }
            }
        }
    }

    @ViewBuilder private var display: some View {
        Section("内置 OLED 显示器") {
            if t.displayW > 0 { LabeledContent("当前模式", value: "\(t.displayW) × \(t.displayH) · \(Int(t.displayHz.rounded())) Hz") }
            if let enabled = t.drrOn {
                Toggle("自动调节刷新率", isOn: Binding(get: { store.drrRequest ?? enabled }, set: store.requestDRR))
                    .disabled(store.drrRequest != nil)
            }
            Button("打开显示器设置…") { openSettings("Displays-Settings.extension") }
        }
        Section("颜色") {
            if t.gammaReady {
                HStack {
                    Text("暗部亮度"); Spacer()
                    Button("提亮") { store.run("已提亮暗部") { try ControlBridge.hardwareGamma(true) } }
                    Button("恢复默认") { store.run("已恢复默认亮度曲线") { try ControlBridge.hardwareGamma(false) } }
                }
            }
            LabeledContent("面板色彩描述文件") {
                Button(ControlBridge.iccInstalled ? "移除" : "安装") {
                    do { try ControlBridge.setICC(!ControlBridge.iccInstalled); store.say(ControlBridge.iccInstalled ? "请在显示器设置中选择新描述文件" : "已移除") }
                    catch { store.say(error.localizedDescription) }
                }
            }
        }
    }

    @ViewBuilder private var network: some View {
        Section("Wi-Fi") {
            LabeledContent("网络接口", value: t.wifiUp ? "已开启" : "已关闭")
            Picker("连接偏好", selection: Binding(get: { t.xyWifi }, set: { store.write("xy101-wifi", $0, "连接偏好") })) {
                Text("自动").tag("auto"); Text("优先网速").tag("speed"); Text("优先隔空投送").tag("sharing")
            }
        }
        Section {
            Button("打开 Wi-Fi 设置…") { openSettings("wifi-settings-extension") }
            Button("打开蓝牙设置…") { openSettings("BluetoothSettings") }
        }
    }

    @ViewBuilder private var general: some View {
        Section {
            Picker("菜单栏显示", selection: $store.style) {
                ForEach(StatusBarStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            Toggle("在终端中验证管理员身份", isOn: $terminalAuth)
        }
        Section("诊断") {
            ForEach(store.healthItems.filter { $0.level != .ok }) { issue in
                Label(issue.text, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            }
            Button("导出诊断报告…") { MachineAudit.export(t, store: store) }
        }
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple." + pane) { NSWorkspace.shared.open(url) }
    }
}

struct EnergyPicker: View {
    @ObservedObject var store: TelemetryStore
    private var value: String {
        let t = store.telemetry
        if t.xyProfile == "original" { return "original" }
        if t.xyProfile == "cool" { return "eco" }
        return t.lab.tier == "sprint" ? "perf" : "balanced"
    }
    var body: some View {
        Picker("电源模式", selection: Binding(get: { value }, set: store.applyPreset)) {
            Text("节能").tag("eco"); Text("均衡").tag("balanced"); Text("性能").tag("perf"); Text("默认").tag("original")
        }.disabled(store.busy)
    }
}

struct ControlCenterView: View {
    @ObservedObject var store: TelemetryStore
    weak var statusBar: StatusBarController?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("星耀 14").font(.headline); Spacer()
                Label("\(store.telemetry.battPct)%", systemImage: store.telemetry.battExternal ? "powerplug" : "battery.75percent")
                    .foregroundStyle(.secondary)
            }
            EnergyPicker(store: store).pickerStyle(.menu)
            SoundPicker(sound: store.sound)
            Divider()
            Button("打开控制中心…") { statusBar?.openMainWindow() }.frame(maxWidth: .infinity)
        }.padding(18).frame(width: 320, height: 224)
    }
}
