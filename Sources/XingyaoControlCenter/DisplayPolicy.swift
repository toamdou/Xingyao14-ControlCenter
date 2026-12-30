import AppKit
import SwiftUI
import CoreGraphics

enum PanelPolicy: String, CaseIterable {
    case manual = "手动", supply = "电池 60 · 接电 120", activity = "交互 120 · 空闲 60"
}

enum Screens {
    static var panel: CGDirectDisplayID? { NSScreen.screens.map(\.displayNumber).first { CGDisplayIsBuiltin($0) != 0 } }
    static func rates(_ id: CGDirectDisplayID) -> [Double] {
        guard let c = CGDisplayCopyDisplayMode(id), let all = CGDisplayCopyAllDisplayModes(id, [kCGDisplayShowDuplicateLowResolutionModes as String:true] as CFDictionary) as? [CGDisplayMode] else { return [] }
        return Set(all.filter { $0.width == c.width && $0.height == c.height && $0.pixelWidth == c.pixelWidth && $0.pixelHeight == c.pixelHeight && $0.refreshRate > 0 && $0.isUsableForDesktopGUI() }.map(\.refreshRate)).sorted()
    }
}
extension NSScreen {
    var displayNumber: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}
struct ExternalControls: View {
    let apply: (String,String,Int) -> Void
    let report: (String) -> Void
    @State private var port = "hdmi"
    @State private var value = 50.0
    var body: some View {
        let displays = NSScreen.screens.filter { CGDisplayIsBuiltin($0.displayNumber) == 0 }
        ForEach(displays,id: \.displayNumber) { screen in
            let id = screen.displayNumber
            SettingRow(label: screen.localizedName) {
                Menu("刷新率") {
                    ForEach(Screens.rates(id),id: \.self) { hz in
                        Button(String(format:"%.2f Hz",hz)) {
                            report(ControlBridge.setRefreshRate(hz, display:id) ? "已切换外屏模式" : "外屏模式不可用")
                        }
                    }
                }
            }
        }
        if !displays.isEmpty {
            let ports = ["hdmi","dp","dp2"].filter { FileManager.default.fileExists(atPath:"/Users/Shared/gpu/hdmi/xy-\($0)-verified") }
            if ports.isEmpty { Text("外屏 DDC/CI 端口尚未确认").font(.caption) }
            else {
                Picker("DDC/CI 端口",selection:$port) { ForEach(ports,id:\.self) { Text($0.uppercased()).tag($0) } }.onAppear { port=ports[0] }
                let suffix = port == "hdmi" ? "" : "-"+port
                let state = (try? String(contentsOfFile:"/Users/Shared/gpu/.run/hdmi-state/state"+suffix,encoding:.utf8))?.split(whereSeparator: \.isWhitespace).compactMap { Int($0) } ?? []
                if state.count == 4 { Text("亮度 \(state[0])/\(state[1]) · 音量 \(state[2])/\(state[3])") }
                HStack { Slider(value:$value,in:0...100,step:1); Text("\(Int(value))%")
                    Button("设置亮度") { apply(port,"brightness",Int(value)) }
                    Button("设置音量") { apply(port,"volume",Int(value)) }
                }.disabled(!ports.contains(port))
            }
        }
    }
}
