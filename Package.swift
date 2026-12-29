// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "XingyaoControlCenter",
    platforms: [.macOS("14.2")],
    products: [
        .executable(name: "XingyaoControlCenter", targets: ["XingyaoControlCenter"])
    ],
    targets: [
        .target(name: "XYDSP", linkerSettings: [.linkedFramework("CoreAudio"), .linkedFramework("Accelerate")]),
        .executableTarget(
            name: "XingyaoControlCenter",
            dependencies: ["XYDSP"],
            path: "Sources/XingyaoControlCenter",
            resources: [
                .copy("Resources/SDC4203-EDID.icc"),
                .copy("Resources/P916F.f32"),
                .copy("Resources/zcperm.sh"),
                .copy("Resources/zcperm-ctl.sh"),
                .copy("Resources/local.xingyao.zcperm.plist")
            ]
        )
    ]
)
