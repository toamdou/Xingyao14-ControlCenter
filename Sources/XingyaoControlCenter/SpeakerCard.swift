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
    private let tabNames = ["音效", "均衡器", "空间", "动态", "高级", "采集/通信", "设备与校准"]

    var body: some View {
        VStack(spacing: 20) {
            modeCard
            HStack(spacing: 4) {
                ForEach(tabNames.indices,id:\.self) { i in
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
            case 4: advancedCard
            case 5: captureCard
            case 6: deviceCard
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

    // MARK: Space: width / upmix / HP3D / Device3D / surround / reverb

    private var spaceCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "waveform.path.ecg.rectangle",
                                title: "空间、上混与混响",
                                subtitle: "开关与编号取自本机配置；多声道/HRTF/混响为合成近似", tint: XYTheme.violet)

                knobBlock(title: "声场宽度", on: store.params.widthOn,
                          binding: boolBinding(\.widthOn), tint: XYTheme.violet,
                          badge: "仅开关有据 · 强度自定",
                          note: "本机模式配置：关/开/开/关。配置只给出开关，没有强度与频率项；宽度量 0.5、200–4000 Hz 与三频段算法为本机近似。") {
                    slider("宽度量", \.widthAmount, 0...1,
                           text: pct(store.params.widthAmount), tint: XYTheme.violet)
                    slider("宽度下限", \.widthLowHz, 20...1000,
                           text: hz(store.params.widthLowHz), tint: XYTheme.violet)
                    slider("宽度上限", \.widthHighHz, 1000...4000,
                           text: hz(store.params.widthHighHz), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "多声道上混（2.0 折叠）", on: store.params.upmixOn,
                          binding: boolBinding(\.upmixOn), tint: XYTheme.violet,
                          badge: "配置开关已接入 · 合成近似",
                          note: "本机模式配置：音乐/通话关，电影/游戏开。目标多声道布局未知；本机实现为延迟侧声道折叠到立体声的合成上混，不是真实 5.1/7.1 上混。") {
                    slider("上混量", \.upmixAmount, 0...1,
                           text: pct(store.params.upmixAmount), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "耳机空间（HP3D · 合成 HRTF）", on: store.params.hp3dOn,
                          binding: boolBinding(\.hp3dOn), tint: XYTheme.violet,
                          badge: "配置开关为电影/游戏开 · 扬声器默认关",
                          note: "本机模式配置：电影/游戏开，扬声器路径默认保持关闭，可在耳机路径手动开启。本机为耳间延迟 + 低通头影串扰的合成近似，不含个性化 HRTF 数据库或试听素材；FilterId 0–15 选择本机预设。") {
                    slider("耳机空间量", \.hp3dAmount, 0...1,
                           text: pct(store.params.hp3dAmount), tint: XYTheme.violet)
                    slider("HP3D 预设编号", \.hp3dFilterId, 0...15,
                           text: String(format: "%.0f", store.params.hp3dFilterId), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "设备 3D（合成空间化）", on: store.params.device3DOn,
                          binding: boolBinding(\.device3DOn), tint: XYTheme.violet,
                          badge: "FilterId=1 有据 · 启用状态未赋值",
                          note: "设备配置 Device3DDatabaseFilterId=1 保留；原机是否启用未赋值，默认关闭。本机无 3D 数据库，以 FilterId 选择合成延迟/串扰预设（0–15）。") {
                    slider("设备空间量", \.device3DAmount, 0...1,
                           text: pct(store.params.device3DAmount), tint: XYTheme.violet)
                    slider("设备 3D 预设编号", \.device3DFilterId, 0...15,
                           text: String(format: "%.0f", store.params.device3DFilterId), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "虚拟环绕（扬声器）", on: store.params.surroundOn,
                          binding: boolBinding(\.surroundOn), tint: XYTheme.violet,
                          badge: "仅开关有据 · 合成串扰",
                          note: "本机模式配置：关/开/开/关。延迟与串扰增益由 Device3DFilterId 选择本机预设；非 HRTF，不含真实 3D 数据库。") {
                    slider("环绕量", \.surroundAmount, 0...1,
                           text: pct(store.params.surroundAmount), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "混响", on: store.params.reverbOn,
                          binding: boolBinding(\.reverbOn), tint: XYTheme.violet,
                          badge: "开关/增益/FilterId 有据 · 合成混响",
                          note: "本机模式配置：关/开/开/关，增益 -10 dB（线性 0.316），FilterId=0。卷积脉冲响应未包含；本机接入 FilterId、预延迟与增益系数到 Schroeder 合成网络，湿声缩放与网络调参为近似。") {
                    slider("混响量", \.reverbAmount, 0...1,
                           text: pct(store.params.reverbAmount), tint: XYTheme.violet)
                    slider("混响滤波器编号", \.reverbFilterId, 0...15,
                           text: String(format: "%.0f", store.params.reverbFilterId), tint: XYTheme.violet)
                    slider("混响预延迟", \.reverbDelaySec, 0...0.2,
                           text: String(format: "%.0f ms", store.params.reverbDelaySec * 1000), tint: XYTheme.violet)
                    slider("混响增益系数", \.reverbGainFactor, 0...2,
                           text: String(format: "%.2f ×", store.params.reverbGainFactor), tint: XYTheme.violet)
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Dynamics (compressor / limiters / DRC / STFT attenuator)

    private var dynamicsCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "waveform.path.ecg", title: "动态处理",
                                subtitle: "配置参数取自本机；Rate 映射与部分时间常数为本机近似", tint: XYTheme.coral)

                knobBlock(title: "压缩器 C1/C2（智能响度）", on: store.params.compOn,
                          binding: boolBinding(\.compOn), tint: XYTheme.coral,
                          badge: "参数有据 · 映射近似",
                          note: "阈值、参考、Rate、释放为本机配置原值；Attack 5 ms 与输出增益 0 dB 为本机默认，Rate→压缩比（1+Rate×15）、增益补偿与参考值用法为本机近似，智能响度精确绑定未实测。") {
                    slider("压缩量", \.compLevel, 0...2,
                           text: String(format: "%.2f ×", store.params.compLevel), tint: XYTheme.coral)
                    slider("分频频率", \.compFreqHz, 50...500,
                           text: hz(store.params.compFreqHz), tint: XYTheme.coral)
                    slider("压缩 Attack", \.compAttackSec, 0.001...0.5,
                           text: sec(store.params.compAttackSec), tint: XYTheme.coral)
                    slider("压缩输出增益", \.compOutGainDb, -12...12,
                           text: db(store.params.compOutGainDb), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 1 · 低频").padding(.top, 6)
                    slider("C1 阈值", \.c1ThrDb, -60...0, text: db(store.params.c1ThrDb), tint: XYTheme.coral)
                    slider("C1 参考", \.c1RefDb, -30...0, text: db(store.params.c1RefDb), tint: XYTheme.coral)
                    slider("C1 Rate 原值", \.c1Rate, 0...1, text: pct(store.params.c1Rate), tint: XYTheme.coral)
                    slider("C1 释放", \.c1ReleaseSec, 0.01...1,
                           text: sec(store.params.c1ReleaseSec), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 2 · 高频").padding(.top, 6)
                    slider("C2 阈值", \.c2ThrDb, -60...0, text: db(store.params.c2ThrDb), tint: XYTheme.coral)
                    slider("C2 参考", \.c2RefDb, -30...0, text: db(store.params.c2RefDb), tint: XYTheme.coral)
                    slider("C2 Rate 原值", \.c2Rate, 0...1, text: pct(store.params.c2Rate), tint: XYTheme.coral)
                    slider("C2 释放", \.c2ReleaseSec, 0.01...1,
                           text: sec(store.params.c2ReleaseSec), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "Stream 限幅器", on: store.params.streamLimiterOn,
                          binding: boolBinding(\.streamLimiterOn), tint: XYTheme.coral,
                          badge: "配置独立 · 阈值自定",
                          note: "本机设备配置：StreamLimiterState=0、MasterLimiterState=1，已分为独立两级。阈值 -1 dB 为本机默认，释放时间与主限幅共用下方参数。") {
                    slider("Stream 阈值", \.streamLimiterThrDb, -12...0,
                           text: db(store.params.streamLimiterThrDb), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "主限幅器（Master）", on: store.params.limiterOn,
                          binding: boolBinding(\.limiterOn), tint: XYTheme.coral,
                          badge: "阈值/释放为本机默认",
                          note: "本机设备配置 MasterLimiterState=1；阈值 -1 dB 与 50 ms 释放为本机默认，无配置来源。") {
                    slider("主限幅阈值", \.limiterThrDb, -12...0,
                           text: db(store.params.limiterThrDb), tint: XYTheme.coral)
                    slider("限幅释放", \.limiterReleaseSec, 0.01...1,
                           text: sec(store.params.limiterReleaseSec), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "DRC（配置为开 · 本机映射）", on: store.params.drcOn,
                          binding: boolBinding(\.drcOn), tint: XYTheme.coral,
                          badge: "配置已跟随 · 语义近似",
                          note: "本机设备配置 DRC 开启，阈值 -70 dB、Rate 0.97、输出 +1 dB。本机将 Rate 解释为压缩系数（比率=1/Rate，0.97≈1.031），Attack 5 ms / Release 100 ms 为本机默认；精确语义仍待原机测量。") {
                    slider("DRC 阈值", \.drcThrDb, -80...0, text: db(store.params.drcThrDb), tint: XYTheme.coral)
                    slider("DRC Rate 原值", \.drcRate, 0...1, text: pct(store.params.drcRate), tint: XYTheme.coral)
                    slider("DRC 输出增益", \.drcOutDb, -12...12,
                           text: db(store.params.drcOutDb), tint: XYTheme.coral)
                    slider("DRC Attack", \.drcAttackSec, 0.001...0.5,
                           text: sec(store.params.drcAttackSec), tint: XYTheme.coral)
                    slider("DRC Release", \.drcReleaseSec, 0.01...2,
                           text: sec(store.params.drcReleaseSec), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "衰减器（STFT 12 段）", on: store.params.attOn,
                          binding: boolBinding(\.attOn), tint: XYTheme.coral,
                          badge: "12 段/左右响应/Bias 已接入 · 近似",
                          note: "本机设备配置：12 段阈值 FL/FR、7 点频响 FL/FR、Bias 13%、StereoReduction=1、Smartness=0。本机 256/64 STFT 以 20 Hz–20 kHz 对数 12 段近似频段边界；7 点响应去均值后作衰减时的频谱整形，Bias 缩放衰减深度；Attack 2 ms、Release 50 ms（Smartness 250 ms）为本机默认。") {
                    slider("Bias", \.attBiasPercent, 0...100,
                           text: pct(store.params.attBiasPercent / 100), tint: XYTheme.coral)
                    AudioParamToggleRow(title: "立体声联动降级（StereoReduction）",
                                        isOn: boolBinding(\.attStereoReduction))
                    AudioParamToggleRow(title: "Smartness（软拐点/慢释放）",
                                        isOn: boolBinding(\.attSmartness))
                    DisclosureGroup("12 段阈值（FL / FR）与 7 点频响") {
                        VStack(alignment: .leading, spacing: 2) {
                            AudioSectionLabel(text: "FL 阈值 dB").padding(.top, 4)
                            ForEach(0..<12, id: \.self) { i in
                                slider("FL 段 \(i + 1)", arrayBinding(\.attThresholdsFL, i),
                                       -60...0,
                                       text: String(format: "%.1f dB", valueAt(\.attThresholdsFL, i)),
                                       tint: XYTheme.coral)
                            }
                            AudioSectionLabel(text: "FR 阈值 dB").padding(.top, 4)
                            ForEach(0..<12, id: \.self) { i in
                                slider("FR 段 \(i + 1)", arrayBinding(\.attThresholdsFR, i),
                                       -60...0,
                                       text: String(format: "%.1f dB", valueAt(\.attThresholdsFR, i)),
                                       tint: XYTheme.coral)
                            }
                            AudioSectionLabel(text: "FL 7 点频响 dB").padding(.top, 4)
                            ForEach(0..<7, id: \.self) { i in
                                slider("FL 响应 \(i + 1)", arrayBinding(\.attResponseFL, i),
                                       -60...12,
                                       text: String(format: "%.2f dB", valueAt(\.attResponseFL, i)),
                                       tint: XYTheme.coral)
                            }
                            AudioSectionLabel(text: "FR 7 点频响 dB").padding(.top, 4)
                            ForEach(0..<7, id: \.self) { i in
                                slider("FR 响应 \(i + 1)", arrayBinding(\.attResponseFR, i),
                                       -60...12,
                                       text: String(format: "%.2f dB", valueAt(\.attResponseFR, i)),
                                       tint: XYTheme.coral)
                            }
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XYTheme.textSecondary)
                }

                AudioHairline()
                VStack(alignment: .leading, spacing: 2) {
                    AudioSectionLabel(text: "Stream / Master 增益（独立四级）").padding(.top, 6)
                    AudioNote("本机设备配置四项增益均为 0 dB；输入/输出级已分开，Stream 位于主输入前与主输出后。")
                    slider("Stream 输入", \.streamInDb, -12...12, text: db(store.params.streamInDb))
                    slider("Stream 输出", \.streamOutDb, -24...6, text: db(store.params.streamOutDb))
                    slider("Master 输入", \.masterInDb, -12...12, text: db(store.params.masterInDb))
                    slider("Master 输出", \.masterOutDb, -24...6, text: db(store.params.masterOutDb))
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Advanced unassigned modules (default off / neutral)

    private var advancedCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "slider.horizontal.3", title: "高级处理模块",
                                subtitle: "本机配置未赋值 · 默认关闭或 0 dB · 原机启用状态未知", tint: XYTheme.slate)
                AudioNote("以下模块在本机声学配置中均无赋值，原机是否默认启用无法仅从配置判定。本机提供完整可选实现与回退，全部默认关闭/中性，不进入默认预设；算法为本机近似，开启前请确认听感与电平。", tint: Color.orange)

                knobBlock(title: "设备均衡器（DeviceEQ · 10 段）", on: store.params.deviceEqOn,
                          binding: boolBinding(\.deviceEqOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "10 段峰值均衡器，中心频率与主均衡器相同；Q=1.0 为本机默认，增益配置无来源。") {
                    VStack(spacing: 2) {
                        ForEach(Array(AudioParams.eqCentersHz.enumerated()), id: \.offset) { index, center in
                            slider("设备 " + eqLabel(center),
                                   arrayBinding(\.deviceEqBands, index), -12...12,
                                   text: String(format: "%.1f dB", valueAt(\.deviceEqBands, index)),
                                   tint: XYTheme.sky)
                        }
                    }
                }

                AudioHairline()
                knobBlock(title: "三段参数校正 EQ", on: store.params.corrEqOn,
                          binding: boolBinding(\.corrEqOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "低搁架 + 峰值 + 高搁架；搁架 Q 固定 0.707、峰值 Q 可调，均为本机近似；频率/增益默认中性。") {
                    slider("低架频率", \.corrLowFreqHz, 20...500, text: hz(store.params.corrLowFreqHz), tint: XYTheme.sky)
                    slider("低架增益", \.corrLowGainDb, -12...12, text: db(store.params.corrLowGainDb), tint: XYTheme.sky)
                    slider("峰值频率", \.corrPeakFreqHz, 200...8000, text: hz(store.params.corrPeakFreqHz), tint: XYTheme.sky)
                    slider("峰值增益", \.corrPeakGainDb, -12...12, text: db(store.params.corrPeakGainDb), tint: XYTheme.sky)
                    slider("峰值 Q", \.corrPeakQ, 0.3...5, text: String(format: "%.2f", store.params.corrPeakQ), tint: XYTheme.sky)
                    slider("高架频率", \.corrHighFreqHz, 2000...16000, text: hz(store.params.corrHighFreqHz), tint: XYTheme.sky)
                    slider("高架增益", \.corrHighGainDb, -12...12, text: db(store.params.corrHighGainDb), tint: XYTheme.sky)
                }

                AudioHairline()
                knobBlock(title: "多段压缩器（MBCompressor）", on: store.params.mbCompOn,
                          binding: boolBinding(\.mbCompOn), tint: XYTheme.coral,
                          badge: "未赋值 · 默认关",
                          note: "2/3/4 段 LR4 分频与逐段压缩。配置只给出段数、分频与输出增益；阈值 -24 dB、比率 4:1、Attack 10 ms、Release 150 ms 为本机默认近似。") {
                    slider("段数（2–4）", \.mbBandNbr, 2...4,
                           text: String(format: "%.0f 段", store.params.mbBandNbr), tint: XYTheme.coral)
                    slider("分频 1", \.mbFreq1, 40...400, text: hz(store.params.mbFreq1), tint: XYTheme.coral)
                    slider("分频 2", \.mbFreq2, 200...2000, text: hz(store.params.mbFreq2), tint: XYTheme.coral)
                    slider("分频 3", \.mbFreq3, 1000...8000, text: hz(store.params.mbFreq3), tint: XYTheme.coral)
                    slider("段 1 输出", \.mbOutDb1, -12...12, text: db(store.params.mbOutDb1), tint: XYTheme.coral)
                    slider("段 2 输出", \.mbOutDb2, -12...12, text: db(store.params.mbOutDb2), tint: XYTheme.coral)
                    slider("段 3 输出", \.mbOutDb3, -12...12, text: db(store.params.mbOutDb3), tint: XYTheme.coral)
                    slider("段 4 输出", \.mbOutDb4, -12...12, text: db(store.params.mbOutDb4), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "动态低音增强（BassEnhancement）", on: store.params.bassEnhOn,
                          binding: boolBinding(\.bassEnhOn), tint: XYTheme.amber,
                          badge: "未赋值 · 默认关",
                          note: "按低频包络阈值动态增减低音；峰值/低通两种模式切换固定提取滤波器，FreqAtMaxVolume 与 FreqWhenThresholdReached 分别作为低电平与阈值处的频率端点混合，Q 可调。阈值下方取最大增益、上方 12 dB 内线性衰减为本机近似。") {
                    slider("滤波类型（0 峰值 / 1 低通）", \.bassEnhFilterType, 0...1,
                           text: store.params.bassEnhFilterType < 0.5 ? "峰值" : "低通", tint: XYTheme.amber)
                    slider("最大增益频率", \.bassEnhFreqMaxHz, 30...200, text: hz(store.params.bassEnhFreqMaxHz), tint: XYTheme.amber)
                    slider("阈值处频率", \.bassEnhFreqThreshHz, 80...400, text: hz(store.params.bassEnhFreqThreshHz), tint: XYTheme.amber)
                    slider("最大增益", \.bassEnhGainMaxDb, 0...15, text: db(store.params.bassEnhGainMaxDb), tint: XYTheme.amber)
                    slider("电平阈值", \.bassEnhThreshDb, -60...0, text: db(store.params.bassEnhThreshDb), tint: XYTheme.amber)
                    slider("Q", \.bassEnhQ, 0.3...3, text: String(format: "%.2f", store.params.bassEnhQ), tint: XYTheme.amber)
                }

                AudioHairline()
                knobBlock(title: "软削波器（Clipper）", on: store.params.clipperOn,
                          binding: boolBinding(\.clipperOn), tint: XYTheme.coral,
                          badge: "未赋值 · 默认关",
                          note: "阈值以下直通，阈值以上以平滑饱和限制到 1.0；曲线为本机 tanh 近似。") {
                    slider("削波阈值", \.clipperThreshold, 0.5...1,
                           text: String(format: "%.2f", store.params.clipperThreshold), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "音量增强（VolumeBoost）", on: store.params.volumeBoostOn,
                          binding: boolBinding(\.volumeBoostOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关 · 不等同智能响度",
                          note: "独立增益级，不等同于智能响度；增益 0 dB 为中性。") {
                    slider("增强增益", \.volumeBoostGainDb, -12...12, text: db(store.params.volumeBoostGainDb), tint: XYTheme.sky)
                }
                slider("音量支持（VolumeSupport）", \.renderVolumeSupportDb, -24...12,
                       text: db(store.params.renderVolumeSupportDb), tint: XYTheme.sky)

                AudioHairline()
                knobBlock(title: "渲染环境降噪（Render AmbientNR）", on: store.params.renderAnrOn,
                          binding: boolBinding(\.renderAnrOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "本机实现为低于门限时按比例下压的扩展器/噪声门近似；Floor 为线性幅度门限，Rate 为最大压低强度；非原机算法。") {
                    slider("门限 Floor", \.renderAnrFloor, 0.001...0.2,
                           text: String(format: "%.4f（%.0f dBFS）", store.params.renderAnrFloor, 20 * log10(max(store.params.renderAnrFloor, 1e-6))),
                           tint: XYTheme.sky)
                    slider("强度 Rate", \.renderAnrRate, 0...1, text: pct(store.params.renderAnrRate), tint: XYTheme.sky)
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Capture / Communication engine capability

    private var captureCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "mic", title: "采集与通信处理",
                                subtitle: "引擎级 DSP 已实现；HAL 输入路由未接入", tint: XYTheme.mint)
                AudioNote("本机全局配置记录 CaptureState=1、Capture 压缩/环境降噪开启，但当前 HAL 仅创建渲染侧 tap，系统麦克风/输入音频不会经过此处理链（引擎状态 captureRoute=\(store.hal?.captureRoute == true ? "1" : "0")、captureEngine=\(boolText(store.hal?.captureEngine))）。本页参数用于预设与离线能力验证；原机通信专用键未赋值，默认关闭/中性，算法为本机近似。", tint: Color.orange)

                knobBlock(title: "采集链总开关（Capture）", on: store.params.captureOn,
                          binding: boolBinding(\.captureOn), tint: XYTheme.mint,
                          badge: "全局配置为开 · 路由未接入",
                          note: "启用下方采集 ANR、噪声门、10 段 EQ 与压缩器；仅作用于 CaptureProcessor，不影响渲染输出。") {
                    EmptyView()
                }
                knobBlock(title: "采集环境降噪（Capture ANR）", on: store.params.captureAnrOn,
                          binding: boolBinding(\.captureAnrOn), tint: XYTheme.mint,
                          badge: "全局 Floor=0.0316 Rate=1 · 近似",
                          note: "全局配置：State=1、Floor=0.0316、Rate=1。本机实现为低于线性门限时按比例下压的扩展器。") {
                    slider("ANR Floor", \.captureAnrFloor, 0.001...0.2,
                           text: String(format: "%.4f", store.params.captureAnrFloor), tint: XYTheme.mint)
                    slider("ANR Rate", \.captureAnrRate, 0...1, text: pct(store.params.captureAnrRate), tint: XYTheme.mint)
                }

                AudioHairline()
                knobBlock(title: "采集噪声门", on: store.params.noiseGateOn,
                          binding: boolBinding(\.noiseGateOn), tint: XYTheme.mint,
                          badge: "全局 NoiseGateState=0 · 默认关",
                          note: "阈值以下按衰减量关门；Attack/Release 为本机默认，原机阈值/衰减曲线未赋值。") {
                    slider("门限", \.noiseGateThrDb, -80...0, text: db(store.params.noiseGateThrDb), tint: XYTheme.mint)
                    slider("衰减", \.noiseGateAttndB, -60...0, text: db(store.params.noiseGateAttndB), tint: XYTheme.mint)
                    slider("Attack", \.noiseGateAttackSec, 0.001...0.5, text: sec(store.params.noiseGateAttackSec), tint: XYTheme.mint)
                    slider("Release", \.noiseGateReleaseSec, 0.01...2, text: sec(store.params.noiseGateReleaseSec), tint: XYTheme.mint)
                }

                AudioHairline()
                knobBlock(title: "采集均衡器（Capture EQ · 10 段）", on: store.params.captureEqOn,
                          binding: boolBinding(\.captureEqOn), tint: XYTheme.mint,
                          badge: "配置存在 · 默认平直",
                          note: "10 段峰值均衡，中心频率与主均衡器相同，Q=1.0 为本机默认。") {
                    VStack(spacing: 2) {
                        ForEach(Array(AudioParams.eqCentersHz.enumerated()), id: \.offset) { index, center in
                            slider("采集 " + eqLabel(center),
                                   arrayBinding(\.captureEqBands, index), -12...12,
                                   text: String(format: "%.1f dB", valueAt(\.captureEqBands, index)),
                                   tint: XYTheme.mint)
                        }
                    }
                }

                AudioHairline()
                knobBlock(title: "采集压缩器", on: store.params.captureCompOn,
                          binding: boolBinding(\.captureCompOn), tint: XYTheme.mint,
                          badge: "全局配置为开 · 映射近似",
                          note: "全局配置 CaptureCompressorState=1、Level=1；阈值/参考/Rate/Attack/Release 默认值为本机近似。") {
                    slider("压缩量", \.captureCompLevel, 0...2, text: String(format: "%.2f ×", store.params.captureCompLevel), tint: XYTheme.mint)
                    slider("阈值", \.captureCompThrDb, -60...0, text: db(store.params.captureCompThrDb), tint: XYTheme.mint)
                    slider("参考", \.captureCompRefDb, -30...0, text: db(store.params.captureCompRefDb), tint: XYTheme.mint)
                    slider("Rate", \.captureCompRate, 0...1, text: pct(store.params.captureCompRate), tint: XYTheme.mint)
                    slider("Attack", \.captureCompAttackSec, 0.001...0.5, text: sec(store.params.captureCompAttackSec), tint: XYTheme.mint)
                    slider("Release", \.captureCompReleaseSec, 0.01...1, text: sec(store.params.captureCompReleaseSec), tint: XYTheme.mint)
                }

                AudioHairline()
                knobBlock(title: "通信专用链（Communication）", on: store.params.commOn,
                          binding: boolBinding(\.commOn), tint: XYTheme.sky,
                          badge: "通信专用键未赋值 · 默认关",
                          note: "通信专用处理链：输入/输出增益、5 段滤波器、ANR、噪声门、压缩器。原机通信专用键在配置中未赋值，所有参数为中性/本机默认。") {
                    slider("通信输入增益", \.commInDb, -12...12, text: db(store.params.commInDb), tint: XYTheme.sky)
                    slider("通信输出增益", \.commOutDb, -24...6, text: db(store.params.commOutDb), tint: XYTheme.sky)
                }

                knobBlock(title: "通信 5 段滤波器", on: store.params.commFilterOn,
                          binding: boolBinding(\.commFilterOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "5 段峰值滤波器，每段可独立开关并调节频率/增益/Q；全部默认中性。") {
                    DisclosureGroup("5 段参数") {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(0..<5, id: \.self) { i in
                                AudioParamToggleRow(title: "频段 \(i + 1) 启用",
                                                    isOn: boolArrayBinding(\.commFilterBandsOn, i))
                                slider("频段 \(i + 1) 频率", arrayBinding(\.commFilterFreqHz, i), 40...16000,
                                       text: hz(Double(valueAt(\.commFilterFreqHz, i))), tint: XYTheme.sky)
                                slider("频段 \(i + 1) 增益", arrayBinding(\.commFilterGainDb, i), -12...12,
                                       text: db(Double(valueAt(\.commFilterGainDb, i))), tint: XYTheme.sky)
                                slider("频段 \(i + 1) Q", arrayBinding(\.commFilterQ, i), 0.3...5,
                                       text: String(format: "%.2f", valueAt(\.commFilterQ, i)), tint: XYTheme.sky)
                            }
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XYTheme.textSecondary)
                }

                knobBlock(title: "通信噪声门", on: store.params.commNoiseGateOn,
                          binding: boolBinding(\.commNoiseGateOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "通信路径噪声门；阈值/衰减/Attack/Release 均为本机默认。") {
                    slider("门限", \.commNoiseGateThrDb, -80...0, text: db(store.params.commNoiseGateThrDb), tint: XYTheme.sky)
                    slider("衰减", \.commNoiseGateAttndB, -60...0, text: db(store.params.commNoiseGateAttndB), tint: XYTheme.sky)
                    slider("Attack", \.commNoiseGateAttackSec, 0.001...0.5, text: sec(store.params.commNoiseGateAttackSec), tint: XYTheme.sky)
                    slider("Release", \.commNoiseGateReleaseSec, 0.01...2, text: sec(store.params.commNoiseGateReleaseSec), tint: XYTheme.sky)
                }

                knobBlock(title: "通信压缩器", on: store.params.commCompOn,
                          binding: boolBinding(\.commCompOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "通信路径压缩器；Rate 映射与采集压缩器一致（比率=1/Rate），其余为本机默认。") {
                    slider("压缩量", \.commCompLevel, 0...2, text: String(format: "%.2f ×", store.params.commCompLevel), tint: XYTheme.sky)
                    slider("阈值", \.commCompThrDb, -60...0, text: db(store.params.commCompThrDb), tint: XYTheme.sky)
                    slider("参考", \.commCompRefDb, -30...0, text: db(store.params.commCompRefDb), tint: XYTheme.sky)
                    slider("Rate", \.commCompRate, 0...1, text: pct(store.params.commCompRate), tint: XYTheme.sky)
                    slider("Attack", \.commCompAttackSec, 0.001...0.5, text: sec(store.params.commCompAttackSec), tint: XYTheme.sky)
                    slider("Release", \.commCompReleaseSec, 0.01...1, text: sec(store.params.commCompReleaseSec), tint: XYTheme.sky)
                }

                knobBlock(title: "通信环境降噪（Communication ANR）", on: store.params.commAnrOn,
                          binding: boolBinding(\.commAnrOn), tint: XYTheme.sky,
                          badge: "未赋值 · 默认关",
                          note: "通信路径 ANR 扩展器近似；Floor/Rate 为本机默认。") {
                    slider("ANR Floor", \.commAnrFloor, 0.001...0.2,
                           text: String(format: "%.4f", store.params.commAnrFloor), tint: XYTheme.sky)
                    slider("ANR Rate", \.commAnrRate, 0...1, text: pct(store.params.commAnrRate), tint: XYTheme.sky)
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
                appProfileSection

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
                        diagRow("paramsSchema", store.hal?.paramsSchema.map { String($0) } ?? "—")
                        diagRow("captureEngine / captureRoute", "\(boolText(store.hal?.captureEngine)) / \(boolText(store.hal?.captureRoute))")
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
                        detail: f.hpVirtualSurroundState[m] == 1 ? "合成 HRTF 近似已实现；扬声器路径默认关闭，可在“空间”手动开启" : nil)
                factRow("Upmix", f.stateText(f.upmixState, mode: m),
                        tint: f.upmixState[m] == 1 ? Color.orange : nil,
                        detail: f.upmixState[m] == 1 ? "已接入合成 2.0 折叠上混（非真实多声道）" : nil)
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
                    detail: "Stream/Master 已分为独立两级；阈值 -1 dB 与释放 50 ms 为本机默认")
            factRow("Device3DDatabaseFilterId", "\(f.device3DDatabaseFilterId)",
                    detail: "3D 数据库未包含；已实现 FilterId 驱动的合成延迟/串扰近似，启用状态未赋值默认关")
            factRow("DRC（设备层）", "State \(f.drcState)（开）· Threshold \(Int(f.drcThresholdDb)) dB · Rate \(f.drcRate) · Output +\(Int(f.drcOutputGainDb)) dB",
                    tint: Color.orange,
                    detail: "预设已跟随配置开启；本机映射 Rate→比率 1/Rate，Attack/Release 为本机默认，语义仍待原机测量")
            factRow("Attenuator", "State \(f.attenuatorState) · StereoReduction \(f.attenuatorStereoReductionState) · Bias \(Int(f.attenuatorFactorBiasPercent))%",
                    detail: "12 段阈值 FL/FR（相同）\(f.attenuatorThresholdsFL.map { String(format: "%.0f", $0) }.joined(separator: ",")) dB；7 点频响 FL [\(f.attenuatorResponseFL.map { String(format: "%.3f", $0) }.joined(separator: ", "))] / FR [\(f.attenuatorResponseFR.map { String(format: "%.3f", $0) }.joined(separator: ", "))]；已接入 12 段 STFT/左右响应/Bias/StereoReduction/Smartness（近似）")

            AudioSectionLabel(text: "全局配置（只读）")
                .padding(.top, 4)
            factRow("渲染与采集", "RenderState \(f.renderState) · CaptureState \(f.captureState)")
            factRow("Capture 环境降噪", "State \(f.captureAmbientNoiseReductionState) · Floor \(f.captureAmbientNoiseReductionFloor) · Rate \(f.captureAmbientNoiseReductionRate)")
            factRow("Capture 压缩 / 噪声门", "CaptureCompressor \(f.captureCompressorState) · Level \(f.captureCompressorLevel) · NoiseGate \(f.noiseGateState) · CompressorBandNbr \(f.compressorBandNbr)",
                    detail: "采集/通信处理引擎已实现并通过离线测试；HAL 输入路由未接入，系统采集音频当前不经过该链")
            factRow("未赋值模块", "DeviceEQ / 3 段校正 EQ / MBCompressor / BassEnhancement / Clipper / VolumeBoost / Render AmbientNR",
                    detail: "本机配置未赋值，原机是否启用未知；已提供可选实现并默认关闭/中性，见“高级”页签")
            AudioNote(f.sourceNote)
        }
    }

    private var appProfileSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            AudioSectionLabel(text: "按应用 Profile（动态切换）")
            AudioNote("为当前前台应用保存模式映射；开启“应用激活时自动切换”后，切换到已映射应用会自动套用该模式。同一应用内手动改模式不会被反复覆盖。")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.frontmostAppName ?? "未识别前台应用")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(XYTheme.textPrimary)
                    Text(store.frontmostBundleID ?? "—")
                        .font(.system(size: 10.5))
                        .foregroundStyle(XYTheme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button("刷新") { store.refreshFrontmostApp() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            HStack(spacing: 10) {
                Text("当前应用映射")
                    .font(.system(size: 13))
                    .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                Spacer(minLength: 8)
                Picker("当前应用映射", selection: Binding(
                    get: { store.mappedModeForFrontmost ?? -1 },
                    set: { store.setFrontmostAppMode($0 < 0 ? nil : $0) }
                )) {
                    Text("不映射").tag(-1)
                    Text("音乐").tag(0)
                    Text("电影").tag(1)
                    Text("游戏").tag(2)
                    Text("通话").tag(3)
                }
                .labelsHidden()
                .frame(minWidth: 120, maxWidth: 160)
                .disabled(store.frontmostBundleID == nil)
            }
            HStack(spacing: 10) {
                Text("应用激活时自动切换")
                    .font(.system(size: 13))
                    .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(get: { store.appProfileAuto },
                                         set: { store.setAppProfileAuto($0) }))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel("应用激活时自动切换")
            }
            HStack(spacing: 10) {
                Text("已保存映射 \(store.appProfileCount) 条")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textSecondary)
                Spacer(minLength: 8)
                Button("清除全部映射") { store.clearAppProfiles() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(store.appProfileCount == 0)
            }
        }
        .padding(.vertical, 2)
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

    private func valueAt(_ keyPath: WritableKeyPath<AudioParams, [Float]>, _ index: Int) -> Float {
        let a = store.params[keyPath: keyPath]
        return index < a.count ? a[index] : 0
    }

    private func arrayBinding(_ keyPath: WritableKeyPath<AudioParams, [Float]>, _ index: Int) -> Binding<Double> {
        Binding(
            get: { Double(valueAt(keyPath, index)) },
            set: { newValue in
                store.edit { params in
                    var a = params[keyPath: keyPath]
                    if index < a.count {
                        a[index] = Float(newValue)
                        params[keyPath: keyPath] = a
                    }
                }
            })
    }

    private func boolArrayBinding(_ keyPath: WritableKeyPath<AudioParams, [Bool]>, _ index: Int) -> Binding<Bool> {
        Binding(
            get: {
                let a = store.params[keyPath: keyPath]
                return index < a.count ? a[index] : false
            },
            set: { newValue in
                store.edit { params in
                    var a = params[keyPath: keyPath]
                    if index < a.count {
                        a[index] = newValue
                        params[keyPath: keyPath] = a
                    }
                }
            })
    }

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

    private func slider(_ label: String, _ value: Binding<Double>,
                        _ range: ClosedRange<Double>, text: String,
                        tint: Color = XYTheme.amber) -> some View {
        AudioParamSliderRow(label: label, valueText: text, value: value,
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
