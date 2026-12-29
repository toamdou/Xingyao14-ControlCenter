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
            .shadow(color: Color.black.opacity(0.06), radius: 12, y: 4)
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
                        .lineLimit(1)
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

// MARK: - Speaker / Nahimic DSP card

struct SpeakerCard: View {
    @ObservedObject var store: TelemetryStore

    private let modeNames = ["原声", "音乐", "电影", "游戏", "通话"]
    private let factoryNames = ["音乐", "电影", "游戏", "通话"]

    /// Param controls need at least one usable route. The legacy engine is
    /// considered available when the default output is the 48 kHz speaker.
    private var controlsEnabled: Bool { store.audioHALPresent || store.audioLegacyReady }

    private var headerStatus: String {
        if store.speakerMode < 0 { return "原声" }
        return store.audioRoute == .plugin ? "HAL 处理中" : "旧路径处理中"
    }

    private var halStatusLine: String {
        guard store.audioRoute == .plugin, let status = store.audioHALStatus else {
            return store.audioStatus
        }
        return status.displayText
    }

    private var routeCaption: String {
        if store.audioHALPresent {
            return "当前使用 HAL 插件路径：处理在 coreaudiod 内完成，退出控制中心不影响发声；下方滑杆实时下发到插件（约 120 ms 防抖）。插件不在时自动回退旧 XYDSP 路径。"
        }
        if store.audioLegacyReady {
            return "当前为旧 XYDSP 路径：仅模式切换生效，下方滑杆的修改只会保存下来供 HAL 插件路径使用，不影响旧引擎。安装 HAL 插件后自动切换到插件路径。"
        }
        return "未检测到 HAL 插件设备，默认输出也不是 48 kHz 内置扬声器，音效控件已禁用。把默认输出切换到内置扬声器后恢复。"
    }

    private var sourceText: String {
        if store.audioParamsIsFactory {
            let mode = min(3, max(0, store.audioParamsBaseMode))
            return "工厂值（\(factoryNames[mode])预设）"
        }
        if store.audioParamsBaseMode >= 0 {
            return "用户值（基于\(factoryNames[min(3, max(0, store.audioParamsBaseMode))])工厂预设，已保存）"
        }
        return "用户值（启动时恢复的参数，已保存）"
    }

    var body: some View {
        VStack(spacing: 20) {
            modeCard
            outputAndTonesCard
            eqCard
            spaceCard
            dynamicsCard
            deviceAndAdvancedCard
        }
    }

    // MARK: Mode + status

    private var modeCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                AudioCardHeader(icon: "waveform", title: "内置扬声器",
                                subtitle: "ALC256 · 双声道 · 48 kHz",
                                status: headerStatus, tint: XYTheme.amber)
                segmentedModeControl
                Text(halStatusLine)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(routeCaption)
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("使用 Nahimic E005 的左右声道滤波系数。均衡、立体声扩展和压缩由本机实现，听感可能与 Windows 不同。首次开启旧路径需要系统音频录制权限；HAL 插件路径由 coreaudiod 托管、无需控制中心常驻。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Segmented pill mode selector: thin quaternary track, selected segment
    /// elevated with a material fill + subtle shadow and accent text.
    private var segmentedModeControl: some View {
        HStack(spacing: 2) {
            ForEach(-1..<4, id: \.self) { id in
                let active = store.speakerMode == id
                Button {
                    store.setSpeaker(id)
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
                .disabled(id >= 0 && !controlsEnabled)
                .opacity(id >= 0 && !controlsEnabled ? 0.4 : 1)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.055),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(XYTheme.hairline, lineWidth: 0.5))
    }

    // MARK: Output + bass/voice/treble

    private var outputAndTonesCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "slider.horizontal.3", title: "输出与音调",
                                subtitle: "主增益与低音 / 人声 / 高音三段", tint: XYTheme.amber)
                AudioSectionLabel(text: "输出")
                    .padding(.top, 8)
                slider("输入增益", \.masterInDb, -12...12,
                       text: db(store.audioParams.masterInDb))
                slider("输出增益", \.masterOutDb, -24...6,
                       text: db(store.audioParams.masterOutDb))

                AudioHairline()
                knobBlock(title: "低音增强", on: store.audioParams.bassOn,
                          binding: boolBinding(\.bassOn)) {
                    slider("低音增益", \.bassGainDb, -12...15,
                           text: db(store.audioParams.bassGainDb))
                    slider("低音频率", \.bassFreqHz, 30...300,
                           text: hz(store.audioParams.bassFreqHz))
                    slider("低音带宽 Q", \.bassQOct, 0.3...3,
                           text: String(format: "%.2f oct", store.audioParams.bassQOct))
                }

                AudioHairline()
                knobBlock(title: "人声增强", on: store.audioParams.voiceOn,
                          binding: boolBinding(\.voiceOn)) {
                    slider("人声增益", \.voiceGainDb, -12...15,
                           text: db(store.audioParams.voiceGainDb))
                    slider("人声下限", \.voiceLowHz, 200...2000,
                           text: hz(store.audioParams.voiceLowHz))
                    slider("人声上限", \.voiceHighHz, 1000...8000,
                           text: hz(store.audioParams.voiceHighHz))
                    slider("存在感", \.presenceDb, -6...12,
                           text: db(store.audioParams.presenceDb))
                }

                AudioHairline()
                knobBlock(title: "高音增强", on: store.audioParams.trebleOn,
                          binding: boolBinding(\.trebleOn)) {
                    slider("高音增益", \.trebleGainDb, -12...15,
                           text: db(store.audioParams.trebleGainDb))
                    slider("高音频率", \.trebleFreqHz, 3000...12000,
                           text: hz(store.audioParams.trebleFreqHz))
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: 10-band EQ

    private var eqCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "equalizer.3.vertical", title: "均衡 EQ",
                                subtitle: "31 Hz – 16 kHz 十段，工厂默认平直", tint: XYTheme.sky)
                AudioParamToggleRow(title: "EQ 开关", isOn: boolBinding(\.eqOn))
                    .padding(.top, 4)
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
                .disabled(!store.audioParams.eqOn)
                .opacity(store.audioParams.eqOn ? 1 : 0.4)
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Space: width / surround / reverb

    private var spaceCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "surround.sound.2.outside",
                                title: "声场、环绕与混响",
                                subtitle: "量为该效果开启时的强度", tint: XYTheme.violet)

                knobBlock(title: "声场宽度", on: store.audioParams.widthOn,
                          binding: boolBinding(\.widthOn), tint: XYTheme.violet) {
                    slider("宽度量", \.widthAmount, 0...1,
                           text: pct(store.audioParams.widthAmount), tint: XYTheme.violet)
                    slider("宽度下限", \.widthLowHz, 20...1000,
                           text: hz(store.audioParams.widthLowHz), tint: XYTheme.violet)
                    slider("宽度上限", \.widthHighHz, 1000...12000,
                           text: hz(store.audioParams.widthHighHz), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "虚拟环绕（扬声器）", on: store.audioParams.surroundOn,
                          binding: boolBinding(\.surroundOn), tint: XYTheme.violet) {
                    slider("环绕量", \.surroundAmount, 0...1,
                           text: pct(store.audioParams.surroundAmount), tint: XYTheme.violet)
                }

                AudioHairline()
                knobBlock(title: "混响", on: store.audioParams.reverbOn,
                          binding: boolBinding(\.reverbOn), tint: XYTheme.violet) {
                    slider("混响量", \.reverbAmount, 0...1,
                           text: pct(store.audioParams.reverbAmount), tint: XYTheme.violet)
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Dynamics

    private var dynamicsCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                AudioCardHeader(icon: "waveform.path.ecg", title: "动态处理",
                                subtitle: "双段压缩、限幅、DRC 与防削波衰减", tint: XYTheme.coral)

                knobBlock(title: "压缩器", on: store.audioParams.compOn,
                          binding: boolBinding(\.compOn), tint: XYTheme.coral) {
                    slider("压缩量", \.compLevel, 0...2,
                           text: String(format: "%.2f ×", store.audioParams.compLevel), tint: XYTheme.coral)
                    slider("分频频率", \.compFreqHz, 50...500,
                           text: hz(store.audioParams.compFreqHz), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 1 · 低频")
                        .padding(.top, 6)
                    slider("C1 阈值", \.c1ThrDb, -60...0, text: db(store.audioParams.c1ThrDb), tint: XYTheme.coral)
                    slider("C1 参考", \.c1RefDb, -60...0, text: db(store.audioParams.c1RefDb), tint: XYTheme.coral)
                    slider("C1 比率", \.c1Rate, 0...1, text: pct(store.audioParams.c1Rate), tint: XYTheme.coral)
                    slider("C1 释放", \.c1ReleaseSec, 0.01...1,
                           text: sec(store.audioParams.c1ReleaseSec), tint: XYTheme.coral)
                    AudioSectionLabel(text: "压缩段 2 · 高频")
                        .padding(.top, 6)
                    slider("C2 阈值", \.c2ThrDb, -60...0, text: db(store.audioParams.c2ThrDb), tint: XYTheme.coral)
                    slider("C2 参考", \.c2RefDb, -60...0, text: db(store.audioParams.c2RefDb), tint: XYTheme.coral)
                    slider("C2 比率", \.c2Rate, 0...1, text: pct(store.audioParams.c2Rate), tint: XYTheme.coral)
                    slider("C2 释放", \.c2ReleaseSec, 0.01...1,
                           text: sec(store.audioParams.c2ReleaseSec), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "限幅器", on: store.audioParams.limiterOn,
                          binding: boolBinding(\.limiterOn), tint: XYTheme.coral) {
                    slider("限幅阈值", \.limiterThrDb, -12...0,
                           text: db(store.audioParams.limiterThrDb), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "DRC", on: store.audioParams.drcOn,
                          binding: boolBinding(\.drcOn), tint: XYTheme.coral) {
                    slider("DRC 阈值", \.drcThrDb, -80...0, text: db(store.audioParams.drcThrDb), tint: XYTheme.coral)
                    slider("DRC 比率", \.drcRate, 0...1, text: pct(store.audioParams.drcRate), tint: XYTheme.coral)
                    slider("DRC 输出增益", \.drcOutDb, -12...12,
                           text: db(store.audioParams.drcOutDb), tint: XYTheme.coral)
                }

                AudioHairline()
                knobBlock(title: "衰减器（防削波）", on: store.audioParams.attOn,
                          binding: boolBinding(\.attOn), tint: XYTheme.coral) {
                    slider("衰减阈值", \.attThrDb, -30...0,
                           text: db(store.audioParams.attThrDb), tint: XYTheme.coral)
                }
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    // MARK: Device FIR + advanced

    private var deviceAndAdvancedCard: some View {
        AudioSurfaceCard {
            VStack(alignment: .leading, spacing: 10) {
                AudioCardHeader(icon: "cpu", title: "设备滤波器与高级",
                                subtitle: "设备层 FIR 与参数来源", tint: XYTheme.slate)
                AudioParamToggleRow(title: "设备优化滤波器 (FIR)", isOn: boolBinding(\.firOn))
                Text("E005 设备优化 FIR（48 kHz 专属、左右声道系数不同）。关闭后插件旁通该卷积段；非 48 kHz 输出时整链自动旁通并在状态行注明原因。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)

                AudioHairline()
                HStack(spacing: 10) {
                    Text("当前生效来源")
                        .font(.system(size: 13))
                        .foregroundStyle(XYTheme.textPrimary.opacity(0.88))
                    Spacer(minLength: 8)
                    Text(sourceText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(store.audioParamsIsFactory ? XYTheme.mint : XYTheme.amber)
                        .lineLimit(1)
                }
                .padding(.vertical, 4)
                if store.audioParamsSavePendingPrivileged {
                    Text("参数已存入本机暂存副本；写入 /Users/Shared/gpu/ctl 需要管理员授权，将在参数变化时再次尝试（或开启「免密写入」）。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(XYTheme.amber.opacity(0.95))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    Button {
                        resetToFactory()
                    } label: {
                        Label("恢复工厂值", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .disabled(!controlsEnabled)

                    Spacer(minLength: 8)
                    Button(role: .destructive) {
                        confirmDisableDriver()
                    } label: {
                        Text("停用音频驱动（标记+重启 coreaudiod）")
                    }
                    .buttonStyle(.borderless)
                    .disabled(!store.audioHALPresent)
                }
                .padding(.top, 2)
                Text("停用将写入 /Users/Shared/gpu/audio-hal-off 并重启 coreaudiod（需要管理员授权），重启期间声音会短暂中断，插件恢复为透传。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XYTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!controlsEnabled)
        .opacity(controlsEnabled ? 1 : 0.5)
    }

    /// One toggle-gated parameter block: small-caps section header + native
    /// switch, sliders dimmed while the block is off.
    private func knobBlock<Content: View>(title: String, on: Bool, binding: Binding<Bool>,
                                          tint: Color = XYTheme.amber,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            AudioParamToggleRow(title: title, isOn: binding, section: true)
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

    // MARK: Bindings + formatting

    private func binding(_ keyPath: WritableKeyPath<AudioParams, Double>) -> Binding<Double> {
        Binding(
            get: { store.audioParams[keyPath: keyPath] },
            set: { newValue in store.updateAudioParams { $0[keyPath: keyPath] = newValue } })
    }

    private func boolBinding(_ keyPath: WritableKeyPath<AudioParams, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.audioParams[keyPath: keyPath] },
            set: { newValue in store.updateAudioParams { $0[keyPath: keyPath] = newValue } })
    }

    private func eqValue(_ index: Int) -> Double {
        guard index < store.audioParams.eqBands.count else { return 0 }
        return Double(store.audioParams.eqBands[index])
    }

    private func eqBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { eqValue(index) },
            set: { newValue in
                store.updateAudioParams { params in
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

    private func eqLabel(_ centerHz: Int) -> String {
        centerHz < 1000 ? "\(centerHz) Hz" : "\(centerHz / 1000) kHz"
    }

    // MARK: Actions

    private func resetToFactory() {
        if store.audioParamsIsFactory {
            store.resetAudioParamsToFactory()
            return
        }
        let mode = store.speakerMode >= 0 ? store.speakerMode
            : (store.audioParamsBaseMode >= 0 ? store.audioParamsBaseMode : 0)
        store.confirm("恢复工厂值",
                      "将丢弃当前用户参数，恢复\(factoryNames[min(3, max(0, mode))])预设的工厂值并立即下发到插件。确定继续？") {
            store.resetAudioParamsToFactory()
        }
    }

    private func confirmDisableDriver() {
        store.confirm("停用音频驱动",
                      "将写入标记 /Users/Shared/gpu/audio-hal-off 并重启 coreaudiod（需要管理员授权）。重启后 HAL 插件只注册透传，本机恢复原声；重新启用需删除该标记并再次重启 coreaudiod。确定继续？") {
            store.disableAudioHAL(reason: "音频驱动已停用，已恢复原声")
        }
    }
}
