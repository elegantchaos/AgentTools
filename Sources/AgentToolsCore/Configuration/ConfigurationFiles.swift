// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Configuration
import Foundation

/// Reads layered `agt` JSON configuration files, so every settings type loads them the same way.
enum ConfigurationFiles {
  /// Returns a reader over the JSON files at `paths`, the first taking precedence; missing files count as empty.
  static func reader(paths: [String]) async throws -> ConfigReader {
    var providers: [any ConfigProvider] = []
    for path in paths {
      let fileConfig = ConfigReader(
        provider: InMemoryProvider(values: [
          AbsoluteConfigKey(["filePath"]): ConfigValue(.string(path), isSecret: false),
          AbsoluteConfigKey(["allowMissing"]): ConfigValue(.bool(true), isSecret: false),
        ])
      )
      do {
        providers.append(try await FileProvider<JSONSnapshot>(config: fileConfig))
      } catch {
        throw ToolError("Invalid configuration file \(path): \(error)")
      }
    }
    return ConfigReader(providers: providers)
  }

  /// Returns the path of the user's own configuration file, following the XDG base directory convention:
  /// `$XDG_CONFIG_HOME/agt/config.json`, or `~/.config/agt/config.json` when that variable is unset, empty or not an
  /// absolute path.
  static func userPath(environment: [String: String], homeDirectory: URL) -> String {
    let configured = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil }
    let configHome = configured ?? homeDirectory.appending(path: ".config", directoryHint: .isDirectory)
    return configHome.appending(path: "agt/config.json").path
  }
}
