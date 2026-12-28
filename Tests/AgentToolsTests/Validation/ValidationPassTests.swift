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

  /// Changing a tool call does not change the build. A project setting still does.
  @Test func stableBuildEnvironment() {
    let inputs = ["CODEX_TOOL_CALL_ID": "call", "XPC_SERVICE_NAME": "service", "FEATURE": "off"]
    #expect(ValidationPassStore.buildEnvironment(inputs) == ["FEATURE": "off"])
  }

  /// A change of inputs or a failed forced rerun revokes the old pass.
  @Test func evidenceRequiresMatchingInputs() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ValidationPassStore(directory: directory, context: "revision")
    let step = PlannedStep(title: "Test", summary: "test", arguments: ["swift", "test"], logName: "test")
    #expect(try store.perform(step) { true } == nil)
    let date = try #require(
      try store.perform(step) {
        Issue.record("Executed a hit")
        return false
      })
    #expect(try store.perform(step) { false } == date)
    let other = ValidationPassStore(directory: directory, context: "different revision")
    #expect(try other.perform(step) { true } == nil)
    let forced = ValidationPassStore(directory: directory, context: "")
    #expect(throws: ToolError.self) { try forced.perform(step) { throw ToolError("Failed") } }
    #expect(try other.perform(step) { false } == nil)
    #expect(try other.perform(step) { true } == nil)
  }
}
