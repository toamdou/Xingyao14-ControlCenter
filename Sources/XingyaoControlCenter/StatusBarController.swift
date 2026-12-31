import AppKit

/// Thin compatibility shell required by retained SwiftUI views (`SettingsCard`, `SnapshotRenderer`).
/// All menu bar, popover and main-window behavior is delegated to `AppShellCoordinator` (frontend/).
final class StatusBarController: NSObject {
    private let coordinator: AppShellCoordinator

    init(store: TelemetryStore) {
        self.coordinator = AppShellCoordinator(store: store)
        super.init()
        coordinator.setCompatibilityBar(self)
    }

    @objc func openMainWindow() {
        coordinator.openMainWindow()
    }

    func closeMainWindow() {
        coordinator.closeMainWindow()
    }

    func close() {
        coordinator.close()
    }

    func showSection(_ section: AppSection) {
        coordinator.showSection(section)
    }

    /// Snapshot / QA hooks (used only by SnapshotRenderer and env-gated debug launches).
    var navModel: AppNavigationModel { coordinator.model }
    var actionProxy: XYActionProxy { coordinator.actions }
    func showPopoverForDebug() { coordinator.showPopoverForDebug() }
}
