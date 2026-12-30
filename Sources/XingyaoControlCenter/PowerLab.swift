import SwiftUI
import IOKit

struct PowerLab {
    var values = [String:Int]()
    var ecore = "auto", clpc = "", idle = "", vm = "", blockers = "—", power = "—", tier = "auto", placement = "auto", sleepMode = "board"
    var disabled = false, mediaGuard = false, zcOff = false
    static let keys = "phxs0ix_ecore_cnt phxs0ix_ecore_max_perf phxs0ix_clpc_dc_max_fg phxs0ix_clpc_dc_max_norm phxs0ix_gpio_pin2 phxs0ix_swdrips_last_us phxs0ix_last_ms phxs0ix_clpc phxs0ix_clpc_ac phxs0ix_choose_cpu phxs0ix_choose_pack phxs0ix_choose_bg_smt phxs0ix_clpc_down_hold_us phxs0ix_clpc_therm_c phxs0ix_clpc_therm_en phxs0ix_cstate phxs0ix_oshint phxs0ix_sleeps phxs0ix_s0i3_hints phxs0ix_s0i3_last_us phxs0ix_s0i3_total_us phxs0ix_d3hot phxs0ix_d3hot_count phxs0ix_gpe_mask phxs0ix_gpio_wake phxs0ix_ec_ready phxs0ix_hpetfix phxs0ix_no_rtc_wake phxs0ix_rsmu_auto phx_pm_dcn_s0i3 phx_pm_dcn_s0i3_rc phx_pm_vcn_s0i3 phx_pm_gfxoff_delay_ms phx_pm_race_idle_cap phx_pm_mode phx_wake_flags phx_wake_stage phx_wake_fence_ok phx_deep_idle_resume phx_pm_throttler phx_tlb_defer phx_vm_frag phxs0ix_pm1_sts_wake phxs0ix_gpe0_sts_wake phxs0ix_s0i3_status".split(separator:" ").map(String.init)
    static func collect() -> PowerLab {
        var p=PowerLab()
        for k in keys { p.values[k]=sysctlInt("debug."+k) }
        p.clpc=sysctlString("debug.phxs0ix_clpc_stat") ?? ""
        p.idle=sysctlString("debug.phxs0ix_idle_stat") ?? ""
        p.vm=sysctlString("debug.phx_vm_diag") ?? ""
        p.blockers=sysctlString("debug.phxs0ix_blockers") ?? "—"
        p.tier=ControlBridge.read("clpc") ?? "auto"
        p.ecore=ControlBridge.read("ecore") ?? "auto"
        p.placement=ControlBridge.read("choose-cpu") ?? "auto"
        p.sleepMode=ControlBridge.read("r20-sleep") ?? "board"
        p.disabled=FileManager.default.fileExists(atPath:"/Users/Shared/gpu/r18-power-off")
        p.mediaGuard=FileManager.default.fileExists(atPath:"/Users/Shared/gpu/vcnup/off")
        p.zcOff=FileManager.default.fileExists(atPath:"/Users/Shared/gpu/zcperm-disable")
        p.power=ControlBridge.read("cppc-mode") ?? "auto"
        return p
    }
    func n(_ k:String)->String { values[k].map(String.init) ?? "—" }
    func field(_ s:String,_ key:String)->String { extractIntAfter(s,key+"=").map(String.init) ?? "—" }
    func seconds(_ key:String)->String { values[key].map{String(format:"%.3f s",Double($0)/1e6)} ?? "—" }
    var ready:String { field(clpc,"ready") }
    var dynamic:Bool { values["phxs0ix_clpc"]==2 && ready=="16" }
    var sleepState:String {
        if disabled {return "唤醒保护已触发"}
        guard let cycles=values["phxs0ix_sleeps"],let us=values["phxs0ix_s0i3_total_us"] else {return "驻留数据不可用"}
        if cycles>0 && values["phxs0ix_s0i3_last_us"]==0 {return "最近一次无硬件驻留"}
        if cycles>0 && us>0 {return "累计驻留 "+seconds("phxs0ix_s0i3_total_us")}
        if values["phxs0ix_oshint"] != 1 || values["phxs0ix_cstate"] != 2 || values["phx_deep_idle_resume"] != 1 {return "深睡条件未就绪"}
        return cycles==0 ? "已配置 · 等待自然睡眠" : "已睡眠 · 未记录驻留"
    }
    var masks:String { ["phxs0ix_d3hot","phx_pm_dcn_s0i3","phx_pm_vcn_s0i3"].map(n).joined(separator:" / ") }
    var expected:String { ["board":"64 / 3 / 0","media":"0 / 3 / 0","safe":"0 / 0 / 0"][sleepMode] ?? "未知" }
    var scheduler:String { dynamic ? "动态调度" : (power.hasPrefix("epp ") ? "手动 "+power.uppercased() : "观测或保护中") }
}
