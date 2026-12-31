import AppKit
import QuartzCore
import SwiftUI

// MARK: - Shared chart specification (§7)
// One ChartSpec drives both the main window and the popover so the same metric
// always has the same fixed Y range, threshold, color and formatting.

struct ChartSpec {
    enum Metric {
        case power
        case temperature
    }

    let metric: Metric
    let title: String
    let yMin: Double
    let yMax: Double
    let threshold: Double
    let thresholdLabel: String
    let color: NSColor
    let maxPoints: Int
    let compact: Bool
    let emptyText: String
    let formatValue: (Double) -> String

    var legendTitle: String {
        switch metric {
        case .power: return "整机功率"
        case .temperature: return "GPU 温度"
        }
    }

    static let power = ChartSpec(
        metric: .power,
        title: "整机功率趋势 · 固定量程 0–30 W",
        yMin: 0, yMax: 30,
        threshold: 20, thresholdLabel: "阈值 20 W",
        color: XYTheme26.amber,
        maxPoints: 40, compact: false,
        emptyText: "整机负载不可观测 · 不伪造权威值",
        formatValue: { String(format: "%.1f W", $0) }
    )

    static let temperature = ChartSpec(
        metric: .temperature,
        title: "GPU 温度趋势 · 固定量程 30–100 °C",
        yMin: 30, yMax: 100,
        threshold: 80, thresholdLabel: "阈值 80 °C",
        color: XYTheme26.sky,
        maxPoints: 40, compact: false,
        emptyText: "温度数据不可用",
        formatValue: { String(format: "%d °C", Int($0.rounded())) }
    )

    func compactVersion(maxPoints: Int) -> ChartSpec {
        ChartSpec(metric: metric, title: title, yMin: yMin, yMax: yMax,
                  threshold: threshold, thresholdLabel: thresholdLabel,
                  color: color, maxPoints: maxPoints, compact: true,
                  emptyText: emptyText, formatValue: formatValue)
    }
}

// MARK: - CAShapeLayer chart (no CADisplayLink, no persistent animation loop)
// CGPath is rebuilt only when update(samples:) is called on a newly published sample.

final class ChartLayerView: NSView {
    let spec: ChartSpec
    private let gridLayer = CAShapeLayer()
    private let thresholdLayer = CAShapeLayer()
    private let areaLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()
    private let endDotLayer = CAShapeLayer()
    private let emptyBoxLayer = CAShapeLayer()
    private let legendSwatch = CAShapeLayer()

    private let legendText = CATextLayer()
    private let thresholdText = CATextLayer()
    private let tickLeft = CATextLayer()
    private let tickMiddle = CATextLayer()
    private let tickRight = CATextLayer()
    private let yMinText = CATextLayer()
    private let yMaxText = CATextLayer()
    private let emptyText = CATextLayer()

    private var lastSignature = ""
    private var plotRect: CGRect = .zero
    private var isObservable = true
    private var lastLegend = ""

    init(spec: ChartSpec) {
        self.spec = spec
        super.init(frame: .zero)
        wantsLayer = true
        setupLayers()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    private func setupLayers() {
        guard let root = layer else { return }
        [gridLayer, thresholdLayer, areaLayer, lineLayer, endDotLayer,
         emptyBoxLayer, legendSwatch].forEach { root.addSublayer($0) }

        gridLayer.lineWidth = XYTheme26.Radius.hairline
        gridLayer.fillColor = nil

        thresholdLayer.lineWidth = XYTheme26.Radius.hairline
        thresholdLayer.lineDashPattern = [4, 4]
        thresholdLayer.fillColor = nil

        areaLayer.lineWidth = 0
        lineLayer.lineWidth = 2
        lineLayer.lineCap = .round
        lineLayer.lineJoin = .round
        lineLayer.fillColor = nil

        endDotLayer.lineWidth = 0

        emptyBoxLayer.lineWidth = XYTheme26.Radius.hairline
        emptyBoxLayer.lineDashPattern = [4, 4]
        emptyBoxLayer.fillColor = nil

        legendSwatch.cornerRadius = 1.5

        for textLayer in [legendText, thresholdText, tickLeft, tickMiddle, tickRight,
                          yMinText, yMaxText, emptyText] {
            textLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
            textLayer.font = XYTheme26.font(.caption2, weight: .medium)
            textLayer.fontSize = XYTheme26.font(.caption2).pointSize
            textLayer.isWrapped = false
            root.addSublayer(textLayer)
        }
        refreshColors()
    }

    private func refreshColors() {
        gridLayer.strokeColor = XYTheme26.grid.cgColor
        thresholdLayer.strokeColor = spec.color.withAlpha(0.55).cgColor
        areaLayer.fillColor = spec.color.withAlpha(0.10).cgColor
        lineLayer.strokeColor = spec.color.cgColor
        endDotLayer.fillColor = spec.color.cgColor
        emptyBoxLayer.strokeColor = XYTheme26.hairlineStrong.cgColor
        legendSwatch.backgroundColor = spec.color.cgColor
        legendText.foregroundColor = XYTheme26.textSecondary.cgColor
        thresholdText.foregroundColor = spec.color.cgColor
        for t in [tickLeft, tickMiddle, tickRight, yMinText, yMaxText] {
            t.foregroundColor = XYTheme26.textTertiary.cgColor
        }
        emptyText.foregroundColor = XYTheme26.textSecondary.cgColor
        updateTextFonts()
    }

    private func updateTextFonts() {
        let font = XYTheme26.font(.caption2, weight: .medium)
        for t in [legendText, thresholdText, tickLeft, tickMiddle, tickRight,
                  yMinText, yMaxText, emptyText] {
            t.font = font
            t.fontSize = font.pointSize
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
        lastSignature = ""
        layoutStaticElements()
    }

    override func layout() {
        super.layout()
        let changed = plotRect != computedPlotRect()
        plotRect = computedPlotRect()
        if changed || lastSignature.isEmpty {
            lastSignature = ""
            layoutStaticElements()
        }
    }

    private func computedPlotRect() -> CGRect {
        let left: CGFloat = spec.compact ? 4 : 34
        let right: CGFloat = spec.compact ? 4 : 52
        let top: CGFloat = spec.compact ? 14 : 30
        let bottom: CGFloat = spec.compact ? 14 : 24
        return CGRect(x: left, y: top,
                      width: max(1, bounds.width - left - right),
                      height: max(1, bounds.height - top - bottom))
    }

    private func layoutStaticElements() {
        let p = plotRect
        // Horizontal grid at min / mid / max + vertical guides at −80s / −40s / now.
        let grid = CGMutablePath()
        for frac in [0.0, 0.5, 1.0] {
            let y = yForFraction(frac)
            grid.move(to: CGPoint(x: p.minX, y: y))
            grid.addLine(to: CGPoint(x: p.maxX, y: y))
        }
        for frac in [0.0, 0.5, 1.0] {
            let x = p.minX + p.width * CGFloat(frac)
            grid.move(to: CGPoint(x: x, y: p.minY))
            grid.addLine(to: CGPoint(x: x, y: p.maxY))
        }
        gridLayer.path = grid

        let thresholdY = yForValue(spec.threshold)
        let th = CGMutablePath()
        th.move(to: CGPoint(x: p.minX, y: thresholdY))
        th.addLine(to: CGPoint(x: p.maxX, y: thresholdY))
        thresholdLayer.path = th

        legendSwatch.frame = CGRect(x: p.minX, y: 6, width: 10, height: 3)
        legendText.frame = CGRect(x: p.minX + 15, y: 0, width: p.width - 15, height: 16)
        thresholdText.string = spec.thresholdLabel
        thresholdText.frame = CGRect(x: p.maxX - (spec.compact ? 0 : 74), y: thresholdY - 8,
                                     width: spec.compact ? p.width : 74, height: 16)
        thresholdText.alignmentMode = spec.compact ? .left : .right

        tickLeft.string = "−80s"
        tickMiddle.string = "−40s"
        tickRight.string = "现在"
        let tickY = p.maxY + 4
        tickLeft.frame = CGRect(x: p.minX, y: tickY, width: 46, height: 16)
        tickMiddle.frame = CGRect(x: p.minX + p.width * 0.5 - 23, y: tickY, width: 46, height: 16)
        tickRight.frame = CGRect(x: p.maxX - 34, y: tickY, width: 40, height: 16)
        tickRight.alignmentMode = .right

        yMinText.string = spec.compact ? "" : String(format: spec.metric == .power ? "%d W" : "%d °C", Int(spec.yMin))
        yMaxText.string = spec.compact ? "" : String(format: spec.metric == .power ? "%d W" : "%d °C", Int(spec.yMax))
        yMinText.frame = CGRect(x: 0, y: p.maxY - 8, width: 32, height: 16)
        yMaxText.frame = CGRect(x: 0, y: p.minY - 8, width: 32, height: 16)
        yMinText.alignmentMode = .right
        yMaxText.alignmentMode = .right

        emptyBoxLayer.frame = p
        let dashed = CGPath(roundedRect: p, cornerWidth: 8, cornerHeight: 8, transform: nil)
        emptyBoxLayer.path = dashed
        emptyText.string = spec.emptyText
        emptyText.alignmentMode = .center
        emptyText.frame = CGRect(x: p.minX + 8, y: p.midY - 9, width: p.width - 16, height: 20)

        if !spec.compact {
            legendText.string = lastLegend.isEmpty ? "\(spec.legendTitle) · —" : lastLegend
        } else {
            legendText.string = ""
            legendSwatch.isHidden = true
        }
    }

    /// Called only when new telemetry is published; never from a display link.
    /// - Parameters:
    ///   - samples: time series (latest last), clipped to spec.maxPoints.
    ///   - current: current authoritative formatted value for the legend.
    ///   - isObservable: false renders the empty-state explanation rather than a fabricated curve.
    ///   - estimateNote: appended to the legend when the value is a calibrated estimate.
    func update(samples: [Double], current: Double?, isObservable: Bool, estimateNote: String? = nil) {
        let visible = Array(samples.suffix(spec.maxPoints))
        let legendValue: String
        if let current, isObservable {
            legendValue = spec.formatValue(current)
        } else {
            legendValue = "—"
        }
        var legend = "\(spec.legendTitle) · \(legendValue)"
        if let estimateNote, isObservable { legend += " · \(estimateNote)" }
        lastLegend = legend
        legendText.string = legend
        setAccessibilityLabel(spec.title)
        setAccessibilityValue(legend)

        let signature = "\(bounds.width)x\(bounds.height)|\(isObservable)|\(visible.map { String(format: "%.3f", $0) }.joined(separator: ","))"
        if signature == lastSignature { return }
        lastSignature = signature
        self.isObservable = isObservable

        let hasData = isObservable && visible.count >= 2
        lineLayer.isHidden = !hasData
        areaLayer.isHidden = !hasData
        endDotLayer.isHidden = !hasData
        emptyBoxLayer.isHidden = hasData
        emptyText.isHidden = hasData
        guard hasData else {
            lineLayer.path = nil
            areaLayer.path = nil
            endDotLayer.path = nil
            return
        }

        let p = plotRect
        let stride = p.width / CGFloat(spec.maxPoints - 1)
        let points = visible.enumerated().map { index, value -> CGPoint in
            let x = p.maxX - CGFloat(visible.count - 1 - index) * stride
            return CGPoint(x: x, y: yForValue(value))
        }

        let line = CGMutablePath()
        line.move(to: points[0])
        for pt in points.dropFirst() { line.addLine(to: pt) }
        lineLayer.path = line

        let area = CGMutablePath()
        area.move(to: CGPoint(x: points[0].x, y: p.maxY))
        for pt in points { area.addLine(to: pt) }
        area.addLine(to: CGPoint(x: points[points.count - 1].x, y: p.maxY))
        area.closeSubpath()
        areaLayer.path = area

        let last = points[points.count - 1]
        endDotLayer.path = CGPath(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6), transform: nil)
    }

    private func yForFraction(_ fraction: CGFloat) -> CGFloat {
        plotRect.minY + (1 - fraction) * plotRect.height
    }

    private func yForValue(_ value: Double) -> CGFloat {
        let clamped = min(max(value, spec.yMin), spec.yMax)
        let t = (clamped - spec.yMin) / (spec.yMax - spec.yMin)
        return yForFraction(CGFloat(t))
    }
}

// MARK: - SwiftUI Canvas chart (same ChartSpec: fixed range, threshold, colors)
// Pure SwiftUI so it renders in ImageRenderer previews and stays GPU-light.

struct XYChartView: View {
    let spec: ChartSpec
    let samples: [Double]
    let current: Double?
    let isObservable: Bool
    var estimateNote: String? = nil
    var emptyTextOverride: String? = nil

    init(spec: ChartSpec, samples: [Double], current: Double?, isObservable: Bool,
         estimateNote: String? = nil, emptyTextOverride: String? = nil) {
        self.spec = spec
        self.samples = samples
        self.current = current
        self.isObservable = isObservable
        self.estimateNote = estimateNote
        self.emptyTextOverride = emptyTextOverride
    }

    private var visible: [Double] {
        Array(samples.suffix(spec.maxPoints))
    }

    private var hasData: Bool {
        isObservable && visible.count >= 2
    }

    private var legendText: String {
        let value: String
        if let current, isObservable {
            value = spec.formatValue(current)
        } else {
            value = "—"
        }
        var legend = "\(spec.legendTitle) · \(value)"
        if let estimateNote, isObservable { legend += " · \(estimateNote)" }
        return legend
    }

    var body: some View {
        Canvas { context, size in
            let compact = spec.compact
            let left: CGFloat = compact ? 4 : 34
            let right: CGFloat = compact ? 4 : 52
            let top: CGFloat = compact ? 14 : 30
            let bottom: CGFloat = compact ? 14 : 24
            let plot = CGRect(x: left, y: top,
                              width: max(1, size.width - left - right),
                              height: max(1, size.height - top - bottom))
            let gridColor = Color(nsColor: XYTheme26.grid)
            let hairline = Color(nsColor: XYTheme26.hairlineStrong)
            let secondary = Color(nsColor: XYTheme26.textSecondary)
            let tertiary = Color(nsColor: XYTheme26.textTertiary)
            let accent = Color(nsColor: spec.color)
            let captionFont = Font.system(size: 10, weight: .medium)

            func yFor(_ value: Double) -> CGFloat {
                let clamped = min(max(value, spec.yMin), spec.yMax)
                let t = CGFloat((clamped - spec.yMin) / (spec.yMax - spec.yMin))
                return plot.minY + (1 - t) * plot.height
            }

            guard hasData else {
                let box = Path(roundedRect: plot.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 8)
                context.stroke(box, with: .color(hairline), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
                let empty = emptyTextOverride ?? spec.emptyText
                context.draw(Text(empty).font(.system(size: compact ? 10.5 : 11, weight: .medium)).foregroundStyle(secondary),
                             at: CGPoint(x: plot.midX, y: plot.midY), anchor: .center)
                return
            }

            // Grid: 0 / 50 / 100 % horizontal + vertical guides.
            var grid = Path()
            for frac in [CGFloat(0), 0.5, 1.0] {
                let y = plot.minY + frac * plot.height
                grid.move(to: CGPoint(x: plot.minX, y: y))
                grid.addLine(to: CGPoint(x: plot.maxX, y: y))
                let x = plot.minX + frac * plot.width
                grid.move(to: CGPoint(x: x, y: plot.minY))
                grid.addLine(to: CGPoint(x: x, y: plot.maxY))
            }
            context.stroke(grid, with: .color(gridColor), lineWidth: 0.6)

            // Threshold dashed line.
            let thresholdY = yFor(spec.threshold)
            var threshold = Path()
            threshold.move(to: CGPoint(x: plot.minX, y: thresholdY))
            threshold.addLine(to: CGPoint(x: plot.maxX, y: thresholdY))
            context.stroke(threshold, with: .color(accent.opacity(0.55)),
                           style: StrokeStyle(lineWidth: 0.75, dash: [4, 4]))

            // Labels.
            if compact {
                context.draw(Text(spec.thresholdLabel).font(captionFont).foregroundStyle(accent),
                             at: CGPoint(x: plot.maxX, y: thresholdY - 9), anchor: .trailing)
            } else {
                // Legend swatch + text.
                let swatch = CGRect(x: plot.minX, y: 7, width: 10, height: 3)
                context.fill(Path(roundedRect: swatch, cornerRadius: 1.5), with: .color(accent))
                context.draw(Text(legendText).font(captionFont).foregroundStyle(secondary),
                             at: CGPoint(x: plot.minX + 15, y: 8.5), anchor: .leading)
                context.draw(Text(spec.thresholdLabel).font(captionFont).foregroundStyle(accent),
                             at: CGPoint(x: plot.maxX, y: thresholdY - 9), anchor: .trailing)
                let yMinLabel = String(format: spec.metric == .power ? "%d W" : "%d °C", Int(spec.yMin))
                let yMaxLabel = String(format: spec.metric == .power ? "%d W" : "%d °C", Int(spec.yMax))
                context.draw(Text(yMinLabel).font(captionFont).foregroundStyle(tertiary),
                             at: CGPoint(x: plot.minX - 5, y: plot.maxY), anchor: .trailing)
                context.draw(Text(yMaxLabel).font(captionFont).foregroundStyle(tertiary),
                             at: CGPoint(x: plot.minX - 5, y: plot.minY), anchor: .trailing)
                let tickY = plot.maxY + 12
                context.draw(Text("−80s").font(captionFont).foregroundStyle(tertiary),
                             at: CGPoint(x: plot.minX, y: tickY), anchor: .leading)
                context.draw(Text("−40s").font(captionFont).foregroundStyle(tertiary),
                             at: CGPoint(x: plot.midX, y: tickY), anchor: .center)
                context.draw(Text("现在").font(captionFont).foregroundStyle(tertiary),
                             at: CGPoint(x: plot.maxX, y: tickY), anchor: .trailing)
            }

            let values = visible
            let stride = plot.width / CGFloat(max(1, spec.maxPoints - 1))
            let points = values.enumerated().map { index, value -> CGPoint in
                let x = plot.maxX - CGFloat(values.count - 1 - index) * stride
                return CGPoint(x: x, y: yFor(value))
            }
            guard let first = points.first, let last = points.last else { return }

            var line = Path()
            line.move(to: first)
            for pt in points.dropFirst() { line.addLine(to: pt) }

            var area = Path()
            area.move(to: CGPoint(x: first.x, y: plot.maxY))
            for pt in points { area.addLine(to: pt) }
            area.addLine(to: CGPoint(x: last.x, y: plot.maxY))
            area.closeSubpath()

            context.fill(area, with: .linearGradient(
                Gradient(colors: [accent.opacity(0.24), accent.opacity(0.02)]),
                startPoint: CGPoint(x: plot.midX, y: plot.minY),
                endPoint: CGPoint(x: plot.midX, y: plot.maxY)))
            context.stroke(line, with: .color(accent),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            let dotRect = CGRect(x: last.x - 3.5, y: last.y - 3.5, width: 7, height: 7)
            context.fill(Path(ellipseIn: dotRect), with: .color(accent))
            context.fill(Path(ellipseIn: dotRect.insetBy(dx: -2, dy: -2)), with: .color(accent.opacity(0.16)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.title)
        .accessibilityValue(legendText)
    }
}
