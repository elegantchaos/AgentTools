import Foundation

/// A warning group that a package target's own settings keep as a warning.
struct WarningException: Hashable {
  /// The target whose settings allow the group.
  let target: String

  /// The target's source files, as absolute paths.
  let sources: Set<String>

  /// The allowed group, such as `DeprecatedDeclaration`.
  let group: String

  /// Reads the exceptions in a package from the output of `swift package dump-package`, which has each target's
  /// settings, and of `swift package describe`, which has each target's files.
  ///
  /// A setting with a condition is no exception, since build output does not say which platform or configuration a
  /// warning came from.
  static func all(manifest: Data, description: Data, packageDir: String) throws -> [WarningException] {
    let described = try JSONDecoder().decode(Description.self, from: description).targets
    let targets = try JSONDecoder().decode(Manifest.self, from: manifest).targets
    return targets.flatMap { target in
      let groups = target.settings.filter { $0.condition == nil }.compactMap(\.kind.treatWarning).filter { $0.level == "warning" }.map(\.group)
      guard !groups.isEmpty, let files = described.first(where: { $0.name == target.name }) else { return [WarningException]() }
      let sources = Set(files.sources.map { normalized("\(packageDir)/\(files.path)/\($0)") })
      return groups.map { WarningException(target: target.name, sources: sources, group: $0) }
    }
  }

  /// Whether this exception covers a warning of some group in a file.
  func covers(group: String, path: String) -> Bool {
    group == self.group && sources.contains(Self.normalized(path))
  }

  /// Returns the one spelling of a path to compare, without `.` or `..`.
  private static func normalized(_ path: String) -> String {
    ValidationPaths.canonical(URL(filePath: path).standardizedFileURL.path)
  }
}

extension WarningException {
  /// The parts of `swift package describe`'s output that hold each target's files.
  private struct Description: Decodable {
    /// The package's targets.
    let targets: [Target]

    /// A target and its files.
    struct Target: Decodable {
      /// The target name.
      let name: String

      /// The target's directory, relative to the package.
      let path: String

      /// The target's source files, relative to its directory.
      let sources: [String]
    }
  }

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
      /// Present when the setting applies only to some platforms or configurations.
      let condition: Condition?

      /// What the setting does.
      let kind: Kind
    }

    /// A setting's condition. Only its presence matters here.
    struct Condition: Decodable {}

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
