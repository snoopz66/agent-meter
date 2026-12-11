// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "AgentMeter",
  platforms: [.macOS(.v26)],
  products: [
    .executable(name: "AgentMeter", targets: ["AgentMeter"])
  ],
  targets: [
    // Models, providers and the store. No UI.
    .target(name: "AgentMeterCore"),
    // The menu bar app.
    .executableTarget(name: "AgentMeter", dependencies: ["AgentMeterCore"]),
    .testTarget(
      name: "AgentMeterCoreTests",
      dependencies: ["AgentMeterCore"],
      resources: [.copy("Fixtures")]
    ),
  ]
)
