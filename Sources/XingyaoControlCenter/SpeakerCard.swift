import SwiftUI

// MARK: - Refined local surfaces (audio card only; other cards unchanged)
//
// Design intent (user feedback: fewer big filled color blocks / harsh
// rectangles): native macOS System Settings aesthetic. Cards are large-radius
// system-colored surfaces with a 0.5pt hairline border and a soft shadow;
// accent color appears only in small doses (selected-segment text, slider
// fill, the 28pt icon tint at ~12% opacity). Grouping is done with small-caps
// section labels and inset hairlines, not background fills.

/// Card surface: control-background fill, 0.5pt adaptive hairline, soft shadow.
private struct AudioSurfaceCard<Content: View>: View {
    @ViewBuilder var content: Content

    private var borderColor: Color {
        Color(nsColor: XYTheme.adaptiveNSColor(light: NSColor(white: 0, alpha: 0.06),
                                               dark: NSColor(white: 1, alpha: 0.08)))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(shape.strokeBorder(borderColor, lineWidth: 0.5))
            .shadow(color: Color.black.opacity(0.06), radius: 10, y: 3)
    }
}

/// Card header: small SF Symbol in a 28pt circle (~12% accent), title/subtitle
/// typography, plain status text on the right (no pill fill).
private struct AudioCardHeader: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var status: String = ""
    var tint: Color = XYTheme.amber

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle().fill(tint.opacity(0.12))
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(XYTheme.textPrimary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(XYTheme.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}

/// Small-caps gray section label used between parameter groups.
private struct AudioSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.1)
            .textCase(.uppercase)
            .foregroundStyle(XYTheme.textSecondary)
    }
}

/// Evidence / provenance tag (e.g. "参数有据 · 算法近似").
private struct AudioEvidenceTag: View {
    let text: String
    var tint: Color = XYTheme.amber

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.12), in: Capsule())
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// Small explanatory note below a block (source / guessed-semantics warning).
private struct AudioNote: View {
    let text: String
    var tint: Color = XYTheme.textSecondary

    init(_ text: String, tint: Color = XYTheme.textSecondary) {
        self.text = text
        self.tint = tint
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 0.5pt inset hairline separating rows/groups.
private struct AudioHairline: View {
    var inset: CGFloat = 16

    var body: some View {
        Rectangle()
            .fill(XYTheme.hairline)
            .frame(height: 0.5)
            .padding(.leading, inset)
    }
}

/// Thin custom slider: 3pt capsule track, accent fill, 14pt white knob with a
/// soft shadow, generous hit area. Drag (including tap-to-position) maps the
/// x location onto the range; the store clamps/binds as with the native slider.
private struct AudioThinSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var tint: Color = XYTheme.amber
    var enabled: Bool = true
    var accessibilityValueText: String = ""

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let span = range.upperBound - range.lowerBound
            let fraction = span > 0 ? CGFloat((value - range.lowerBound) / span) : 0
            let clampedFraction = min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.14))
                Capsule().fill(tint).frame(width: max(3, width * clampedFraction))
                Circle()
                    .fill(Color.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: Color.black.opacity(0.18), radius: 3, y: 1)
                    .offset(x: (width - 14) * clampedFraction)
            }
            .frame(height: 14)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard enabled, width > 0 else { return }
                        let x = min(width, max(0, gesture.location.x))
                        value = range.lowerBound + Double(x / width) * span
                    })
        }
        .frame(height: 20)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(accessibilityValueText)
    }
}

/// One parameter row: label left (13pt), slider in the middle, monospaced
/// tabular value right (12pt, secondary), 10pt vertical rhythm.
private struct AudioParamSliderRow: View {
    let label: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var tint: Color = XYTheme.amber

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                .frame(width: 116, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            AudioThinSlider(value: $value, range: range, tint: tint,
                            accessibilityValueText: valueText)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(label)
            Text(valueText)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(XYTheme.textSecondary)
                .frame(width: 74, alignment: .trailing)
                .lineLimit(1)
        }
        .padding(.vertical, 5)
    }
}

/// Toggle row: 13pt label left, native switch right. With `section: true` the
/// label renders as a small-caps section header instead (block header + switch).
private struct AudioParamToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    var section: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            if section {
                AudioSectionLabel(text: title)
            } else {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(XYTheme.textPrimary.opacity(0.92))
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .accessibilityLabel(title)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Speaker audio card

struct SpeakerCard: View {
    @ObservedObject var store: SpeakerController
    @State var tab = 0
    @State private var reset = false
    @State private var diagOpen = false
    @State private var pauseConfirm = false
    @State private var maintenanceMessage: String?
    init(store:SpeakerController,tab:Int=0) { self.store=store; _tab=State(initialValue:tab) }
    private var controlsEnabled: Bool { store.available && store.mode >= 0 }
    private var headerStatus: String { store.message }
    private var sourceText: String { store.mode < 0 ? "原声旁通" : (store.params == .factory(forMode: store.mode) ? "预设" : "自定义") }
    private var modeIndex: Int? { (0...3).contains(store.mode) ? store.mode : nil }

    private let modeNames = ["原声", "音乐", "电影", "游戏", "通话"]
    private let tabNames = ["音效", "均衡器", "空间", "动态", "设备与校准"]

    var body: some View {
        VStack(spacing: 20) {
            modeCard
            HStack(spacing: 4) {
                ForEach(0..<5,id:\.self) { i in
                    Button { tab = i } label: {
                        Text(tabNames[i])
                            .font(.system(size:12.5,weight:tab == i ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth:.infinity,minHeight:32)
                            .background(tab == i ? XYTheme.sky.opacity(0.18) : Color.clear,in:RoundedRectangle(cornerRadius:9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(tab == i ? .isSelected : [])
                }
            }.padding(4).background(XYTheme.insetFill,in:RoundedRectangle(cornerRadius:12))
            switch tab {
            case 1: eqCard
            case 2: spaceCard
            case 3: dynamicsCard
            case 4: deviceCard
            default: officialEffectsCard
            }
        }
    }

    // MARK: Mode + status

    private var modeCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                AudioCardHeader(icon: "waveform", title: "内置扬声器",
                                subtitle: "ALC256 · 双声道 · 48 kHz · 引擎 v\(store.hal?.version ?? "—")",
                                status: headerStatus, tint: XYTheme.amber)
                segmentedModeControl
                outputVolumeRow
                if let protection = store.protection {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange)
                        Text(protection).font(.system(size: 11.5)).foregroundStyle(Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 10) {
                    Text(store.failure ?? (store.mode < 0 ? "原声旁通：音效引擎不处理音频，系统输出仍可独立调节。" : "当前模式 · " + sourceText))
                        .font(.callout)
                        .foregroundStyle(store.failure == nil ? Color.secondary : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if store.mode >= 0 {
                        Button("切回原声") { store.select(-1) }
                            .disabled(!store.available)
                    }
                    Button("恢复本模式默认值") { reset = true }
                        .disabled(!controlsEnabled || sourceText == "预设")
                }.font(.callout)
                .confirmationDialog("恢复本模式的默认参数？",isPresented: $reset) {
                    Button("恢复默认值",role:.destructive) { store.reset() }
                }
                HStack(spacing: 6) {
                    AudioEvidenceTag(text: "参数：本机声学配置", tint: XYTheme.mint)
                    AudioEvidenceTag(text: "算法：本机近似", tint: XYTheme.amber)
                    Spacer(minLength: 4)
                    if store.enginePaused {
                        AudioEvidenceTag(text: "引擎已暂停", tint: XYTheme.coral)
                    } else if store.hal?.firLoaded == false {
                        AudioEvidenceTag(text: "FIR 未加载", tint: XYTheme.coral)
                    } else if store.hal?.firActive == true {
                        AudioEvidenceTag(text: "FIR 生效", tint: XYTheme.mint)
                    }
                }
            }
        }
    }

    /// Segmented pill mode selector: thin quaternary track, selected segment
    /// elevated with a material fill + subtle shadow and accent text.
    private var segmentedModeControl: some View {
        HStack(spacing: 2) {
            ForEach(-1..<4, id: \.self) { id in
                let active = store.mode == id
                Button {
                    store.select(id)
                } label: {
                    Text(modeNames[id + 1])
                        .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? XYTheme.amber : XYTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background {
                            if active {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: Color.black.opacity(0.10), radius: 3, y: 1)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!store.available)
                .opacity(!store.available ? 0.4 : 1)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.055),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(XYTheme.hairline, lineWidth: 0.5))
    }

    /// Real system output volume/mute of Speaker (Analog), independent of the
    /// effect mode. The virtual control device intentionally has no volume.
    private var outputVolumeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: store.outputMuted == true ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(store.outputAvailable ? XYTheme.sky : XYTheme.textTertiary)
                .frame(width: 18)
            Text("系统输出")
                .font(.system(size: 13))
                .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
            AudioThinSlider(value: Binding(get: { store.outputVolume ?? 0 },
                                           set: { store.setOutputVolume($0) }),
                            range: 0...1, tint: XYTheme.sky, enabled: store.outputAvailable,
                            accessibilityValueText: pct(store.outputVolume ?? 0))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("系统输出音量")
            Text(store.outputAvailable ? pct(store.outputVolume ?? 0) : "—")
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(XYTheme.textSecondary)
                .frame(width: 42, alignment: .trailing)
            Toggle("静音", isOn: Binding(get: { store.outputMuted ?? false },
                                         set: { store.setOutputMuted($0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .disabled(!store.outputAvailable)
                .accessibilityLabel("系统输出静音")
        }
        .padding(.vertical, 2)
        .opacity(store.outputAvailable ? 1 : 0.55)
    }

    // MARK: Core 5 output effects (top layer)

    private var officialEffectsCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 8) {
                AudioCardHeader(icon: "sparkles", title: "核心音效",
                                subtitle: "5 项常用声音增强 · 开关与主增益可直接调节",
                                tint: XYTheme.amber)
                AudioNote("高级参数、强度与分频在“空间”“动态”中；每项均标注参数依据与近似程度。")

                effectBlock(title: "低音增强", subtitle: "低音搁架 · 独立增益",
                            badge: "参数有据 · 算法近似", on: store.params.bassOn,
                            binding: boolBinding(\.bassOn), tint: XYTheme.amber,
                            note: "增益按模式取自本机配置；250 Hz / 0.707 oct 来自设备校准。低搁架为近似实现，部分补偿系数未建模。") {
                    slider("低音增益", \.bassGainDb, -12...15, text: db(store.params.bassGainDb))
                }

                AudioHairline()
                effectBlock(title: "智能响度", subtitle: "响度均衡 · 压缩器",
                            badge: "映射待验证", badgeTint: XYTheme.coral, on: store.params.compOn,
                            binding: boolBinding(\.compOn), tint: XYTheme.coral,
                            note: "按本机配置的压缩器开关与强度映射（电影/通话默认开启，音乐/游戏关闭）；精确曲线与时间常数尚未经原机测量。细项在“动态”。") {
                    slider("响度强度（压缩量）", \.compLevel, 0...2,
                           text: String(format: "%.2f ×", store.params.compLevel), tint: XYTheme.coral)
                }

                AudioHairline()
                effectBlock(title: "人声清晰度", subtitle: "低频修整 + 存在感补偿",
                            badge: "参数有据 · 算法近似", on: store.params.voiceOn,
                            binding: boolBinding(\.voiceOn), tint: XYTheme.amber,
                            note: "增益按模式取自本机配置；500–4000 Hz 来自设备校准。存在感中心、Q 与组合方式为本机近似。") {
                    slider("人声增益", \.voiceGainDb, -12...15, text: db(store.params.voiceGainDb))
                }

                AudioHairline()
                effectBlock(title: "虚拟环绕", subtitle: "扬声器空间扩展",
                            badge: "仅开关有据 · 非 HRTF", badgeTint: XYTheme.violet, on: store.params.surroundOn,
                            binding: boolBinding(\.surroundOn), tint: XYTheme.violet,
                            note: "本机配置：音乐/通话关，电影/游戏开。强度为应用内自定量（见“空间”）；当前为延迟串扰近似，不含 HRTF/3D 与多声道上混。") {
                    EmptyView()
                }

                AudioHairline()
                effectBlock(title: "高音增强", subtitle: "高音搁架 · 独立增益",
                            badge: "参数有据 · 频率近似", on: store.params.trebleOn,
                            binding: boolBinding(\.trebleOn), tint: XYTheme.amber,
                            note: "增益按模式取自本机配置（电影默认关闭）；8 kHz 与 Q 0.707 为本机默认，未在原配置中单独给出。") {
                    slider("高音增益", \.trebleGainDb, -12...15, text: db(store.params.trebleGainDb))
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: 10-band EQ + built-in presets

    private var currentPreset: EQPreset? {
        guard let m = modeIndex else { return nil }
        return BuiltInEQPresets.matching(mode: m, bands: store.params.eqBands)
    }

    private var presetSelection: Binding<String> {
        Binding(get: { currentPreset?.id ?? "" }, set: { id in
            guard let m = modeIndex, let p = BuiltInEQPresets.all.first(where: { $0.id == id && $0.mode == m }) else { return }
            store.edit { $0.eqBands = p.gains }
            store.flush()
        })
    }

    private var eqCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "equalizer.3.vertical", title: "十段均衡器",
                                subtitle: "31 Hz – 16 kHz · 内置 17 组场景预设 · Q=1.0 为本机默认",
                                tint: XYTheme.sky)
                HStack(spacing: 10) {
                    Text("场景预设").font(.system(size: 13)).foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                    Spacer(minLength: 8)
                    Picker("场景预设", selection: presetSelection) {
                        if currentPreset == nil {
                            Text("自定义（未匹配预设）").tag("")
                        }
                        ForEach(BuiltInEQPresets.presets(forMode: store.mode)) { p in
                            Text(p.label).tag(p.id)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 140, maxWidth: 230, alignment: .trailing)
                    .disabled(!controlsEnabled)
                }
                .padding(.top, 4)
                AudioNote("预设频点按相邻段映射到 10 段均衡器，未改动滤波器中心；选择预设只更新 10 段增益。")
                AudioHairline().padding(.vertical, 4)
                AudioParamToggleRow(title: "EQ 开关", isOn: boolBinding(\.eqOn))
                VStack(spacing: 2) {
                    ForEach(Array(AudioParams.eqCentersHz.enumerated()), id: \.offset) { index, center in
                        AudioParamSliderRow(
                            label: eqLabel(center),
                            valueText: db(eqValue(index)),
                            value: eqBinding(index),
                            range: -12...12,
                            tint: XYTheme.sky)
                    }
                }
                .disabled(!store.params.eqOn)
                .opacity(store.params.eqOn ? 1 : 0.4)
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Space: width / surround / reverb (approximate)

    private var spaceCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "waveform.path.ecg.rectangle",
                                title: "空间与混响（近似）",
                                subtitle: "本机配置主要记录开关；强度与分频为本机近似量", tint: XYTheme.violet)

                knobBlock(title: "声场宽度", on: store.params.widthOn,
                          binding: boolBinding(\.widthOn), tint: XYTheme.violet,
                          badge: "仅开关有据 · 强度自定",
                          note: "本机模式配置：关/开/开/关。配置只给出开关，没有强度与频率项；宽度量 0.5、200–4000 Hz 与三频段算法为本机近似。") {
                    slider("宽度量", \.widthAmount, 0...1,
                           text: pct(store.params.widthAmount), tint: XYTheme.violet)
                    slider("宽度下限", \.widthLowHz, 20...1000,
                           text: hz(store.params.widthLowHz), tint: XYTheme.violet)
                    slider("宽度上限", \.widthHighHz, 1000...12000,
                           text: hz(store.params.widthHighHz), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "虚拟环绕（扬声器）", on: store.params.surroundOn,
                          binding: boolBinding(\.surroundOn), tint: XYTheme.violet,
                          badge: "仅开关有据 · 非 HRTF",
                          note: "本机模式配置：关/开/开/关；多声道上混与耳机空间未实现，3D 数据库未使用。环绕量为应用自定量；24 样本延迟 + 0.6 串扰为本机近似，非 HRTF。") {
                    slider("环绕量", \.surroundAmount, 0...1,
                           text: pct(store.params.surroundAmount), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "混响", on: store.params.reverbOn,
                          binding: boolBinding(\.reverbOn), tint: XYTheme.violet,
                          badge: "开关/增益有据 · 滤波器近似",
                          note: "本机模式配置：关/开/开/关，增益 -10 dB（线性 0.316），滤波器编号 0 的脉冲响应未包含。Schroeder 网络、湿声 ×0.5 与线性映射为本机近似。") {
                    slider("混响量", \.reverbAmount, 0...1,
                           text: pct(store.params.reverbAmount), tint: XYTheme.violet)
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Dynamics (approximate)

    private var dynamicsCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "waveform.path.ecg", title: "动态处理（近似）",
                                subtitle: "参数取自本机声学配置；部分语义与时间常数尚未经原机测量", tint: XYTheme.coral)

                knobBlock(title: "压缩器 C1/C2（智能响度）", on: store.params.compOn,
                          binding: boolBinding(\.compOn), tint: XYTheme.coral,
                          badge: "语义待验证",
                          note: "Attack≈5 ms、Rate→压缩比映射、增益补偿、Level/2 与参考值用法为本机近似；阈值、参考、Rate、释放为本机配置原值。") {
                    slider("压缩量", \.compLevel, 0...2,
                           text: String(format: "%.2f ×", store.params.compLevel), tint: XYTheme.coral)
                    slider("分频频率", \.compFreqHz, 50...500,
                           text: hz(store.params.compFreqHz), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 1 · 低频")
                        .padding(.top, 6)
                    slider("C1 阈值", \.c1ThrDb, -60...0, text: db(store.params.c1ThrDb), tint: XYTheme.coral)
                    slider("C1 参考", \.c1RefDb, -30...0, text: db(store.params.c1RefDb), tint: XYTheme.coral)
                    slider("C1 Rate 原值", \.c1Rate, 0...1, text: pct(store.params.c1Rate), tint: XYTheme.coral)
                    slider("C1 释放", \.c1ReleaseSec, 0.01...1,
                           text: sec(store.params.c1ReleaseSec), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 2 · 高频")
                        .padding(.top, 6)
                    slider("C2 阈值", \.c2ThrDb, -60...0, text: db(store.params.c2ThrDb), tint: XYTheme.coral)
                    slider("C2 参考", \.c2RefDb, -30...0, text: db(store.params.c2RefDb), tint: XYTheme.coral)
                    slider("C2 Rate 原值", \.c2Rate, 0...1, text: pct(store.params.c2Rate), tint: XYTheme.coral)
                    slider("C2 释放", \.c2ReleaseSec, 0.01...1,
                           text: sec(store.params.c2ReleaseSec), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "限幅器", on: store.params.limiterOn,
                          binding: boolBinding(\.limiterOn), tint: XYTheme.coral,
                          badge: "阈值/释放为本机默认",
                          note: "本机配置：主限幅开启、流限幅关闭，四项增益均为 0；阈值 -1 dB 与 50 ms 释放为本机默认，Stream/Master 未区分。") {
                    slider("限幅阈值", \.limiterThrDb, -12...0,
                           text: db(store.params.limiterThrDb), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "DRC（配置为开，当前默认关）", on: store.params.drcOn,
                          binding: boolBinding(\.drcOn), tint: XYTheme.coral,
                          badge: "语义未验证",
                          note: "本机配置 DRC 开启，阈值 -70 dB、Rate 0.97、输出 +1 dB。当前速率映射与时间常数为本机近似，按此语义会过度压缩，故默认预设保持关闭；开启前请谨慎。",
                          noteColor: Color.orange) {
                    slider("DRC 阈值", \.drcThrDb, -80...0, text: db(store.params.drcThrDb), tint: XYTheme.coral)
                    slider("DRC Rate 原值", \.drcRate, 0...1, text: pct(store.params.drcRate), tint: XYTheme.coral)
                    slider("DRC 输出增益", \.drcOutDb, -12...12,
                           text: db(store.params.drcOutDb), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "衰减器（防削波）", on: store.params.attOn,
                          binding: boolBinding(\.attOn), tint: XYTheme.coral,
                          badge: "多段已折叠",
                          note: "本机配置 12 段阈值 FL/FR [0,-2,-12,-15,-25,-25,-19,-19,-19,-13,-3,0] 在本机折叠为均值 -12.67 dB；左右 7 点频响、Bias=13%、StereoReduction=1 未建模；50 ms 释放为本机默认。") {
                    slider("衰减阈值", \.attThrDb, -30...0,
                           text: db(store.params.attThrDb), tint: XYTheme.coral)
                }

                AudioHairline()
                VStack(alignment: .leading, spacing: 2) {
                    AudioSectionLabel(text: "主增益（合并输入/输出级）")
                        .padding(.top, 6)
                    AudioNote("本机配置的输入/输出四项增益均为 0；当前接口合并为输入/输出两个增益。")
                    slider("输入增益", \.masterInDb, -12...12, text: db(store.params.masterInDb))
                    slider("输出增益", \.masterOutDb, -24...6, text: db(store.params.masterOutDb))
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Device calibration + profile facts + engine diagnostics

    private var deviceCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 10) {
                AudioCardHeader(icon: "cpu", title: "设备与校准",
                                subtitle: "扬声器配置记录、校准滤波器状态与引擎诊断", tint: XYTheme.slate)
                AudioParamToggleRow(title: "设备优化滤波器 (FIR)", isOn: boolBinding(\.firOn))
                    .disabled(!controlsEnabled)
                    .opacity(controlsEnabled ? 1 : 0.5)
                fIRSummary
                AudioHairline()
                HStack(spacing: 10) {
                    Text("当前配置来源")
                        .font(.system(size: 13))
                        .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                    Spacer(minLength: 8)
                    Text(sourceText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(sourceText == "预设" ? XYTheme.mint : XYTheme.amber)
                        .lineLimit(1)
                }
                .padding(.vertical, 4)

                AudioHairline()
                factsSection

                AudioHairline()
                DisclosureGroup(isExpanded: $diagOpen) {
                    VStack(alignment: .leading, spacing: 4) {
                        diagRow("route", store.hal?.route ?? "—")
                        diagRow("reason", store.hal?.reason ?? "—")
                        diagRow("mode / enabled", "\(store.hal?.mode.map { String($0) } ?? "—") / \(boolText(store.hal?.enabled))")
                        diagRow("sampleRate", store.hal?.sampleRate.map { String(format: "%.0f Hz", $0) } ?? "—")
                        diagRow("tapActive / badFormat", "\(boolText(store.hal?.tapActive)) / \(boolText(store.hal?.badFormat))")
                        diagRow("firLoaded / firActive", "\(boolText(store.hal?.firLoaded)) / \(boolText(store.hal?.firActive))")
                        diagRow("paramsClamped", boolText(store.hal?.paramsClamped))
                        diagRow("frames / engineFrames", "\(store.hal?.frames.map { String($0) } ?? "—") / \(store.hal?.engineFrames.map { String($0) } ?? "—")")
                        diagRow("lastError", store.hal?.lastError.map { String($0) } ?? "—")
                        diagRow("tapFormat", store.hal?.tapFormat ?? "—")
                        diagRow("speaker", store.hal?.speakerName.map { "\($0) (\(store.hal?.speakerUID ?? "—"))" } ?? "—")
                    }
                    .padding(.top, 4)
                } label: {
                    AudioSectionLabel(text: "引擎只读诊断")
                }

                AudioHairline()
                maintenanceSection

                HStack(spacing: 12) {
                    Button {
                        reset = true
                    } label: {
                        Label("恢复默认配置", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .disabled(!controlsEnabled)
                }
                .padding(.top, 2)
            }
        }
        .confirmationDialog("暂停音效引擎？", isPresented: $pauseConfirm) {
            Button("暂停引擎", role: .destructive) { runMaintenance(pause: true) }
        } message: {
            Text("音效引擎会立即切回原声并暂停处理，直到恢复。不会重启系统或改动驱动文件。")
        }
    }

    private var factsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            AudioSectionLabel(text: "当前模式配置（只读）")
            if let m = modeIndex {
                let f = AudioProfileFacts.self
                factRow("当前模式", "\(f.modeNames[m])（\(m)）")
                factRow("低音增强", "State \(f.stateText(f.bassBoostState, mode: m)) · Gain \(f.valueText(f.bassBoostGainDb, mode: m, unit: " dB"))")
                factRow("高音增强", "State \(f.stateText(f.trebleBoostState, mode: m)) · Gain \(f.valueText(f.trebleBoostGainDb, mode: m, unit: " dB"))",
                        detail: m == 1 ? "电影模式未赋值增益，已关闭" : nil)
                factRow("人声增强", "State \(f.stateText(f.voiceBoostState, mode: m)) · Gain \(f.valueText(f.voiceBoostGainDb, mode: m, unit: " dB"))")
                factRow("SpkVirtualSurround", f.stateText(f.spkVirtualSurroundState, mode: m))
                factRow("HpVirtualSurround", f.stateText(f.hpVirtualSurroundState, mode: m),
                        detail: f.hpVirtualSurroundState[m] == 1 ? "未实现 / 扬声器路径不适用" : nil)
                factRow("Upmix", f.stateText(f.upmixState, mode: m),
                        tint: f.upmixState[m] == 1 ? Color.orange : nil,
                        detail: f.upmixState[m] == 1 ? "未实现：当前引擎固定 2.0 扬声器链" : nil)
                factRow("StereoWidening", f.stateText(f.stereoWideningState, mode: m))
                factRow("Reverb", "\(f.stateText(f.reverbState, mode: m)) · FilterId \(f.reverbFilterId) · Gain \(f.reverbGainDb) dB")
                factRow("Compressor", "\(f.stateText(f.compressorState, mode: m)) · Freq0 \(Int(f.compressorFreq0Hz)) Hz · Level \(f.compressorLevel)",
                        detail: "C1/C2 阈值 \(f.c1ThresholdDb) dB · 参考 \(f.c1ReferenceDb) dB · Rate \(f.c1Rate) · 释放 \(f.c1ReleaseSec) / \(f.c2ReleaseSec) s（四模式相同）")
                factRow("EQ", f.stateText(f.eqState, mode: m) + " · 模式配置无分段增益")
            } else {
                factRow("当前模式", "原声旁通（不应用处理）")
            }

            AudioSectionLabel(text: "设备层配置（只读）")
                .padding(.top, 4)
            let f = AudioProfileFacts.self
            factRow("设备优化 FIR", "UseDeviceOptimizationFilter=\(f.useDeviceOptimizationFilter) · \(f.firTapsPerChannel) taps/声道 · FL≡FR",
                    detail: "FL SHA-256 \(f.firFLSHA256.prefix(16))…；FL‖FR SHA-256 \(f.firFLFRSHA256.prefix(16))…（与出厂校准 FIR 一致）")
            factRow("低音设备参数", "Frequency \(Int(f.bassBoostFrequencyHz)) Hz · BandWidth \(f.bassBoostBandWidthOctave) oct · Deboost \(f.bassBoostDeboostFactor)")
            factRow("人声设备参数", "Low \(Int(f.voiceBoostLowFreqHz)) Hz · High \(Int(f.voiceBoostHighFreqHz)) Hz · PresenceGainFactor \(f.voiceBoostPresenceGainFactor) · Deboost \(f.voiceBoostDeboostFactor)")
            factRow("输入/输出增益", "Stream In/Out \(Int(f.streamInputGainDb))/\(Int(f.streamOutputGainDb)) dB · Master In/Out \(Int(f.masterInputGainDb))/\(Int(f.masterOutputGainDb)) dB")
            factRow("限幅器（设备层）", "StreamLimiter \(f.streamLimiterState) · MasterLimiter \(f.masterLimiterState)",
                    detail: "当前为单一限幅器，Stream/Master 未区分；阈值 -1 dB / 50 ms 为本机默认")
            factRow("Device3DDatabaseFilterId", "\(f.device3DDatabaseFilterId)",
                    detail: "3D 数据库 / HRTF 未实现")
            factRow("DRC（设备层）", "State \(f.drcState)（开）· Threshold \(Int(f.drcThresholdDb)) dB · Rate \(f.drcRate) · Output +\(Int(f.drcOutputGainDb)) dB",
                    tint: Color.orange,
                    detail: "当前默认预设关闭：速率与时间常数映射未验证")
            factRow("Attenuator", "State \(f.attenuatorState) · StereoReduction \(f.attenuatorStereoReductionState) · Bias \(Int(f.attenuatorFactorBiasPercent))%",
                    detail: "12 段阈值 FL/FR（相同）\(f.attenuatorThresholdsFL.map { String(format: "%.0f", $0) }.joined(separator: ",")) dB；7 点频响 FL [\(f.attenuatorResponseFL.map { String(format: "%.3f", $0) }.joined(separator: ", "))] / FR [\(f.attenuatorResponseFR.map { String(format: "%.3f", $0) }.joined(separator: ", "))]；当前折叠为均值 -12.67 dB")

            AudioSectionLabel(text: "全局配置（只读）")
                .padding(.top, 4)
            factRow("渲染与采集", "RenderState \(f.renderState) · CaptureState \(f.captureState)")
            factRow("Capture 环境降噪", "State \(f.captureAmbientNoiseReductionState) · Floor \(f.captureAmbientNoiseReductionFloor) · Rate \(f.captureAmbientNoiseReductionRate)")
            factRow("Capture 压缩 / 噪声门", "CaptureCompressor \(f.captureCompressorState) · Level \(f.captureCompressorLevel) · NoiseGate \(f.noiseGateState) · CompressorBandNbr \(f.compressorBandNbr)",
                    detail: "当前引擎只处理播放侧，采集链路未实现")
            factRow("未赋值模块", "DeviceEQ / 3 段校正 EQ / MBCompressor / BassEnhancement / Clipper / VolumeBoost / Render AmbientNR",
                    detail: "本机配置未赋值，原机是否启用未知；未在未验证前加入处理链")
            AudioNote(f.sourceNote)
        }
    }

    private var maintenanceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            AudioSectionLabel(text: "维护")
            AudioNote("暂停后引擎会切回原声并停止处理，直到恢复；不会重启系统或改动驱动文件。")
            HStack(spacing: 10) {
                if store.enginePaused {
                    Button("恢复音效引擎") { runMaintenance(pause: false) }
                        .buttonStyle(.bordered)
                } else {
                    Button("暂停音效引擎") { pauseConfirm = true }
                        .buttonStyle(.bordered)
                }
                if let maintenanceMessage {
                    Text(maintenanceMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(XYTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func runMaintenance(pause: Bool) {
        maintenanceMessage = "等待管理员授权…"
        let path = SpeakerController.pauseMarkerPath
        let command = pause
            ? "/bin/mkdir -p /Users/Shared/gpu && /usr/bin/touch \(path)"
            : "/bin/rm -f \(path)"
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try LocalAdmin.run(command)
                DispatchQueue.main.async {
                    maintenanceMessage = pause ? "已请求暂停，引擎将自动切回原声。" : "已请求恢复，引擎将自动重新接入。"
                    store.poll()
                }
            } catch {
                DispatchQueue.main.async {
                    maintenanceMessage = "未执行：\(error.localizedDescription)"
                }
            }
        }
    }

    private var fIRSummary: some View {
        let loaded = store.hal?.firLoaded
        let active = store.hal?.firActive
        let ok = loaded != false
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: ok ? (active == true ? "checkmark.seal.fill" : "info.circle.fill")
                                     : "exclamationmark.triangle.fill")
                    .foregroundStyle(ok ? (active == true ? XYTheme.mint : XYTheme.textSecondary) : Color.orange)
                Text(ok ? (active == true ? "FIR 已加载且生效（firOn 开）"
                                          : (loaded == nil ? "FIR 加载状态未知（未读到引擎状态）" : "FIR 已加载，当前 firOn 关闭或引擎未启用"))
                        : "FIR 文件未加载：引擎静默跳过卷积，界面 firOn 仅保留开关")
                    .font(.system(size: 11.5))
                    .foregroundStyle(ok ? XYTheme.textSecondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("本机设备优化 FIR（48 kHz 专属，2048 taps/声道；左右声道系数逐字节相同；与出厂校准 FIR 一致，SHA-256 \(AudioProfileFacts.firFLFRSHA256Short)）。关闭后跳过该卷积段；非 48 kHz 或 tap 格式不符时整链自动旁通并上报原因，运行中持续监听并在条件恢复后自动重建。")
                .font(.system(size: 11.5))
                .foregroundStyle(XYTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Block helpers

    private func effectBlock<Content: View>(title: String, subtitle: String, badge: String,
                                            badgeTint: Color = XYTheme.amber, on: Bool,
                                            binding: Binding<Bool>, tint: Color,
                                            note: String,
                                            @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(XYTheme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(XYTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: binding)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel(title)
            }
            AudioEvidenceTag(text: badge, tint: badgeTint)
            VStack(alignment: .leading, spacing: 2) {
                content()
            }
            .disabled(!on)
            .opacity(on ? 1 : 0.4)
            AudioNote(note)
        }
        .padding(.top, 4)
    }

    /// One toggle-gated parameter block: small-caps section header + evidence
    /// tag + native switch, sliders dimmed while the block is off.
    private func knobBlock<Content: View>(title: String, on: Bool, binding: Binding<Bool>,
                                          tint: Color = XYTheme.amber,
                                          badge: String? = nil,
                                          note: String? = nil,
                                          noteColor: Color = XYTheme.textSecondary,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                AudioSectionLabel(text: title)
                if let badge {
                    AudioEvidenceTag(text: badge, tint: tint)
                }
                Spacer(minLength: 6)
                Toggle("", isOn: binding)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel(title)
            }
            .padding(.vertical, 4)
            if let note {
                AudioNote(note, tint: noteColor)
                    .padding(.bottom, 2)
            }
            VStack(alignment: .leading, spacing: 2) {
                content()
            }
            .disabled(!on)
            .opacity(on ? 1 : 0.4)
        }
        .padding(.top, 4)
        // `tint` documents the block's accent; individual sliders receive it
        // explicitly at their call sites above.
    }

    private func factRow(_ name: String, _ value: String, tint: Color? = nil, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(XYTheme.textSecondary)
                    .frame(width: 162, alignment: .leading)
                Text(value)
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(tint ?? XYTheme.textPrimary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail {
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(XYTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 170)
            }
        }
        .padding(.vertical, 2)
    }

    private func diagRow(_ name: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(XYTheme.textSecondary)
                .frame(width: 158, alignment: .leading)
            Text(value)
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(XYTheme.textPrimary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Bindings + formatting

    private func binding(_ keyPath: WritableKeyPath<AudioParams, Double>) -> Binding<Double> {
        Binding(
            get: { store.params[keyPath: keyPath] },
            set: { newValue in store.edit { $0[keyPath: keyPath] = newValue } })
    }

    private func boolBinding(_ keyPath: WritableKeyPath<AudioParams, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.params[keyPath: keyPath] },
            set: { newValue in store.edit { $0[keyPath: keyPath] = newValue } })
    }

    private func eqValue(_ index: Int) -> Double {
        guard index < store.params.eqBands.count else { return 0 }
        return Double(store.params.eqBands[index])
    }

    private func eqBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { eqValue(index) },
            set: { newValue in
                store.edit { params in
                    if index < params.eqBands.count { params.eqBands[index] = Float(newValue) }
                }
            })
    }

    private func slider(_ label: String, _ keyPath: WritableKeyPath<AudioParams, Double>,
                        _ range: ClosedRange<Double>, text: String,
                        tint: Color = XYTheme.amber) -> some View {
        AudioParamSliderRow(label: label, valueText: text, value: binding(keyPath),
                            range: range, tint: tint)
    }

    private func db(_ value: Double) -> String { String(format: "%.1f dB", value) }
    private func hz(_ value: Double) -> String { String(format: "%.0f Hz", value) }
    private func pct(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
    private func sec(_ value: Double) -> String { String(format: "%.2f s", value) }
    private func boolText(_ value: Bool?) -> String {
        guard let value else { return "—" }
        return value ? "1" : "0"
    }

    private func eqLabel(_ centerHz: Int) -> String {
        centerHz < 1000 ? "\(centerHz) Hz" : "\(centerHz / 1000) kHz"
    }

}

private extension AudioProfileFacts {
    static var firFLFRSHA256Short: String { String(firFLFRSHA256.prefix(12)) + "…" + String(firFLFRSHA256.suffix(4)) }
}
