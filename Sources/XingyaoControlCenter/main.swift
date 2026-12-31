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
        let env = ProcessInfo.processInfo.environment
        // Start sampling asynchronously after the first runloop turn: never block
        // the first frame with a synchronous sound.poll() / refresh().
        DispatchQueue.main.async { s.start() }
        if env["XY_SNAPSHOT_DIR"] != nil {
            DispatchQueue.main.async {
                s.setVisible(true)
                s.setUserActive(true)
            }
        }
        if env["XY_SHOW_MAIN"] == "1" {
            DispatchQueue.main.async { b.openMainWindow() }
        }
        if env["XY_SHOW_POPOVER"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { b.showPopoverForDebug() }
        }
        if let dir = env["XY_SNAPSHOT_DIR"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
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
