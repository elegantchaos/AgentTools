// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation
import Testing

@testable import AgentToolsCore

/// Tests opt-in reuse without depending on a global cache.
struct ValidationPassTests {
  /// Both explicit choices are accepted without changing default submodule selection.
  @Test(arguments: ["--reuse", "--no-reuse"])
  func flags(_ option: String) throws {
    let settings = try ValidateCommand.parse(["--full", option]).config(repoPath: "/repo")
    #expect(settings.reuse == (option == "--reuse"))
    #expect(settings.testSubmodules == .changed)
  }

  /// Session, connection and location variables do not affect a build. Anything else might, because a manifest can read it.
  @Test(arguments: [
    "CODEX_TOOL_CALL_ID", "CLAUDE_CODE_SESSION_ID", "SRT_SSH_PROXY_COMMAND", "XPC_SERVICE_NAME", "SSH_AUTH_SOCK", "TERM_SESSION_ID", "PWD",
    "HTTP_PROXY", "http_proxy", "ALL_PROXY", "GRPC_PROXY", "DOCKER_HTTPS_PROXY", "CLOUDSDK_PROXY_USERNAME",
  ])
  func transientVariables(_ name: String) {
    #expect(ValidationPassStore.buildEnvironment([name: "value", "FEATURE": "off", "PROXY_MODE": "on"]) == ["FEATURE": "off", "PROXY_MODE": "on"])
  }

  /// A step whose passes are saved in these tests.
  private let step = PlannedStep(title: "Test", summary: "test", arguments: ["swift", "test"], logName: "test")

  /// Inputs of a saved pass, which each test varies.
  private let inputs = ValidationPassStore.Inputs(commit: "revision", configuration: "full", tools: "swift", environment: ["FEATURE": "off", "TOKEN": "secret"])

  /// Calls `body` with a function that makes stores sharing one temporary directory.
  private func withStores(_ body: (_ store: (ValidationPassStore.Inputs?, _ reuses: Bool) -> ValidationPassStore) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body { ValidationPassStore(directory: directory, inputs: $0, reuses: $1) }
  }

  /// A forced run repeats the work, and its pass replaces the saved one for later runs to reuse.
  @Test func forcedPassIsReusedLater() throws {
    try withStores { store in
      #expect(try store(inputs, true).perform(step) { true } == nil)
      let first = try #require(try store(inputs, true).reusableDate(for: step))
      #expect(try store(inputs, false).reusableDate(for: step) == nil)
      #expect(try store(inputs, false).perform(step) { true } == nil)
      let forced = try #require(
        try store(inputs, true).perform(step) {
          Issue.record("Ran a step that had already passed")
          return false
        })
      #expect(forced > first)
    }
  }

  /// A failure, an interruption or a pass with warnings leaves nothing to reuse, even when an earlier run passed.
  @Test(arguments: [false, true])
  func unsuccessfulRunRevokesThePass(throwing: Bool) throws {
    try withStores { store in
      #expect(try store(inputs, false).perform(step) { true } == nil)
      do {
        _ = try store(inputs, false).perform(step) {
          if throwing { throw ToolError("Failed") }
          return false
        }
      } catch is ToolError {}
      #expect(try store(inputs, true).reusableDate(for: step) == nil)
      #expect(try store(inputs, true).mismatch(for: step) == nil)
    }
  }

  /// A pass counts only for identical inputs, and the reason it does not names variables without their values.
  @Test func changedInputsAreExplained() throws {
    try withStores { store in
      _ = try store(inputs, true).perform(step) { true }
      #expect(try store(inputs, true).mismatch(for: step) == nil)

      /// Expects one changed input to rule out the saved pass for the reason given.
      func expect(_ reason: String, _ change: (inout ValidationPassStore.Inputs) -> Void) throws {
        var changed = inputs
        change(&changed)
        #expect(try store(changed, true).reusableDate(for: step) == nil)
        #expect(try store(changed, true).mismatch(for: step) == reason)
      }
      try expect("commit") { $0.commit = "other" }
      try expect("baseline") { $0.baseline = "other" }
      try expect("configuration") { $0.configuration = "fast" }
      try expect("toolchain, macOS or agt version") { $0.tools = "other" }
      try expect("environment (EXTRA, FEATURE, TOKEN)") { $0.environment = ["FEATURE": "on", "EXTRA": "1"] }

      let other = PlannedStep(title: "Test", summary: "test", arguments: ["swift", "test", "--parallel"], logName: "test")
      #expect(try store(inputs, true).reusableDate(for: other) == nil)
      #expect(try store(inputs, true).mismatch(for: other) == "command")
    }
  }

  /// Without identified tools, a run neither saves a pass nor uses one.
  @Test func unidentifiedToolsPreventReuse() throws {
    try withStores { store in
      _ = try store(inputs, true).perform(step) { true }
      #expect(try store(nil, true).perform(step) { true } == nil)
      #expect(try store(inputs, true).reusableDate(for: step) == nil)
    }
  }
}
