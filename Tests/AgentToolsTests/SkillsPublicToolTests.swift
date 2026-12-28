// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 23/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests linking discovered skills into runtime skill directories.
struct SkillsPublicToolTests {
  /// Defaults to each runtime's home directory when no overrides are set.
  @Test func defaultDestinationsUseRuntimeHomes() {
    let home = URL(fileURLWithPath: "/home/user")

    let destinations = SkillLinkDestination.defaults(environment: [:], homeDirectory: home)

    #expect(
      destinations == [
        .init(label: "codex", directory: URL(fileURLWithPath: "/home/user/.codex/skills")),
        .init(label: "claude", directory: URL(fileURLWithPath: "/home/user/.claude/skills")),
        .init(label: "opencode", directory: URL(fileURLWithPath: "/home/user/.config/opencode/skills")),
      ]
    )
  }

  /// Honours each runtime's home override.
  @Test func destinationsHonourRuntimeHomeOverrides() {
    let destinations = SkillLinkDestination.defaults(
      environment: ["CODEX_HOME": "/custom/codex", "CLAUDE_CONFIG_DIR": "/custom/claude", "OPENCODE_CONFIG_DIR": "/custom/opencode"],
      homeDirectory: URL(fileURLWithPath: "/home/user")
    )

    #expect(
      destinations == [
        .init(label: "codex", directory: URL(fileURLWithPath: "/custom/codex/skills")),
        .init(label: "claude", directory: URL(fileURLWithPath: "/custom/claude/skills")),
        .init(label: "opencode", directory: URL(fileURLWithPath: "/custom/opencode/skills")),
      ]
    )
  }

  /// An empty override counts as unset, so no runtime's files land in the working directory.
  @Test(arguments: [
    (AgentRuntime.codex, "/home/user/.codex"),
    (.claude, "/home/user/.claude"),
    (.opencode, "/home/user/.config/opencode"),
  ])
  func emptyHomeOverrideIsIgnored(runtime: AgentRuntime, expected: String) {
    let home = runtime.home(environment: [runtime.homeVariable: ""], homeDirectory: URL(fileURLWithPath: "/home/user"))
    #expect(home.path == expected)
  }

  /// OpenCode follows `XDG_CONFIG_HOME` when it names an absolute path, unless its own override is set.
  @Test(arguments: [
    (["XDG_CONFIG_HOME": "/xdg"], "/xdg/opencode"),
    (["XDG_CONFIG_HOME": "relative"], "/home/user/.config/opencode"),
    (["XDG_CONFIG_HOME": "/xdg", "OPENCODE_CONFIG_DIR": "/custom"], "/custom"),
  ])
  func opencodeFollowsXDG(environment: [String: String], expected: String) {
    #expect(AgentRuntime.opencode.home(environment: environment, homeDirectory: URL(fileURLWithPath: "/home/user")).path == expected)
  }

  /// Creates no runtime directories when there are no skills to link.
  @Test func createsNothingWithoutSkills() throws {
    try withTemporarySkillsRepository { repoRoot, destinations in
      try FileManager.default.removeItem(at: repoRoot.appendingPathComponent(".gitmodules"))

      try SkillsPublicTool(repoRoot: repoRoot, linkDestinations: destinations).runLink()

      #expect(destinations.allSatisfy { FileManager.default.fileExists(atPath: $0.directory.path) == false })
    }
  }

  /// Links every discovered skill into every destination.
  @Test func linksSkillsIntoEveryDestination() throws {
    try withTemporarySkillsRepository { repoRoot, destinations in
      try SkillsPublicTool(repoRoot: repoRoot, linkDestinations: destinations).runLink()

      let expected = repoRoot.appendingPathComponent("skills/example-skill").path
      for destination in destinations {
        let link = destination.directory.appendingPathComponent("example")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == expected)
      }
    }
  }

  /// Leaves a real directory in place rather than deleting it to create a link.
  @Test func refusesToReplaceRealDirectory() throws {
    try withTemporarySkillsRepository { repoRoot, destinations in
      let existing = destinations[0].directory.appendingPathComponent("example")
      let marker = existing.appendingPathComponent("SKILL.md")
      try write("user skill", to: marker)

      #expect(throws: ToolError.self) {
        try SkillsPublicTool(repoRoot: repoRoot, linkDestinations: destinations).runLink()
      }
      #expect(try String(contentsOf: marker, encoding: .utf8) == "user skill")
    }
  }

  /// Creates a repository with one checked-out skill submodule and two empty destinations.
  private func withTemporarySkillsRepository(
    _ body: (URL, [SkillLinkDestination]) throws -> Void
  ) throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
      .resolvingSymlinksInPath()
    let repoRoot = root.appendingPathComponent("repo", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    try write(
      "[submodule \"skills/example-skill\"]\n\tpath = skills/example-skill\n",
      to: repoRoot.appendingPathComponent(".gitmodules")
    )
    try write("gitdir: ../../.git/modules/example-skill\n", to: repoRoot.appendingPathComponent("skills/example-skill/.git"))
    try write(
      "---\nname: example\n---\n",
      to: repoRoot.appendingPathComponent("skills/example-skill/SKILL.md")
    )
    let destinations = [
      SkillLinkDestination(label: "codex", directory: root.appendingPathComponent("codex/skills")),
      SkillLinkDestination(label: "claude", directory: root.appendingPathComponent("claude/skills")),
    ]
    try body(repoRoot, destinations)
  }

  /// Writes UTF-8 test content, creating its parent directory when needed.
  private func write(_ contents: String, to url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try contents.write(to: url, atomically: true, encoding: .utf8)
  }
}
