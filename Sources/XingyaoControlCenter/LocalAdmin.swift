import AppKit
import Foundation

enum LocalAdmin {
    static let key = "xyTerminalAuth"
    static func script(_ command:String) -> String {
        let quoted = "'" + command.replacingOccurrences(of:"'",with:"'\\''") + "'"
        return """
        #!/bin/bash
        set -u
        cd "$(/usr/bin/dirname "$0")" || exit 1
        [[ -t 0 && $(/usr/bin/stat -f %u /dev/console) == $(/usr/bin/id -u) ]] || exit 1
        umask 077
        finish(){ printf '%s' "$1" > result.tmp && /bin/mv result.tmp result; }
        trap 'finish 130; exit 130' INT HUP TERM
        echo '星耀控制中心 · 本机管理员授权，取消请按 Control-C'
        printf '%s\\n' \(quoted)
        /usr/bin/sudo -k -- /bin/sh -c \(quoted)
        code=$?
        finish "$code"
        exit "$code"
        """
    }
    static func run(_ command:String) throws {
        let fm=FileManager.default
        let dir=fm.temporaryDirectory.appendingPathComponent("xy-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:dir)}
        let url=dir.appendingPathComponent("星耀授权.command")
        try script(command).write(to:url,atomically:true,encoding:.utf8)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:url.path)
        let proc=Process();proc.executableURL=URL(fileURLWithPath:"/usr/bin/open");proc.arguments=["-b","com.apple.Terminal",url.path]
        try proc.run();proc.waitUntilExit()
        guard proc.terminationStatus==0 else {throw BridgeError.failed("无法启动终端，请在设置中切换系统授权")}
        let deadline=ProcessInfo.processInfo.systemUptime+300
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let code=try? String(contentsOf:dir.appendingPathComponent("result"),encoding:.utf8){
                guard code=="0" else {throw BridgeError.denied("终端授权已取消或命令失败，请检查实际读数")}
                return
            }
            Thread.sleep(forTimeInterval:0.2)
        }
        throw BridgeError.failed("未收到终端结果，请关闭授权窗口并核对状态")
    }
}
