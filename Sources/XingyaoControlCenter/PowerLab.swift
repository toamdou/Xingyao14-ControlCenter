import SwiftUI
import IOKit

struct PowerLab {
    var actions = PowerActions()
    var edge = "", pending = false
    var fch: String {
        guard let raw=edge.split(separator:" ").first(where:{$0.hasPrefix("fchUs=")}), let us=Int64(raw.dropFirst(6)), us>=0 else {return "尚无有效记录"}
        return String(format:"%.3f s", Double(us)/1e6)
    }
    var values = [String:Int]()
    var ecore = "auto", clpc = "", idle = "", vm = "", blockers = "—", power = "—", tier = "auto", placement = "auto", sleepMode = "board"
    var disabled = false, mediaGuard = false, zcOff = false
    static let keys = "phx56_totalms phx56_smutimeouts phx_pm_state phxs0ix_ecore_cnt phxs0ix_ecore_max_perf phxs0ix_clpc_dc_max_fg phxs0ix_clpc_dc_max_norm phxs0ix_gpio_pin2 phxs0ix_swdrips_last_us phxs0ix_last_ms phxs0ix_clpc phxs0ix_clpc_ac phxs0ix_choose_cpu phxs0ix_choose_pack phxs0ix_choose_bg_smt phxs0ix_clpc_down_hold_us phxs0ix_clpc_therm_c phxs0ix_clpc_therm_en phxs0ix_cstate phxs0ix_oshint phxs0ix_sleeps phxs0ix_s0i3_hints phxs0ix_s0i3_last_us phxs0ix_s0i3_total_us phxs0ix_d3hot phxs0ix_d3hot_count phxs0ix_gpe_mask phxs0ix_gpio_wake phxs0ix_ec_ready phxs0ix_hpetfix phxs0ix_no_rtc_wake phxs0ix_rsmu_auto phx_pm_dcn_s0i3 phx_pm_dcn_s0i3_rc phx_pm_vcn_s0i3 phx_pm_gfxoff_delay_ms phx_pm_race_idle_cap phx_pm_mode phx_wake_flags phx_wake_stage phx_wake_fence_ok phx_deep_idle_resume phx_pm_throttler phx_tlb_defer phx_vm_frag phxs0ix_pm1_sts_wake phxs0ix_gpe0_sts_wake phxs0ix_s0i3_status".split(separator:" ").map(String.init)
    static func collect() -> PowerLab {
        var p=PowerLab()
        p.actions = PowerActions.collect()
        p.edge=sysctlString("debug.xy57_edges") ?? ""
        p.pending=FileManager.default.fileExists(atPath:"/var/db/xy51-display.pending")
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
    func seconds(_ key:String)->String { values[key].flatMap{$0 >= 0 ? $0 : nil}.map{String(format:"%.3f s",Double($0)/1e6)} ?? "—" }
    var ready:String { field(clpc,"ready") }
    var dynamic:Bool { values["phxs0ix_clpc"]==2 && ready=="16" }
    var sleepState:String {
        if disabled {return "唤醒保护已触发"}
        if values["phxs0ix_oshint"] == 0 {return "浅睡 · 保留显示供电"}
        guard let cycles=values["phxs0ix_sleeps"],let us=values["phxs0ix_s0i3_total_us"] else {return "驻留数据不可用"}
        if cycles>0 && values["phxs0ix_s0i3_last_us"]==0 {return "最近一次无硬件驻留"}
        if cycles>0 && us>0 {return "累计驻留 "+seconds("phxs0ix_s0i3_total_us")}
        if values["phxs0ix_oshint"] != 1 || values["phxs0ix_cstate"] != 2 || values["phx_deep_idle_resume"] != 1 {return "深睡条件未就绪"}
        return cycles==0 ? "已配置 · 等待自然睡眠" : "已睡眠 · 未记录驻留"
    }
    var masks:String { ["phxs0ix_d3hot","phx_pm_dcn_s0i3","phx_pm_vcn_s0i3"].map(n).joined(separator:" / ") }
    var expected:String { values["phxs0ix_oshint"] == 0 ? "0 / 0 / 0" : "未验证" }
    var scheduler:String { dynamic ? "动态调度" : values["phxs0ix_clpc"] == 0 ? "内核调度已关闭" : (power.hasPrefix("epp ") ? "手动 "+power.uppercased() : "观测或保护中") }
}

struct PowerLabCard:View {
    @ObservedObject var store:TelemetryStore
    var t:Telemetry { store.telemetry }
    var p:PowerLab { t.lab }
    func line(_ label:String,_ value:String)->some View {
        HStack { Text(label).foregroundStyle(XYTheme.textSecondary); Spacer(); Text(value).monospacedDigit().multilineTextAlignment(.trailing).textSelection(.enabled) }.font(.system(size:12))
    }
    func options(_ kind:String,_ selected:String,_ items:[(String,String)])->some View {
        HStack { ForEach(items.indices,id:\.self){ index in
            let pair=items[index]
            Chip(title:pair.1,value:pair.0,current:selected,tint:XYTheme.sky){
                store.run("已保存，请核对实际读数") { try ControlBridge.policy(kind,pair.0) }
            }
        }}.disabled(store.busy)
    }
    var body:some View {
        VStack(spacing:16){
            SurfaceCard { VStack(spacing:13){
                CardHeader(icon:"cpu",title:"H 255 · 动态调度",subtitle:"选择策略会退出手动 EPP。电池自动 6+2，接电释放全部核心。",status:p.scheduler,tint:XYTheme.sky)
                SettingRow(label:"CLPC 策略"){options("clpc",p.power.hasPrefix("epp ") ? "manual" : p.tier,[("auto","自适应"),("eco","节能"),("sprint","响应优先"),("1","仅观测"),("0","关闭")])}
                SettingRow(label:"优选核"){options("choose",p.placement,[("auto","自动"),("1","仅观测"),("0","关闭")])}
                Group {
                    SettingRow(label:"电池虚拟能效核"){options("ecore",p.ecore,[("auto","自动"),("0","关闭"),("1","7+1"),("2","6+2"),("2-eco","6+2 节能"),("2-nom","额定")])}
                    if p.values["phxs0ix_ecore_cnt"] == nil { Text("当前内核尚无虚拟能效核接口，已保存的设置将在支持该功能的内核加载后生效。").font(.caption).foregroundStyle(.secondary) }
                    Toggle("电池后台应用节能 · 已调整 \(store.gentleCount) 个应用", isOn: $store.gentleEnabled)
                    Text("切到后台 15 秒或隐藏 1.5 秒后降低优先级，回到前台或接电后恢复。跳过系统应用和检测到正在播放媒体的应用。")
                        .font(.caption).foregroundStyle(XYTheme.textSecondary)
                    line("实际核数 / 后台上限",p.n("phxs0ix_ecore_cnt")+" / "+p.n("phxs0ix_ecore_max_perf"))
                    line("前台 / 普通任务上限",p.n("phxs0ix_clpc_dc_max_fg")+" / "+p.n("phxs0ix_clpc_dc_max_norm"))
                }
                CoreActivity(lab:p)
                line("CLPC / pmChooseCPU · 就绪线程", "\(p.n("phxs0ix_clpc")) / \(p.n("phxs0ix_choose_cpu")) · \(p.ready)/16")
                line("电池聚核 / 后台 SMT · 降档迟滞", "\(p.n("phxs0ix_choose_pack")) / \(p.n("phxs0ix_choose_bg_smt")) · \(p.n("phxs0ix_clpc_down_hold_us")) µs")
                line("热反馈 / SoC · 写入 / 跳过", "\(p.n("phxs0ix_clpc_therm_en")) / \(p.n("phxs0ix_clpc_therm_c")) °C · \(p.field(p.clpc,"wr")) / \(p.field(p.clpc,"skip"))")
                line("C1 / C2 / C3 进入次数", ["c1","c2","c3"].map{p.field(p.idle,$0)}.joined(separator:" / "))
                line("GPU 模式 / 空闲上限 / GFXOFF", "\(p.n("phx_pm_mode")) / \(p.n("phx_pm_race_idle_cap")) MHz / \(p.n("phx_pm_gfxoff_delay_ms")) ms")
                line("APU / 插槽平均 / 电池功率",String(format:"%.2f / %.2f / %.2f W",Double(t.apuMw)/1000,Double(t.socketMwAvg)/1000,t.battWatts))
                Text(t.battExternal ? "外接电源 · 芯片功率不包含屏幕及其余外设" : "电池供电 · 整机估值使用电池电压和电流").font(.caption).foregroundStyle(XYTheme.textSecondary)
            }}
            PowerActionsCard(store:store, actions:p.actions)
            SurfaceCard { VStack(spacing:13){
                CardHeader(icon:"moon.stars",title:"S0i3 与唤醒",subtitle:p.pending ? "上次内屏恢复未完成，完整断电受保护。" : "合盖节电会延后 RTC 定时唤醒。",status:p.sleepState,tint:XYTheme.violet)
                SettingRow(label:"合盖定时唤醒"){ options("sleep",p.sleepMode == "board" ? "media" : p.sleepMode,[("safe","保留"),("media","合盖节电")]) }.disabled(p.disabled)
                line("实际 D3hot / DCN / VCN",p.masks)
                line("最近 FCH 硬件驻留",p.fch)
                if (p.values["phxs0ix_sleeps"] ?? 0)>0 {
                    line("GPU 恢复 / SMU 超时次数",p.n("phx56_totalms")+" ms / "+p.n("phx56_smutimeouts"))
                }
                line("睡眠 / OS Hint / D3hot 次数",["phxs0ix_sleeps","phxs0ix_s0i3_hints","phxs0ix_d3hot_count"].map(p.n).joined(separator:" / "))
                line("最近驻留 / 累计驻留",p.seconds("phxs0ix_s0i3_last_us")+" / "+p.seconds("phxs0ix_s0i3_total_us"))
                Group {
                    line("软件空闲 / 辅助唤醒 GPIO",p.seconds("phxs0ix_swdrips_last_us")+" / "+p.n("phxs0ix_gpio_pin2"))
                    line("媒体 / 持续零拷贝",(p.mediaGuard ? "保护停用" : "无停用标记")+" / "+(p.zcOff ? "已停用" : t.zcMode))
                    line("上次睡眠阻塞项（µs）",p.blockers)
                }
                line("EC 就绪 / GPE 掩码 / GPIO",["phxs0ix_ec_ready","phxs0ix_gpe_mask","phxs0ix_gpio_wake"].map(p.n).joined(separator:" / "))
                line("唤醒阶段 / 栅栏 / DCN 返回值",p.values["phxs0ix_sleeps"]==0 ? "等待首次唤醒" : ["phx_wake_stage","phx_wake_fence_ok","phx_pm_dcn_s0i3_rc"].map(p.n).joined(separator:" / "))
                line("PM1 / GPE 唤醒状态",["phxs0ix_pm1_sts_wake","phxs0ix_gpe0_sts_wake"].map(p.n).joined(separator:" / "))
            }}
        }
    }
}

private struct CoreActivity: View {
    let lab: PowerLab
    private var cores: [String] {
        guard let line = lab.clpc.split(separator:"\n").first(where: { $0.hasPrefix("cpus:") }) else { return [] }
        return line.split(separator:" ").dropFirst().map(String.init)
    }
    private func isBackground(_ index:Int) -> Bool {
        guard let r = lab.clpc.range(of:"mask=0x"),let mask = Int(lab.clpc[r.upperBound...].prefix(while:{$0.isHexDigit}),radix:16) else { return false }
        return (mask & (3 << (index * 2))) != 0
    }
    private func label(_ value:String) -> String {
        let fields = value.split(separator:":").last?.split(separator:"/") ?? []
        guard fields.count == 3 else { return "—" }
        let names = ["I":"空闲","R":"实时","F":"前台","N":"常规","U":"辅助","B":"后台"]
        return (names[String(fields[0])] ?? String(fields[0])) + "  " + String(fields[1])
    }
    var body: some View {
        let rows = cores
        if rows.count == 16 {
            VStack(alignment:.leading,spacing:8) {
                HStack { Text("核心活动").font(.headline); Spacer(); Text("每核两线程 · 任务级别与 EPP").foregroundStyle(.secondary) }
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:8) {
                    ForEach(0..<8,id:\.self) { i in
                        VStack(alignment:.leading,spacing:4) {
                            Text("Core \(i)" + (isBackground(i) ? " · 后台" : "")).font(.caption.bold()).foregroundStyle(isBackground(i) ? XYTheme.mint : XYTheme.sky)
                            ForEach(0..<2,id:\.self) { j in
                                Text(label(rows[2*i+j])).monospacedDigit().help(rows[2*i+j])
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(9).background(XYTheme.insetFill,in:RoundedRectangle(cornerRadius:10))
                    }
                }
                Text("优选核 \(lab.field(lab.clpc,"golden"))    CC6 聚核 \(lab.field(lab.clpc,"cc6pack"))    后台 SMT \(lab.field(lab.clpc,"bgsmt"))    热调节 \(lab.field(lab.clpc,"adj"))").monospacedDigit().foregroundStyle(.secondary)
            }.font(.callout)
        }
    }
}
