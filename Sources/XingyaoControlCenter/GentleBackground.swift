// Adapted from lhdswl/mechrevo-wujie14-macos-tahoe, ad1eb7e, WujieBar.swift
/*
MIT License

Copyright (c) 2026 luuumi-dev and the nullarc contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
import Cocoa
import CoreGraphics
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import Darwin

// libproc child-PID traversal for zero-subprocess Gentle Background E-Core Cage (PRIO_DARWIN_BG)
@_silgen_name("proc_listchildpids")
private func c_proc_listchildpids(_ ppid: pid_t, _ buffer: UnsafeMutableRawPointer?, _ buffersize: Int32) -> Int32

// MARK: - Gentle Background E-Core Cage (ZERO SIGSTOP, macOS-native PRIO_DARWIN_BG + PhxS0ix v22.7)

final class BackgroundECoreCage {
    private static let kPrioDarwinProcess: Int32 = 4     // PRIO_DARWIN_PROCESS
    private static let kPrioDarwinBg: Int32 = 0x1000     // PRIO_DARWIN_BG (PRI=4 + 10s timer coalescing + Virtual E-Core)
    private static let kGraceBackgroundSec: TimeInterval = 15.0
    private static let kGraceHiddenSec: TimeInterval = 1.5

    // Strict safety exclusions: never throttle VPN/proxy, input methods, or desktop-control helpers.
    private static let excludedBundleSubstrings: [String] = [
        "xingyao", "opencode", "zoom", "teams", "facetime", "obsproject", "shadowrocket", "clash", "surge", "mihomo", "v2ray", "sing-box", "singbox",
        "tailscale", "wireguard", "zerotier", "openvpn", "tunnelblick", "proxifier",
        "karabiner", "betterdisplay", "macmousefix", "linearmouse", "raycast", "alfred",
        "inputmethod", "rime", "squirrel", "sogou", "wujiebar"
    ]

    private let myPid: pid_t = getpid()
    private let myUid: uid_t = getuid()
    private var enabled: Bool = false
    private var onBattery: Bool = false
    private var lastFrontPid: pid_t = 0
    // Tracked caged root apps: rootPid -> (appName, set of all caged PIDs including helpers)
    private var cagedApps: [pid_t: (name: String, pids: Set<pid_t>)] = [:]
    private var pendingTimers: [pid_t: Timer] = [:]
    private var starts: [pid_t: String] = [:]
    private var observers: [NSObjectProtocol] = []

    var onStateChanged: (() -> Void)?

    var isEnabled: Bool { enabled }
    var isActiveOnBattery: Bool { enabled && onBattery }
    var cagedAppCount: Int { cagedApps.count }
    var cagedProcessCount: Int { cagedApps.values.reduce(0) { $0 + $1.pids.count } }
    var cagedAppNames: [String] { cagedApps.values.map { $0.name }.sorted() }

    init(initialEnabled: Bool) {
        self.enabled = initialEnabled
        self.lastFrontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        installObservers()
    }

    deinit {
        restoreAll()
        let nc = NSWorkspace.shared.notificationCenter
        for obs in observers { nc.removeObserver(obs) }
    }

    func setEnabled(_ want: Bool) {
        guard want != enabled else { return }
        enabled = want
        if !enabled {
            restoreAll()
        } else if onBattery {
            scanExistingBackgroundApps()
        }
        onStateChanged?()
    }

    func updatePowerSource(isExternal: Bool, battPresent: Bool) {
        let nowBatt = battPresent && !isExternal
        guard nowBatt != onBattery else { return }
        onBattery = nowBatt
        if !onBattery {
            // Plugged into AC: immediately restore all apps to full uncapped P-Core performance (<1 ms).
            restoreAll()
        } else if enabled {
            scanExistingBackgroundApps()
        }
        onStateChanged?()
    }

    func restoreAll() {
        for (_, t) in pendingTimers { t.invalidate() }
        pendingTimers.removeAll()
        for (_, entry) in cagedApps {
            for pid in entry.pids {
                restore(pid)
            }
        }
        cagedApps.removeAll()
    }

    private func installObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        observers.append(nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self else { return }
            let newApp = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let newPid = newApp?.processIdentifier ?? 0
            if newPid > 0 {
                self.uncageApp(rootPid: newPid)
            }
            let prevPid = self.lastFrontPid
            self.lastFrontPid = newPid
            if self.enabled && self.onBattery && prevPid > 0 && prevPid != newPid {
                if let prevApp = NSRunningApplication(processIdentifier: prevPid) {
                    self.scheduleCage(app: prevApp, delay: Self.kGraceBackgroundSec)
                }
            }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didHideApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self, self.enabled, self.onBattery else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self.scheduleCage(app: app, delay: Self.kGraceHiddenSec)
            }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didUnhideApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self.uncageApp(rootPid: app.processIdentifier)
            }
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self = self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                let pid = app.processIdentifier
                self.pendingTimers.removeValue(forKey: pid)?.invalidate()
                if self.cagedApps[pid] != nil { self.uncageApp(rootPid: pid) }
            }
        })
    }

    private func scanExistingBackgroundApps() {
        guard enabled && onBattery else { return }
        let frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        lastFrontPid = frontPid
        for app in NSWorkspace.shared.runningApplications {
            guard app.processIdentifier != frontPid else { continue }
            guard isEligibleForGentleCage(app) else { continue }
            let delay = app.isHidden ? Self.kGraceHiddenSec : Self.kGraceBackgroundSec
            scheduleCage(app: app, delay: delay)
        }
    }

    private func isEligibleForGentleCage(_ app: NSRunningApplication) -> Bool {
        let pid = app.processIdentifier
        if pid <= 1 || pid == myPid || app.isTerminated { return false }
        // Only regular GUI apps (never background menu-bar daemons/agents/XPC services)
        if app.activationPolicy != .regular { return false }
        if app.isActive { return false }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        // Never touch Apple system apps (Finder, Dock, Terminal, Safari already has native App Nap, etc.)
        if bid.isEmpty || bid.hasPrefix("com.apple.") { return false }
        for ex in Self.excludedBundleSubstrings {
            if bid.contains(ex) { return false }
        }
        return true
    }

    private func scheduleCage(app: NSRunningApplication, delay: TimeInterval) {
        guard enabled && onBattery && isEligibleForGentleCage(app) else { return }
        let pid = app.processIdentifier
        if cagedApps[pid] != nil { return }
        pendingTimers[pid]?.invalidate()
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.pendingTimers.removeValue(forKey: pid)
            guard self.enabled && self.onBattery else { return }
            guard let liveApp = NSRunningApplication(processIdentifier: pid),
                  self.isEligibleForGentleCage(liveApp) else { return }
            self.cageApp(liveApp)
        }
        t.tolerance = min(1.0, delay * 0.2)
        RunLoop.main.add(t, forMode: .common)
        pendingTimers[pid] = t
    }

    private func collectSameUidDescendants(rootPid: pid_t) -> Set<pid_t> {
        var result: Set<pid_t> = [rootPid]
        var queue: [pid_t] = [rootPid]
        var depth = 0
        while !queue.isEmpty && depth < 4 && result.count < 64 {
            let batch = queue
            queue.removeAll()
            depth += 1
            for parent in batch {
                let cap = 64
                var buf = [pid_t](repeating: 0, count: cap)
                let bytes = c_proc_listchildpids(parent, &buf, Int32(cap * MemoryLayout<pid_t>.size))
                if bytes <= 0 { continue }
                let cnt = min(cap, Int(bytes) / MemoryLayout<pid_t>.size)
                for i in 0..<cnt {
                    let child = buf[i]
                    if child > 1 && child != myPid && !result.contains(child) {
                        var kinfo = kinfo_proc()
                        var sz = MemoryLayout<kinfo_proc>.size
                        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, child]
                        if sysctl(&mib, 4, &kinfo, &sz, nil, 0) == 0 && kinfo.kp_eproc.e_ucred.cr_uid == myUid {
                            result.insert(child)
                            queue.append(child)
                        }
                    }
                }
            }
        }
        return result
    }

    private func pidsHoldingActiveMediaOrSleepAssertion() -> Set<pid_t>? {
        var busy: Set<pid_t> = []
        var ref: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&ref) == kIOReturnSuccess,
              let dict = ref?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return nil
        }
        for (pidNum, assertions) in dict {
            for a in assertions {
                let typ = (a[kIOPMAssertionTypeKey as String] as? String) ?? ""
                let name = ((a[kIOPMAssertionNameKey as String] as? String) ?? "").lowercased()
                if typ == kIOPMAssertionTypePreventUserIdleDisplaySleep as String ||
                   typ == kIOPMAssertionTypeNoDisplaySleep as String ||
                   name.contains("audio") || name.contains("playback") ||
                   name.contains("video") || name.contains("screen") || name.contains("call") {
                    busy.insert(pid_t(pidNum.int32Value))
                    break
                }
            }
        }
        return busy
    }

    private func cageApp(_ app: NSRunningApplication) {
        let rootPid = app.processIdentifier
        let pids = collectSameUidDescendants(rootPid: rootPid)
        // Never gently throttle an app currently playing audio/video or presenting/calling!
        guard let activeAsserts = pidsHoldingActiveMediaOrSleepAssertion() else { return }
        if !pids.isDisjoint(with: activeAsserts) { return }

        var applied: Set<pid_t> = []
        for pid in pids {
            guard let birth = identity(pid), starts[pid] == nil, getpriority(Self.kPrioDarwinProcess, id_t(pid)) == 0 else { continue }
            if setpriority(Self.kPrioDarwinProcess, id_t(pid), Self.kPrioDarwinBg) == 0 {
                starts[pid] = birth
                applied.insert(pid)
            }
        }
        if !applied.isEmpty {
            let name = app.localizedName ?? app.bundleIdentifier ?? "PID \(rootPid)"
            cagedApps[rootPid] = (name: name, pids: applied)
            onStateChanged?()
        }
    }

    private func identity(_ pid: pid_t) -> String? {
        var k = kinfo_proc()
        var n = MemoryLayout<kinfo_proc>.size
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard pid > 1, pid != myPid, sysctl(&mib, 4, &k, &n, nil, 0) == 0,
              n == MemoryLayout<kinfo_proc>.size, k.kp_eproc.e_ucred.cr_uid == myUid else { return nil }
        let t = k.kp_proc.p_un.__p_starttime
        return "\(t.tv_sec).\(t.tv_usec)"
    }

    private func restore(_ pid: pid_t) {
        guard let start = starts.removeValue(forKey: pid), identity(pid) == start,
              getpriority(Self.kPrioDarwinProcess, id_t(pid)) == 1 else { return }
        _ = setpriority(Self.kPrioDarwinProcess, id_t(pid), 0)
    }

    private func uncageApp(rootPid: pid_t) {
        pendingTimers.removeValue(forKey: rootPid)?.invalidate()
        guard let entry = cagedApps.removeValue(forKey: rootPid) else { return }
        entry.pids.forEach(restore)
        onStateChanged?()
    }

    func checkActiveMedia() {
        guard !cagedApps.isEmpty else { return }
        guard let busy = pidsHoldingActiveMediaOrSleepAssertion() else { restoreAll(); return }
        for (root, entry) in cagedApps where !entry.pids.isDisjoint(with: busy) || root == NSWorkspace.shared.frontmostApplication?.processIdentifier {
            uncageApp(rootPid: root)
        }
    }
}
