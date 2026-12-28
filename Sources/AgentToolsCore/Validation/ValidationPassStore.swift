// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import CryptoKit
import Foundation

/// Keeps the latest clean pass of each committed validation step, and finds one that can stand in for a new run.
///
/// Records live in the paired checkout's state directory, and the checkout lock serialises access to them.
/// Starting a step removes its saved pass, so a failed or interrupted attempt leaves none behind.
struct ValidationPassStore {
  /// Outside the snapshot so resets cannot replace validation evidence.
  let directory: URL

  /// What this run checks and how, or `nil` when the tools could not be identified, which turns off saving and reuse.
  let inputs: Inputs?

  /// Whether a matching pass can stand in for running a step.
  let reuses: Bool

  /// Everything that can affect the result of a run, apart from each step's own command.
  struct Inputs: Codable, Equatable {
    /// Revision being checked.
    var commit: String

    /// Revision it is compared with, if any.
    var baseline: String?

    /// Digest of the settings that choose what to check.
    var configuration: String

    /// Digest of the versions of Swift, Xcode, macOS and `agt`.
    var tools: String

    /// Digest of each build variable's value, by name.
    var environment: [String: String]

    /// Names the kinds of input that differ from those of a saved pass. Variables are named without their values.
    func changes(since saved: Inputs) -> [String] {
      var changes: [String] = []
      if commit != saved.commit { changes.append("commit") }
      if baseline != saved.baseline { changes.append("baseline") }
      if configuration != saved.configuration { changes.append("configuration") }
      if tools != saved.tools { changes.append("toolchain, macOS or agt version") }
      let names = Set(environment.keys).union(saved.environment.keys).filter { environment[$0] != saved.environment[$0] }
      if !names.isEmpty { changes.append("environment (\(names.sorted().joined(separator: ", ")))") }
      return changes
    }
  }

  /// Returns a digest, so records identify inputs without holding the values of variables or command arguments.
  static func digest<T: Encodable>(_ inputs: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return Data(SHA256.hash(data: try encoder.encode(inputs))).base64EncodedString().replacing("/", with: "_")
  }

  /// Leaves out variables that identify a session, connection or location, which change between identical runs.
  ///
  /// Everything else stays, because a manifest or build script can read any variable.
  static func buildEnvironment(_ environment: [String: String]) -> [String: String] {
    let transient: Set<String> = [
      BackgroundLauncher.snapshotVariable, BackgroundLauncher.tokenVariable, "_", "SHLVL", "PWD", "OLDPWD",
      "SSH_AUTH_SOCK", "TERM_SESSION_ID", "XPKG_HOOKS_ZSH_LOADED_PID", "XPC_SERVICE_NAME",
    ]
    let transientPrefixes = ["BROWSER_USE_", "CLAUDE_", "CLOUDSDK_PROXY_", "CODEX_", "SRT_"]
    return environment.filter { name, _ in
      !transient.contains(name) && !name.uppercased().hasSuffix("_PROXY") && !transientPrefixes.contains { name.hasPrefix($0) }
    }
  }

  /// Identifies the inputs of a run. Throws when a tool's version is unavailable.
  static func inputs(for snapshot: ValidationSnapshot, process: ValidationProcess) throws -> Inputs {
    var settings = snapshot.config
    settings.background = false
    settings.backgroundWorker = false
    settings.reuse = false
    settings.clean = false
    var tools = [ToolVersion.current, ProcessInfo.processInfo.operatingSystemVersionString]
    for command in [["swift", "--version"], ["xcode-select", "--print-path"], ["xcodebuild", "-version"]] {
      let result = try process.capture(command)
      guard result.status == 0, !result.stdout.isEmpty else { throw ToolError("Cannot identify \(command[0]) for validation reuse.") }
      tools.append(result.stdout)
    }
    return Inputs(
      commit: snapshot.commit,
      baseline: snapshot.baseline,
      configuration: try digest(settings),
      tools: try digest(tools),
      environment: try buildEnvironment(ProcessInfo.processInfo.environment).mapValues { try digest($0) }
    )
  }

  /// Returns when a step passed with the same inputs, or `nil` when it has to run.
  func reusableDate(for step: PlannedStep) throws -> Date? {
    guard reuses, let inputs, let pass = try savedPass(for: step), pass.inputs == inputs, pass.command == (try Self.command(of: step)) else { return nil }
    return pass.date
  }

  /// Says what stops a step's saved pass from being reused, or returns `nil` when it has none or can be reused.
  func mismatch(for step: PlannedStep) throws -> String? {
    guard reuses, let inputs, let pass = try savedPass(for: step) else { return nil }
    var changes = inputs.changes(since: pass.inputs)
    if pass.command != (try Self.command(of: step)) { changes.append("command") }
    return changes.isEmpty ? nil : changes.joined(separator: ", ")
  }

  /// Returns the date of a reusable pass. Otherwise runs the step, saves it when `execute` reports a clean pass, and returns `nil`.
  func perform(_ step: PlannedStep, execute: () throws -> Bool) throws -> Date? {
    if let date = try reusableDate(for: step) { return date }
    let file = try file(for: step)
    let files = FileManager.default
    if files.fileExists(atPath: file.path) {
      try files.removeItem(at: file)
    }
    if try execute(), let inputs {
      try files.createDirectory(at: directory, withIntermediateDirectories: true)
      let pass = Pass(inputs: inputs, command: try Self.command(of: step), date: .now)
      try JSONEncoder().encode(pass).write(to: file, options: .atomic)
    }
    return nil
  }

  /// Returns the step's record, treating an unreadable one as missing.
  private func savedPass(for step: PlannedStep) throws -> Pass? {
    guard let bytes = try? Data(contentsOf: file(for: step)) else { return nil }
    return try? JSONDecoder().decode(Pass.self, from: bytes)
  }

  /// Returns where a step's record is kept, refusing a directory that leads elsewhere.
  private func file(for step: PlannedStep) throws -> URL {
    guard (try? directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
      throw ToolError("Refusing redirected validation records at \(directory.path).")
    }
    return directory.appending(path: try Self.digest(step.logName))
  }

  /// Returns a digest of what a step runs and where.
  private static func command(of step: PlannedStep) throws -> String {
    try digest([step.workingDirectory ?? ""] + step.arguments)
  }

  /// Evidence of one successful execution.
  private struct Pass: Codable {
    /// What the run checked and how.
    let inputs: Inputs

    /// Digest of the command and its working directory.
    let command: String

    /// Original completion time.
    let date: Date
  }
}
