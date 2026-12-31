import SwiftUI
import AppKit

struct Board54 {
    var fields = [String:Int]()
    var buses = "", delay="0"
    var stamp = Date.distantPast
    var light = -1, hz = 0, cycle = -1
    func text(_ k:String)->String { fields[k].map(String.init) ?? "—" }
    func bit(_ k:String)->String { fields[k].map{$0==1 ? "开":"关"} ?? "—" }
    var mode:String { [1:"均衡",2:"性能",3:"合盖"][fields["ftvl"] ?? -1] ?? "未就绪" }
    var fresh:Bool { (0...12).contains(Date().timeIntervalSince(stamp)) }
    mutating func update(_ t:Telemetry) {
        let epoch=t.lab.values["phxs0ix_sleeps"] ?? -1
        if cycle != epoch { self=Board54() }
        guard epoch>=0,sysctlInt("debug.phxfb_bl_dark")==0,sysctlInt("debug.phx_pm_state")==1 else { self=Board54();return }
        cycle=epoch
        if let s=sysctlString("debug.xingyao_oled"),s.contains("source_enabled=1 "),s.contains("blanked=0"),s.contains("feedback_valid=1 ") {light=extractIntAfter(s,"avg_mnits=") ?? -1} else {light = -1}
        hz=(sysctlString("debug.phxfb_drr_stat").flatMap{extractIntAfter($0,"eff_mhz=")} ?? 0)/1000
        if (0..<5).contains(Date().timeIntervalSince(stamp)){return}
        stamp=Date();fields.removeAll()
        for k in ["temp","fns0","fns1","kbfn","wins","cpls","tpst","lids","acin","msfl","ftvl","kb","ax210"] {
            let prefix=["kb":"xy24_","ftvl":"xy47_","ax210":"xy32_"][k] ?? "xy54_"
            if let v=sysctlInt("debug."+prefix+k),v>=0 { fields[k]=v }
        }
        delay=ControlBridge.read("key-idle") ?? "0"
        buses=sysctlString("debug.phxs0ix_pcie_aspm") ?? ""
        if sysctlInt("debug.phxs0ix_sleeps") != epoch {self=Board54()}
    }
}

final class History54 {
    private var last=Date.distantPast,cycle = -1,flush=Date.distantPast
    private let prefs=UserDefaults.standard
    var totals=[Int](),days=[String](),fans=[[Int]]()
    init(){totals=prefs.array(forKey:"panel54") as? [Int] ?? [];if totals.count != 3 {totals=[0,0,0]};days=prefs.stringArray(forKey:"battery54") ?? []}
    func accept(_ b:Board54,_ t:Telemetry){
        let now=Date(), delta=now.timeIntervalSince(last)
        defer {last=now;cycle=b.cycle}
        guard b.fresh,b.cycle>=0 else{return}
        if b.cycle==cycle && delta>0 && delta<5 && b.light>=0 {
            let ms=Int(delta*1000);totals[0]+=ms
            if b.light>=300000 {totals[1]+=ms};if b.hz==48 {totals[2]+=ms}
        }
        if delta>5 || cycle != b.cycle {fans=[]}
        if let a=b.fields["fns0"],let c=b.fields["fns1"] {fans=Array((fans+[[a,c]]).suffix(60))}
        if now.timeIntervalSince(flush)>60 {
            flush=now;prefs.set(totals,forKey:"panel54")
            if t.battPresent && t.battFullMah>0 && t.battDesignMah>0 {
                let date=now.formatted(date:.numeric,time:.omitted)
                let row="\(date) · \(t.battFullMah)/\(t.battDesignMah) mAh · \(t.battCycle) 次"
                days=Array((days.filter{!$0.hasPrefix(date+" ·")}+[row]).suffix(90));prefs.set(days,forKey:"battery54")
            }
        }
    }
}
struct Platform54:View {
    @ObservedObject var store:TelemetryStore
    @AppStorage("dimAC54") var dimAC=false
    @AppStorage("dimDC54") var dimDC=false
    @AppStorage("showKeys54") var events=false
    var body:some View {
        let t=store.telemetry,b=store.board54,h=store.history54
        SurfaceCard { VStack(alignment:.leading,spacing:12){
            CardHeader(icon:"sensor",title:"星耀 · 平台状态",subtitle:"固件档位与系统场景分别显示。风扇通道为原始值。",status:b.fresh ? b.mode:"等待读数",tint:XYTheme.sky)
            HStack {ForEach(["eco","quiet","balanced","perf","adaptive"],id:\.self){ key in
                Button(["eco":"续航","quiet":"安静","balanced":"均衡","perf":"性能","adaptive":"自适应"][key]!) {store.applyPreset(key)}.disabled(store.busy || t.lab.power.hasPrefix("epp ") || (key=="perf" && (!t.battExternal || b.fields["ftvl"] != 2 || !b.fresh)))
            }}
            Text("性能档需接电并先按 Fn+X 切到性能。手动 EPP 优先。当前 \(t.xyProfile) · \(t.lab.tier) · GPU \(t.gpuCap)").font(.caption)
            if b.fresh {
                Text("EC \(b.text("temp")) °C　风扇 A \(b.text("fns0"))　B \(b.text("fns1"))　键盘灯 \(b.text("kb"))")
                if !h.fans.isEmpty {Canvas {context,size in
                    let scale=CGFloat(max(1,h.fans.flatMap{$0}.max() ?? 1))
                    for c in 0...1 {var path=Path();for (i,row) in h.fans.enumerated(){let pt=CGPoint(x:CGFloat(i)*size.width/59,y:size.height*(1-CGFloat(row[c])/scale));if i==0 {path.move(to:pt)}else{path.addLine(to:pt)}};context.stroke(path,with:.color(c==0 ? .blue:.orange),lineWidth:2)}
                }.frame(height:48)}
                Text("Fn 锁 \(b.bit("kbfn"))　Win 锁 \(b.bit("wins"))　Copilot 锁 \(b.bit("cpls"))　TPST \(b.text("tpst"))")
                if let kb=b.fields["kb"],b.fields["lids"]==1 {
                    HStack { Text("键盘灯"); ForEach(0..<3,id:\.self){n in Button(["关","低","高"][n]){store.run("灯光已回读"){try ControlBridge.lamp54(kb,n)}}.disabled(n==kb || store.busy) } }
                }
                Picker("键盘灯空闲熄灭 · 随调度周期检查",selection:Binding(get:{b.delay},set:{ value in store.run("已保存键盘灯超时") { try ControlBridge.policy("key-idle",value) } })) {
                    ForEach(["0","5","15","30","60","300"],id:\.self){v in Text(v=="0" ? "关闭":v+" 秒").tag(v)}
                }.disabled(store.busy || b.fields["lids"]==nil)
                Toggle("显示键盘灯和 Fn 档位变化提示",isOn:$events)
                Text("OLED 反馈 \(b.light<0 ? "—":String(b.light/1000)) nit　\(b.hz) Hz")
            }
            DisclosureGroup("静态画面保护 · \(store.care54.status)"){
                Toggle("接电时启用",isOn:$dimAC);Toggle("电池时启用",isOn:$dimDC)
                Text("单内屏闲置且送显停止后按保护参数临时调暗。检测到活动时恢复，保留手动调整。").font(.caption)
            }
            Text(String(format:"应用采样累计 · 亮屏 %.1f 分钟　≥300 nit %.1f 分钟　48 Hz %.1f 分钟",Double(h.totals[0])/60000,Double(h.totals[1])/60000,Double(h.totals[2])/60000)).font(.caption)
            Extras55(store:store)
            DisclosureGroup("电池容量历史 · \(t.batteryFlow)"){Text(h.days.reversed().joined(separator:"\n")).font(.caption);Text("电池端净功率 · PD 合约与旁路状态未知").font(.caption)}
            DisclosureGroup("PCIe 链路 · AX210 ASPM \(b.fresh ? b.text("ax210"):"—")"){Text(b.fresh ? b.buses.replacingOccurrences(of:"; ",with:"\n"):"等待读数").font(.caption.monospaced()).textSelection(.enabled);Text(t.lab.blockers).font(.caption)}
        }.font(.system(size:13)) }
    }
}
