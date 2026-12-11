// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "HiDPILite",
  platforms: [.macOS(.v14)],
  targets: [
    // All private (undocumented) Apple API declarations live here, and only here.
    .target(name: "PrivateShim", path: "Sources/PrivateShim", publicHeadersPath: "include"),
    .executableTarget(
      name: "HiDPILite",
      dependencies: ["PrivateShim"],
      path: "Sources/HiDPILite",
      linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("IOKit")]
    ),
  ]
)
