import SwiftUI

// MARK: - Power detail (SwiftUI, macOS 26+)
// Authoritative EC whole-machine power + source badge, charging fallback, side-by-side
// APU package reference and battery ±W, five-state powerAuthority explanation, layered
// adaptive sampling table, fixed-range charts and retained diagnostics.

enum XYAuthorityInfo: String, CaseIterable {
    case batteryEC, batteryECSupplement, chargingEC, calibratedSMU, unavailable

    init(_ authority: PowerAuthority) {
        switch authority {
        case .batteryEC: self = .batteryEC
        case .batteryECSupplement: self = .batteryECSupplement
        case .chargingEC: self = .chargingEC
        case .calibratedSMU: self = .calibratedSMU
        case .unavailable: self = .unavailable
        }
    }

    var name: String {
        switch self {
        case .batteryEC: return "batteryEC · 电池放电权威"
        case .batteryECSupplement: return "batteryECSupplement · 接电补电"
        case .chargingEC: return "chargingEC · 接电充电"
        case .calibratedSMU: return "calibratedSMU · 校准估算"
        case .unavailable: return "unavailable · 不可观测"
        }
    }

    var condition: String {
        switch self {
        case .batteryEC: return "电池在位 + EC 有效 + 未接电 + I < −150 mA → 整机功率 = P_discharge（权威）"
        case .batteryECSupplement: return "接电 + 电池补电（I < −150 mA）→ liveWatts = nil，整机负载仅知下限 ≥ P_discharge"
        case .chargingEC: return "接电 + 充电（I > +150 mA）→ EC 仅测得充电功率；UI 主读数回退为电池充电功率，APU SMU 仅作未校准参考"
        case .calibratedSMU: return "接电静置 / EC 失效 + k 有效 + 驱动新鲜 + 置信度 ≥ 0.3 → k × socketMwAvg/1000（估算）"
        case .unavailable: return "EC 门控失败且校准不可用 → 显示「—」，禁止沿用旧值冒充实时"
        }
    }
}

struct XYPowerPage: View {
    @ObservedObject var store: TelemetryStore
    let actions: XYActionProxy
    @State private var showRetained = false
    private var t: Telemetry { store.telemetry }

    var body: some View {
        GlassEffectContainer(spacing: 18) {
            VStack(alignment: .leading, spacing: 16) {
                heroCard
                HStack(alignment: .top, spacing: 14) {
                    powerChartCard
                    tempChartCard
                }
                HStack(alignment: .top, spacing: 14) {
                    apuCard
                    flowCard
                }
                authorityCard
                samplingCard
                retainedCard
            }
        }
    }

    // MARK: Hero: authoritative reading + sampling frequency

    private var heroCard: some View {
        let reading = XYDisplay.reading(t)
        let tint: Color? = reading.tone == .neutral ? nil : reading.tone.color
        return XYCard(padding: 22, tint: tint) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    XYIconTile(symbol: reading.symbol, tint: reading.tone.color, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(reading.headline)
                            .font(XYTheme26.swiftFont(.footnote, weight: .semibold))
                            .foregroundStyle(XYTheme26.cTextPrimary)
                        Text("powerAuthority · \(t.powerAuthority.rawValue)")
                            .font(XYTheme26.swiftFont(.caption2))
                            .foregroundStyle(XYTheme26.cTextSecondary)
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
                HStack(alignment: .center, spacing: 20) {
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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    freqInset.frame(width: 252)
                }
            }
        }
    }

    private var freqInset: some View {
        let sampling = XYSamplingPresentation(state: t.samplingState)
        let ec = String(format: "EC %.2f Hz 新样本", t.ecSampleHz)
        let driver = String(format: "驱动 %.2f Hz · %d ms · %d 次更新", t.driverSampleHz, t.pmMs, t.pmUpdates)
        let detail = t.driverFresh
            ? "EC 约 1 Hz 真实新样本上限，不伪造高频；SMU 分项新鲜度门控通过"
            : "驱动等待中：phx_pm_updates 未增长，SMU 分项冻结灰显，不沿用旧值"
        return XYInset(padding: 13) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                    Text("有效采样频率")
                        .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextSecondary)
                    Spacer(minLength: 0)
                    XYPill(text: sampling.title, dot: sampling.color, tint: sampling.color,
                           fill: sampling.color.opacity(0.10), stroke: sampling.color.opacity(0.26))
                }
                Text(ec)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(XYTheme26.cTextPrimary)
                Text(driver)
                    .font(XYTheme26.swiftFont(.caption2, weight: .medium, monospacedDigits: true))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("发布节流 ≤2 Hz · \(detail)")
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextTertiary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Charts

    private var powerChartCard: some View {
        let reading = XYDisplay.reading(t)
        let source = XYDisplay.source(t)
        return XYCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                XYCardHeader(icon: "chart.xyaxis.line", title: "整机功率趋势",
                             subtitle: "固定量程 0–30 W · 阈值 20 W · 最近 80 秒",
                             tint: XYTheme26.cAmber)
                XYChartView(spec: .power, samples: store.powerHistory,
                            current: reading.chartValue, isObservable: reading.isObservable,
                            estimateNote: reading.isEstimate ? "估算 · 非权威" : nil,
                            emptyTextOverride: source.chartEmptyText)
                    .frame(height: 138)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var tempChartCard: some View {
        let temp = t.gfxTemp > 0 ? t.gfxTemp : t.socTemp
        return XYCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                XYCardHeader(icon: "thermometer.medium", title: "GPU 温度趋势",
                             subtitle: "固定量程 30–100 °C · 阈值 80 °C · 最近 80 秒",
                             tint: XYTheme26.cSky)
                XYChartView(spec: .temperature, samples: store.tempHistory,
                            current: temp > 0 ? temp : nil, isObservable: temp > 0)
                    .frame(height: 138)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Parallel cards: APU package reference & battery flow

    private var apuCard: some View {
        let calibrated = t.powerConfidence >= 0.3
        let apuText = XYDisplay.apuEstimate(t)
        return XYCard(padding: 16, tint: XYTheme26.cSky) {
            VStack(alignment: .leading, spacing: 10) {
                XYCardHeader(icon: "cpu", title: "APU 封装 · SMU 分项",
                             subtitle: "debug.phx_pm_apu_mw · 非整机功率", tint: XYTheme26.cSky)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(apuText)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(t.driverFresh ? XYTheme26.cSky : XYTheme26.cTextTertiary)
                    XYPill(text: calibrated ? "已校准 k=\(String(format: "%.2f", t.calibrationK))" : "未校准参考",
                           tint: calibrated ? XYTheme26.cSky : XYTheme26.cTextSecondary,
                           fill: calibrated ? XYTheme26.cSkySoft : XYTheme26.cControlFill,
                           stroke: calibrated ? XYTheme26.cSkyLine : XYTheme26.cHairline)
                    Spacer(minLength: 0)
                }
                Text(t.driverFresh
                     ? "SMU 原始封装估算，仅用于分项诊断；未校准参考，绝不冒充整机 liveWatts。"
                     : "驱动等待中 · SMU 分项冻结灰显，不沿用旧值。")
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    metricChip("Socket 平均", UniqueFormatter.watts(Double(t.socketMwAvg) / 1000))
                    metricChip("Core 平均", UniqueFormatter.watts(Double(t.coreMwAvg) / 1000))
                    metricChip("SoC", UniqueFormatter.watts(Double(t.socMw) / 1000))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var flowCard: some View {
        let flow = XYDisplay.batteryFlow(t)
        let direction = t.battCharging ? "充电" : (t.battWatts < -0.05 ? "放电" : "静置")
        let dirTint: Color = t.battCharging ? XYTheme26.cMint : (t.battWatts < -0.05 ? XYTheme26.cAmber : XYTheme26.cTextSecondary)
        return XYCard(padding: 16, tint: t.battCharging ? XYTheme26.cMint : nil) {
            VStack(alignment: .leading, spacing: 10) {
                XYCardHeader(icon: "battery.100.bolt", title: "电池充 / 放电",
                             subtitle: "AppleSmartBattery EC · 带符号 ±W · 二补码 + 饱和门控",
                             tint: t.battCharging ? XYTheme26.cMint : XYTheme26.cOk)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(flow)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(t.battCharging ? XYTheme26.cMint : XYTheme26.cTextPrimary)
                    XYPill(text: direction, tint: dirTint,
                           fill: dirTint.opacity(0.11), stroke: dirTint.opacity(0.26))
                    Spacer(minLength: 0)
                }
                Text("EC 是电池端口功率权威源 · + 充电 / − 放电；电池供电时即整机功率权威值。")
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    metricChip("电压", "\(t.battVoltage) mV")
                    metricChip("电流", "\(t.battCurrentMa) mA")
                    metricChip("循环", "\(t.battCycle) 次")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func metricChip(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(XYTheme26.swiftFont(.caption2))
                .foregroundStyle(XYTheme26.cTextTertiary)
                .lineLimit(1)
            Text(value)
                .font(XYTheme26.swiftFont(.caption2, weight: .semibold, monospacedDigits: true))
                .foregroundStyle(XYTheme26.cTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(XYTheme26.cInsetFill))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(XYTheme26.cHairline, lineWidth: 0.6))
    }

    // MARK: Five-state authority explanation

    private var authorityCard: some View {
        XYCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                XYCardHeader(icon: "slider.horizontal.3", title: "功率权威仲裁 · 五态说明",
                             subtitle: "接电时绝不把 apuMw 冒充整机功率 · 当前 powerAuthority = \(t.powerAuthority.rawValue)",
                             tint: XYTheme26.cAmber)
                VStack(spacing: 6) {
                    ForEach(XYAuthorityInfo.allCases, id: \.rawValue) { info in
                        authorityRow(info, active: info.rawValue == t.powerAuthority.rawValue)
                    }
                }
            }
        }
    }

    private func authorityRow(_ info: XYAuthorityInfo, active: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? XYTheme26.cAmber : XYTheme26.cTextTertiary)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(info.name)
                    .font(XYTheme26.swiftFont(.caption1, weight: .semibold, monospacedDigits: true))
                    .foregroundStyle(active ? XYTheme26.cAmber : XYTheme26.cTextPrimary)
                Text(info.condition)
                    .font(XYTheme26.swiftFont(.caption2))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            if active { XYPill(text: "当前", tint: XYTheme26.cAmber, fill: XYTheme26.cAmberSoft, stroke: XYTheme26.cAmberLine) }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(active ? XYTheme26.cAmberSoft : XYTheme26.cInsetFill))
        .overlay(shape.strokeBorder(active ? XYTheme26.cAmberLine : XYTheme26.cHairline, lineWidth: 0.8))
    }

    // MARK: Adaptive sampling table

    private var samplingCard: some View {
        let sampling = XYSamplingPresentation(state: t.samplingState)
        let channels = sampling.channels
        return XYCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                XYCardHeader(icon: "clock.badge.checkmark", title: "自适应采样状态机",
                             subtitle: "低耗电分层采样 · 可见性 / IOKit 事件 / 睡眠唤醒驱动 · 六态",
                             tint: XYTheme26.cOk) {
                    XYPill(text: sampling.title, dot: sampling.color, tint: sampling.color,
                           fill: sampling.color.opacity(0.10), stroke: sampling.color.opacity(0.26))
                }
                Text(sampling.summary)
                    .font(XYTheme26.swiftFont(.caption1))
                    .foregroundStyle(XYTheme26.cTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                tableHeader
                VStack(spacing: 0) {
                    ForEach(Array(channels.enumerated()), id: \.offset) { idx, c in
                        channelRow(idx: idx, c: c)
                        if idx < channels.count - 1 {
                            Rectangle().fill(XYTheme26.cHairline).frame(height: 0.6)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(XYTheme26.cInsetFill))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(XYTheme26.cHairline, lineWidth: 0.8))
            }
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 8) {
            Text("通道").frame(width: 92, alignment: .leading)
            Text("内容").frame(maxWidth: .infinity, alignment: .leading)
            Text("间隔").frame(width: 98, alignment: .leading)
            Text("有效新样本").frame(width: 94, alignment: .trailing)
            Text("状态").frame(width: 40, alignment: .trailing)
        }
        .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
        .foregroundStyle(XYTheme26.cTextTertiary)
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private func channelRow(idx: Int, c: XYSamplingPresentation.ChannelRow) -> some View {
        let hz: String
        switch idx {
        case 0: hz = String(format: "EC %.2f Hz", t.ecSampleHz)
        case 1: hz = String(format: "驱动 %.2f Hz", t.driverSampleHz)
        case 2: hz = String(format: "有效 %.2f Hz", t.effectiveSampleHz)
        default: hz = "事件触发"
        }
        return HStack(spacing: 8) {
            Text(c.channel)
                .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                .foregroundStyle(XYTheme26.cTextPrimary)
                .frame(width: 92, alignment: .leading)
            Text(c.content)
                .font(XYTheme26.swiftFont(.caption2))
                .foregroundStyle(XYTheme26.cTextSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(c.interval)
                .font(XYTheme26.swiftFont(.caption2, monospacedDigits: true))
                .foregroundStyle(XYTheme26.cTextSecondary)
                .frame(width: 98, alignment: .leading)
            Text(hz)
                .font(XYTheme26.swiftFont(.caption2, weight: .medium, monospacedDigits: true))
                .foregroundStyle(XYTheme26.cTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 94, alignment: .trailing)
            Text(c.active ? "运行" : "暂停")
                .font(XYTheme26.swiftFont(.caption2, weight: .semibold))
                .foregroundStyle(c.active ? XYTheme26.cOk : XYTheme26.cTextTertiary)
                .frame(width: 40, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
    }

    // MARK: Retained diagnostics (PowerLab / PowerCard / Platform54)

    private var retainedCard: some View {
        XYCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                XYCardHeader(icon: "wrench.and.screwdriver.fill", title: "高级诊断 · 保留视图",
                             subtitle: "PowerLabCard · PowerCard · Platform54 · 完整保留既有电源策略能力",
                             tint: XYTheme26.cTextSecondary) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { showRetained.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Text(showRetained ? "收起诊断" : "展开诊断")
                            Image(systemName: showRetained ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(XYTheme26.swiftFont(.caption1, weight: .semibold))
                        .foregroundStyle(XYTheme26.cTextPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(XYTheme26.cControlFill))
                        .overlay(Capsule().strokeBorder(XYTheme26.cHairline, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
                if showRetained {
                    VStack(alignment: .leading, spacing: 16) {
                        PowerLabCard(store: store)
                        PowerCard(store: store)
                        Platform54(store: store)
                    }
                    .transition(.opacity)
                }
            }
        }
    }
}
