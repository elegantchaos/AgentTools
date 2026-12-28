// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Darwin
import Foundation
import Testing

@testable import AgentToolsCore

/// Tests the parts of `agt refresh` that find runtimes and plan plugin installs.
struct RefreshTests {
  /// Plugin commands inherit the caller's process group; the probe also rejects a mismatched group.
  @Test(arguments: [true, false])
  func pluginCommandSharesProcessGroup(matchesGroup: Bool) throws {
    try withTemporaryDirectory { root in
      let probe = try makeProcessGroupProbe(in: root)
      let tool = RefreshTool(repoRoot: root, locator: RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root))
      let expectedGroup = getpgrp() + (matchesGroup ? 0 : 1)
      let arguments = [String(expectedGroup)]
      if matchesGroup {
        try tool.runPassingThrough(probe, arguments)
      } else {
        do {
          try tool.runPassingThrough(probe, arguments)
          Issue.record("Expected the probe to reject a different process group.")
        } catch let error as ToolError {
          #expect(error.description == "\(probe.path) \(expectedGroup) failed with status 43")
        }
      }
    }
  }

  /// Plugin maintenance receives EOF instead of inheriting terminal input.
  @Test func pluginCommandHasNoTerminalInput() throws {
    try withTemporaryDirectory { root in
      let tool = RefreshTool(repoRoot: root, locator: RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root))
      try tool.runPassingThrough(URL(fileURLWithPath: "/bin/sh"), ["-c", "[ /dev/fd/0 -ef /dev/null ] || exit 42"])
    }
  }

  /// Announces the executable and arguments before the child begins work.
  @Test func announcesPluginCommandBeforeLaunch() throws {
    try withTemporaryDirectory { root in
      let marker = root.appendingPathComponent("started")
      let tool = RefreshTool(repoRoot: root, locator: RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root))
      let arguments = ["-c", "touch started"]
      var messages: [String] = []
      try tool.runPassingThrough(URL(fileURLWithPath: "/bin/sh"), arguments) { message in
        #expect(FileManager.default.fileExists(atPath: marker.path) == false)
        messages.append(message)
      }
      #expect(messages == ["refresh: /bin/sh -c touch started"])
      #expect(FileManager.default.fileExists(atPath: marker.path))
    }
  }

  /// Preserves a failing child command's status and identity in its error.
  @Test func reportsPluginCommandFailure() throws {
    try withTemporaryDirectory { root in
      let tool = RefreshTool(repoRoot: root, locator: RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root))
      do {
        try tool.runPassingThrough(URL(fileURLWithPath: "/bin/sh"), ["-c", "exit 7"])
        Issue.record("Expected the failed plugin command to throw.")
      } catch let error as ToolError {
        #expect(error.description == "/bin/sh -c exit 7 failed with status 7")
      }
    }
  }

  /// Prefers a runtime command on `PATH`.
  @Test func locatesCommandOnPath() throws {
    try withTemporaryDirectory { root in
      let onPath = try makeExecutable(root.appendingPathComponent("bin/codex"))
      _ = try makeExecutable(root.appendingPathComponent("Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"))
      let locator = RuntimeCommandLocator(environment: ["PATH": "/nowhere:\(root.path)/bin"], homeDirectory: root, rootDirectory: root)
      #expect(locator.locate(.codex) == onPath)
    }
  }

  /// Falls back to the newest command bundled with the Claude app.
  @Test func fallsBackToNewestBundledClaude() throws {
    try withTemporaryDirectory { root in
      let versions = root.appendingPathComponent("Library/Application Support/Claude/claude-code")
      for version in ["2.1.9", "2.1.281", "2.1.30"] {
        _ = try makeExecutable(versions.appendingPathComponent("\(version)/claude.app/Contents/MacOS/claude"))
      }
      let locator = RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root)
      #expect(locator.locate(.claude)?.path.contains("/2.1.281/") == true)
    }
  }

  /// Falls back to the command bundled with the ChatGPT app.
  @Test func fallsBackToBundledCodex() throws {
    try withTemporaryDirectory { root in
      let bundled = try makeExecutable(root.appendingPathComponent("Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"))
      let locator = RuntimeCommandLocator(environment: ["PATH": ""], homeDirectory: root, rootDirectory: root)
      #expect(locator.locate(.codex) == bundled)
    }
  }

  /// Finds OpenCode where Homebrew or its own installer puts it.
  @Test(arguments: ["opt/homebrew/bin/opencode", ".opencode/bin/opencode"])
  func fallsBackToInstalledOpenCode(path: String) throws {
    try withTemporaryDirectory { root in
      let installed = try makeExecutable(root.appendingPathComponent(path))
      let locator = RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root)
      #expect(locator.locate(.opencode) == installed)
    }
  }

  /// Finds nothing when the runtime is not installed.
  @Test func locatesNothingWhenMissing() throws {
    try withTemporaryDirectory { root in
      let locator = RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root)
      #expect(locator.locate(.claude) == nil)
      #expect(locator.locate(.codex) == nil)
      #expect(locator.locate(.opencode) == nil)
    }
  }

  /// Plans Claude Code's marketplace registration, then an install and update for each plugin.
  @Test func plansClaudePluginInstalls() throws {
    let marketplace = try decodeMarketplace(#"{"name": "shop", "plugins": [{"name": "one"}, {"name": "two"}]}"#)
    #expect(
      PluginInstallPlan.claudeCommands(for: marketplace, repoRoot: URL(fileURLWithPath: "/repo")) == [
        ["plugin", "marketplace", "add", "/repo"],
        ["plugin", "marketplace", "update", "shop"],
        ["plugin", "install", "one@shop"],
        ["plugin", "update", "one@shop"],
        ["plugin", "install", "two@shop"],
        ["plugin", "update", "two@shop"],
      ]
    )
  }

  /// Plans Codex's marketplace registration, then an add for each plugin, which refreshes its cached copy.
  @Test func plansCodexPluginInstalls() throws {
    let marketplace = try decodeMarketplace(#"{"name": "shop", "plugins": [{"name": "one"}]}"#)
    let commands = PluginInstallPlan.codexCommands(for: marketplace, repoRoot: URL(fileURLWithPath: "/repo"))
    #expect(commands == [["plugin", "marketplace", "add", "/repo"], ["plugin", "add", "one@shop"]])
  }

  /// Rejects a marketplace file without a name.
  @Test func rejectsMalformedMarketplace() {
    #expect(throws: DecodingError.self) { try decodeMarketplace(#"{"plugins": []}"#) }
  }

  /// Runs each runtime's own commands for its marketplace file, and links the skills into OpenCode's folder instead.
  @Test func givesEveryRuntimeThePlugins() throws {
    try withTemporaryDirectory { root in
      let repo = root.appending(path: "repo")
      try write(#"{"name": "claude-shop", "plugins": [{"name": "swift", "source": "./plugins/swift"}]}"#, to: repo.appending(path: ".claude-plugin/marketplace.json"))
      try write(
        #"{"name": "codex-shop", "plugins": [{"name": "swift", "source": {"source": "local", "path": "./plugins/swift"}}]}"#,
        to: repo.appending(path: ".agents/plugins/marketplace.json"))
      let skill = repo.appending(path: "plugins/swift/skills/language", directoryHint: .notDirectory)
      try write("---\nname: language\n---\n", to: skill.appending(path: "SKILL.md"))
      let claude = try makeExecutable(root.appending(path: "bin/claude"))
      let codex = try makeExecutable(root.appending(path: "bin/codex"))
      _ = try makeExecutable(root.appending(path: "bin/opencode"))
      let environment = ["PATH": root.appending(path: "bin").path, "XDG_CONFIG_HOME": root.appending(path: "config").path]
      let locator = RuntimeCommandLocator(environment: environment, homeDirectory: root, rootDirectory: root)

      var messages: [String] = []
      try RefreshTool(repoRoot: repo, locator: locator).providePlugins { messages.append($0) }

      #expect(
        messages == [
          "refresh: \(codex.path) plugin marketplace add \(repo.path)",
          "refresh: \(codex.path) plugin add swift@codex-shop",
          "refresh: \(claude.path) plugin marketplace add \(repo.path)",
          "refresh: \(claude.path) plugin marketplace update claude-shop",
          "refresh: \(claude.path) plugin install swift@claude-shop",
          "refresh: \(claude.path) plugin update swift@claude-shop",
          "opencode: linked swift:language\nopencode: 1 plugin skills linked",
        ]
      )
      let link = root.appending(path: "config/opencode/skills/swift:language", directoryHint: .notDirectory)
      #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == skill.path)
    }
  }

  /// Skips every runtime that is not installed, without reading the repository or creating any folders.
  @Test func skipsMissingRuntimes() throws {
    try withTemporaryDirectory { root in
      let locator = RuntimeCommandLocator(environment: [:], homeDirectory: root, rootDirectory: root)

      var messages: [String] = []
      try RefreshTool(repoRoot: root, locator: locator).providePlugins { messages.append($0) }

      #expect(
        messages
          == ["codex", "claude", "opencode"].map { "\($0): not found on PATH or in the usual install locations; skipping its plugins" }
      )
      #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }
  }

  /// Decodes a marketplace file's contents.
  private func decodeMarketplace(_ contents: String) throws -> PluginMarketplace {
    try JSONDecoder().decode(PluginMarketplace.self, from: Data(contents.utf8))
  }

  /// Builds a child executable that checks its own process group without inspecting other processes.
  private func makeProcessGroupProbe(in root: URL) throws -> URL {
    let source = root.appendingPathComponent("process-group.c")
    let executable = root.appendingPathComponent("process-group")
    try write(
      """
      #include <stdlib.h>
      #include <unistd.h>

      int main(int argc, char **argv) {
        if (argc != 2) return 2;
        return getpgrp() == (pid_t)strtol(argv[1], NULL, 10) ? 0 : 43;
      }
      """, to: source)
    let compiler = Process()
    compiler.executableURL = URL(fileURLWithPath: "/usr/bin/cc")
    compiler.arguments = [source.path, "-o", executable.path]
    try compiler.run()
    compiler.waitUntilExit()
    try #require(compiler.terminationStatus == 0, "Could not build the process-group probe.")
    return executable
  }

  /// Runs `body` with a temporary directory that is removed afterwards.
  private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true).resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try body(root)
  }

  /// Creates an executable file at `url`, returning it.
  private func makeExecutable(_ url: URL) throws -> URL {
    try write("#!/bin/sh\n", to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
  }

  /// Writes `contents` to `url`, creating its directory.
  private func write(_ contents: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try contents.write(to: url, atomically: true, encoding: .utf8)
  }
}
