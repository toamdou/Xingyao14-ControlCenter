import SwiftUI
import IOKit

struct MachineAudit {
    static func count(_ type:String)->Int {
        var iter:io_iterator_t=0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching(type),&iter)==KERN_SUCCESS else {return -1}
        defer {IOObjectRelease(iter)}
        var n=0
        while true {let service=IOIteratorNext(iter);if service==0 {break};n+=1;IOObjectRelease(service)}
        return n
    }
    static func modules()->[String] {
        let p=Process(), pipe=Pipe()
        p.executableURL=URL(fileURLWithPath:"/usr/bin/kmutil");p.arguments=["showloaded"];p.standardOutput=pipe;p.standardError=FileHandle.nullDevice
        do {try p.run()} catch {return []}
        let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
        guard p.terminationStatus==0 else {return []}
        return String(decoding:data,as:UTF8.self).split(separator:"\n").compactMap { row in
            let a=row.split(whereSeparator:{$0.isWhitespace}).map(String.init)
            guard let i=a.firstIndex(where:{$0.contains(".") && !$0.hasPrefix("com.apple.")}),i+2<a.count,UUID(uuidString:a[i+2]) != nil else{return nil}
            return "\(a[i]) \(a[i+1])  \(a[i+2])"
        }.sorted()
    }
    static func report(_ t:Telemetry,_ drivers:[String])->String {
        let p=t.lab
        var lines=["星耀 14 R20 · "+ProcessInfo.processInfo.operatingSystemVersionString,p.scheduler,p.sleepState,t.zcSummary,t.drrDetail,t.gammaDetail,"OpenUSB4=\(t.usb4) ThunderboltController=\(t.tbControllers)","VCN=\(t.vcnUp) MMVM=\(t.mmvm) submits=\(t.vcnSubmits) lost=\(t.vcnLostFences)","GPU hangs=\(t.hangKills) faults=\(t.gcFaultHex)","AC=\(t.battExternal) battery=\(t.battPct)%",p.vm,p.idle,p.clpc]
        lines += p.values.keys.sorted().map{ $0+"="+p.n($0) }
        lines += drivers
        return lines.joined(separator:"\n")
    }
    static func export(_ t:Telemetry,store:TelemetryStore){
        let panel=NSSavePanel();panel.nameFieldStringValue="Xingyao-R20.txt"
        panel.directoryURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/780mmetal/R20")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        store.run("已导出硬件诊断摘要"){try report(t,modules()).write(to:url,atomically:true,encoding:.utf8)}
    }
}
struct MaintenanceCard:View {
    @ObservedObject var store:TelemetryStore
    @State private var modules=[String]()
    @State private var busy=false
    var t:Telemetry {store.telemetry}
    func reload(){
        guard !busy else{return};busy=true
        DispatchQueue.global(qos:.utility).async {let m=MachineAudit.modules();DispatchQueue.main.async{modules=m;busy=false}}
    }
    var body:some View {
        SurfaceCard { VStack(alignment:.leading,spacing:12){
            CardHeader(icon:"externaldrive",title:"实载驱动与维护",subtitle:"版本与 UUID 来自本次启动，更新磁盘文件后需重新核对。",status:busy ? "读取中" : "\(modules.count) 个模块",tint:XYTheme.mint)
            Text("USB4 主机 \(t.usb4) · 雷雳控制器 \(t.tbControllers) · Wi-Fi \(t.wifiTxMbps) Mbps · AWDL \(t.awdlUp ? "开启" : "关闭")")
            Text("GPUVM 固定内存 \(t.lab.field(t.lab.vm,"wired_mb")) MiB · 预算 \(t.lab.field(t.lab.vm,"uma_mb")) MiB · 回收页表 \(t.lab.field(t.lab.vm,"pt_reclaimed"))")
            Text("AV1 解码能力位 \(t.vcnAv1Cap) · VCN 提交 \(t.vcnSubmits) · 丢失围栏 \(t.vcnLostFences) · 直接编码仍取决于应用枚举")
            HStack { Button("重新核对"){reload()};Button("导出诊断摘要"){MachineAudit.export(t,store:store)};Button("打开维护目录"){NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/780mmetal/R20"))} }
            if modules.isEmpty && !busy {Text("未获得实载信息").foregroundStyle(XYTheme.coral)}
            ForEach(modules,id:\.self){ m in Text(m).font(.system(size:10,design:.monospaced)).textSelection(.enabled) }
        }.font(.system(size:12)).onAppear{reload()} }
    }
}
