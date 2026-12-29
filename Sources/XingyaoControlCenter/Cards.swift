import SwiftUI
import AppKit
import XYDSP
import Foundation

// MARK: - Press feedback

struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Reusable controls

struct Chip<Value: Equatable>: View {
    let title: String
    let value: Value?
    let current: Value
    let tint: Color
    let action: () -> Void

    init(title: String, value: Value?, current: Value, tint: Color = XYTheme.amber, action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.current = current
        self.tint = tint
        self.action = action
    }

    var body: some View {
        let active = value == current
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? tint : XYTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 32)
                .padding(.horizontal, 6)
                .background(active ? tint.opacity(0.18) : XYTheme.controlFill,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(active ? tint.opacity(0.55) : XYTheme.controlStroke, lineWidth: 1)
                )
        }
        .buttonStyle(TilePressStyle())
    }
}

/// Horizontal action button for toolbars and footers.
struct ActionTile: View {
    let icon: String
    let title: String
    var tint: Color = XYTheme.amber
    var enabled: Bool = true
    var prominent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(enabled ? (prominent ? XYTheme.textPrimary : tint) : XYTheme.textTertiary)
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, 8)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                if prominent {
                    shape.fill(LinearGradient(colors: [tint.opacity(0.40), tint.opacity(0.18)],
                                              startPoint: .top, endPoint: .bottom))
                } else {
                    shape.fill(XYTheme.controlFillStrong)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(prominent ? tint.opacity(0.58) : XYTheme.controlStroke, lineWidth: 1)
            )
        }
        .buttonStyle(TilePressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.42)
    }
}

/// Vertical feature tile for dashboard / popover quick actions.
struct QuickActionTile: View {
    let icon: String
    let title: String
    var caption: String = ""
    var tint: Color = XYTheme.amber
    var active: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(active ? 0.30 : 0.16))
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(tint)
                }
                VStack(spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(XYTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if !caption.isEmpty {
                        Text(caption)
                            .font(.system(size: 9.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 66)
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(
                LinearGradient(colors: [active ? XYTheme.tileFillTopActive : XYTheme.tileFillTop,
                                        active ? XYTheme.tileFillBottomActive : XYTheme.tileFillBottom],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.55) : XYTheme.controlStroke, lineWidth: 1)
            )
        }
        .buttonStyle(TilePressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.42)
    }
}

struct SettingRow<Content: View>: View {
    let label: String
    var hint: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(XYTheme.textSecondary)
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 10.5))
                        .foregroundStyle(XYTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            content
        }
    }
}

// MARK: - Power & Performance

struct PowerCard: View {
    @ObservedObject var store: TelemetryStore
    private var t: Telemetry { store.telemetry }
    private var selectedEpp: String {
        let mode = t.cppcMode.hasPrefix("epp ") ? t.cppcMode : "auto"
        return ["auto", "epp 0", "epp 128", "epp 192", "epp 224"].contains(mode) ? mode : "auto"
    }
    private var boostValue: String? { ControlBridge.read("cppc-boost") }
    private var gfxoffValue: String? { ControlBridge.read("gfxoff") }
    private var idleCstateValue: String { ControlBridge.read("idle-cstate") ?? "auto" }
    private var selectedGpuCap: String {
        let cap = t.gpuCap.isEmpty ? "auto" : t.gpuCap
        return ["auto", "eco", "silent", "max"].contains(cap) ? cap : "auto"
    }

    var body: some View {
        VStack(spacing: 16) {
            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "bolt.fill", title: "性能预设",
                               subtitle: "一键切换整机的功耗与性能取向", tint: XYTheme.amber)
                    HStack(spacing: 10) {
                        QuickActionTile(icon: "leaf.fill", title: "超级续航", caption: "低功耗 · 60 Hz",
                                        tint: XYTheme.mint) { store.applyPreset("eco") }
                        QuickActionTile(icon: "dial.medium.fill", title: "智能均衡", caption: "日常推荐 · 120 Hz",
                                        tint: XYTheme.amber) { store.applyPreset("balanced") }
                        QuickActionTile(icon: "flame.fill", title: "满血性能", caption: "EPP 0 · 解除封顶",
                                        tint: XYTheme.coral) { store.applyPreset("perf") }
                        QuickActionTile(icon: "arrow.counterclockwise", title: "恢复原厂", caption: "清除自定义策略",
                                        tint: XYTheme.slate) { store.applyPreset("original") }
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "cpu", title: "CPPC 能效与睿频",
                               subtitle: "EPP 越低越偏向性能，越高越省电",
                               status: "当前 EPP \(t.epp >= 0 ? "\(t.epp)" : "—")", tint: XYTheme.sky)
                    SettingRow(label: "CPPC 偏好（EPP）", hint: "自动模式遵循系统策略") {
                        HStack(spacing: 8) {
                            Chip(title: "自动", value: "auto", current: selectedEpp, tint: XYTheme.sky) {
                                store.write("cppc-mode", "auto", "CPPC 自动")
                            }
                            Chip(title: "性能 0", value: "epp 0", current: selectedEpp, tint: XYTheme.sky) {
                                store.write("cppc-mode", "epp 0", "EPP 0")
                            }
                            Chip(title: "均衡 128", value: "epp 128", current: selectedEpp, tint: XYTheme.sky) {
                                store.write("cppc-mode", "epp 128", "EPP 128")
                            }
                            Chip(title: "节能 192", value: "epp 192", current: selectedEpp, tint: XYTheme.sky) {
                                store.write("cppc-mode", "epp 192", "EPP 192")
                            }
                            Chip(title: "极致省电 224", value: "epp 224", current: selectedEpp, tint: XYTheme.sky) {
                                store.write("cppc-mode", "epp 224", "EPP 224")
                            }
                        }
                    }
                    Hairline()
                    SettingRow(label: "GPU 硬件中断 · MSI") {
                        HStack {
                            ForEach(["1", "0"], id: \.self) { value in
                                Chip(title: value == "1" ? "开启" : "关闭", value: value, current: ControlBridge.read("irq-fence")) {
                                    store.write("irq-fence", value, "已提交 MSI 设置")
                                }
                            }
                        }
                    }
                    SettingRow(label: "CPU 睿频与 GFXOFF") {
                        HStack(spacing: 8) {
                            Chip(title: "睿频开启", value: "1", current: boostValue, tint: XYTheme.amber) {
                                store.write("cppc-boost", "1", "CPU 睿频开启")
                            }
                            Chip(title: "睿频关闭", value: "0", current: boostValue, tint: XYTheme.amber) {
                                store.write("cppc-boost", "0", "CPU 睿频关闭")
                            }
                            Chip(title: "GFXOFF 开启", value: "1", current: gfxoffValue, tint: XYTheme.amber) {
                                store.write("gfxoff", "1", "GFXOFF 开启")
                            }
                        }
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "speedometer", title: "GPU 上限与空闲状态",
                               subtitle: "频率上限在开机保护期结束后生效",
                               status: "\(t.gfxClk) / \(t.effectiveGpuCap) MHz", tint: XYTheme.violet)
                    SettingRow(label: "GPU 频率上限") {
                        HStack(spacing: 8) {
                            Chip(title: "自动", value: "auto", current: selectedGpuCap, tint: XYTheme.violet) {
                                store.write("gpu-cap", "auto", "GPU 自动")
                            }
                            Chip(title: "均衡 1200 MHz", value: "eco", current: selectedGpuCap, tint: XYTheme.violet) {
                                store.write("gpu-cap", "eco", "GPU ≤1200 MHz")
                            }
                            Chip(title: "静音 800 MHz", value: "silent", current: selectedGpuCap, tint: XYTheme.violet) {
                                store.write("gpu-cap", "silent", "GPU 800 MHz")
                            }
                            Chip(title: "满血 2700 MHz", value: "max", current: selectedGpuCap, tint: XYTheme.violet) {
                                store.write("gpu-cap", "max", "GPU 解除封顶")
                            }
                        }
                    }
                    Hairline()
                    SettingRow(label: "空闲 C-state", hint: "S0i3 未武装，仅运行时生效") {
                        HStack(spacing: 8) {
                            Chip(title: "自动", value: "auto", current: idleCstateValue, tint: XYTheme.violet) {
                                store.write("idle-cstate", "auto", "C-state 自动")
                            }
                            Chip(title: "C1", value: "0", current: "\(t.idleCstate)", tint: XYTheme.violet) {
                                store.write("idle-cstate", "0", "C-state C1")
                            }
                            Chip(title: "C2 / CC6", value: "3", current: "\(t.idleCstate)", tint: XYTheme.violet) {
                                store.write("idle-cstate", "3", "C-state C2/CC6")
                            }
                        }
                    }
                    Hairline()
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("实时功耗")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(XYTheme.textTertiary)
                            Text(String(format: "%.1f W", t.liveWatts))
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(XYTheme.amber)
                        }
                        Sparkline(samples: store.powerHistory, tint: XYTheme.amber, maxValue: 25)
                            .frame(height: 34)
                    }
                }
            }

            chargeLimitCard
        }
    }

    // MARK: Charge limit

    private var chargeSelected: Int {
        t.chargeLimit == 80 ? 80 : (t.chargeLimit == 0 ? 0 : -1)
    }

    private var chargeBadge: String {
        if !t.chargeStatusAvailable { return "未启用" }
        if !t.chargeLimitWritable { return t.chargeEnabled == 1 ? "只读 · 已启用" : "只读" }
        switch t.chargeLimit {
        case 80: return "上限 80%"
        case 0: return "充满 100%"
        case -1: return "其他策略"
        default: return "状态未知"
        }
    }

    private var chargeTint: Color {
        if !t.chargeStatusAvailable { return XYTheme.slate }
        if !t.chargeLimitWritable { return XYTheme.amber }
        switch t.chargeLimit {
        case 80: return XYTheme.mint
        case 0: return XYTheme.amber
        default: return XYTheme.coral
        }
    }

    private var chargeDetail: String {
        if !t.chargeStatusAvailable { return "" }
        if !t.chargeLimitWritable { return "接口已注册，但未开启写入（缺 -xychargewrite）。" }
        switch t.chargeLimit {
        case 80: return "已启用 80% 充电上限（charge_below \(t.chargeBelow) · discharge_above \(t.chargeDischargeAbove)），充满到 80% 后停止充电。"
        case 0: return "未限制充电，允许充至 100%。"
        case -1: return "检测到其他已启用策略（charge_below \(t.chargeBelow) · discharge_above \(t.chargeDischargeAbove)），不在驱动允许的 0/80 写入范围内。"
        default: return "接口已注册，但当前策略无法识别。"
        }
    }

    private var chargeLimitCard: some View {
        SurfaceCard {
            VStack(spacing: 14) {
                CardHeader(icon: "battery.75percent",
                           title: "电池充电上限",
                           subtitle: "80% 上限可减缓长期插电老化 · PanelBridge PMC2",
                           status: chargeBadge,
                           tint: chargeTint)
                if !t.chargeStatusAvailable {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(XYTheme.textTertiary)
                        Text("当前 boot-args 未包含 -xychargeprobe -xychargewrite，PanelBridge 没有注册充电控制接口，因此这里暂时只能显示未启用。需要先加入这两个启动参数并重启一次，重启后即可在此设置 80% 上限或恢复 100%。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(XYTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chargeDetail)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XYTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("当前状态：\(t.chargeStatusRaw.isEmpty ? "—" : t.chargeStatusRaw)")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Chip(title: "限制 80%", value: 80, current: chargeSelected, tint: XYTheme.mint) {
                            store.setChargeLimit(80)
                        }
                        .disabled(!t.chargeLimitWritable || t.chargeLimit == 80)
                        .opacity(t.chargeLimitWritable ? 1 : 0.45)
                        Chip(title: "恢复 100%", value: 0, current: chargeSelected, tint: XYTheme.amber) {
                            store.setChargeLimit(0)
                        }
                        .disabled(!t.chargeLimitWritable || t.chargeLimit == 0)
                        .opacity(t.chargeLimitWritable ? 1 : 0.45)
                    }
                    Text(t.chargeLimitWritable
                         ? "写入需要管理员授权；驱动仅接受 0 或 80，写入后会回读 debug.xingyao_charge_status 校验，失败会尝试恢复原策略。"
                         : "当前只有只读状态（缺 -xychargewrite），写入按钮已禁用。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(XYTheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

// MARK: - Display & Scanout

struct DisplayCard: View {
    @State private var panelValue: Double = 0
    @ObservedObject var store: TelemetryStore
    private var t: Telemetry { store.telemetry }

    var body: some View {
        VStack(spacing: 16) {
            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "display", title: "屏幕与刷新率",
                               subtitle: "SDC4203 OLED · 原生 \(t.displayW)×\(t.displayH)",
                               status: "\(Int(t.displayHz)) Hz", tint: XYTheme.sky)
                    SettingRow(label: "自适应刷新率 DRR") {
                        Toggle("自动调节", isOn: Binding(get: { store.drrRequest ?? (t.drrOn == true) }, set: { enabled in
                            store.requestDRR(enabled)
                        })).toggleStyle(.switch).disabled(t.drrOn == nil || store.drrRequest != nil)
                    }
                    Text(store.drrRequest != nil ? "正在应用，等待驱动确认…" : (t.drrOn == nil ? "驱动未提供 DRR 接口" : t.drrDetail))
                        .font(.caption).foregroundStyle(XYTheme.textSecondary)
                    SettingRow(label: "硬件 Gamma") {
                        Button("提亮暗部") { store.run("已验证硬件曲线") { try ControlBridge.hardwareGamma(true) } }
                        Button("恢复线性") { store.run("已恢复线性曲线") { try ControlBridge.hardwareGamma(false) } }
                    }.disabled(!t.gammaReady)
                    Text(t.gammaDetail).font(.caption).foregroundStyle(XYTheme.textSecondary)
                    SettingRow(label: "OLED 亮度") {
                        Slider(value: Binding(get: {
                            panelValue > 0 ? panelValue : sqrt(max(0.0001,Double(t.auxBrightnessMNits - 2000)/405376))
                        }, set: { value in
                            panelValue = value
                            if XYPanel(Int32(max(1, (value*value*1024).rounded()))) != 0 { store.say("亮度写入失败") }
                        }), in: 0.03...1, onEditingChanged: { editing in
                            if !editing { store.refresh(); DispatchQueue.main.asyncAfter(deadline: .now()+0.4) { panelValue = 0 } }
                        }).frame(width: 245)
                    }
                    HStack(spacing: 8) {
                        Chip(title: "120 Hz 高刷", value: 120.0, current: round(t.displayHz / 10) * 10, tint: XYTheme.sky) {
                            setHz(120)
                        }
                        Chip(title: "60 Hz 省电", value: 60.0, current: round(t.displayHz / 10) * 10, tint: XYTheme.sky) {
                            setHz(60)
                        }
                    }
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(XYTheme.textTertiary)
                        Text("60 Hz 为系统模式请求，OLED 物理刷新率仍由面板决定；AUX 亮度 \(t.auxBrightnessMNits > 0 ? "\(t.auxBrightnessMNits / 1000) nits" : "由系统管理")，EDID 已挂接：\(t.panelEDID ? "是" : "否")。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(XYTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "sparkles", title: "送显模式与色彩",
                               subtitle: "SSE 稳定输出 · 零拷贝仅单次验证",
                               status: badgeText, tint: scanoutTint)
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(scanoutTint.opacity(0.16))
                            Image(systemName: scanoutIcon)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(scanoutTint)
                        }
                        .frame(width: 32, height: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scanoutTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(XYTheme.textPrimary)
                            Text(scanoutDetail)
                                .font(.system(size: 10.5))
                                .foregroundStyle(XYTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(t.iopOk)")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(XYTheme.textPrimary)
                            Text("送显帧")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(XYTheme.textTertiary)
                        }
                    }
                    .padding(12)
                    .background(scanoutTint.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(scanoutTint.opacity(0.18), lineWidth: 1)
                    )

                    HStack(spacing: 10) {
                        QuickActionTile(icon: "bolt.slash.fill",
                                        title: "永久零拷贝",
                                        caption: t.zcPermanent ? "已启用 · 点击停用" : "登录后自动启用",
                            tint: XYTheme.sky, enabled: t.zcPermanent || (t.zcEnabled == 0 && t.zcFaults == 0)) {
                            let enable = !t.zcPermanent
                            store.run(enable ? "已请求持续零拷贝" : "已恢复 SSE") { try ControlBridge.setPersistentZeroCopy(enable) }
                        }
                        QuickActionTile(icon: "timer", title: "零拷贝验证",
                                        caption: "单次最长 90 秒",
                                        tint: XYTheme.sky, enabled: t.zcEnabled == 0) {
                            runZeroCopyCheck()
                        }
                        QuickActionTile(icon: "arrow.uturn.backward.circle.fill", title: "立即回退 SSE",
                                        caption: t.zcEnabled == 1 ? "切回稳定送显" : "当前已是 SSE",
                                        tint: XYTheme.mint, enabled: t.zcEnabled == 1) {
                            fallbackToSSE()
                        }
                        QuickActionTile(icon: ControlBridge.iccInstalled ? "checkmark.seal.fill" : "paintbrush.fill",
                                        title: "SDR 参考 ICC",
                                        caption: ControlBridge.iccInstalled ? "已安装 · 点按移除" : "安装到 ColorSync",
                                        tint: XYTheme.violet, active: ControlBridge.iccInstalled) {
                            toggleICC()
                        }
                    }

                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(XYTheme.amber.opacity(0.85))
                        Text("持续模式在桌面稳定后接管。检测到页表异常或 GPU 挂起时尝试回退 SSE。旧版曾出现灰屏，系统硬锁时软件保护可能失效。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(XYTheme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: Scanout copy

    private var scanoutTint: Color {
        if t.zcFaults > 0 { return XYTheme.coral }
        if t.zcEnabled == 1 { return XYTheme.sky }
        return XYTheme.mint
    }

    private var scanoutIcon: String {
        if t.zcFaults > 0 { return "exclamationmark.triangle.fill" }
        if t.zcEnabled == 1 { return "timer" }
        return "checkmark.circle.fill"
    }

    private var badgeText: String {
        if t.zcFaults > 0 { return "异常 \(t.zcFaults)" }
        if t.zcPermanent { return "持续模式" }
        if t.zcEnabled == 1 { return "限时验证" }
        return "SSE 稳定"
    }

    private var scanoutTitle: String {
        if t.zcFaults > 0 { return "零拷贝出现异常" }
        if t.zcPermanent { return "持续零拷贝" }
        if t.zcEnabled == 1 { return "零拷贝验证进行中" }
        return "SSE 送显稳定"
    }

    private var scanoutDetail: String {
        if t.zcFaults > 0 { return "已记录 \(t.zcFaults) 次页表异常；建议立即回退 SSE 送显。" }
        if t.zcPermanent { return "累计翻页 \(t.zcFlips) 次" }
        if t.zcEnabled == 1 { return "单次最长 90 秒，到期或异常时自动回退 SSE · 当前 \(t.zcFlips) 帧。" }
        return "送显帧计数持续增长，SSE 输出稳定 · 0 故障记录。"
    }

    // MARK: Actions

    private func setHz(_ hz: Double) {
        if ControlBridge.setRefreshRate(hz) {
            store.say("已请求 \(Int(hz)) Hz，请确认面板实际刷新率")
            store.refresh()
        } else {
            store.say("未找到同 HiDPI 分辨率的 \(Int(hz)) Hz 模式")
        }
    }

    private func runZeroCopyCheck() {
        store.confirm("启动零拷贝验证",
                      "零拷贝将临时接管送显，单次最长 90 秒；到期或检测到异常时会自动切回 SSE。R10 上曾出现灰画面或硬锁，请先保存工作。确定继续？") {
            store.run("零拷贝验证已启动（最长 90 秒）") { try ControlBridge.trialZeroCopy(from: nil) }
        }
    }

    private func fallbackToSSE() {
        if t.zcPermanent {
            store.run("永久零拷贝已关闭，已回退 SSE") { try ControlBridge.setPersistentZeroCopy(false) }
        } else {
            store.run("已回退 SSE 送显") { try ControlBridge.stopZeroCopy(from: nil) }
        }
    }

    private func toggleICC() {
        do {
            try ControlBridge.setICC(!ControlBridge.iccInstalled)
            store.say(ControlBridge.iccInstalled ? "ICC 已移除" : "已安装参考 ICC，请在显示器设置中手动选用")
        } catch {
            store.say(error.localizedDescription)
        }
    }

}

// MARK: - Connectivity

struct ConnectivityCard: View {
    @ObservedObject var store: TelemetryStore
    private var t: Telemetry { store.telemetry }

    var body: some View {
        SurfaceCard {
            VStack(spacing: 14) {
                CardHeader(icon: "wifi", title: "Wi-Fi 与无线策略",
                           subtitle: "en0 实时链路 · 当前信道 \(t.wifiChannel)",
                           status: t.wifiUp ? "\(t.wifiTxMbps) Mbps · \(t.wifiRssi) dBm" : "未连接",
                           tint: XYTheme.mint)

                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(XYTheme.mint.opacity(0.16))
                        Image(systemName: t.wifiUp ? "wifi" : "wifi.slash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(t.wifiUp ? XYTheme.mint : XYTheme.coral)
                    }
                    .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.wifiUp ? "Wi-Fi 已连接" : "Wi-Fi 未连接")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(XYTheme.textPrimary)
                        Text("发送速率 \(t.wifiTxMbps) Mbps · 信号 \(t.wifiRssi) dBm · 信道 \(t.wifiChannel)")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    StatusPill(text: "awdl0 \(t.awdlUp ? "UP" : "DOWN")",
                               icon: t.awdlUp ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash",
                               tint: t.awdlUp ? XYTheme.mint : XYTheme.slate)
                }
                .padding(12)
                .background(XYTheme.insetFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(XYTheme.insetStroke, lineWidth: 1)
                )

                SettingRow(label: "xy101-wifi 信号策略", hint: "优先于底层 awdl") {
                    HStack(spacing: 8) {
                        Chip(title: "speed · 关闭 AWDL", value: "speed", current: t.xyWifi, tint: XYTheme.mint) {
                            store.write("xy101-wifi", "speed", "Wi-Fi speed 策略")
                        }
                        Chip(title: "sharing · 允许共享", value: "sharing", current: t.xyWifi, tint: XYTheme.mint) {
                            store.write("xy101-wifi", "sharing", "Wi-Fi sharing 策略")
                        }
                        Chip(title: "auto · 自动", value: "auto", current: t.xyWifi, tint: XYTheme.mint) {
                            store.write("xy101-wifi", "auto", "Wi-Fi auto 策略")
                        }
                    }
                }
                Hairline()
                SettingRow(label: "底层 awdl 策略", hint: "仅当 xy101-wifi=auto 时由服务接管") {
                    HStack(spacing: 8) {
                        Chip(title: "自动", value: "auto", current: t.awdlPolicy, tint: XYTheme.sky) {
                            store.write("awdl", "auto", "awdl 自动")
                        }
                        Chip(title: "强制开启", value: "on", current: t.awdlPolicy, tint: XYTheme.sky) {
                            store.write("awdl", "on", "awdl 开启")
                        }
                        Chip(title: "强制关闭", value: "off", current: t.awdlPolicy, tint: XYTheme.sky) {
                            store.write("awdl", "off", "awdl 关闭")
                        }
                    }
                }
                Hairline()
                HStack(spacing: 10) {
                    ActionTile(icon: "gauge.with.needle", title: "Wi-Fi 测速", tint: XYTheme.mint) {
                        if !ControlBridge.openHelper("WiFi-Test.command") { store.say("未找到 WiFi-Test.command") }
                    }
                    ActionTile(icon: "wrench.and.screwdriver.fill", title: "修复 Wi-Fi", tint: XYTheme.amber) {
                        store.write("repair", "repair-wifi \(Int(Date().timeIntervalSince1970))", "Wi-Fi 修复请求")
                    }
                }
            }
        }
    }
}

// MARK: - Media

struct MediaCard: View {
    @ObservedObject var store: TelemetryStore
    private var t: Telemetry { store.telemetry }
    private var selectedVcn: String {
        let mode = ControlBridge.read("vcn") ?? "full"
        return ["full", "decode", "off"].contains(mode) ? mode : "full"
    }

    var body: some View {
        VStack(spacing: 16) {
            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "film.stack.fill", title: "视频硬解 VCN 4.0.2",
                               subtitle: "硬件解码与媒体引擎状态",
                               status: t.vcnUp == 1 ? "已就绪" : "未拉起",
                               tint: XYTheme.violet)
                    HStack(spacing: 10) {
                        MetricCell(label: "VCN 状态", value: t.vcnUp == 1 ? "已就绪" : "未拉起",
                                   tint: t.vcnUp == 1 ? XYTheme.mint : XYTheme.coral)
                        MetricCell(label: "AV1 能力", value: t.vcnAv1Cap == 1 ? "已开放" : "未开放",
                                   tint: t.vcnAv1Cap == 1 ? XYTheme.mint : XYTheme.amber)
                        MetricCell(label: "HEVC board-id", value: "\(t.vcnHevcBoardId)")
                        MetricCell(label: "MMHUB Fault", value: t.mmvmFault,
                                   tint: t.mmvmFault == "0x0" ? XYTheme.mint : XYTheme.coral)
                    }
                    HStack(spacing: 10) {
                        MetricCell(label: "提交次数", value: "\(t.vcnSubmits)")
                        MetricCell(label: "卡死计数", value: "\(t.vcnStuck)",
                                   tint: t.vcnStuck == 0 ? XYTheme.mint : XYTheme.coral)
                        MetricCell(label: "丢失 Fence", value: "\(t.vcnLostFences)",
                                   tint: t.vcnLostFences == 0 ? XYTheme.mint : XYTheme.coral)
                        MetricCell(label: "模式生效范围", value: "仅新会话")
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "slider.horizontal.3", title: "工作模式",
                               subtitle: "切换 VCN 的启用范围，修改后仅影响新启动的媒体会话",
                               tint: XYTheme.violet)
                    HStack(spacing: 8) {
                        Chip(title: "完整启用", value: "full", current: selectedVcn, tint: XYTheme.violet) {
                            store.write("vcn", "full", "VCN 完整启用")
                        }
                        Chip(title: "仅硬解", value: "decode", current: selectedVcn, tint: XYTheme.violet) {
                            store.write("vcn", "decode", "VCN 仅硬解")
                        }
                        Chip(title: "暂停（软解）", value: "off", current: selectedVcn, tint: XYTheme.violet) {
                            store.write("vcn", "off", "VCN 已暂停")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Health

struct HealthCard: View {
    @ObservedObject var store: TelemetryStore
    private var okCount: Int { store.healthItems.filter { $0.level == .ok }.count }

    var body: some View {
        SurfaceCard {
            VStack(spacing: 14) {
                CardHeader(icon: "heart.text.square.fill", title: "驱动体检",
                           subtitle: "GPU 内核、送显、VCN、CPPC 与网络的实时检查",
                           status: "\(okCount)/\(store.healthItems.count) 正常",
                           tint: store.worstLevel == .ok ? XYTheme.mint : store.worstLevel.color)
                VStack(spacing: 0) {
                    ForEach(Array(store.healthItems.enumerated()), id: \.element.id) { idx, item in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: item.level.symbol)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(item.level.color)
                                .frame(width: 22, height: 22)
                                .background(item.level.color.opacity(0.13), in: Circle())
                            Text(item.text)
                                .font(.system(size: 12))
                                .foregroundStyle(XYTheme.textPrimary.opacity(0.86))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 9)
                        if idx < store.healthItems.count - 1 { Hairline() }
                    }
                }
                HStack(spacing: 10) {
                    ActionTile(icon: "doc.text.magnifyingglass", title: "生成健康报告", tint: XYTheme.slate) {
                        if !ControlBridge.openHelper("Health.command") { store.say("未找到 Health.command") }
                    }
                    ActionTile(icon: "arrow.clockwise", title: "立即刷新", tint: XYTheme.sky) {
                        store.refresh()
                    }
                }
            }
        }
    }
}

// MARK: - Settings

struct SettingsCard: View {
    @ObservedObject var store: TelemetryStore
    let statusBar: StatusBarController?

    var body: some View {
        VStack(spacing: 16) {
            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "menubar.rectangle", title: "Finder 栏显示",
                               subtitle: "选择顶部菜单栏实时读数的样式", tint: XYTheme.amber)
                    HStack(spacing: 8) {
                        ForEach(StatusBarStyle.allCases) { st in
                            Chip(title: styleTitle(st), value: st, current: store.style, tint: XYTheme.amber) {
                                store.style = st
                            }
                        }
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: store.ctlWritable ? "lock.open.fill" : "lock.fill",
                               title: "策略写入权限",
                               subtitle: "/Users/Shared/gpu/ctl",
                               status: store.ctlWritable ? "免密已开启 · 777" : "755 · 需管理员授权",
                               tint: store.ctlWritable ? XYTheme.mint : XYTheme.amber)
                    HStack(alignment: .center, spacing: 14) {
                        Text(store.ctlWritable
                             ? "当前权限为 777：手动切换单个策略不再弹出管理员密码；「性能预设」仍会申请一次管理员授权，并在 service.sh 校验期间临时恢复 755，成功后再还原 777。"
                             : "当前权限为 755：手动切换单个策略需要管理员授权；「性能预设」一次授权即可完成 service.sh 与各策略文件写入。开启免密会改为 777，便于连续调整，但本机任意进程都可写入这些策略文件。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XYTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        ActionTile(icon: store.ctlWritable ? "lock.fill" : "lock.open.fill",
                                   title: store.ctlWritable ? "恢复 755" : "开启免密写入",
                                   tint: store.ctlWritable ? XYTheme.mint : XYTheme.amber,
                                   prominent: !store.ctlWritable) {
                            togglePasswordless()
                        }
                        .frame(width: 156)
                    }
                }
            }

            SurfaceCard {
                VStack(spacing: 14) {
                    CardHeader(icon: "wrench.and.screwdriver.fill", title: "工具与关于",
                               subtitle: "诊断脚本、菜单栏交互与版本信息", tint: XYTheme.sky)
                    HStack(spacing: 10) {
                        ActionTile(icon: "macwindow", title: "隐藏主界面", tint: XYTheme.sky) {
                            statusBar?.closeMainWindow()
                        }
                        ActionTile(icon: "doc.text.magnifyingglass", title: "健康报告", tint: XYTheme.slate) {
                            if !ControlBridge.openHelper("Health.command") { store.say("未找到 Health.command") }
                        }
                        ActionTile(icon: "gauge.with.needle", title: "Wi-Fi 测速", tint: XYTheme.slate) {
                            if !ControlBridge.openHelper("WiFi-Test.command") { store.say("未找到 WiFi-Test.command") }
                        }
                        ActionTile(icon: "power", title: "退出控制中心", tint: XYTheme.coral) {
                            NSApp.terminate(nil)
                        }
                    }
                    Hairline()
                    HStack(alignment: .top, spacing: 8) {
                        BrandMark(size: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("星耀 14 控制中心 · R10.1")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(XYTheme.textSecondary)
                            Text("左键点击菜单栏图标打开快速面板；右键可打开主界面或退出。遥测数据每 2 秒在后台采样。")
                                .font(.system(size: 10.5))
                                .foregroundStyle(XYTheme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func styleTitle(_ s: StatusBarStyle) -> String {
        switch s {
        case .powerBattery: return "功率 + 电量"
        case .powerTemp: return "功率 + 温度"
        case .powerGpu: return "功率 + 频率"
        case .powerOnly: return "仅功率"
        case .iconOnly: return "仅图标"
        }
    }

    private func togglePasswordless() {
        if store.ctlWritable {
            store.confirm("恢复 ctl 权限", "恢复 /Users/Shared/gpu/ctl 为 755？之后每次切换策略都需要管理员授权。") {
                store.run("已恢复 755 权限") { try ControlBridge.restoreCtlPermissions(from: nil) }
            }
        } else {
            store.confirm("开启免密写入", "将 /Users/Shared/gpu/ctl 设为 777（与无界上游一致）。之后手动修改单条策略不再询问密码，但本机任意进程都可写入这些策略文件；「性能预设」仍会申请一次管理员授权，并在校验时临时恢复 755。确定继续？") {
                store.run("免密写入已开启") { try ControlBridge.enablePasswordlessCtl(from: nil) }
            }
        }
    }
}

// MARK: - Popover footer

struct FooterBar: View {
    @ObservedObject var store: TelemetryStore
    let statusBar: StatusBarController?

    var body: some View {
        HStack(spacing: 8) {
            ActionTile(icon: "macwindow", title: "打开主界面", tint: XYTheme.sky, prominent: true) {
                statusBar?.openMainWindow()
            }
            ActionTile(icon: store.ctlWritable ? "lock.open.fill" : "lock.fill",
                       title: store.ctlWritable ? "免密已开" : "免密写入",
                       tint: store.ctlWritable ? XYTheme.mint : XYTheme.amber) {
                if store.ctlWritable {
                    store.confirm("恢复 ctl 权限", "恢复 /Users/Shared/gpu/ctl 为 755？") {
                        store.run("已恢复 755 权限") { try ControlBridge.restoreCtlPermissions(from: nil) }
                    }
                } else {
                    store.confirm("开启免密写入", "将 /Users/Shared/gpu/ctl 设为 777（同无界上游）。单条策略可直接写入，但本机任意进程都可修改；「性能预设」仍会申请一次管理员授权并在校验时临时恢复 755。继续？") {
                        store.run("免密写入已开启") { try ControlBridge.enablePasswordlessCtl(from: nil) }
                    }
                }
            }
            ActionTile(icon: "power", title: "退出", tint: XYTheme.coral) {
                NSApp.terminate(nil)
            }
        }
    }
}
