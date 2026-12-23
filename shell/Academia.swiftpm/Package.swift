// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Academia",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "Academia",
            targets: ["AppModule"],
            bundleIdentifier: "com.acdemia.playground",
            displayVersion: "0.1",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .star),
            accentColor: .presetColor(.yellow),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/syncbumousa-crypto/academia-ios.git", branch: "main")
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            dependencies: [
                .product(name: "AcademiaKit", package: "academia-ios")
            ],
            path: "."
        )
    ]
)
