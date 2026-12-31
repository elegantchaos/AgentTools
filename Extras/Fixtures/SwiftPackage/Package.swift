// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "SwiftPackage",
  platforms: [
    .macOS(.v26),
    .iOS(.v26),
  ],
  products: [
    .library(name: "Greeting", targets: ["Greeting"])
  ],
  targets: [
    .target(name: "Greeting"),
    .testTarget(name: "GreetingTests", dependencies: ["Greeting"]),
  ]
)

for target in package.targets where [.regular, .executable, .test, .macro].contains(target.type) {
  target.swiftSettings =
    [
      .enableUpcomingFeature("ApproachableConcurrency"),
      .treatAllWarnings(as: .error),
    ] + (target.swiftSettings ?? [])
}
