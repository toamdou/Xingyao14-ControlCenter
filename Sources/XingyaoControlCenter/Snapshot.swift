import SwiftUI
import AppKit

/// Offscreen preview renderer, enabled only with XY_SNAPSHOT_DIR for visual QA.
/// Renders every page in both light and dark appearances so adaptive tokens can be checked.
@MainActor
enum SnapshotRenderer {
    static func render(store: TelemetryStore, statusBar: StatusBarController, dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for scheme in [ColorScheme.light, .dark] {
            let tag = scheme == .dark ? "dark" : "light"
            for sec in SidebarSection.allCases {
                save(preview(store: store, statusBar: statusBar, sec: sec, size: CGSize(width: 1040, height: 700))
                        .environment(\.colorScheme, scheme),
                     path: "\(dir)/\(tag)-main-\(sec.rawValue).png")
                save(preview(store: store, statusBar: statusBar, sec: sec, size: CGSize(width: 1040, height: 1400))
                        .environment(\.colorScheme, scheme),
                     path: "\(dir)/\(tag)-full-\(sec.rawValue).png")
            }
            for index in 0...4 {
                save(SpeakerCard(store:store.sound,tab:index).padding(24).frame(width:800).background(Color(nsColor:.windowBackgroundColor)).environment(\.colorScheme,scheme), path:"\(dir)/\(tag)-audio-\(index).png")
            }
            let pop = ControlCenterView(store: store, statusBar: statusBar)
                .frame(width: 364, height: 454)
                .environment(\.colorScheme, scheme)
            save(pop, path: "\(dir)/\(tag)-popover.png")
        }
    }

    private static func preview(store: TelemetryStore, statusBar: StatusBarController,
                                sec: SidebarSection, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            AppBackground()
            HStack(alignment: .top, spacing: 0) {
                SidebarView(store: store, statusBar: statusBar, selection: .constant(sec))
                    .frame(width: 226, height: size.height, alignment: .top)
                MainDashboardContent(store: store, statusBar: statusBar, selection: sec)
                    .frame(width: size.width - 226, alignment: .topLeading)
                    .clipped()
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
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
