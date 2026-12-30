import Foundation
import AppKit
import CoreGraphics

// MARK: - Whitelisted control surface

enum BridgeError: LocalizedError {
    case denied(String)
    case invalidValue(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .denied(let s): return s
        case .invalidValue(let s): return "参数被拒绝：" + s
        case .failed(let s): return "执行失败：" + s
        }
    }
}

enum ControlBridge {
    static let ctlDir = "/Users/Shared/gpu/ctl"

    static let allowedFiles: Set<String> = [
        "xy101-profile", "key-idle", "ecore", "clpc", "choose-cpu", "r20-sleep", "cppc-mode", "cppc-boost", "gpu-cap", "gfxoff", "idle-cstate",
        "irq-fence", "surf-sync", "vcn", "awdl", "xy101-wifi", "zerocopy", "drr", "repair"
    ]

    static let allowedValues: [String: Set<String>] = [
        "cppc-mode": ["auto", "epp 0", "epp 128", "epp 192", "epp 224", "epp 255"],
        "cppc-boost": ["0","1"], "irq-fence": ["0","1"], "gfxoff": ["0","1"],
        "idle-cstate": ["auto","0","3"], "vcn": ["full","decode","off"], "awdl": ["auto","on","off"],
        "gpu-cap": ["auto", "factory", "race", "race-max", "eco", "silent", "max"],
        "xy101-wifi": ["speed", "sharing", "auto"],
        "drr": ["0", "1"]
    ]

    static var ctlIsWritable: Bool {
        FileManager.default.isWritableFile(atPath: ctlDir)
    }

    static func read(_ name: String) -> String? {
        guard allowedFiles.contains(name) else { return nil }
        let path = "\(ctlDir)/\(name)"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Writes one whitelisted short value. Uses direct atomic write if ctl is writable,
    /// otherwise asks for administrator rights with an exact, injection-free command.
    static func write(_ name: String, _ value: String, from window: NSWindow?) throws {
        guard allowedFiles.contains(name) else { throw BridgeError.invalidValue(name) }
        guard allowedValues[name]?.contains(value) == true else { throw BridgeError.invalidValue(name) }
        let path = "\(ctlDir)/\(name)"
        if ctlIsWritable {
            do {
                try Data((value + "\n").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
                return
            } catch {
                throw BridgeError.failed(error.localizedDescription)
            }
        }
        // Values and file names come exclusively from the whitelist above.
        let escaped = value.replacingOccurrences(of: "'", with: "'\\''")
        let cmd = "printf '%s\\n' '\(escaped)' > '\(path)'"
        try runAdmin(cmd, from: window)
        guard read(name) == value else { throw BridgeError.failed("策略回读不一致") }
    }

    static func lamp54(_ before:Int,_ target:Int)throws {
        guard (0...2).contains(before),(0...2).contains(target),sysctlInt("debug.xy54_light")==before,sysctlInt("debug.phxfb_bl_dark")==0,sysctlInt("debug.xy47_lamp")==(-1) else {throw BridgeError.failed("灯光状态已变化或正在休眠")}
        try runAdmin("/usr/sbin/sysctl -w debug.xy54_light=\(before*10+target)",from:nil)
        guard sysctlInt("debug.xy24_kb")==target else {throw BridgeError.failed("灯光回读未确认")}
    }
    static func applyChargeLimit(_ target: Int) throws {
        guard target == 0 || target == 80 else {
            throw BridgeError.invalidValue("charge limit=\(target)")
        }
        guard sysctlString("debug.xingyao_charge_status") != nil else {
            throw BridgeError.failed("充电控制接口未注册：需在 boot-args 添加 -xychargeprobe -xychargewrite 并重启")
        }
        guard let before = sysctlInt("debug.xingyao_charge_limit") else {
            throw BridgeError.failed("充电写入未启用：需在 boot-args 添加 -xychargewrite 并重启")
        }
        let cmd = "/usr/sbin/sysctl -w debug.xingyao_charge_limit=\(target)"
        var writeError: Error?
        do { try runAdmin(cmd, from: nil) } catch { writeError = error }
        let after = sysctlInt("debug.xingyao_charge_limit") ?? -2
        if after == target { return }

        let reason: String
        if let writeError = writeError {
            reason = writeError.localizedDescription
        } else {
            reason = "回读校验失败（期望 \(target)，实际 \(after)）"
        }
        // Best-effort rollback, only to documented values 0 or 80.
        if before == 0 || before == 80 {
            if after != before {
                try? runAdmin("/usr/sbin/sysctl -w debug.xingyao_charge_limit=\(before)", from: nil)
            }
            let restored = (sysctlInt("debug.xingyao_charge_limit") ?? -2) == before
            if restored {
                throw BridgeError.failed("\(reason)；已恢复原策略（\(before == 80 ? "80% 上限" : "未限制")）")
            }
            throw BridgeError.failed("\(reason)；恢复原策略未确认成功，请检查 debug.xingyao_charge_status")
        }
        throw BridgeError.failed("\(reason)；原策略为其他值（\(before)），未自动改写，请检查 debug.xingyao_charge_status")
    }

    static func powerAction(_ key: String, _ value: String) throws {
        let valid = ["press":["sleep","display"], "close":["system","sleep","display"], "open":["assist","system"]]
        guard valid[key]?.contains(value) == true else { throw BridgeError.invalidValue(key) }
        try runAdmin("/Users/Shared/gpu/xywake --action \(key) \(value)", from:nil)
    }
    static func policy(_ kind:String,_ value:String) throws {
        let choices=["key-idle":["0","5","15","30","60","300"],"ecore":["auto","0","1","2","2-eco","2-nom"],"clpc":["auto","eco","sprint","off","1","0"],"choose":["auto","off","1","0"],"sleep":["board","media","safe"],"preset":["quiet","adaptive","balanced","eco","perf","original"]]
        guard choices[kind]?.contains(value)==true else {throw BridgeError.invalidValue(kind)}
        try runAdmin("/usr/bin/python3 -IB /Users/Shared/gpu/r20-policy.py \(kind) \(value)",from:nil)
    }
    static func refreshRate(forPreset preset:String)->Double? {
        ["original","quiet","adaptive"].contains(preset) ? nil : (preset == "eco" ? 60 : 120)
    }
    static func applyPreset(_ preset:String,from window:NSWindow?) throws {try policy("preset",preset)}
    static func hardwareGamma(_ enabled: Bool) throws {
        try runAdmin("/Users/Shared/gpu/xy-gamma " + (enabled ? "soft" : "restore"), from: nil)
    }

    // MARK: Display

    @discardableResult
    static func external(_ port:String,_ key:String,_ value:Int) throws {
        guard ["hdmi","dp","dp2"].contains(port), ["brightness","volume"].contains(key), (0...100).contains(value) else { throw BridgeError.invalidValue(port) }
        try runAdmin("/Users/Shared/gpu/xyctl display \(port) \(key) \(value)",from:nil)
    }
    static func setRefreshRate(_ targetHz: Double, display:CGDirectDisplayID? = nil, temporary:Bool = false) -> Bool {
        guard let did = display ?? Screens.panel, CGDisplayIsOnline(did) != 0, CGDisplayIsAsleep(did) == 0 else { return false }
        guard let cur = CGDisplayCopyDisplayMode(did) else { return false }
        let opts: CFDictionary = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue!] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(did, opts) as? [CGDisplayMode] else { return false }
        var best: CGDisplayMode?
        var bestDiff = Double.greatestFiniteMagnitude
        for m in modes {
            if m.isUsableForDesktopGUI() && m.width == cur.width && m.height == cur.height &&
               m.pixelWidth == cur.pixelWidth && m.pixelHeight == cur.pixelHeight {
                let diff = abs(m.refreshRate - targetHz)
                if diff < bestDiff && diff < 2.0 {
                    bestDiff = diff
                    best = m
                }
            }
        }
        guard let chosen = best else { return false }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let cfg = config else { return false }
        guard CGConfigureDisplayWithDisplayMode(cfg, did, chosen, nil) == .success else {
            CGCancelDisplayConfiguration(cfg)
            return false
        }
        if CGCompleteDisplayConfiguration(cfg, temporary ? .forSession : .permanently) != .success {
            CGCancelDisplayConfiguration(cfg)
            return false
        }
        return true
    }

    // MARK: ICC (user-level, no admin needed)

    static var iccInstalled: Bool {
        let dest = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/ColorSync/Profiles/SDC4203-EDID.icc")
        return FileManager.default.fileExists(atPath: dest.path)
    }

    static func setICC(_ install: Bool) throws {
        let dest = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/ColorSync/Profiles/SDC4203-EDID.icc")
        let fm = FileManager.default
        if !install {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            return
        }
        guard let src = Bundle.main.url(forResource: "SDC4203-EDID", withExtension: "icc") else {
            throw BridgeError.failed("内置 ICC 资源缺失")
        }
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) {
            let current = try Data(contentsOf: dest)
            let wanted = try Data(contentsOf: src)
            if current == wanted { return }
            throw BridgeError.denied("已存在同名且内容不同的 ICC，未覆盖")
        }
        try fm.copyItem(at: src, to: dest)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!)
    }

    private static func runAdmin(_ command: String, from window: NSWindow?) throws {
        if !Thread.isMainThread && (UserDefaults.standard.object(forKey:LocalAdmin.key) as? Bool ?? true) {
            return try LocalAdmin.run(command)
        }
        if !Thread.isMainThread {
            return try DispatchQueue.main.sync { try runAdmin(command, from: window) }
        }
        let source = "do shell script \"\(escapeAppleScript(command))\" with administrator privileges"
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error = error {
            let msg = error[NSAppleScript.errorMessage] as? String ?? "未知错误"
            if msg.contains("User canceled") || msg.contains("canceled") {
                throw BridgeError.denied("已取消管理员授权")
            }
            throw BridgeError.failed(msg)
        }
        guard result != nil else { throw BridgeError.failed("未收到管理员操作结果") }
    }

    private static func escapeAppleScript(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
