// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Opens an application in a clone as the guest user.
struct VMLaunchCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "launch",
    abstract: "Open an application in a clone.",
    discussion: """
      Pass launch arguments after --, as in \
      `agt vm launch --env TEST_MUTATION_STORE=local Leaves.app -- -FeatureMode development`. \
      Environment variables apply to the clone's whole desktop session, so an app reopened there keeps them. \
      Each launch replaces the variables the last one set, even if the app then fails to open. \
      \(VMSessionEnvironment.namesVariable) is reserved. Launch arguments apply to that launch only.
      """
  )

  /// The clone to use.
  @OptionGroup var clone: VMCloneOptions

  /// Environment assignments that override the configured defaults.
  @Option(help: ArgumentHelp("Set an environment variable in the clone's desktop session. Repeat for multiple variables.", valueName: "NAME=VALUE"))
  var env: [String] = []

  /// The application's path in the guest.
  @Argument(help: "Path of the .app bundle, relative to the share, or absolute in the guest.")
  var application: String

  /// Arguments to pass to the application.
  @Argument(parsing: .postTerminator, help: "Arguments for the application.")
  var arguments: [String] = []

  /// Resolves the application's environment, applying CLI assignments in the order supplied.
  func launchEnvironment(defaults: [String: String]) throws -> [String: String] {
    var environment = defaults
    for assignment in env {
      let parts = assignment.unicodeScalars.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 2 else {
        throw ToolError("Invalid --env assignment. Use --env NAME=VALUE.")
      }
      environment[String(parts[0])] = String(parts[1])
    }

    guard
      environment.allSatisfy({ name, value in
        name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]*/) != nil && !value.utf8.contains(0)
      })
    else {
      throw ToolError("Invalid launch environment. Names must be shell identifiers and values cannot contain NUL.")
    }
    guard environment[VMSessionEnvironment.namesVariable] == nil else {
      throw ToolError("\(VMSessionEnvironment.namesVariable) is reserved: agt keeps the names of the variables it set there.")
    }
    return environment
  }

  /// Sets the environment of the guest's desktop session, then opens the application with `open` over ssh.
  mutating func run() async throws {
    let settings = try await VMSettings.load()
    let environment = try launchEnvironment(defaults: try VMSettings.loadLaunchEnvironment())
    let guest = try clone.guest(tart: try Tart.current(settings: settings), settings: settings)
    try guest.setSessionEnvironment(VMSessionEnvironment(variables: environment))
    let command = VMGuest.launchCommand(app: application, arguments: arguments)
    let result = try guest.capture(command)
    guard result.status == 0 else {
      throw ToolError("Could not open \(command[1]): \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    print("Opened \(command[1]).")
  }
}
