// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Configuration
import Foundation

/// The settings `agt vm` uses to clone, reach and share a folder with a tart test machine.
///
/// They come from the `vm` key of the project's `.agt/local/config.json`, then its `.agt/config.json`, then the
/// user's `~/.config/agt/config.json`, the first that sets a value winning. The project is the git working tree
/// holding the directory `agt` runs in, or that directory outside a working tree. Machine-specific values, such as
/// the base image, tart home and ssh key, belong in the user's file; the scheme and share belong in the project's.
struct VMSettings: Equatable {
  /// The tart image that clones are made from. `agt vm` never stops, deletes or runs it.
  var baseImage: String

  /// The guest account that is logged in to the console and runs the app.
  var guestUser: String

  /// The private key ssh uses for the guest user.
  var sshKey: String

  /// The known hosts file for tart guests, kept apart from `~/.ssh` because clones reuse addresses.
  var knownHosts: String

  /// The path of `agt` in the guest, which holds the guest's Accessibility and Screen Recording grants.
  var guestAgt: String

  /// The scheme that `agt vm start --build` builds, or `nil` when none is configured.
  var scheme: String?

  /// The host folder shared read-only with each clone.
  var share: String

  /// The folder tart keeps its VMs in, passed to it as `TART_HOME`, or `nil` for tart's default, `~/.tart`.
  var home: String?

  /// Loads the settings for the project holding `directory`, filling in defaults.
  static func load(
    directory: String = FileManager.default.currentDirectoryPath, homeDirectory: URL = .homeDirectory,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) async throws -> VMSettings {
    let repoPath = try projectPath(directory)
    let paths = configurationPaths(repoPath: repoPath, homeDirectory: homeDirectory, environment: environment)
    let config = try await ConfigurationFiles.reader(paths: paths)
    let repo = URL(fileURLWithPath: repoPath, isDirectory: true)
    let home = homeDirectory.path
    let homeURL = URL(fileURLWithPath: home, isDirectory: true)

    /// Expands a leading `~` to the home directory and resolves a relative path against `base`.
    func path(_ raw: String, base: URL) -> String {
      let expanded = raw == "~" ? home : raw.hasPrefix("~/") ? home + raw.dropFirst() : raw
      return URL(fileURLWithPath: expanded, relativeTo: base).standardizedFileURL.path
    }

    let tartHome = config.string(forKey: "vm.home")
    guard tartHome?.isEmpty != true else {
      throw ToolError("vm.home is empty; set it to the folder tart keeps its VMs in, or remove it to use tart's default.")
    }

    return VMSettings(
      baseImage: config.string(forKey: "vm.baseImage") ?? "golden-gate",
      guestUser: config.string(forKey: "vm.guestUser") ?? "tester",
      sshKey: path(config.string(forKey: "vm.sshKey") ?? "~/.tart/ssh/id_ed25519", base: homeURL),
      knownHosts: path(config.string(forKey: "vm.knownHosts") ?? "~/.tart/ssh/known_hosts", base: homeURL),
      guestAgt: config.string(forKey: "vm.guestAgt") ?? "/usr/local/bin/agt",
      scheme: config.string(forKey: "vm.scheme") ?? config.stringArray(forKey: "validate.schemes")?.first,
      share: path(config.string(forKey: "vm.share") ?? ValidationPaths(repoPath: repoPath).debugProductsPath, base: repo),
      home: tartHome.map { path($0, base: homeURL) }
    )
  }

  /// Loads app launch defaults for the project holding `directory`, separately from the settings needed to manage
  /// clones. ConfigReader can look up individual keys but cannot enumerate the environment dictionary.
  static func loadLaunchEnvironment(
    directory: String = FileManager.default.currentDirectoryPath, homeDirectory: URL = .homeDirectory,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) throws -> [String: String] {
    let paths = configurationPaths(repoPath: try projectPath(directory), homeDirectory: homeDirectory, environment: environment)
    let decoder = JSONDecoder()
    var environment: [String: String] = [:]
    for path in paths.reversed() {
      do {
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let file = try decoder.decode(EnvironmentFile.self, from: data)
        if let overrides = file.vm?.environment {
          environment.merge(overrides) { _, override in override }
        }
      } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
        continue
      } catch {
        throw ToolError("Could not read vm.environment in \(path). Expected an object with string values.")
      }
    }
    return environment
  }

  /// Returns the git working tree holding `directory`, or `directory` itself outside one.
  private static func projectPath(_ directory: String) throws -> String {
    try GitQuery(workingDirectory: directory).workingTreeRoot() ?? directory
  }

  /// Returns VM configuration paths in order of precedence.
  private static func configurationPaths(repoPath: String, homeDirectory: URL, environment: [String: String]) -> [String] {
    ProjectConfiguration.files(repoPath: repoPath) + [ConfigurationFiles.userPath(environment: environment, homeDirectory: homeDirectory)]
  }

  /// The part of an AgentTools configuration file that declares launch environment defaults.
  private struct EnvironmentFile: Decodable {
    /// VM settings in the file.
    let vm: VM?

    /// The environment dictionary in the VM settings.
    struct VM: Decodable {
      /// Variable names and their literal string values.
      let environment: [String: String]?
    }
  }
}
