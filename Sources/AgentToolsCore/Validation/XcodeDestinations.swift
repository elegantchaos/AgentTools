// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Reads the platforms a scheme supports and the destinations available to test it.
enum XcodeDestinations {
  /// Minimal build settings metadata decoded from `xcodebuild -showBuildSettings -json`.
  struct BuildSettingsEntry: Decodable {
    /// Target that owns the build settings.
    let target: String?

    /// Build settings indexed by their Xcode keys.
    let buildSettings: [String: String]
  }

  /// `xcodebuild` arguments that trust a package's build plugins and macros without Xcode's interactive prompt, as
  /// `swift build` does. Every `xcodebuild` invocation passes them.
  static let trustArguments = ["-skipPackagePluginValidation", "-skipMacroValidation"]

  /// Returns the `xcodebuild` arguments that print a scheme's build settings as JSON.
  static func showBuildSettingsArguments(container: [String], scheme: String, paths: ValidationPaths, sandbox: EnclosingSandbox) -> [String] {
    ["xcodebuild"] + container + ["-scheme", scheme, "-derivedDataPath", paths.derivedDataPath] + trustArguments + sandbox.xcodebuildDefaults
      + ["-showBuildSettings", "-json"]
  }

  /// Returns the `xcodebuild` arguments that list a scheme's available destinations.
  static func showDestinationsArguments(container: [String], scheme: String, paths: ValidationPaths, sandbox: EnclosingSandbox) -> [String] {
    ["xcodebuild"] + container + ["-scheme", scheme, "-derivedDataPath", paths.derivedDataPath] + trustArguments + sandbox.xcodebuildDefaults
      + ["-showdestinations"]
  }

  /// Returns the unique platforms in every `SUPPORTED_PLATFORMS` entry of build settings JSON, in order.
  static func platforms(fromBuildSettingsJSON output: String) throws -> [ApplePlatform] {
    let entries = try JSONDecoder().decode([BuildSettingsEntry].self, from: Data(output.utf8))
    var platforms: [ApplePlatform] = []
    for entry in entries {
      let sdks = entry.buildSettings["SUPPORTED_PLATFORMS"]?.split { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" } ?? []
      for platform in sdks.compactMap({ ApplePlatform(sdk: String($0)) }) where !platforms.contains(platform) {
        platforms.append(platform)
      }
    }
    return platforms
  }

  /// Returns the simulator that runs tests on each simulator platform in `xcodebuild -showdestinations` output.
  ///
  /// Only dedicated validation devices are eligible. The preferred device for the newest runtime is chosen first,
  /// followed by the newest older validation device. With no installed runtime information, use the newest listed OS.
  static func simulators(fromShowDestinations output: String, newestOS: [ApplePlatform: String] = [:]) -> [ApplePlatform: SimulatorChoice] {
    var available: [ApplePlatform: [(id: String, name: String, os: String)]] = [:]
    for line in output.split(separator: "\n") {
      let fields = destinationFields(String(line))
      guard let platformName = fields["platform"], let id = fields["id"], let os = fields["OS"], let name = fields["name"],
        let platform = ApplePlatform.allCases.first(where: { $0.simulatorName == platformName }),
        platform.validationDeviceNames(os: os).contains(name),
        newestOS[platform].map({ ValidationSimulators.version(os, isSupportedBy: $0) }) ?? true
      else { continue }
      available[platform, default: []].append((id, name, os))
    }

    var chosen: [ApplePlatform: SimulatorChoice] = [:]
    for (platform, simulators) in available {
      guard let newestAvailable = newest(simulators) else { continue }
      let wanted = platform.validationDeviceNames(os: newestOS[platform] ?? newestAvailable.os)
      let simulator =
        wanted.lazy.compactMap { name in simulators.first { $0.name == name } }.first ?? newestAvailable
      chosen[platform] = SimulatorChoice(platform: platform, id: simulator.id, name: simulator.name, os: simulator.os, currentDeviceNames: wanted)
    }
    return chosen
  }

  /// Returns the first of `simulators` with the newest OS.
  private static func newest(_ simulators: [(id: String, name: String, os: String)]) -> (id: String, name: String, os: String)? {
    simulators.reduce(nil) { best, candidate in
      best.map { ValidationSimulators.version($0.os).lexicographicallyPrecedes(ValidationSimulators.version(candidate.os)) ? candidate : $0 } ?? candidate
    }
  }

  /// Splits a `{ key:value, key:value }` destination line into its fields.
  private static func destinationFields(_ line: String) -> [String: String] {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}") else { return [:] }
    var fields: [String: String] = [:]
    for field in trimmed.dropFirst().dropLast().split(separator: ",") {
      let parts = field.split(separator: ":", maxSplits: 1)
      if parts.count == 2 {
        fields[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces)
      }
    }
    return fields
  }
}
