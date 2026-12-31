import SwiftUI
import AppKit
import Darwin
import UniformTypeIdentifiers

struct Charge55: View {
    @ObservedObject var store:TelemetryStore
    @State var draft=0
    @AppStorage("alerts55") var alerts=true
    var body:some View {
        let t=store.telemetry, f=store.features55, limit=t.chargeLimit
        let enabled=t.chargeLimitWritable && limit>=0 && !store.busy
        SurfaceCard { VStack(alignment:.leading,spacing:12){
            CardHeader(icon:"battery.75percent",title:"电池养护",subtitle:"只调整充电目标。主动放电阈值保持 100%。",status:limit<0 ? "不可用":limit==0 ? "不限充":"当前 \(limit)%",tint:XYTheme.mint)
            if f.ready {
                HStack {
                    Slider(value:Binding(get:{Double(draft)},set:{draft=Int($0)}),in:50...100,step:1)
                    Stepper("\(draft)%",value:$draft,in:50...100).fixedSize()
                    Button("应用"){store.setChargeLimit(draft==100 ? 0:draft)}.disabled(limit==(draft==100 ? 0:draft))
                }.disabled(!enabled || f.once || draft==0)
                Button(f.once ? "立即恢复养护":"本次充满后恢复"){store.command55("topup",f.once ? "restore":"start")}.disabled(!enabled || (!f.once && (limit==0 || !t.battExternal)))
                Text("选择 100% 可取消限充。临时充满在系统确认充满或拔电后，由完整唤醒的后台服务恢复。") .font(.caption)
            } else {Text("可调上限等待 R55 面板驱动加载。当前保留原充电策略。").font(.caption)}
            Text(t.batteryFlow+" · "+f.estimate)
            Toggle("达到目标时提醒",isOn:$alerts)
        }.onAppear{draft=limit>0 ? limit:100}.onChange(of:limit){_,v in if v>=0 {draft=v>0 ? v:100}} }
    }
}
final class Features55 {
    var ready=false,once=false,estimate="正在采样",last=Date.distantPast,source=false
    var flow=[Double](),summary="",active="",stamp=Date.distantPast,token:Int32 = -1
    var lastFault="",lastPct = -1,hot=0,cycle = -1,report="",rows=[String]()
    let prefs=UserDefaults.standard
    var hud:NSPanel?
    init(){_ = notify_register_check("local.xingyao.scene55",&token)}
    func present(_ text:String){
        guard let screen=NSScreen.main else{return}
        hud?.orderOut(nil)
        let p=NSPanel(contentRect:NSRect(x:0,y:0,width:300,height:60),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isOpaque=false;p.backgroundColor = .clear;p.ignoresMouseEvents=true;p.level = .floating
        p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        p.contentView=NSHostingView(rootView:Text(text).font(.headline).lineLimit(2).frame(width:280,height:50).background(.regularMaterial,in:Capsule()))
        p.setFrameOrigin(NSPoint(x:screen.visibleFrame.midX-150,y:screen.visibleFrame.minY+70));p.orderFrontRegardless();hud=p
        DispatchQueue.main.asyncAfter(deadline:.now()+2){[weak p] in p?.orderOut(nil)}
    }
    func update(_ t:Telemetry,_ b:Board54){
        let now=Date(),dt=now.timeIntervalSince(last),pct=t.battPct
        ready=sysctlInt("debug.xy55_charge_min")==50
        once=FileManager.default.fileExists(atPath:"/var/db/xy55-topup")
        if dt>6 || dt<=0 || cycle != b.cycle || source != t.battExternal {flow=[];lastPct = -1;hot=0;active=""}
        cycle=b.cycle;last=now;source=t.battExternal
        let target=t.chargeLimit>0 ? t.chargeLimit:100
        estimate="正在采样"
        if t.battPresent && t.battFullMah>0 && abs(t.battWatts)<300 {
            flow=Array((flow+[Double(t.battCurrentMa)]).suffix(90))
            let mean=flow.reduce(0,+)/Double(flow.count)
            if flow.count>=8 && abs(mean)>100 && (mean>0)==t.battCharging && (mean<0 || pct<target) {
                let mins=Double(t.battFullMah)*Double(mean>0 ? target-pct:pct)*0.6/abs(mean)
                if mins>0 && mins<6000 {estimate=(mean>0 ? "预计到 \(target)%":"预计续航")+String(format:" %d 小时 %02d 分",Int(mins)/60,Int(mins)%60)}
            }
            if lastPct>=0 && lastPct<target && pct>=target && source && prefs.object(forKey:"alerts55") as? Bool != false {present("电池已达 \(target)%")}
            lastPct=pct
        }
        let key=Date().formatted(.iso8601.year().month().day())
        var stats=prefs.dictionary(forKey:"energy55") as? [String:[Double]] ?? [:]
        var day=stats[key] ?? [0,0,0,0]
        if day.count != 4 {day=[0,0,0,0]}
        if dt>0 && dt<6 && b.fresh && t.battPresent && abs(t.battWatts)<300 {
            day[0]+=dt;day[1]+=max(0,-t.battWatts)*dt/3600;day[2]+=Double(max(0,t.apuMw))*dt/1000
            if b.light>=300000 {day[3]+=dt}
            stats[key]=day
            for k in stats.keys.sorted().dropLast(30){stats.removeValue(forKey:k)}
            prefs.set(stats,forKey:"energy55")
        }
        rows=stats.keys.sorted().reversed().compactMap { k in guard let d=stats[k],d.count==4,d[0]>0 else{return nil};return String(format:"%@　%.0f 分　放电 %.2f Wh　APU 均值 %.1f W　高亮 %.0f 分",k,d[0]/60,d[1],d[2]/d[0],d[3]/60)}
        let front=NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        if front != active {active=front;stamp=now}
        let rule=(prefs.dictionary(forKey:"apps55") as? [String:Int])?[front] ?? 0
        let delay=prefs.integer(forKey:"delay55")
        let valid=b.fresh && t.xyProfile=="adaptive" && t.lab.power=="auto" && t.lab.tier=="auto" && (1...3).contains(rule) && now.timeIntervalSince(stamp)>=Double(delay>0 ? delay:8) && ControlBridge.read("rules55")=="on"
        if token>=0 {let packed:UInt64=valid ? UInt64(now.timeIntervalSince1970)*10+UInt64(rule):0;_ = notify_set_state(token,packed)}
        summary=valid ? ["","静音","节能","响应优先"][rule]+" · 已请求":"跟随全局"
        let faults=[t.hangKills>0 ? "GPU 恢复":"",t.vcnStuck>0 ? "VCN 卡住":"",t.lab.mediaGuard ? "VCN 保护":"",t.pmState != 1 ? "GPU 电源":"",t.zcEnabled==1 ? "零拷贝开启":"",t.lab.values["phxs0ix_sleeps",default:0]>0 && t.lab.values["phxs0ix_s0i3_last_us"]==0 ? "无驻留":""].filter{!$0.isEmpty}.joined(separator:"、")
        report="EC \(b.text("temp")) °C · USB4 \(t.usb4) · VCN \(t.vcnUp) · 帧 \(t.iopOk) · 显示 \(b.hz) Hz · \(faults.isEmpty ? "未见新增告警":faults)"
        if faults != lastFault && !faults.isEmpty {
            let records=prefs.stringArray(forKey:"faults55") ?? []
            prefs.set(Array((records+[now.formatted()+" · "+report]).suffix(40)),forKey:"faults55")
        }
        lastFault=faults
    }
}
extension TelemetryStore {
    func command55(_ kind:String,_ value:String){run("操作已提交，等待状态刷新"){try ControlBridge.policy(kind,value)}}
}
struct Extras55:View {
    @ObservedObject var store:TelemetryStore
    @AppStorage("delay55") var delay=8
    @AppStorage("idle55") var idle=180
    @AppStorage("amount55") var amount=20
    @State var ac=1; @State var dc=1; @State var scene=2
    @State var rules=UserDefaults.standard.dictionary(forKey:"apps55") as? [String:Int] ?? [:]
    var body:some View {
        let b=store.board54,f=store.features55
        VStack(alignment:.leading,spacing:10){
            if b.fresh,b.fields["lids"]==1 {
                HStack {
                    ForEach(["kbfn","wins"],id:\.self){ k in
                        if let n=b.fields[k],k != "ftvl" || n==1 || n==2 {
                            Button(k=="ftvl" ? (n==1 ? "原厂性能":"原厂均衡") : (k=="kbfn" ? "Fn 锁":"Win 锁")+(n==1 ? " · 解锁":" · 锁定")){
                                let code=k=="ftvl" ? (n==1 ? 312:321):(k=="kbfn" ? 100:200)+n*10+1-n
                                store.command55("fn",String(code))
                            }
                        }
                    }
                }
                DisclosureGroup("按供电记忆键盘灯"){
                    Stepper("接电 \(ac)",value:$ac,in:0...2);Stepper("电池 \(dc)",value:$dc,in:0...2)
                    HStack{Button("保存两档"){store.command55("lamps","\(ac)\(dc)")};Button("跟随手动"){store.command55("lamps","off")}}
                }.onAppear{ac=Int(ControlBridge.read("lamp-ac") ?? "") ?? 1;dc=Int(ControlBridge.read("lamp-dc") ?? "") ?? 1}
            }
            DisclosureGroup("OLED 保护参数"){
                Stepper("闲置 \(idle) 秒",value:$idle,in:60...900,step:30)
                Stepper("降低 \(amount)%",value:$amount,in:5...40,step:5)
            }
            DisclosureGroup("前台应用策略 · \(f.summary)"){
                Text("在自适应场景下生效。离开应用即撤销临时请求，手动 EPP 和温度保护优先。").font(.caption)
                Toggle("启用规则",isOn:Binding(get:{ControlBridge.read("rules55")=="on"},set:{store.command55("rules",$0 ? "on":"off")}))
                Stepper("切换延迟 \(delay) 秒",value:$delay,in:2...60)
                Picker("场景",selection:$scene){Text("静音").tag(1);Text("节能").tag(2);Text("响应优先").tag(3)}.pickerStyle(.segmented)
                Button("选取应用并保存规则"){let p=NSOpenPanel();p.allowedContentTypes=[.application];p.directoryURL=URL(fileURLWithPath:"/Applications");if p.runModal() == .OK,let u=p.url,let id=Bundle(url:u)?.bundleIdentifier {rules[id]=scene;UserDefaults.standard.set(rules,forKey:"apps55")}}
                ForEach(rules.keys.sorted(),id:\.self){ id in HStack{Text(id);Spacer();Text([1:"静音",2:"节能",3:"响应优先"][rules[id] ?? 0] ?? "—");Button("移除"){rules[id]=nil;UserDefaults.standard.set(rules,forKey:"apps55")}}}
            }
            DisclosureGroup("每日能耗 · 最近 30 天"){Text(f.rows.joined(separator:"\n")).font(.caption)}
            DisclosureGroup("驱动诊断与异常归档"){Text(f.report);Text((UserDefaults.standard.stringArray(forKey:"faults55") ?? []).reversed().joined(separator:"\n")).font(.caption).textSelection(.enabled)}
        }.disabled(store.busy)
    }
}
@_silgen_name("notify_register_check") private func notify_register_check(_ key:UnsafePointer<CChar>,_ token:UnsafeMutablePointer<Int32>)->UInt32
@_silgen_name("notify_set_state") private func notify_set_state(_ token:Int32,_ value:UInt64)->UInt32
