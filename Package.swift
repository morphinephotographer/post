// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "post", platforms: [.macOS(.v14)], dependencies: [.package(path: "Packages/PostEngine")], targets: [
    .target(name: "PostWorkspace", dependencies: [.product(name: "PostEngine", package: "PostEngine")], path: "macos/PostWorkspace"),
    .executableTarget(name: "PostApp", dependencies: ["PostWorkspace", .product(name: "PostEngine", package: "PostEngine")], path: "macos/PostApp"),
    .executableTarget(name: "PostWorkspaceChecks", dependencies: ["PostWorkspace"], path: "Tests/WorkspaceTests", swiftSettings: [.unsafeFlags(["-F/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"])], linkerSettings: [.unsafeFlags(["-F/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-Xlinker", "-rpath", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks", "-Xlinker", "-rpath", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"]) ])
])
