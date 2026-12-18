// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests resolving `agt vm` settings from the user's and the project's configuration files.
struct VMSettingsTests {
  /// A temporary home directory and repository, removed when the test ends.
  private let root = FileManager.default.temporaryDirectory.appending(path: "agt-vm-settings-\(UUID().uuidString)")

  /// The temporary home directory.
  private var home: URL { root.appending(path: "home") }

  /// The temporary repository.
  private var repo: String { root.appending(path: "repo").path }

  /// The user's configuration file in the temporary home directory.
  private var userConfig: String { home.appending(path: ".config/agt/config.json").path }

  /// Creates the temporary directories; each test removes them.
  init() throws {
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
  }

  /// Writes `json` to `path`, creating its directory.
  private func write(_ json: String, to path: String) throws {
    try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try json.write(toFile: path, atomically: true, encoding: .utf8)
  }

  /// Without configuration files, the settings match the tart test machine's conventions and share validation's
  /// Debug build products.
  @Test func defaults() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let settings = try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])
    #expect(settings.baseImage == "golden-gate")
    #expect(settings.guestUser == "tester")
    #expect(settings.sshKey == home.appending(path: ".tart/ssh/id_ed25519").path)
    #expect(settings.knownHosts == home.appending(path: ".tart/ssh/known_hosts").path)
    #expect(settings.guestAgt == "/usr/local/bin/agt")
    #expect(settings.scheme == nil)
    #expect(settings.home == nil)
    #expect(try VMSettings.loadLaunchEnvironment(directory: repo, homeDirectory: home, environment: [:]).isEmpty)
    #expect(settings.share == "\(repo)/.build/agt/DerivedData/Build/Products/Debug")
  }

  /// The project's files override the user's, the local project file overrides the committed one, and the scheme
  /// falls back to the first validation scheme.
  @Test func layering() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm": {"baseImage": "user-base", "guestUser": "someone", "sshKey": "~/keys/vm"}}"#, to: userConfig)
    try write(#"{"vm": {"baseImage": "project-base", "share": "Build/Products"}, "validate": {"schemes": ["Bookish", "Other"]}}"#, to: "\(repo)/.agt/config.json")
    try write(#"{"vm": {"baseImage": "local-base"}}"#, to: "\(repo)/.agt/local/config.json")

    let settings = try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])

    #expect(settings.baseImage == "local-base")
    #expect(settings.guestUser == "someone")
    #expect(settings.sshKey == home.appending(path: "keys/vm").path)
    #expect(settings.scheme == "Bookish")
    #expect(settings.share == "\(repo)/Build/Products")
  }

  /// Local, project and user environment defaults combine by name, with the most specific value winning.
  @Test func environmentLayering() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm":{"environment":{"STORE":"user","USER_ONLY":"kept","Mode":"mixed case"}}}"#, to: userConfig)
    try write(#"{"vm":{"environment":{"STORE":"project","PROJECT_ONLY":"kept","MODE":"upper case"}}}"#, to: "\(repo)/.agt/config.json")
    try write(#"{"vm":{"environment":{"STORE":""}}}"#, to: "\(repo)/.agt/local/config.json")

    let environment = try VMSettings.loadLaunchEnvironment(directory: repo, homeDirectory: home, environment: [:])

    #expect(
      environment == [
        "STORE": "", "USER_ONLY": "kept", "PROJECT_ONLY": "kept", "Mode": "mixed case", "MODE": "upper case",
      ])
  }

  /// A malformed launch default leaves the base image available to commands that manage clones.
  @Test func malformedEnvironmentPreservesCloneSettings() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm":{"baseImage":"agt-golden","environment":{"TEST_MUTATION_STORE":true}}}"#, to: "\(repo)/.agt/config.json")

    let settings = try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])

    #expect(settings.baseImage == "agt-golden")
    #expect(throws: ToolError.self) {
      try VMSettings.loadLaunchEnvironment(directory: repo, homeDirectory: home, environment: [:])
    }
  }

  /// An explicit scheme wins over the validation schemes, and an absolute share is used as it is.
  @Test func explicitSchemeAndAbsoluteShare() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm": {"scheme": "App", "share": "/Volumes/Builds"}, "validate": {"schemes": ["Bookish"]}}"#, to: "\(repo)/.agt/config.json")

    let settings = try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])

    #expect(settings.scheme == "App")
    #expect(settings.share == "/Volumes/Builds")
  }

  /// `vm.home` comes from the user's file, with a leading `~` expanded.
  @Test func tartHome() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm": {"home": "~/VMs/tart"}}"#, to: userConfig)

    let settings = try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])

    #expect(settings.home == home.appending(path: "VMs/tart").path)
  }

  /// An empty `vm.home` is refused, instead of resolving to the user's home and moving tart's store there.
  @Test func emptyTartHome() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    try write(#"{"vm": {"home": ""}}"#, to: userConfig)

    await #expect(throws: ToolError.self) {
      try await VMSettings.load(directory: repo, homeDirectory: home, environment: [:])
    }
  }

  /// Run from a subdirectory of a repository, the settings still come from the repository's own files.
  @Test func subdirectoryOfRepository() async throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let initialise = try ValidationProcess(workingDirectory: repo).capture(["git", "init", "--quiet"])
    try #require(initialise.status == 0, "git init failed: \(initialise.stderr)")
    try write(#"{"vm": {"baseImage": "project-base"}}"#, to: "\(repo)/.agt/config.json")
    let nested = "\(repo)/Sources/Nested"
    try FileManager.default.createDirectory(atPath: nested, withIntermediateDirectories: true)

    let settings = try await VMSettings.load(directory: nested, homeDirectory: home, environment: [:])

    #expect(settings.baseImage == "project-base")
  }
}
