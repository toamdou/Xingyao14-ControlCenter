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
        var lines=["星耀 14 · "+ProcessInfo.processInfo.operatingSystemVersionString,p.scheduler,p.sleepState,t.zcSummary,t.drrDetail,t.gammaDetail,"OpenUSB4=\(t.usb4) ThunderboltController=\(t.tbControllers)","VCN=\(t.vcnUp) MMVM=\(t.mmvm) submits=\(t.vcnSubmits) lost=\(t.vcnLostFences)","GPU hangs=\(t.hangKills) faults=\(t.gcFaultHex)","AC=\(t.battExternal) battery=\(t.battPct)%",p.vm,p.idle,p.clpc]
        lines += p.values.keys.sorted().map{ $0+"="+p.n($0) }
        lines += drivers
        return lines.joined(separator:"\n")
    }
    static func export(_ t:Telemetry,store:TelemetryStore){
        let panel=NSSavePanel();panel.nameFieldStringValue="星耀诊断.txt"
        panel.directoryURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        store.run("已导出硬件诊断摘要"){try report(t,modules()).write(to:url,atomically:true,encoding:.utf8)}
    }
}
