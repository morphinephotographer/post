// swift-tools-version: 6.0
import PackageDescription
import Foundation
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().path
let package = Package(name: "PostEngine", platforms: [.macOS(.v14)], products: [
    .library(name: "PostEngine", targets: ["PostEngine"]),
    .executable(name: "post-diagnostic", targets: ["PostDiagnostic"]),
    .executable(name: "PostEngineChecks", targets: ["PostEngineChecks"])
], targets: [
    .target(name: "CPostJPEG", linkerSettings: [.linkedLibrary("z"), .unsafeFlags([root + "/.build/jpeg-install/lib/libjpeg.a"])]),
    .target(name: "PostEngine", dependencies: ["CPostJPEG"]),
    .executableTarget(name: "PostDiagnostic", dependencies: ["PostEngine", "CPostJPEG"]),
    .executableTarget(name: "PostEngineChecks", dependencies: ["PostEngine", "CPostJPEG"], path: "Tests/PostEngineTests", swiftSettings: [.unsafeFlags(["-F/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"])], linkerSettings: [.unsafeFlags(["-F/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-Xlinker", "-rpath", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-Xlinker", "-rpath", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"]) ])
])
