// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "AgentHarbor", platforms: [.macOS(.v14)],
  products: [.executable(name: "AgentHarbor", targets: ["AgentHarbor"])],
  targets: [
    .target(name: "HarborCore"),
    .executableTarget(name: "AgentHarbor", dependencies: ["HarborCore"]),
    .testTarget(name: "HarborCoreTests", dependencies: ["HarborCore"]),
  ])
