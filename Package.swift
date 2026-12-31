// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "AgentTools",
  platforms: [
    .macOS(.v26)
  ],
  products: [
    .executable(name: "agt", targets: ["AgentTools"])
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", from: "1.7.1"),
    // swift-collections is only used indirectly (through swift-configuration), but
    // 1.7.0 built with Swift 6.4 links `swift_initBorrow`, which is missing before macOS 27.
    .package(url: "https://github.com/apple/swift-collections", from: "1.7.1"),
    .package(url: "https://github.com/apple/swift-configuration", from: "1.2.1"),
    .package(url: "https://github.com/elegantchaos/Versionator.git", from: "2.1.1"),
  ],
  targets: [
    .executableTarget(
      name: "AgentTools",
      dependencies: [
        "AgentToolsCore"
      ],
      exclude: ["Info.plist"],
      linkerSettings: [
        // Embeds the Info.plist that gives `agt` an identity and usage descriptions for macOS privacy prompts.
        .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "\(Context.packageDirectory)/Sources/AgentTools/Info.plist"])
      ]
    ),
    .target(
      name: "AgentToolsCore",
      dependencies: [
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "Configuration", package: "swift-configuration"),
      ],
      plugins: [
        .plugin(name: "VersionatorPlugin", package: "Versionator")
      ]
    ),
    .testTarget(
      name: "AgentToolsTests",
      dependencies: [
        "AgentToolsCore"
      ]
    ),
  ]
)

// Every target uses the settings that the shared Swift guidance asks for.
for target in package.targets where [.regular, .executable, .test, .macro].contains(target.type) {
  target.swiftSettings =
    [
      .enableUpcomingFeature("ApproachableConcurrency"),
      .treatAllWarnings(as: .error),
    ] + (target.swiftSettings ?? [])
}
