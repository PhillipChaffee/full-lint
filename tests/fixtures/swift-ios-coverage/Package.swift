// swift-tools-version: 6.4
import PackageDescription

let package = Package(
  name: "Bridge",
  platforms: [.iOS(.v18)],
  products: [.library(name: "Bridge", targets: ["Bridge"])],
  targets: [.target(name: "Bridge"), .testTarget(name: "BridgeTests", dependencies: ["Bridge"])]
)
