import Foundation
import AppKit
import CoreGraphics

// MARK: - Whitelisted control surface for this exact Xingyao 14 R10 + R10.1 machine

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
    static let service = "/Library/Application Support/Xingyao101/service.sh"

    static let allowedFiles: Set<String> = [
        "cppc-mode", "cppc-boost", "gpu-cap", "gfxoff", "idle-cstate",
        "irq-fence", "surf-sync", "vcn", "awdl", "xy101-wifi", "zerocopy", "drr", "repair"
    ]

    static let allowedValues: [String: Set<String>] = [
        "cppc-mode":   ["auto", "epp 0", "epp 64", "epp 128", "epp 160", "epp 192", "epp 208", "epp 224", "epp 255"],
        "cppc-boost":  ["0", "1", ""],
        "gpu-cap":     ["auto", "eco", "silent", "max", ""],
        "gfxoff":      ["0", "1", ""],
        "idle-cstate": ["auto", "0", "1", "2", "3"],
        "irq-fence":   ["0", "1", ""],
        "surf-sync":   ["0", "1"],
        "vcn":         ["full", "decode", "off"],
        "awdl":        ["on", "off", "auto"],
        "xy101-wifi":  ["speed", "sharing", "auto"],
        "drr": ["0", "1"],
        "zerocopy":    ["0", "1"]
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
        if name == "repair" {
            guard value.range(of: #"^repair-(all|vcn|wifi) [0-9]{10}$"#, options: .regularExpression) != nil else {
                throw BridgeError.invalidValue("repair=\(value)")
            }
        } else {
            guard let allowed = allowedValues[name], allowed.contains(value) else {
                throw BridgeError.invalidValue("\(name)=\(value)")
            }
        }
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
    }

    /// Upstream-compatible optional passwordless mode: chmod 777 on ctl only.
    static func enablePasswordlessCtl(from window: NSWindow?) throws {
        try runAdmin("chmod 777 '\(ctlDir)'", from: window)
    }

    static func restoreCtlPermissions(from window: NSWindow?) throws {
        try runAdmin("chmod 755 '\(ctlDir)'", from: window)
    }

    // MARK: Charge limit (PanelBridge PMC2 sysctl, only registered with -xychargeprobe/-xychargewrite)

    /// Writes 0 or 80 to debug.xingyao_charge_limit with administrator rights, then verifies by
    /// readback. On failure it attempts to restore the previous 0/80 policy and reports the result.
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

    // MARK: R10.1 service actions (all performed by the hash-verified service.sh)

    private struct PresetSpec {
        let profile: String
        let writes: [(String, String)]
        let refreshHz: Double?
    }

    private static let presets: [String: PresetSpec] = [
        "eco": PresetSpec(profile: "cool",
                          writes: [("cppc-mode", "epp 224"), ("cppc-boost", "0"), ("gpu-cap", "silent"), ("gfxoff", "1")],
                          refreshHz: 60),
        "balanced": PresetSpec(profile: "balanced",
                               writes: [("cppc-mode", "auto"), ("cppc-boost", ""), ("gpu-cap", "auto"), ("gfxoff", "1")],
                               refreshHz: 120),
        "perf": PresetSpec(profile: "balanced",
                           writes: [("cppc-mode", "epp 0"), ("cppc-boost", "1"), ("gpu-cap", "max"), ("gfxoff", "1")],
                           refreshHz: 120),
        "original": PresetSpec(profile: "original",
                               writes: [("cppc-mode", "auto"), ("cppc-boost", ""), ("gpu-cap", ""), ("gfxoff", "")],
                               refreshHz: nil)
    ]

    static func refreshRate(forPreset preset: String) -> Double? {
        presets[preset]?.refreshHz
    }

    /// One administrator-authorized script per preset. service.sh's trust check requires
    /// /Users/Shared/gpu/ctl to be 755 (not group/world writable), so a user-selected 777 is
    /// lowered first and restored only after the profile and whitelisted ctl writes succeed.
    /// On any failure ctl stays at the safer 755.
    static func applyPreset(_ preset: String, from window: NSWindow?) throws {
        guard let spec = presets[preset] else { throw BridgeError.invalidValue(preset) }
        guard FileManager.default.fileExists(atPath: service) else {
            throw BridgeError.failed("未找到 \(service)")
        }
        var lines: [String] = [
            "set -e",
            "G='/Users/Shared/gpu'",
            "C=\"$G/ctl\"",
            "orig=$(/usr/bin/stat -f '%Lp' \"$C\")",
            "/bin/chmod 755 \"$C\"",
            "/bin/bash '\(escapeShell(service))' \(spec.profile)"
        ]
        for (name, value) in spec.writes {
            guard allowedFiles.contains(name),
                  let allowed = allowedValues[name], allowed.contains(value) else {
                throw BridgeError.invalidValue("\(name)=\(value)")
            }
            lines.append("printf '%s\\n' '\(escapeShell(value))' > \"$C/\(name)\"")
            lines.append("/bin/chmod 644 \"$C/\(name)\"")
        }
        lines.append("case \"$orig\" in *7) /bin/chmod 777 \"$C\" ;; esac")
        let script = lines.joined(separator: "; ")
        do {
            try runAdmin(script, from: window)
        } catch {
            throw BridgeError.failed("\(error.localizedDescription)；若刚才处于 777 免密模式，ctl 已保持安全的 755，可在「设置与权限」重新开启")
        }
    }

    static func trialZeroCopy(from window: NSWindow?) throws {
        try runAdmin("'/bin/bash' '\(service)' trial", from: window)
    }

    static func stopZeroCopy(from window: NSWindow?) throws {
        try runAdmin("'/bin/bash' '\(service)' off", from: window)
    }

    static func hardwareGamma(_ enabled: Bool) throws {
        try runAdmin("/Users/Shared/gpu/xy-gamma " + (enabled ? "soft" : "restore"), from: nil)
    }

    static func setPersistentZeroCopy(_ enabled: Bool) throws {
        guard let ctl = Bundle.main.resourceURL?.appendingPathComponent("zcperm-ctl.sh"),
              FileManager.default.fileExists(atPath: ctl.path) else {
            throw BridgeError.failed("未找到 zcperm-ctl.sh")
        }
        try runAdmin("'/bin/bash' '\(escapeShell(ctl.path))' \(enabled ? "enable" : "disable")", from: nil)
    }

    // MARK: Audio HAL plugin (marker + params file install, same runAdmin channel)

    /// Marker checked by the HAL plugin at coreaudiod load: while present the
    /// plugin registers passthrough only and builds no tap.
    static let audioHALOffMarker = "/Users/Shared/gpu/audio-hal-off"

    /// Installs the staged binary-plist params file into ctl with one
    /// administrator-authorized copy. Used only when the direct write fails
    /// (ctl at 755); with passwordless 777 the app writes ctl directly.
    static func installAudioParamsFile(from stagedPath: String) throws {
        guard FileManager.default.fileExists(atPath: stagedPath) else {
            throw BridgeError.failed("未找到已暂存的参数文件：\(stagedPath)")
        }
        let dest = AudioParamsStore.ctlPath
        let cmd = "cp '\(escapeShell(stagedPath))' '\(escapeShell(dest))' && chmod 644 '\(escapeShell(dest))'"
        try runAdmin(cmd, from: nil)
    }

    /// Emergency/manual HAL disable: write the off-marker, then restart
    /// coreaudiod so the plugin reloads in passthrough-only mode. This is the
    /// exact privileged call the audio watchdog and the 停用音频驱动 button share;
    /// because it goes through runAdmin it may prompt for an administrator
    /// password (a fully unattended variant would need a privileged helper,
    /// which the existing infra does not provide).
    static func disableAudioHALDriver() throws {
        let cmd = "touch '\(escapeShell(audioHALOffMarker))' && (/usr/bin/killall coreaudiod || true)"
        try runAdmin(cmd, from: nil)
    }

    private static func escapeShell(_ s: String) -> String {
        s.replacingOccurrences(of: "'", with: "'\\''")
    }

    // MARK: Display

    @discardableResult
    static func setRefreshRate(_ targetHz: Double) -> Bool {
        let did = CGMainDisplayID()
        guard let cur = CGDisplayCopyDisplayMode(did) else { return false }
        let opts: CFDictionary = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue!] as CFDictionary
        guard let modes = CGDisplayCopyAllDisplayModes(did, opts) as? [CGDisplayMode] else { return false }
        var best: CGDisplayMode?
        var bestDiff = Double.greatestFiniteMagnitude
        for m in modes {
            if m.width == cur.width && m.height == cur.height &&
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
        if CGCompleteDisplayConfiguration(cfg, .permanently) != .success {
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

    // MARK: Existing verified diagnostic scripts

    static func openHelper(_ name: String) -> Bool {
        let candidates = [
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/780mmetal/R10.1/Hotfix/\(name)"),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/\(name)")
        ]
        guard let script = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            return false
        }
        let escaped = script.path.replacingOccurrences(of: "\"", with: "\\\"")
        let source = "tell application \"Terminal\" to do script \"bash \\\"\(escaped)\\\"\""
        var err: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err == nil
    }

    // MARK: Privileged command helper

    private static func runAdmin(_ command: String, from window: NSWindow?) throws {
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
