// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// A warning group that a package target's own settings keep as a warning.
struct WarningException: Hashable {
  /// The target whose settings allow the group.
  let target: String
  /// The target's source directory, as an absolute path.
  let directory: String
  /// The allowed group, such as `DeprecatedDeclaration`.
  let group: String

  /// Reads the exceptions in a package from the output of `swift package dump-package`, which has each target's
  /// settings, and its description, which has each target's directory.
  static func all(manifest: Data, description: SwiftPackageDescription, packageDir: String) throws -> [WarningException] {
    let targets = try JSONDecoder().decode(Manifest.self, from: manifest).targets
    return targets.flatMap { target in
      guard let path = description.targets.first(where: { $0.name == target.name })?.path else { return [WarningException]() }
      return target.settings.compactMap(\.kind.treatWarning).filter { $0.level == "warning" }.map {
        WarningException(target: target.name, directory: "\(packageDir)/\(path)", group: $0.group)
      }
    }
  }
}

extension WarningException {
  /// The parts of `swift package dump-package`'s output that hold warning settings.
  private struct Manifest: Decodable {
    /// The package's targets.
    let targets: [Target]

    /// A target and its build settings.
    struct Target: Decodable {
      /// The target name.
      let name: String
      /// Build settings for every tool.
      let settings: [Setting]
    }

    /// One build setting.
    struct Setting: Decodable {
      /// What the setting does.
      let kind: Kind
    }

    /// The setting's name and values, of which only `treatWarning` matters here.
    struct Kind: Decodable {
      /// Present for `.treatWarning(_:as:)`.
      let treatWarning: TreatWarning?
    }

    /// The arguments of `.treatWarning(_:as:)`.
    struct TreatWarning: Decodable {
      /// The warning group.
      let group: String
      /// Either `warning` or `error`.
      let level: String

      /// SwiftPM numbers the arguments, as Swift does for unlabelled values.
      private enum CodingKeys: String, CodingKey {
        case group = "_0"
        case level = "_1"
      }
    }
  }
}
