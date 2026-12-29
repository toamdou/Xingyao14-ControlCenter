import SwiftUI

/// 总览仪表盘：功耗主视觉 + 四个环形仪表 + 实时曲线 + 关键读数 + 快捷操作。
struct DashboardView: View {
    @ObservedObject var store: TelemetryStore
    private var t: Telemetry { store.telemetry }

    var body: some View {
        VStack(spacing: 16) {
            heroCard

            HStack(spacing: 16) {
                chartCard(title: "功率曲线", subtitle: "最近 80 秒 · 每 2 秒采样",
                          current: String(format: "%.1f W", t.liveWatts),
                          samples: store.powerHistory, tint: XYTheme.amber, ceiling: 25)
                chartCard(title: "GPU 温度曲线", subtitle: "最近 80 秒 · GFX 传感器",
                          current: "\(Int(t.gfxTemp))°C",
                          samples: store.tempHistory, tint: XYTheme.coral, ceiling: 90)
            }

            metricsCard
            quickActionsCard
        }
    }

    // MARK: Hero

    private var heroCard: some View {
        SurfaceCard(radius: 24, padding: 20, glow: XYTheme.amber) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Circle().fill(XYTheme.mint).frame(width: 6, height: 6)
                        Text(t.battExternal ? "实时 APU 功耗 · SMU" : "实时整机功耗 · 电池侧")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(XYTheme.textSecondary)
                        Spacer(minLength: 0)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(format: "%.1f", t.liveWatts))
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme.textPrimary)
                        Text("W")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(XYTheme.textSecondary)
                    }
                    Text(powerSubtitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XYTheme.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        ProgressBar(value: Double(t.battPct) / 100.0,
                                    tint: t.battCharging ? XYTheme.mint : XYTheme.amber,
                                    height: 5)
                            .frame(width: 112)
                        Text("\(t.battPct)%")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(XYTheme.textSecondary)
                    }
                }
                .frame(minWidth: 178, alignment: .leading)

                Spacer(minLength: 0)

                HStack(alignment: .top, spacing: 14) {
                    ArcGauge(value: t.liveWatts, maxValue: 45, title: "实时功率",
                             display: String(format: "%.1f", t.liveWatts), unit: "W", tint: XYTheme.amber)
                    ArcGauge(value: t.gfxTemp, maxValue: 95, title: "GPU 温度",
                             display: "\(Int(t.gfxTemp))", unit: "°C", tint: XYTheme.coral)
                    ArcGauge(value: Double(t.gfxClk), maxValue: 2700, title: "GPU 频率",
                             display: "\(t.gfxClk)", unit: "MHz", tint: XYTheme.sky)
                    ArcGauge(value: Double(t.epp >= 0 ? t.epp : 0), maxValue: 255, title: "CPPC EPP",
                             display: t.epp >= 0 ? "\(t.epp)" : "—", tint: XYTheme.mint)
                }
            }
        }
    }

    private var powerSubtitle: String {
        if t.battExternal {
            return t.battCharging ? "外接电源 · 充电中" : "外接电源 · 已接通"
        }
        if t.battRemainingMin > 0 {
            let h = t.battRemainingMin / 60
            let m = t.battRemainingMin % 60
            return h > 0 ? "电池供电 · 预计剩余 \(h) 小时 \(m) 分钟" : "电池供电 · 预计剩余 \(m) 分钟"
        }
        return "电池供电"
    }

    // MARK: Charts

    private func chartCard(title: String, subtitle: String, current: String,
                           samples: [Double], tint: Color, ceiling: Double) -> some View {
        SurfaceCard(radius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(XYTheme.textPrimary)
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(XYTheme.textTertiary)
                    }
                    Spacer()
                    Text(current)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(tint)
                }
                Sparkline(samples: samples, tint: tint, maxValue: ceiling)
                    .frame(height: 62)
            }
        }
    }

    // MARK: Key readings

    private var metricsCard: some View {
        SurfaceCard(radius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(icon: "square.grid.2x2.fill", title: "关键读数",
                           subtitle: "实时采样 · 每 2 秒刷新", tint: XYTheme.sky)
                let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10),
                               GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: columns, spacing: 10) {
                    MetricCell(label: "APU 功率", value: "\(t.apuMw) mW")
                    MetricCell(label: "Socket 平均", value: "\(t.socketMwAvg) mW")
                    MetricCell(label: "GFX / SoC 温度", value: "\(Int(t.gfxTemp))° / \(Int(t.socTemp))°")
                    MetricCell(label: "GPU 占用", value: "\(t.gfxBusy)%")
                    MetricCell(label: "GPU 上限", value: "\(t.effectiveGpuCap) MHz")
                    MetricCell(label: "GFXOFF", value: t.gfxoff == 1 ? "开启 · \(t.gfxoffState)" : "关闭")
                    MetricCell(label: "电池瞬时功率", value: String(format: "%.1f W", t.battWatts))
                    MetricCell(label: "循环 / 满充容量", value: "\(t.battCycle) 次 · \(t.battFullMah) mAh")
                    MetricCell(label: "AUX 亮度", value: t.auxBrightnessMNits > 0 ? "\(t.auxBrightnessMNits / 1000) nits" : "系统管理")
                    MetricCell(label: "零拷贝帧 / 故障", value: "\(t.zcFlips) / \(t.zcFaults)",
                               tint: t.zcFaults > 0 ? XYTheme.coral : XYTheme.textPrimary)
                    MetricCell(label: "VCN 提交 / 卡死", value: "\(t.vcnSubmits) / \(t.vcnStuck)",
                               tint: t.vcnStuck > 0 ? XYTheme.coral : XYTheme.textPrimary)
                    MetricCell(label: "Wi-Fi 速率 / 信号", value: "\(t.wifiTxMbps) Mbps · \(t.wifiRssi) dBm")
                }
            }
        }
    }

    // MARK: Quick actions

    private var quickActionsCard: some View {
        SurfaceCard(radius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(icon: "bolt.badge.clock.fill", title: "快捷操作",
                           subtitle: "一键切换场景与送显模式", tint: XYTheme.amber)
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
                HStack(spacing: 10) {
                    QuickActionTile(icon: "bolt.slash.fill",
                                    title: "永久零拷贝",
                                    caption: t.zcPermanent ? "已启用 · 点击停用" : (t.zcWaiting ? "等待桌面稳定" : "点击启用"),
                            tint: XYTheme.sky, enabled: t.zcPermanent || (t.zcEnabled == 0 && !t.zcWaiting && t.zcFaults == 0)) {
                            let enable = !t.zcPermanent
                            store.run(enable ? "已请求持续零拷贝" : "已恢复 SSE") { try ControlBridge.setPersistentZeroCopy(enable) }
                        }
                    QuickActionTile(icon: "timer", title: "零拷贝验证",
                                    caption: "单次最长 90 秒",
                                    tint: XYTheme.sky, enabled: t.zcEnabled == 0 && !t.zcWaiting) {
                        runZeroCopyCheck()
                    }
                    QuickActionTile(icon: "arrow.uturn.backward.circle.fill", title: "回退 SSE",
                                    caption: t.zcEnabled == 1 ? "切回稳定送显" : t.zcMode,
                                    tint: XYTheme.mint, enabled: t.zcEnabled == 1) {
                        fallbackToSSE()
                    }
                    QuickActionTile(icon: "heart.text.square.fill", title: "驱动体检",
                                    caption: "\(okCount)/\(store.healthItems.count) 项正常",
                                    tint: XYTheme.violet) {
                        NotificationCenter.default.post(name: .xingyaoSelectSection, object: SidebarSection.health.rawValue)
                    }
                }
            }
        }
    }

    private var okCount: Int { store.healthItems.filter { $0.level == .ok }.count }

    // MARK: Actions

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
}

extension Notification.Name {
    static let xingyaoSelectSection = Notification.Name("local.xingyao.cc.selectSection")
}
