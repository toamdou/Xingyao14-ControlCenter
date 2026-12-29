import AppKit
import CoreGraphics
import Foundation

// Generates an AppIcon.iconset (1024 down to 16) using CoreGraphics only.
let outDir = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: "AppIcon.iconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func render(_ size: Int) -> CGImage? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    // Rounded squircle-ish base with dark slate -> deep graphite gradient
    let pad = s * 0.06
    let rect = CGRect(x: pad, y: pad, width: s - 2 * pad, height: s - 2 * pad)
    let r = s * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    ctx.addPath(path)
    ctx.clip()

    let colors = [
        CGColor(red: 0.16, green: 0.18, blue: 0.22, alpha: 1),
        CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    }

    // Liquid-glass highlight arc
    ctx.saveGState()
    ctx.setAlpha(0.18)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    let sheen = CGPath(ellipseIn: CGRect(x: -s * 0.2, y: s * 0.45, width: s * 1.4, height: s * 0.8), transform: nil)
    ctx.addPath(sheen)
    ctx.fillPath()
    ctx.restoreGState()

    // Orange accent ring
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.58, blue: 0.16, alpha: 0.72))
    ctx.setLineWidth(s * 0.018)
    let ring = CGPath(roundedRect: rect.insetBy(dx: s * 0.045, dy: s * 0.045),
                      cornerWidth: r - s * 0.04, cornerHeight: r - s * 0.04, transform: nil)
    ctx.addPath(ring)
    ctx.strokePath()

    // Stylized glowing bolt
    let bolt = CGMutablePath()
    bolt.move(to: CGPoint(x: s * 0.56, y: s * 0.78))
    bolt.addLine(to: CGPoint(x: s * 0.34, y: s * 0.52))
    bolt.addLine(to: CGPoint(x: s * 0.49, y: s * 0.52))
    bolt.addLine(to: CGPoint(x: s * 0.42, y: s * 0.24))
    bolt.addLine(to: CGPoint(x: s * 0.68, y: s * 0.49))
    bolt.addLine(to: CGPoint(x: s * 0.52, y: s * 0.49))
    bolt.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.045,
                  color: CGColor(red: 1.0, green: 0.55, blue: 0.1, alpha: 0.85))
    let warm = [
        CGColor(red: 1.0, green: 0.82, blue: 0.32, alpha: 1),
        CGColor(red: 1.0, green: 0.46, blue: 0.10, alpha: 1)
    ] as CFArray
    if let g = CGGradient(colorsSpace: cs, colors: warm, locations: [0, 1]) {
        ctx.addPath(bolt)
        ctx.clip()
        ctx.drawLinearGradient(g, start: CGPoint(x: s * 0.3, y: s * 0.8), end: CGPoint(x: s * 0.7, y: s * 0.2), options: [])
    }
    ctx.restoreGState()

    // Small chip pins on the sides
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.68, blue: 0.28, alpha: 0.42))
    ctx.setLineWidth(s * 0.012)
    for f in [0.36, 0.50, 0.64] as [CGFloat] {
        ctx.move(to: CGPoint(x: s * 0.16, y: s * f))
        ctx.addLine(to: CGPoint(x: s * 0.23, y: s * f))
        ctx.move(to: CGPoint(x: s * 0.77, y: s * f))
        ctx.addLine(to: CGPoint(x: s * 0.84, y: s * f))
    }
    ctx.strokePath()

    return ctx.makeImage()
}

let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]
for (px, name) in sizes {
    guard let img = render(px) else { fatalError("render failed") }
    let rep = NSBitmapImageRep(cgImage: img)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png failed") }
    try png.write(to: outDir.appendingPathComponent(name))
}
print("iconset written to \(outDir.path)")
