// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AiLimitTool",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AiLimitTool", targets: ["AiLimitTool"])
    ],
    targets: [
        .target(name: "LimitCore"),
        .executableTarget(name: "AiLimitTool", dependencies: ["LimitCore"]),
        .testTarget(name: "LimitCoreTests", dependencies: ["LimitCore"])
    ]
)
