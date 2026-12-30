import SwiftUI
import AppKit

/// Render only the app's own offscreen views, including native AppKit controls.
@MainActor
enum SnapshotRenderer {
    static func render(store: TelemetryStore, statusBar: StatusBarController, dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for dark in [false, true] {
            let tag = dark ? "dark" : "light"
            for pane in Pane.allCases {
                save(MainDashboardView(store: store, selection: pane, previewSound: SpeakerController(preview: true)), dark: dark,
                     size: CGSize(width: 820, height: 590), path: "\(dir)/\(tag)-main-\(pane.rawValue).png")
            }
            save(ControlCenterView(store: store, statusBar: statusBar), dark: dark,
                 size: CGSize(width: 320, height: 224), path: "\(dir)/\(tag)-popover.png")
        }
    }

    private static func save<V: View>(_ view: V, dark: Bool, size: CGSize, path: String) {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderBack(nil)
        defer { window.close() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.22))
        guard let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        guard let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
        content.cacheDisplay(in: content.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("snapshot \(path) \(data.count)")
        }
    }
}
