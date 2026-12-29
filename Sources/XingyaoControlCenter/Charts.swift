import SwiftUI

/// Lightweight live sparkline: dashed grid, soft area fill, gradient line and an end-point dot.
struct Sparkline: View {
    let samples: [Double]
    let tint: Color
    let maxValue: Double

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            let topPad: CGFloat = 6
            let bottomPad: CGFloat = 4
            let usableH = max(h - topPad - bottomPad, 1)
            let ceiling = max(maxValue, (samples.max() ?? 0) * 1.12, 1)
            let pts: [CGPoint] = samples.enumerated().map { i, s in
                let x = samples.count > 1 ? w * CGFloat(i) / CGFloat(samples.count - 1) : w
                let y = topPad + usableH - CGFloat(min(1, max(0, s / ceiling))) * usableH
                return CGPoint(x: x, y: y)
            }

            ZStack(alignment: .topLeading) {
                Path { p in
                    for i in 0..<3 {
                        let y = topPad + usableH * CGFloat(i) / 2
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: w, y: y))
                    }
                }
                .stroke(XYTheme.gridLine, style: StrokeStyle(lineWidth: 0.8, dash: [3, 4]))

                if pts.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: topPad + usableH))
                        for pt in pts { p.addLine(to: pt) }
                        p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: topPad + usableH))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.0)],
                                         startPoint: .top, endPoint: .bottom))

                    Path { p in
                        p.move(to: pts[0])
                        for pt in pts.dropFirst() { p.addLine(to: pt) }
                    }
                    .stroke(LinearGradient(colors: [tint.opacity(0.50), tint],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    Circle()
                        .fill(tint.opacity(0.25))
                        .frame(width: 12, height: 12)
                        .position(pts[pts.count - 1])
                    Circle()
                        .fill(tint)
                        .frame(width: 5.5, height: 5.5)
                        .position(pts[pts.count - 1])
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }
}
