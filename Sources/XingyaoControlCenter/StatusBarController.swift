import AppKit
import SwiftUI
import Combine

final class StatusBarController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let contextMenu = NSMenu()
    private var mainWindow: NSWindow?
    private let store: TelemetryStore

    init(store: TelemetryStore) {
        self.store = store
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        setupMenu()
        setupStatusItem()
        setupPopover()
        bind()
    }

    private func setupMenu() {
        let open = NSMenuItem(title: "打开主界面", action: #selector(openMainWindow), keyEquivalent: "")
        open.target = self
        contextMenu.addItem(open)
        contextMenu.addItem(.separator())
        let quit = NSMenuItem(title: "退出控制中心", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        contextMenu.addItem(quit)
    }

    private func setupStatusItem() {
        guard let button = statusItem.button else { return }
        if let icon = NSImage(named: "AppIcon") {
            icon.size = NSSize(width: 17, height: 17)
            button.image = icon
        } else {
            button.image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "星耀 14 控制中心")
        }
        button.imagePosition = .imageLeading
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        button.toolTip = "星耀 14 控制中心 · 左键展开，右键菜单"
        button.target = self
        button.action = #selector(handleClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        // Appearance is inherited from the system so the panel follows light/dark switches live.
        popover.contentSize = NSSize(width: 344, height: 408)
    }

    private func bind() {
        store.$telemetry
            .combineLatest(store.$style)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] t, style in
                self?.updateTitle(t, style: style)
            }
            .store(in: &cancellables)
    }

    private var cancellables: Set<AnyCancellable> = []

    private func updateTitle(_ t: Telemetry, style: StatusBarStyle) {
        guard let button = statusItem.button else { return }
        let watts = String(format: "%.1fW", t.liveWatts)
        let temp = Int(round(t.gfxTemp > 0 ? t.gfxTemp : t.socTemp))
        let warn = store.worstLevel == .ok ? "" : (store.worstLevel == .error ? " ⛔" : " ⚠️")
        let title: String
        let imagePosition: NSControl.ImagePosition
        switch style {
        case .powerBattery:
            imagePosition = .imageLeading
            title = String(format: " %@ %d%%%@", watts, t.battPct, warn)
        case .powerTemp:
            imagePosition = .imageLeading
            title = String(format: " %@ %d°%@", watts, temp, warn)
        case .powerGpu:
            imagePosition = .imageLeading
            title = String(format: " %@ %dM%@", watts, t.gfxClk, warn)
        case .powerOnly:
            imagePosition = .imageLeading
            title = " " + watts + warn
        case .iconOnly:
            imagePosition = warn.isEmpty ? .imageOnly : .imageLeading
            title = warn
        }
        // Re-assigning identical values still triggers a menu-bar redraw, which is costly on this
        // display; only touch AppKit when the rendered text or layout actually changed.
        if button.imagePosition != imagePosition { button.imagePosition = imagePosition }
        if button.title != title { button.title = title }
        let tooltip = "EPP \(t.epp) · GFX \(t.gfxClk) MHz / \(t.effectiveGpuCap) · GPU \(Int(t.gfxTemp))°C · SoC \(Int(t.socTemp))°C · \(t.battPct)% \(t.battExternal ? "接电" : "电池") \(t.battCharging ? "充电中" : "") · 左键展开 / 右键菜单"
        if button.toolTip != tooltip { button.toolTip = tooltip }
    }

    // MARK: Click handling

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        if let ev = NSApp.currentEvent, ev.type == .rightMouseUp {
            close()
            let p = sender.window?.convertToScreen(sender.frame) ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
            contextMenu.popUp(positioning: nil, at: NSPoint(x: p.minX, y: p.minY - 4), in: nil)
        } else {
            togglePopover()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: Popover

    private func togglePopover() {
        if popover.isShown {
            close()
            return
        }
        guard let button = statusItem.button else { return }
        store.refresh()
        // Build the panel lazily and release it on close so hidden SwiftUI views never tick.
        if popover.contentViewController == nil {
            let root = ControlCenterView(store: store, statusBar: self)
            popover.contentViewController = NSHostingController(rootView: root)
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }

    // MARK: Main window

    @objc func openMainWindow() {
        close()
        if let win = mainWindow, win.isVisible {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let root = MainDashboardView(store: store, statusBar: self)
        let hosting = NSHostingController(rootView: root)

        // Opaque native window with a visible title bar that follows the system light/dark appearance.
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        win.title = "星耀 14 控制中心"
        win.titleVisibility = .visible
        win.titlebarAppearsTransparent = false
        win.titlebarSeparatorStyle = .none
        win.isOpaque = true
        win.backgroundColor = XYTheme.nsWindowBackground
        win.isMovableByWindowBackground = false
        win.contentViewController = hosting
        win.setContentSize(NSSize(width: 1040, height: 700))
        win.contentMinSize = NSSize(width: 940, height: 600)
        win.center()
        win.delegate = self
        win.isReleasedWhenClosed = false
        self.mainWindow = win
        store.refresh()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func closeMainWindow() {
        guard let win = mainWindow else { return }
        mainWindow = nil
        win.orderOut(nil)
        // Drop the hosting view so no hidden SwiftUI tree keeps observing telemetry.
        win.contentViewController = nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        closeMainWindow()
        return false
    }
}
