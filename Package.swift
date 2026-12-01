// swift-tools-version: 6.0
// Fusuma — a macOS menu bar app that tiles windows automatically.
// 开发编译：swift build；正式打包：bash Support/build-app.sh；测试：bash Support/run-tests.sh

import PackageDescription

let package = Package(
    name: "Fusuma",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Fusuma",
            path: "Sources/Fusuma",
            swiftSettings: [
                // 与 MoniSwitch 一致：AppKit/AX 回调层暂未 Sendable 化。
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "FusumaTests",
            dependencies: ["Fusuma"],
            path: "Tests/FusumaTests"
        )
    ]
)
