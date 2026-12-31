import SwiftUI
import AppKit

/// Offscreen preview renderer, enabled only with XY_SNAPSHOT_DIR for visual QA.
/// Renders the native SwiftUI frontend (light + dark) with live telemetry.
@MainActor
enum SnapshotRenderer {
    static func render(store: TelemetryStore, statusBar: StatusBarController, dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let model = statusBar.navModel
        let actions = statusBar.actionProxy

        for scheme in [ColorScheme.light, .dark] {
            let tag = scheme == .dark ? "dark" : "light"
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            appearance?.performAsCurrentDrawingAppearance {
                for sec in AppSection.allCases {
                    model.section = sec
                    let height: CGFloat = 760
                    let main = XYRootView(store: store, model: model, actions: actions)
                        .environment(\.colorScheme, scheme)
                        .environment(\.xyStaticPreview, true)
                        .frame(width: 1120, height: height)
                    save(main, path: "\(dir)/\(tag)-main-\(sec.rawValue).png")
                    if sec == .overview || sec == .power {
                        let fullHeight: CGFloat = sec == .overview ? 860 : 1660
                        let full = XYRootView(store: store, model: model, actions: actions)
                            .environment(\.colorScheme, scheme)
                            .environment(\.xyStaticPreview, true)
                            .frame(width: 1120, height: fullHeight)
                        save(full, path: "\(dir)/\(tag)-full-\(sec.rawValue).png")
                    }
                }
                model.section = .overview
                let pop = XYPopoverView(store: store, model: model, actions: actions,
                                        opaquePreviewBackground: true)
                    .environment(\.colorScheme, scheme)
                save(pop, path: "\(dir)/\(tag)-popover.png")
            }
        }
        print("snapshots written to \(dir)")
    }

    private static func save<V: View>(_ view: V, path: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cg = renderer.cgImage else {
            print("snapshot failed \(path)")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("snapshot \(path) \(cg.width)x\(cg.height)")
        }
    }
}
