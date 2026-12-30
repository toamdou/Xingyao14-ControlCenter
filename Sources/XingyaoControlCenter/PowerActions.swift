import SwiftUI
import IOKit

struct PowerActions {
    var saved = 0
    var applied: Int?
    var closed: Bool?
    var systemSleep: Bool?
    var valid = true
    static func collect() -> Self {
        func number(_ cls:String, _ key:String) -> NSNumber? {
            let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(cls))
            guard s != 0 else { return nil }
            defer { IOObjectRelease(s) }
            return IORegistryEntryCreateCFProperty(s,key as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? NSNumber
        }
        var result = Self()
        let path = ControlBridge.ctlDir + "/actions"
        if FileManager.default.fileExists(atPath:path) {
            if let text = try? String(contentsOfFile:path,encoding:.utf8),
               let n = Int(text.trimmingCharacters(in:.whitespacesAndNewlines)), (0...13).contains(n), n & 6 != 6 {
                result.saved = n
            } else { result.valid = false }
        }
        result.applied = number("XingyaoPowerButton","XYActions")?.intValue
        result.closed = number("IOPMrootDomain","AppleClamshellState")?.boolValue
        result.systemSleep = number("IOPMrootDomain","AppleClamshellCausesSleep")?.boolValue
        return result
    }
    var status: String {
        if !valid { return "设置读取失败" }
        guard let applied else { return "驱动未加载 · 可预设" }
        if applied != saved { return "等待驱动应用" }
        if saved & 6 == 4 && systemSleep == true { return "系统仍要求合盖睡眠" }
        return closed.map { $0 ? "已合盖" : "已开盖" } ?? "盖状态未知"
    }
}

struct PowerActionsCard: View {
    @ObservedObject var store: TelemetryStore
    let actions: PowerActions
    func choice(_ key:String, _ selected:String, _ items:[(String,String)]) -> some View {
        HStack {
            ForEach(items.indices,id:\.self) { i in
                let item = items[i]
                Chip(title:item.1,value:item.0,current:selected,tint:XYTheme.sky) {
                    store.run(actions.applied == nil ? "已预设，将在新驱动加载后应用" : "已保存电源操作") {
                        try ControlBridge.powerAction(key,item.0)
                    }
                }
            }
        }.disabled(store.busy || !actions.valid || actions.closed != false)
    }
    var body: some View {
        let mode = actions.saved
        SurfaceCard { VStack(alignment:.leading,spacing:13) {
            CardHeader(icon:"power",title:"电源键与开合盖",subtitle:"短按仅在亮屏时执行所选操作，熄屏后按键仍可唤屏。",status:actions.status,tint:XYTheme.sky)
            SettingRow(label:"短按电源键") { choice("press",mode & 1 == 0 ? "sleep":"display",[("sleep","睡眠"),("display","熄屏")]) }
            SettingRow(label:"合上屏幕盖") { choice("close",[2:"sleep",4:"display"][mode & 6] ?? "system",[("system","跟随系统"),("sleep","睡眠"),("display","仅熄屏")]) }
            SettingRow(label:"翻开屏幕盖") { choice("open",mode & 8 == 0 ? "assist":"system",[("system","跟随系统"),("assist","辅助唤屏")]) }
            Text(mode & 6 == 4 ? "仅熄屏会关闭所有显示器，系统仍可按空闲策略睡眠。装包前建议选择睡眠。" : "合盖跟随系统时，外接显示器和供电状态会影响睡眠。选择睡眠会让整机进入睡眠。")
                .font(.caption).foregroundStyle(XYTheme.textSecondary)
            Text("辅助唤屏会在开盖时补发亮屏请求。跟随系统保留固件唤醒，两种模式均保留锁屏验证。")
                .font(.caption).foregroundStyle(XYTheme.textSecondary)
        }}
    }
}
