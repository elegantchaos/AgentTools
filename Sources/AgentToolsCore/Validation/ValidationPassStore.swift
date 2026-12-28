// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import CryptoKit
import Foundation

/// Keeps one successful result per step in the pair's state directory. The checkout lock serialises
/// access. A fresh attempt removes any previous pass before starting, including on a forced rerun.
struct ValidationPassStore {
  /// Outside the snapshot so resets cannot replace validation evidence.
  let directory: URL

  /// Digest of the requested revision, comparison, configuration, environment and tools.
  let context: String

  /// Returns an isolated digest without persisting raw environment variables or command arguments.
  static func digest<T: Encodable>(_ inputs: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return Data(SHA256.hash(data: try encoder.encode(inputs))).base64EncodedString().replacing("/", with: "_")
  }

  /// Strip process and transport identities that change between invocations. Retain build
  /// settings and arbitrary project variables rather than relying on a fixed settings list.
  static func buildEnvironment(_ environment: [String: String]) -> [String: String] {
    let transient: Set<String> = [
      BackgroundLauncher.snapshotVariable, BackgroundLauncher.tokenVariable, "_", "SHLVL", "OLDPWD",
      "CODEX_TOOL_CALL_ID", "XPKG_HOOKS_ZSH_LOADED_PID", "XPC_SERVICE_NAME", "CODEX_TASK_WORKSPACE_VERIFYING_IDENTITY",
      "BROWSER_USE_ACCESS_VERIFYING_IDENTITY", "BROWSER_USE_ACCESS_EXECUTOR_ID",
    ]
    return environment.filter { !transient.contains($0.key) }
  }

  /// Resolve the toolchain once per opted-in run. Unavailable identity disables reuse.
  static func context(for snapshot: ValidationSnapshot, process: ValidationProcess) throws -> String {
    var settings = snapshot.config
    settings.background = false
    settings.backgroundWorker = false
    settings.reuse = false
    settings.clean = false
    let environment = buildEnvironment(ProcessInfo.processInfo.environment)
    var inputs = [
      "1", ToolVersion.current, snapshot.commit, snapshot.baseline ?? "", try digest(settings),
      try digest(environment), ProcessInfo.processInfo.operatingSystemVersionString,
    ]
    for command in [["swift", "--version"], ["xcode-select", "--print-path"], ["xcodebuild", "-version"]] {
      let result = try process.capture(command)
      guard result.status == 0, !result.stdout.isEmpty else { throw ToolError("Cannot identify \(command[0]) for validation reuse.") }
      inputs.append(result.stdout)
    }
    return try digest(inputs)
  }

  /// Return the original date on a hit. A miss runs the step and records only a clean success.
  func perform(_ step: PlannedStep, execute: () throws -> Bool) throws -> Date? {
    guard (try? directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
      throw ToolError("Refusing redirected validation records at \(directory.path).")
    }
    let file = directory.appending(path: try Self.digest(step.logName))
    let key = try Self.digest([context, step.workingDirectory ?? ""] + step.arguments)
    let files = FileManager.default
    if files.fileExists(atPath: file.path) {
      if !context.isEmpty, let bytes = try? Data(contentsOf: file),
        let pass = try? JSONDecoder().decode(Pass.self, from: bytes), pass.key == key
      {
        return pass.date
      }
      try files.removeItem(at: file)
    }
    if try execute(), !context.isEmpty {
      try files.createDirectory(at: directory, withIntermediateDirectories: true)
      try JSONEncoder().encode(Pass(key: key, date: .now)).write(to: file, options: .atomic)
    }
    return nil
  }

  /// Evidence of one successful execution.
  private struct Pass: Codable {
    /// Digest of every checked input.
    let key: String

    /// Original completion time.
    let date: Date
  }
}
