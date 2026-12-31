import SwiftUI

// MARK: - Overview (three-layer IA deduplication, §4.3)
// Only: whole-machine three readings (power / temperature / battery) + health summary
// + 3 core presets + domain jump. No 12-cell detail grid, no ArcGauge.

struct XYOverviewPage: View {
    @ObservedObject var store: TelemetryStore
    let actions: XYActionProxy
    private var t: Telemetry { store.telemetry }

    var body: some View {
        GlassEffectContainer(spacing: 18) {
            VStack(alignment: .leading, spacing: 16) {
                heroCard
                presetsCard
                domainsCard
            }
        }
    }

    // MARK: Hero: single authoritative reading + three whole-machine readings

    private var heroCard: some View {
        let reading = XYDisplay.reading(t)
        let source = XYDisplay.source(t)
        let apuRef = t.driverFresh ? UniqueFormatter.watts(t.apuEstimateWatts) : "等待驱动"
        let sampling = XYSamplingPresentation(state: t.samplingState)
        let tint: Color? = reading.tone == .neutral ? nil : reading.tone.color

        return XYCard(padding: 22, tint: tint) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 10) {
                    XYIconTile(symbol: reading.symbol, tint: reading.tone.color, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(reading.headline)
                            .font(XYTheme26.swiftFont(.footnote, weight: .semibold))
                            .foregroundStyle(XYTheme26.cTextPrimary)
                        Text(t.driverFresh
                             ? String(format: "EC %.2f Hz · 驱动 %.2f Hz · 采样 %@ · 输出 ≤2 Hz", t.ecSampleHz, t.driverSampleHz, sampling.title)
                             : "EC \(String(format: "%.2f", t.ecSampleHz)) Hz · 驱动等待中 · 采样 \(sampling.title)")
                            .font(XYTheme26.swiftFont(.caption2, monospacedDigits: true))
                            .foregroundStyle(XYTheme26.cTextSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    XYPill(text: reading.badge,
                           dot: reading.tone == .neutral ? nil : reading.tone.color,
                           tint: reading.tone == .neutral ? XYTheme26.cTextSecondary : reading.tone.color,
                           fill: reading.tone.soft, stroke: reading.tone.line)
                    if reading.isEstimate {
                        XYPill(text: "估算 · 非权威", symbol: "exclamationmark.triangle.fill",
                               tint: XYTheme26.cSky, fill: XYTheme26.cSkySoft, stroke: XYTheme26.cSkyLine)
                    }
                }

                HStack(alignment: .center, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(reading.value)
                                .font(.system(size: 58, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(reading.tone.color)
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                            if !reading.unit.isEmpty {
                                Text(reading.unit)
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .foregroundStyle(reading.tone.color)
                            }
                        }
                        Text(reading.note)
                            .font(XYTheme26.swiftFont(.caption1))
                            .foregroundStyle(XYTheme26.cTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineLimit(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    XYChartView(spec: .power.compactVersion(maxPoints: 24),
                                samples: store.powerHistory,
                                current: reading.chartValue,
                                isObservable: reading.isObservable,
                                estimateNote: reading.isEstimate ? "估算" : nil,
                                emptyTextOverride: reading.isCharging ? "整机负载不可观测" : source.chartEmptyText)
                        .frame(width: 232, height: 92)
                        .accessibilityHidden(true)
                }

                HStack(spacing: 10) {
                    readingTile(icon: "thermometer.medium", label: "GPU 温度",
                                value: XYDisplay.temperature(t),
                                note: "GFX 传感器 · 阈值 80 °C",
                                tint: XYTheme26.cSky, progress: nil)
                    readingTile(icon: "battery.75percent", label: "电池电量",
                                value: XYDisplay.percent(t),
                                note: batteryNote,
                                tint: t.battCharging ? XYTheme26.cMint : XYTheme26.cAmber,
                                progress: Double(max(0, min(100, t.battPct))) / 100)
                    readingTile(icon: "cpu", label: "APU 封装 · SMU",
                                value: apuRef,
                                note: t.driverFresh ? "未校准参考 · 绝非整机功率" : "phx_pm 驱动等待中",
                                tint: t.driverFresh ? XYTheme26.cSky : XYTheme26.cTextTertiary,
                                progress: nil)
                }
            }
        }
    }

    private var batteryNote: String {
        if t.battCharging { return "充电中 · \(XYDisplay.chargeFlow(t))" }
        if t.battExternal { return "接电 · 未充电" }
        if t.battRemainingMin >= 0 {
            return String(format: "预计剩余 %d 小时 %02d 分钟", t.battRemainingMin / 60, t.battRemainingMin % 60)
        }
        return "电池供电 · \(XYDisplay.batteryFlow(t))"
    }

    private func readingTile(icon: String, label: String, value: String, note: String,
                             tint: Color, progress: Double?) -> some View {
        XYInset(padding: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(label)
                        .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                    Spacer(minLength: 0)
                }
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint == XYTheme26.cAmber || tint == XYTheme26.cMint ? XYTheme26.cTextPrimary : tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let progress {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(XYTheme26.cTrack)
                            Capsule()
                                .fill(LinearGradient(colors: [tint.opacity(0.55), tint],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(5, geo.size.width * CGFloat(min(1, max(0, progress)))))
                        }
                    }
                    .frame(height: 4)
                }
                Text(note)
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    // MARK: Core presets

    private var presetsCard: some View {
        let busy = store.commandBus.isBusy || store.busy
        let profile = t.xyProfile
        return XYCard(padding: 18, tint: XYTheme26.cAmber) {
            VStack(alignment: .leading, spacing: 12) {
                XYCardHeader(icon: "dial.medium.fill", title: "核心预设",
                             subtitle: "写入经统一状态机确认 · 无静默吞点击 · 当前：\(profileTitle(profile))",
                             tint: XYTheme26.cAmber) {
                    if busy {
                        XYPill(text: "写入中", symbol: "clock", tint: XYTheme26.cAmber,
                               fill: XYTheme26.cAmberSoft, stroke: XYTheme26.cAmberLine)
                    }
                }
                HStack(spacing: 10) {
                    presetTile("eco", "超级续航", "leaf.fill", "低功耗 · 60 Hz", XYTheme26.cMint, profile: profile, busy: busy)
                    presetTile("balanced", "智能均衡", "dial.medium.fill", "日常推荐 · 120 Hz", XYTheme26.cAmber, profile: profile, busy: busy)
                    presetTile("perf", "满血性能", "flame.fill", "响应优先 · 解封上限", XYTheme26.cError, profile: profile, busy: busy)
                }
            }
        }
    }

    private func profileTitle(_ key: String) -> String {
        switch key {
        case "eco": return "超级续航"
        case "perf": return "满血性能"
        case "balanced": return "智能均衡"
        case "original": return "基础策略"
        case "adaptive": return "自适应"
        case "quiet": return "安静"
        default: return key
        }
    }

    private func presetTile(_ key: String, _ title: String, _ symbol: String, _ caption: String,
                            _ tint: Color, profile: String, busy: Bool) -> some View {
        let active = profile == key
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            actions.submitPreset(key)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(tint.opacity(active ? 0.26 : 0.14))
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(XYTheme26.swiftFont(.footnote, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextPrimary)
                        .lineLimit(1)
                    Text(caption)
                        .font(XYTheme26.swiftFont(.caption2))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if active {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(shape.fill(active ? tint.opacity(0.12) : XYTheme26.cControlFill))
            .overlay(shape.strokeBorder(active ? tint.opacity(0.46) : XYTheme26.cHairline, lineWidth: 0.8))
            .contentShape(shape)
        }
        .buttonStyle(XYTileButtonStyle(active: active, tint: tint))
        .disabled(busy)
        .opacity(busy && !active ? 0.62 : 1)
        .accessibilityLabel("\(title)预设\(active ? "，当前已启用" : "")")
    }

    // MARK: Domain jump

    private var domainsCard: some View {
        let domains: [(AppSection, String, String, Color)] = [
            (.power, "功率仲裁 · GFXOFF · 采样", "bolt.fill", XYTheme26.cAmber),
            (.display, "刷新率 · DRR · 零拷贝", "display", XYTheme26.cSky),
            (.video, "VCN · AV1 · HEVC", "film.stack.fill", XYTheme26.cIndigo),
            (.network, "Wi-Fi · AWDL · 修复", "wifi", XYTheme26.cMint),
            (.audio, "星耀音效 · FIR 引擎", "waveform", XYTheme26.cAmber),
            (.system, "菜单栏 · 授权 · 诊断", "slider.horizontal.3", XYTheme26.cTextSecondary)
        ]
        return XYCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                XYCardHeader(icon: "arrow.up.right", title: "按域进入",
                             subtitle: "读数在上、策略在下 · 详情不再回到总览重复",
                             tint: XYTheme26.cSky)
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ], spacing: 10) {
                    ForEach(domains, id: \.0) { item in
                        domainTile(section: item.0, subtitle: item.1, symbol: item.2, tint: item.3)
                    }
                }
            }
        }
    }

    private func domainTile(section: AppSection, subtitle: String, symbol: String, tint: Color) -> some View {
        Button {
            actions.navigate(section, from: .sidebar)
        } label: {
            HStack(spacing: 10) {
                XYIconTile(symbol: symbol, tint: tint, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(XYTheme26.swiftFont(.footnote, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(XYTheme26.swiftFont(.caption2))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(XYTheme26.cTextTertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .xyHoverSurface(active: false, tint: tint, radius: 14, baseFill: XYTheme26.cControlFill.opacity(0.55))
        }
        .buttonStyle(XYTileButtonStyle())
        .accessibilityLabel("\(section.title)：\(subtitle)")
    }
}
