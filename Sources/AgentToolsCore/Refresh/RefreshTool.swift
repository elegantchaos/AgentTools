// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Darwin
import Foundation

/// Brings this machine's agent runtimes up to date with the shared Agents repository.
///
/// It syncs and links the public skills, and configures Claude Code's and Codex's sandboxes with
/// ``SandboxConfigurator``. Then, in each runtime whose command ``RuntimeCommandLocator`` finds, it installs or
/// refreshes every marketplace plugin, or for OpenCode links the plugins' skills with ``PluginSkillLinker``. Every step
/// is idempotent.
struct RefreshTool {
  /// Root of the Agents repository.
  let repoRoot: URL

  /// Finds each runtime's command, and holds the environment and home directory that place its files.
  let locator: RuntimeCommandLocator

  /// Creates the tool for `AGENTS_REPO_ROOT`, or the shared checkout at `~/.local/share/agents`.
  static func current() throws -> RefreshTool {
    let fileManager = FileManager.default
    let repoRoot = try RepoRootLocator.locateRepoRoot(
      environment: ProcessInfo.processInfo.environment,
      homeDirectory: fileManager.homeDirectoryForCurrentUser,
      fileExistsAtPath: fileManager.fileExists(atPath:)
    )
    return RefreshTool(repoRoot: repoRoot, locator: .current)
  }

  /// Runs every step, stopping at the first failure.
  func run() throws {
    let skills = SkillsPublicTool(
      repoRoot: repoRoot,
      linkDestinations: SkillLinkDestination.defaults(environment: locator.environment, homeDirectory: locator.homeDirectory)
    )
    try skills.runSync(selection: .all)
    try skills.runLink()

    for entry in try SandboxConfigurator.current().configure() {
      print(entry.summary)
    }

    try providePlugins()
  }

  /// Gives every installed runtime the marketplace's plugins, reporting each step and each runtime that is missing.
  func providePlugins(report: (String) -> Void = { print($0) }) throws {
    for runtime in AgentRuntime.allCases {
      if let command = locator.locate(runtime) {
        try providePlugins(to: runtime, using: command, report: report)
      } else {
        report("\(runtime.rawValue): not found on PATH or in the usual install locations; skipping its plugins")
      }
    }
  }

  /// Installs or refreshes the plugins with the runtime's own command, or links their skills when it cannot install them.
  private func providePlugins(to runtime: AgentRuntime, using command: URL, report: (String) -> Void) throws {
    let marketplace = try PluginMarketplace(for: runtime, repoRoot: repoRoot)
    switch runtime {
      case .claude:
        for arguments in PluginInstallPlan.claudeCommands(for: marketplace, repoRoot: repoRoot) {
          try runPassingThrough(command, arguments, report: report)
        }
      case .codex:
        for arguments in PluginInstallPlan.codexCommands(for: marketplace, repoRoot: repoRoot) {
          try runPassingThrough(command, arguments, report: report)
        }
      case .opencode:
        let destination = SkillLinkDestination(runtime: runtime, environment: locator.environment, homeDirectory: locator.homeDirectory)
        report(try PluginSkillLinker(repoRoot: repoRoot, destination: destination).link(marketplace).summary)
    }
  }

  /// Announces and runs plugin maintenance in this process's group, with inherited output and EOF on input.
  func runPassingThrough(_ command: URL, _ arguments: [String], report: (String) -> Void = { print($0) }) throws {
    let description = ([command.path] + arguments).joined(separator: " ")
    report("refresh: \(description)")
    fflush(stdout)

    var actions: posix_spawn_file_actions_t?
    let initializeStatus = posix_spawn_file_actions_init(&actions)
    guard initializeStatus == 0 else {
      throw ToolError("Could not prepare \(command.path): \(String(cString: strerror(initializeStatus))).")
    }
    defer { posix_spawn_file_actions_destroy(&actions) }
    let directoryStatus = posix_spawn_file_actions_addchdir(&actions, repoRoot.path)
    guard directoryStatus == 0 else {
      throw ToolError("Could not set the working directory for \(command.path): \(String(cString: strerror(directoryStatus))).")
    }
    let inputStatus = posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
    guard inputStatus == 0 else {
      throw ToolError("Could not redirect input for \(command.path): \(String(cString: strerror(inputStatus))).")
    }

    let argv = ([command.path] + arguments).map { strdup($0) } + [nil]
    let envp = ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
    defer {
      for string in argv + envp {
        free(string)
      }
    }
    var pid = pid_t()
    let spawnStatus = posix_spawn(&pid, command.path, &actions, nil, argv, envp)
    guard spawnStatus == 0 else {
      throw ToolError("Could not start \(command.path): \(String(cString: strerror(spawnStatus))).")
    }

    var status: Int32 = 0
    while waitpid(pid, &status, 0) == -1 {
      guard errno == EINTR else {
        throw ToolError("Lost track of \(command.path): \(String(cString: strerror(errno))).")
      }
    }
    let signal = status & 0x7f
    let exitStatus = signal == 0 ? (status >> 8) & 0xff : 128 + signal
    guard exitStatus == 0 else {
      throw ToolError("\(description) failed with status \(exitStatus)")
    }
  }

  /// Writes a line to standard error.
  private func printError(_ line: String) {
    FileHandle.standardError.write(Data((line + "\n").utf8))
  }
}
