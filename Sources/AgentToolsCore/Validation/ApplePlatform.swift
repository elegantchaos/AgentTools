// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// An Apple platform that validation builds and tests for.
enum ApplePlatform: String, Codable, CaseIterable {
  case macOS
  case iOS
  case tvOS
  case watchOS
  case visionOS

  /// Creates a platform from its name, ignoring case.
  init?(name: String) {
    guard let platform = Self.allCases.first(where: { $0.rawValue.lowercased() == name.lowercased() }) else { return nil }
    self = platform
  }

  /// Creates a platform from an SDK name in Xcode's `SUPPORTED_PLATFORMS` build setting.
  init?(sdk: String) {
    switch sdk {
      case "macosx": self = .macOS
      case "iphoneos", "iphonesimulator": self = .iOS
      case "appletvos", "appletvsimulator": self = .tvOS
      case "watchos", "watchsimulator": self = .watchOS
      case "xros", "xrsimulator": self = .visionOS
      default: return nil
    }
  }

  /// The generic `xcodebuild` destination that builds for this platform.
  var buildDestination: String {
    "generic/platform=\(rawValue)"
  }

  /// The platform name `xcodebuild -showdestinations` uses for this platform's simulators, or `nil` for macOS.
  var simulatorName: String? {
    self == .macOS ? nil : "\(rawValue) Simulator"
  }

  /// The name of this platform's simulator SDK, as `xcrun --sdk` takes it, or `nil` for macOS.
  var simulatorSDK: String? {
    switch self {
      case .macOS: nil
      case .iOS: "iphonesimulator"
      case .tvOS: "appletvsimulator"
      case .watchOS: "watchsimulator"
      case .visionOS: "xrsimulator"
    }
  }

  /// The simulator families reserved for validation on this platform, most preferred first.
  var validationDeviceFamilies: [String] {
    switch self {
      case .macOS: []
      case .iOS: ["iPhone", "iPad"]
      case .tvOS: ["TV"]
      case .watchOS: ["Watch"]
      case .visionOS: ["Vision"]
    }
  }

  /// The reserved names for OS version `os`, such as `Validation iPhone 27.2`.
  func validationDeviceNames(os: String) -> [String] {
    validationDeviceFamilies.map { "Validation \($0) \(os)" }
  }

  /// Returns platforms with macOS first, where builds are fastest and tests need no simulator, keeping the
  /// others in order.
  static func hostFirst(_ platforms: [ApplePlatform]) -> [ApplePlatform] {
    platforms.filter { $0 == .macOS } + platforms.filter { $0 != .macOS }
  }
}
