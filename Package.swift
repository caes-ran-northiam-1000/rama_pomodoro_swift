// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RamaPomodoro",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "RamaPomodoro", path: "Sources/RamaPomodoro"),
        .testTarget(name: "RamaPomodoroTests", dependencies: ["RamaPomodoro"], path: "Tests/RamaPomodoroTests")
    ]
)
