// swift-tools-version: 5.9
import PackageDescription
import Foundation

/// SwiftPM 的 sources 不接受通配符，改为在 manifest 求值阶段枚举目录中的 .swift 文件。
/// 注意：SwiftPM 会缓存 manifest 求值结果（仅以 Package.swift 字节为键）；新增/删除
/// 源文件后需改动本文件（更新下方 cache-salt）以让目录枚举重新执行。
/// cache-salt: r38-swiftui-frontend-1
func swiftSources(in directory: String) -> [String] {
    guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory) else { return [] }
    return entries
        .filter { $0.hasSuffix(".swift") }
        .sorted()
        .map { "\(directory)/\($0)" }
}

let appSources = swiftSources(in: "Sources/XingyaoControlCenter")
    + swiftSources(in: "backend")
    + swiftSources(in: "frontend")

let package = Package(
    name: "XingyaoControlCenter",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "XingyaoControlCenter", targets: ["XingyaoControlCenter"])
    ],
    targets: [
        .executableTarget(
            name: "XingyaoControlCenter",
            path: ".",
            exclude: [
                "Sources/XingyaoControlCenter/Resources/P916F.f32",
                "Sources/XingyaoControlCenter/Resources/zcperm.sh",
                "Sources/XingyaoControlCenter/Resources/zcperm-ctl.sh",
                "Sources/XingyaoControlCenter/Resources/local.xingyao.zcperm.plist",
                "Sources/XYDSP",
                "Assets", "docs", "scripts", "Tests",
                "README.md", "REDESIGN-RESEARCH.md", "AUDIO-UI-NOTES.md"
            ],
            sources: appSources,
            resources: [.copy("Sources/XingyaoControlCenter/Resources/SDC4203-EDID.icc")]
        )
    ]
)
