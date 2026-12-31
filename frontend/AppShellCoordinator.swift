import AppKit
import SwiftUI
import Combine

// MARK: - Explicit navigation (§5.1)
// Popover -> main window deep links through the same enum; window root is reused.

enum AppSection: String, CaseIterable {
    case overview, power, display, video, network, audio, system, health

    var title: String {
        switch self {
        case .overview: return "总览"
        case .power: return "电源"
        case .display: return "显示"
        case .video: return "视频硬解"
        case .network: return "网络"
        case .audio: return "音频"
        case .system: return "系统"
        case .health: return "驱动体检"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.33percent"
        case .power: return "bolt.fill"
        case .display: return "display"
        case .video: return "film.stack.fill"
        case .network: return "wifi"
        case .audio: return "waveform"
        case .system: return "slider.horizontal.3"
        case .health: return "heart.text.square.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .overview: return "整机状态与去哪操作 · 单一权威读数，不重复子页明细"
        case .power: return "整机权威功率仲裁 · EC 与 SMU 分项严格分离 · 自适应采样"
        case .display: return "刷新率、动态刷新率与送显链路 · 读数在上，策略在下"
        case .video: return "VCN 引擎状态与工作模式"
        case .network: return "CoreWLAN 状态与无线策略"
        case .audio: return "星耀音效 · 扬声器 HAL / DSP 保留链路"
        case .system: return "菜单栏样式、外观、管理员授权与诊断归档"
        case .health: return "GPU 内核、送显、VCN、CPPC 与网络的实时体检"
        }
    }

    var group: String {
        switch self {
        case .overview, .power, .display, .video, .network, .audio: return "监控"
        case .system, .health: return "系统"
        }
    }
}

enum NavigationSource {
    case sidebar, popover, menu
}

// MARK: - AppShellCoordinator (AppKit shell: status item / NSWindow / NSPopover)

final class AppShellCoordinator: NSObject, NSPopoverDelegate, NSWindowDelegate {
    let store: TelemetryStore
    let model = AppNavigationModel()
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let contextMenu = NSMenu()
    private var window: NSWindow?
    private var hostWindow: NSWindow?
    private var popoverHost: NSViewController?
    lazy var actions = XYActionProxy(self)

    /// Exposed read-only to the SwiftUI pages (SettingsCard needs the legacy shell).
    weak var compatibilityBar: StatusBarController?

    private var cancellables: Set<AnyCancellable> = []
    private var lastStatusSignature = ""
    private var lastWriteCommand: WriteCommand?
    private var activeSection: AppSection = .overview
    private var idleTimer: Timer?
    private var inputMonitor: Any?
    private var appearanceOverride: NSAppearance?
    private var writeClearWork: DispatchWorkItem?

    var isWriteBusy: Bool { store.commandBus.isBusy || store.busy }

    init(store: TelemetryStore) {
        self.store = store
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        setupStatusItem()
        setupContextMenu()
        setupPopover()
        bind()
        observeActivity()
    }

    func setCompatibilityBar(_ bar: StatusBarController) {
        compatibilityBar = bar
    }

    // MARK: Status item: 22pt/11pt monospaced digits + status dot + SF Symbol, 0 redraw on unchanged text

    private func setupStatusItem() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "星耀控制中心")
        button.image?.isTemplate = true
        button.contentTintColor = XYTheme26.amber
        button.imagePosition = .imageLeading
        button.toolTip = "星耀控制中心 · 左键展开，右键菜单"
        button.target = self
        button.action = #selector(handleStatusClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func setupContextMenu() {
        let open = NSMenuItem(title: "打开主界面", action: #selector(openMainWindow), keyEquivalent: "")
        open.target = self
        contextMenu.addItem(open)
        contextMenu.addItem(.separator())

        let styleMenu = NSMenu(title: "菜单栏样式")
        for style in StatusBarStyle.allCases {
            let item = NSMenuItem(title: style.rawValue, action: #selector(selectStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style
            item.state = store.style == style ? .on : .off
            styleMenu.addItem(item)
        }
        let styleItem = NSMenuItem(title: "菜单栏样式", action: nil, keyEquivalent: "")
        styleItem.submenu = styleMenu
        contextMenu.addItem(styleItem)

        let light = NSMenuItem(title: "浅色 Aqua", action: #selector(setLightAppearance), keyEquivalent: "")
        light.target = self
        contextMenu.addItem(light)
        let dark = NSMenuItem(title: "深色 Aqua", action: #selector(setDarkAppearance), keyEquivalent: "")
        dark.target = self
        contextMenu.addItem(dark)
        contextMenu.addItem(.separator())

        let quit = NSMenuItem(title: "退出控制中心", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        contextMenu.addItem(quit)
    }

    @objc private func handleStatusClick(_ sender: NSStatusBarButton) {
        if let ev = NSApp.currentEvent, ev.type == .rightMouseUp {
            close()
            let p = sender.window?.convertToScreen(sender.frame) ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
            contextMenu.popUp(positioning: nil, at: NSPoint(x: p.minX, y: p.minY - 4), in: nil)
        } else {
            togglePopover()
        }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
    @objc private func selectStyle(_ sender: NSMenuItem) {
        guard let style = sender.representedObject as? StatusBarStyle else { return }
        store.style = style
        lastStatusSignature = ""
        updateStatusItem()
    }
    @objc private func setLightAppearance() { applyAppearance(.aqua) }
    @objc private func setDarkAppearance() { applyAppearance(.darkAqua) }

    func applyAppearance(_ name: NSAppearance.Name) {
        appearanceOverride = NSAppearance(named: name)
        NSApp.appearance = appearanceOverride
        window?.appearance = appearanceOverride
        popover.contentViewController?.view.appearance = appearanceOverride
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let t = store.telemetry
        let reading = XYDisplay.reading(t)
        let power = reading.menuText
        let temp = Int((t.gfxTemp > 0 ? t.gfxTemp : t.socTemp).rounded())
        let tone = XYHealthTone(level: store.worstLevel)
        let style = store.style
        let sampling = XYSamplingPresentation(state: t.samplingState)

        let tooltip = "\(reading.headline) \(power) · \(reading.badge) · \(XYDisplay.temperature(t)) · \(XYDisplay.percent(t)) · EPP \(t.epp) · GFX \(UniqueFormatter.mhz(t.gfxClk)) · \(sampling.title) · 左键展开 / 右键菜单"

        let signature = "\(style.rawValue)|\(reading.headline)|\(power)|\(t.battPct)|\(temp)|\(t.gfxClk)|\(tone.label)|\(reading.badge)|\(tooltip)"
        if signature == lastStatusSignature { return }
        lastStatusSignature = signature

        let primarySize = XYTheme26.font(.title2, weight: .semibold, monospacedDigits: true).pointSize
        let secondarySize = XYTheme26.font(.caption2, weight: .medium, monospacedDigits: true).pointSize
        let primaryColor = reading.tone == .neutral ? XYTheme26.textSecondary : reading.tone.nsColor
        let secondaryColor = XYTheme26.textSecondary

        var segments: [(String, CGFloat, NSColor)] = []
        switch style {
        case .powerBattery:
            segments.append((power, primarySize, primaryColor))
            segments.append(("  \(XYDisplay.percent(t))", secondarySize, secondaryColor))
        case .powerTemp:
            segments.append((power, primarySize, primaryColor))
            segments.append(("  \(UniqueFormatter.celsius(Double(temp)))", secondarySize, XYTheme26.sky))
        case .powerGpu:
            segments.append((power, primarySize, primaryColor))
            segments.append(("  \(UniqueFormatter.mhz(t.gfxClk))", secondarySize, secondaryColor))
        case .powerOnly:
            segments.append((power, primarySize, primaryColor))
        case .iconOnly:
            segments.append((" ", secondarySize, secondaryColor))
        }
        // Status dot (SF Symbol-style vector, never emoji) + source badge when EC marker style applies.
        let dot = XYStatusDotImage(color: tone.color)
        let attachment = NSTextAttachment()
        attachment.image = dot
        attachment.bounds = CGRect(x: 0, y: -1, width: 7, height: 7)

        let attributed = NSMutableAttributedString()
        for (text, size, color) in segments {
            attributed.append(NSAttributedString(string: text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: size > 18 ? .semibold : .medium),
                .foregroundColor: color
            ]))
        }
        attributed.append(NSAttributedString(attachment: attachment))
        if style == .iconOnly && reading.isEstimate {
            attributed.append(NSAttributedString(string: " 估算", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: secondarySize, weight: .medium),
                .foregroundColor: XYTheme26.sky
            ]))
        } else if style == .iconOnly && reading.isCharging {
            attributed.append(NSAttributedString(string: " 充电", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: secondarySize, weight: .medium),
                .foregroundColor: XYTheme26.mint
            ]))
        }

        if button.attributedTitle.string != attributed.string {
            button.attributedTitle = attributed
        }
        let wantedPosition: NSControl.ImagePosition = style == .iconOnly ? .imageOnly : .imageLeading
        if button.imagePosition != wantedPosition { button.imagePosition = wantedPosition }
        if button.contentTintColor != XYTheme26.amber { button.contentTintColor = XYTheme26.amber }
        if button.toolTip != tooltip { button.toolTip = tooltip }
        button.setAccessibilityLabel("星耀控制中心 \(reading.headline) \(power) \(tone.label)")
    }

    // MARK: Bindings

    private func bind() {
        let telemetry = store.$telemetry.combineLatest(store.$style, store.$worstLevel)
            .receive(on: DispatchQueue.main)
        telemetry.sink { [weak self] _, _, _ in self?.updateStatusItem() }.store(in: &cancellables)

        store.commandBus.statusPublisher.receive(on: DispatchQueue.main)
            .sink { [weak self] status in self?.handleWriteStatus(status) }
            .store(in: &cancellables)
    }

    private func handleWriteStatus(_ status: CommandStatus) {
        let phase = XYWritePhase(rawValue: status.state.rawValue) ?? .idle
        let detail = status.errorText.isEmpty
            ? (status.progressText.isEmpty ? "所有策略与驱动回读一致" : status.progressText)
            : "\(status.errorText)（\(status.state.rawValue)）"
        writeClearWork?.cancel()
        writeClearWork = nil
        let state = XYWriteState(phase: phase, detail: detail, commandId: status.commandId)
        model.write = phase == .idle ? XYWriteState() : state
        DispatchQueue.main.async { [weak self] in self?.resizePopoverToFit() }
        guard phase == .confirmed || phase == .failed || phase == .canceled else { return }
        // Auto-dismiss terminal states after a short readable dwell; failed stays longer.
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.write.commandId == state.commandId,
                  self.model.write.phase == phase else { return }
            self.model.write = XYWriteState()
            self.resizePopoverToFit()
        }
        writeClearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (phase == .failed ? 9.0 : 5.0), execute: work)
    }

    func cancelWrite() {
        store.commandBus.cancel(model.write.commandId)
    }

    func retryLastWrite() {
        store.wakeForWrite()
        if let command = lastWriteCommand {
            _ = store.commandBus.submit(command)
        } else {
            store.refresh()
        }
    }

    func submitPreset(_ key: String) {
        let label: String
        switch key {
        case "eco": label = "超级续航"
        case "balanced": label = "智能均衡"
        case "perf": label = "满血性能"
        case "original": label = "基础策略"
        default: label = key
        }
        store.wakeForWrite()
        let command = WriteCommand(kind: .preset, key: key, label: "\(label)预设")
        lastWriteCommand = command
        _ = store.commandBus.submit(command)
    }

    // MARK: Visibility / activity -> adaptive sampling engine

    private func observeActivity() {
        // Visibility drives sampling, not app activation: a visible window or popover
        // must keep sampling even when another app is frontmost. Activation only
        // notifies a transient key-event race, so it refreshes the idle timer.
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                               name: NSApplication.didBecomeActiveNotification, object: nil)
        inputMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]) { [weak self] event in
            self?.markUserActive()
            return event
        }
    }

    @objc private func appDidBecomeActive() { markUserActive() }

    private func updateSamplingVisibility() {
        // A visible window or popover must always sample, even if activation is still
        // settling or another app is frontmost; hidden/sleep drops to event-driven/0 Hz.
        setSamplingActive(popover.isShown || window?.isVisible == true)
    }

    /// Explicit visibility transitions (window/popover show/hide) force the engine state
    /// immediately instead of waiting for a notification whose isShown flag may lag.
    private func setSamplingActive(_ visible: Bool) {
        store.setVisible(visible)
        if visible {
            store.setUserActive(true)
            idleTimer?.invalidate()
            idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
                self?.store.setUserActive(false)
            }
        } else {
            idleTimer?.invalidate()
            idleTimer = nil
            store.setUserActive(false)
        }
    }

    private func markUserActive() {
        guard popover.isShown || window?.isVisible == true else { return }
        setSamplingActive(true)
    }

    /// Follows the active screen in multi-monitor setups (main window centering).
    private var activeScreen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    // MARK: Popover

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 384, height: 560)
    }

    private func togglePopover() {
        if popover.isShown {
            close()
            return
        }
        let host = NSHostingController(rootView: XYPopoverView(store: store, model: model, actions: actions))
        host.sizingOptions = [.preferredContentSize]
        popoverHost = host
        popover.contentViewController = host
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        resizePopoverToFit()
        setSamplingActive(true)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Keep NSPopover sized to its SwiftUI content (write banner appearing/clearing).
    private func resizePopoverToFit() {
        guard popover.isShown, let host = popoverHost else { return }
        let size = host.view.fittingSize
        guard size.width > 1, size.height > 1 else { return }
        let target = NSSize(width: max(384, size.width), height: size.height)
        if abs(popover.contentSize.height - target.height) > 0.5 || abs(popover.contentSize.width - target.width) > 0.5 {
            popover.contentSize = target
        }
    }

    func showPopoverForDebug() {
        if !popover.isShown { togglePopover() }
        if let dump = ProcessInfo.processInfo.environment["XY_UI_DUMP"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                self?.dumpUI(to: dump)
                NSApp.terminate(nil)
            }
        }
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidShow(_ notification: Notification) { setSamplingActive(true) }

    func popoverDidClose(_ notification: Notification) {
        popoverHost = nil
        popover.contentViewController = nil
        updateSamplingVisibility()
    }

    // MARK: Main window (reused root, explicit routing, native SwiftUI + Liquid Glass)

    @objc func openMainWindow() {
        close()
        if window == nil {
            buildMainWindow()
        }
        guard let win = window else { return }
        if !win.isVisible {
            if let screen = activeScreen {
                let origin = NSPoint(x: screen.frame.minX + (screen.frame.width - win.frame.width) / 2,
                                     y: screen.frame.minY + (screen.frame.height - win.frame.height) / 2)
                win.setFrameOrigin(origin)
            }
        }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateSamplingVisibility()
        if let dump = ProcessInfo.processInfo.environment["XY_UI_DUMP"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                self?.dumpUI(to: dump)
                NSApp.terminate(nil)
            }
        }
    }

    private func dumpUI(to path: String) {
        var lines: [String] = []
        let t = store.telemetry
        let reading = XYDisplay.reading(t)
        lines.append("TELEMETRY authority=\(t.powerAuthority.rawValue) headline=\(reading.headline) value=\(reading.value) unit=\(reading.unit) live=\(t.liveWatts) batt=\(t.battWatts) charge=\(t.battChargeWatts) ext=\(t.battExternal) chg=\(t.battCharging) apu=\(t.apuMw) socketAvg=\(t.socketMwAvg) fresh=\(t.driverFresh) conf=\(t.powerConfidence) k=\(t.calibrationK) state=\(t.samplingState) effHz=\(t.effectiveSampleHz) pct=\(t.battPct)")
        func walk(_ v: NSView, _ depth: Int, _ origin: NSPoint) {
            let f = v.frame
            let absOrigin = NSPoint(x: origin.x + f.origin.x, y: origin.y + f.origin.y)
            var extra = ""
            if let tf = v as? NSTextField { extra = " text=\"\(tf.stringValue)\"" }
            lines.append("\(String(repeating: "  ", count: depth))\(type(of: v)) frame=\(f) abs=\(absOrigin) hidden=\(v.isHidden)\(extra)")
            for sub in v.subviews { walk(sub, depth + 1, absOrigin) }
        }
        for w in NSApp.windows where w.isVisible {
            lines.append("WINDOW \(w.title) frame=\(w.frame) visible=\(w.isVisible) content=\(w.contentView?.frame ?? .zero)")
            if let cv = w.contentViewController { walk(cv.view, 1, .zero) }
        }
        if let pv = popover.contentViewController?.view {
            lines.append("POPOVER shown=\(popover.isShown) contentSize=\(popover.contentSize) frame=\(pv.frame) fitting=\(pv.fittingSize) preferred=\(popover.contentViewController?.preferredContentSize ?? .zero)")
            walk(pv, 1, .zero)
        }
        try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    func closeMainWindow() {
        guard let win = window else { return }
        win.orderOut(nil)
        updateSamplingVisibility()
    }

    private func buildMainWindow() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 740),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.title = "星耀 14 控制中心"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.contentMinSize = NSSize(width: 960, height: 640)
        win.backgroundColor = .windowBackgroundColor
        win.appearance = appearanceOverride
        win.delegate = self
        win.collectionBehavior = [.fullScreenPrimary]

        let host = NSHostingController(rootView: XYRootView(store: store, model: model, actions: actions))
        let container = XYGlassContainerView(spacing: 16, content: host.view)
        let rootVC = XYHostContainerViewController(host: host)
        rootVC.view = container
        win.contentViewController = rootVC
        // Assigning contentViewController adopts the hosting view's fitting size; restore
        // the intended default window frame before centering on the active screen.
        win.setFrame(NSRect(x: 0, y: 0, width: 1120, height: 740), display: false)
        if let screen = activeScreen {
            win.setFrameOrigin(NSPoint(x: screen.frame.minX + (screen.frame.width - win.frame.width) / 2,
                                       y: screen.frame.minY + (screen.frame.height - win.frame.height) / 2))
        } else {
            win.center()
        }

        self.window = win
        self.hostWindow = win
        navigate(activeSection, from: .menu)
    }

    func showSection(_ section: AppSection) { navigate(section, from: .menu) }

    func navigate(_ section: AppSection, from source: NavigationSource = .sidebar) {
        activeSection = section
        model.section = section
        if source == .popover { close() }
        if window == nil {
            buildMainWindow()
        }
        guard let win = window else { return }
        if !win.isVisible {
            if let screen = activeScreen {
                let origin = NSPoint(x: screen.frame.minX + (screen.frame.width - win.frame.width) / 2,
                                     y: screen.frame.minY + (screen.frame.height - win.frame.height) / 2)
                win.setFrameOrigin(origin)
            }
        }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateSamplingVisibility()
    }

    func windowDidBecomeKey(_ notification: Notification) { updateSamplingVisibility() }
    func windowDidResignKey(_ notification: Notification) { updateSamplingVisibility() }
    func windowDidExpose(_ notification: Notification) { updateSamplingVisibility() }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        closeMainWindow()
        return false
    }
}

// MARK: - Child hosting controller for the main window root

private final class XYHostContainerViewController: NSViewController {
    private let host: NSViewController

    init(host: NSViewController) {
        self.host = host
        super.init(nibName: nil, bundle: nil)
        addChild(host)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

// MARK: - Small status dot image

private func XYStatusDotImage(color: NSColor) -> NSImage {
    NSImage(size: NSSize(width: 7, height: 7), flipped: false) { rect in
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return true
    }
}
