// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "XingyaoControlCenter",
    platforms: [.macOS("14.2")],
    products: [
        .executable(name: "XingyaoControlCenter", targets: ["XingyaoControlCenter"])
    ],
    targets: [
        .executableTarget(
            name: "XingyaoControlCenter",
            path: "Sources/XingyaoControlCenter",
            exclude: ["Resources/P916F.f32", "Resources/zcperm.sh", "Resources/zcperm-ctl.sh", "Resources/local.xingyao.zcperm.plist"],
            resources: [.copy("Resources/SDC4203-EDID.icc")]
        )
    ]
)
