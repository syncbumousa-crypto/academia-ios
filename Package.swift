// swift-tools-version: 5.9
// حزمة تطبيق أكاديميا — يسحبها غلاف Swift Playgrounds من هذا الفرع (ios-package)
import PackageDescription

let package = Package(
    name: "AcademiaKit",
    platforms: [.iOS("18.0")],
    products: [
        .library(name: "AcademiaKit", targets: ["AcademiaKit"])
    ],
    targets: [
        .target(
            name: "AcademiaKit",
            path: "Sources/AcademiaKit",
            resources: [.process("Resources")]
        )
    ]
)
