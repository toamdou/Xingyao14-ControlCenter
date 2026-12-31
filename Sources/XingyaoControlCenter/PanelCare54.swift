import AppKit
import IOKit.pwr_mgt

// One temporary change per idle interval. A newer user change always wins.
final class PanelCare54 {
    typealias Read = @convention(c)(UInt32,UnsafeMutablePointer<Float>)->Int32
    typealias Write = @convention(c)(UInt32,Float)->Int32
    private var read:Read?,write:Write?
    private var held:(id:UInt32,prior:Float,dim:Float)?
    private var previous:(Int,Int,Int)?
    private var stable=0,attempted=false
    private(set) var status="未启用"
    init(){
        guard let lib=dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",RTLD_LAZY),let r=dlsym(lib,"DisplayServicesGetBrightness"),let w=dlsym(lib,"DisplayServicesSetBrightness") else{return}
        read=unsafeBitCast(r,to:Read.self);write=unsafeBitCast(w,to:Write.self)
    }
    private func noPresentation()->Bool {
        var out:Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&out)==0,let d=out?.takeRetainedValue() as? [String:NSNumber],let active=d["PreventUserIdleDisplaySleep"] else{return false}
        return !active.boolValue
    }
    static func matches(_ a:Float,_ b:Float)->Bool {abs(a-b)<0.003}
    func update(_ b:Board54,_ t:Telemetry,stop:Bool=false){
        let enabled=UserDefaults.standard.bool(forKey:t.battExternal ? "dimAC54":"dimDC54") && !stop
        guard enabled || held != nil else {status="未启用";stable=0;previous=nil;return}
        let id=CGMainDisplayID()
        guard let read,let write,b.fresh,b.light>0,CGDisplayIsBuiltin(id) != 0,CGDisplayIsAsleep(id)==0,
              sysctlInt("debug.phxfb_bl_dark")==0,sysctlInt("debug.phx_pm_state")==1,
              sysctlInt("debug.phxs0ix_sleeps")==b.cycle,sysctlInt("debug.phx_pm_ms") ?? 0 > 0,
              sysctlInt("debug.phx_hang_kills")==0,sysctlInt("debug.nvaccel_iop_fail")==0,
              !FileManager.default.fileExists(atPath:"/var/db/xy51-display.pending"),
              !FileManager.default.fileExists(atPath:"/var/db/phxboot.pending") else {status="等待内屏就绪";stable=0;return}
        let idle=[CGEventType.mouseMoved,.keyDown,.flagsChanged,.leftMouseDown,.rightMouseDown,.scrollWheel,.leftMouseDragged,.otherMouseDown].map {CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:$0)}.min() ?? 0
        if idle<5 {attempted=false}
        if let p=previous,p.0==b.cycle,p.1==t.iopOk,p.2==t.vcnSubmits {stable+=1}else{stable=0}
        previous=(b.cycle,t.iopOk,t.vcnSubmits)
        let seconds=UserDefaults.standard.integer(forKey:"idle55"),amount=UserDefaults.standard.integer(forKey:"amount55")
        let eligible=enabled && idle.isFinite && idle>=Double((60...900).contains(seconds) ? seconds:180) && NSScreen.screens.count==1 && noPresentation()
        var value:Float=0
        guard read(id,&value)==0,(0...1).contains(value) else {status="无法读取亮度";return}
        if let h=held {
            guard id==h.id,Self.matches(value,h.dim) else {held=nil;status="保留手动亮度";return}
            if !eligible || stable==0 {
                held=nil
                status=write(id,h.prior)==0 && read(id,&value)==0 && Self.matches(value,h.prior) ? "已恢复":"请核对亮度"
            }
            return
        }
        status="等待静态画面"
        guard eligible,stable>=5,!attempted,value>0.35,t.iopOk>0,ProcessInfo.processInfo.systemUptime>90 else{return}
        let dim=value*(1-Float((5...40).contains(amount) ? amount:20)/100),prior=value;attempted=true
        guard write(id,dim)==0 else {status="请求被拒绝";return}
        guard read(id,&value)==0,Self.matches(value,dim) else {status="亮度未确认";return}
        held=(id,prior,value);status="已临时调暗"
    }
}
