import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: TelemetryStore?
    private var bar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let icon = NSImage(named: "AppIcon") { NSApp.applicationIconImage = icon }
        let s = TelemetryStore()
        let b = StatusBarController(store: s)
        self.store = s
        self.bar = b
        if ProcessInfo.processInfo.environment["XY_SNAPSHOT_DIR"] == nil { s.start() } else { s.refresh() }
        if ProcessInfo.processInfo.environment["XY_SHOW_MAIN"] == "1" {
            DispatchQueue.main.async { b.openMainWindow() }
        }
        if let dir = ProcessInfo.processInfo.environment["XY_SNAPSHOT_DIR"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                SnapshotRenderer.render(store: s, statusBar: b, dir: dir)
                NSApp.terminate(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.stop()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
