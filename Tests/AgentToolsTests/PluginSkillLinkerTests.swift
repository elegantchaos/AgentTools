// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests linking the shared plugins' skills into a runtime that cannot install plugins.
struct PluginSkillLinkerTests {
  /// Skills that share a folder name stay apart, because each link carries its plugin's name.
  @Test func linksEverySkillUnderItsFullName() throws {
    try withFixture { fixture in
      try fixture.addSkill("language", to: "swift")
      try fixture.addSkill("testing", to: "swift")
      try fixture.addSkill("language", to: "ruby")

      let outcome = try fixture.link(plugins: ["swift", "ruby"])

      #expect(outcome == .init(label: "opencode", linked: ["ruby:language", "swift:language", "swift:testing"], removed: [], total: 3))
      #expect(try fixture.linkedPath("swift:language") == fixture.skill("language", in: "swift").path)
      #expect(try fixture.linkedPath("ruby:language") == fixture.skill("language", in: "ruby").path)
    }
  }

  /// Linking again finds everything in place and changes nothing.
  @Test func linkingAgainChangesNothing() throws {
    try withFixture { fixture in
      try fixture.addSkill("git", to: "baseline")
      _ = try fixture.link(plugins: ["baseline"])

      #expect(try fixture.link(plugins: ["baseline"]) == .init(label: "opencode", linked: [], removed: [], total: 1))
    }
  }

  /// A link left pointing at an old location is moved to the skill's current one.
  @Test func repointsAnOutdatedLink() throws {
    try withFixture { fixture in
      try fixture.addSkill("git", to: "baseline")
      try fixture.addLink("baseline:git", to: "/old/checkout/git")

      #expect(try fixture.link(plugins: ["baseline"]).linked == ["baseline:git"])
      #expect(try fixture.linkedPath("baseline:git") == fixture.skill("git", in: "baseline").path)
    }
  }

  /// Links to skills that the plugins no longer provide are removed, whether or not the skill's folder survives.
  @Test func removesLinksToRetiredSkills() throws {
    try withFixture { fixture in
      try fixture.addSkill("git", to: "baseline")
      try fixture.addSkill("language", to: "ruby")
      try fixture.addLink("baseline:gone", to: fixture.skill("gone", in: "baseline").path)
      try fixture.addLink("ruby:language", to: fixture.skill("language", in: "ruby").path)

      let outcome = try fixture.link(plugins: ["baseline"])

      #expect(outcome == .init(label: "opencode", linked: ["baseline:git"], removed: ["baseline:gone", "ruby:language"], total: 1))
      #expect(try fixture.names() == ["baseline:git"])
    }
  }

  /// A link made from another checkout of the repository is ours too, so it goes once its skill is not in this one.
  @Test func removesRetiredLinksFromAnotherCheckout() throws {
    try withFixture { fixture in
      let branch = Fixture(repoRoot: fixture.repoRoot.deletingLastPathComponent().appending(path: "branch"), destination: fixture.destination)
      try fixture.addSkill("language", to: "swift")
      try branch.addSkill("language", to: "swift")
      try branch.addSkill("unmerged", to: "swift")
      _ = try branch.link(plugins: ["swift"])

      let outcome = try fixture.link(plugins: ["swift"])

      #expect(outcome == .init(label: "opencode", linked: ["swift:language"], removed: ["swift:unmerged"], total: 1))
      #expect(try fixture.names() == ["swift:language"])
    }
  }

  /// Everything `agt` did not make is left alone: the user's own skills, and links under other names or to other places.
  @Test func keepsWhatItDidNotMake() throws {
    try withFixture { fixture in
      try fixture.addSkill("git", to: "baseline")
      try fixture.write("mine", to: fixture.destination.directory.appending(path: "own/SKILL.md"))
      try fixture.addLink("shortcut", to: fixture.skill("git", in: "baseline").path)
      try fixture.addLink("other:skill", to: "/somewhere/else")
      try fixture.addLink("swift:mine", to: "/somewhere/plugins/swift/skills/other")

      #expect(try fixture.link(plugins: ["baseline"]).removed.isEmpty)
      #expect(try fixture.names() == ["baseline:git", "other:skill", "own", "shortcut", "swift:mine"])
    }
  }

  /// A real folder that has a skill's name is reported and kept.
  @Test func refusesToReplaceARealFolder() throws {
    try withFixture { fixture in
      try fixture.addSkill("git", to: "baseline")
      let own = fixture.destination.directory.appending(path: "baseline:git/SKILL.md")
      try fixture.write("mine", to: own)

      let error = #expect(throws: ToolError.self) { try fixture.link(plugins: ["baseline"]) }
      let path = fixture.destination.directory.appending(path: "baseline:git").path
      #expect(error?.description == "Refusing to replace runtime skill path because it is not a symlink: \(path)")
      #expect(try String(contentsOf: own, encoding: .utf8) == "mine")
    }
  }

  /// A plugin whose folder is missing stops the pass before any existing link is removed.
  @Test func missingPluginRemovesNothing() throws {
    try withFixture { fixture in
      try fixture.addLink("swift:language", to: fixture.skill("language", in: "swift").path)

      let error = #expect(throws: ToolError.self) { try fixture.link(plugins: ["swift"]) }
      let folder = fixture.repoRoot.appending(path: "plugins/swift").path
      #expect(error?.description == "The marketplace lists the plugin swift, but \(folder) does not exist.")
      #expect(try fixture.names() == ["swift:language"])
    }
  }

  /// A marketplace that does not give a plugin's folder is refused, and no existing link is removed.
  @Test func pluginWithoutAFolderRemovesNothing() throws {
    try withFixture { fixture in
      try fixture.addLink("swift:language", to: fixture.skill("language", in: "swift").path)
      let marketplace = try JSONDecoder().decode(PluginMarketplace.self, from: Data(#"{"name": "shop", "plugins": [{"name": "swift"}]}"#.utf8))

      let error = #expect(throws: ToolError.self) {
        try PluginSkillLinker(repoRoot: fixture.repoRoot, destination: fixture.destination).link(marketplace)
      }

      #expect(error?.description == "The marketplace gives no folder for the plugin swift.")
      #expect(try fixture.names() == ["swift:language"])
    }
  }

  /// Folders without a `SKILL.md`, and plugins without skills, provide nothing to link.
  @Test func ignoresFoldersThatAreNotSkills() throws {
    try withFixture { fixture in
      try fixture.write("notes", to: fixture.skill("drafts", in: "baseline").appending(path: "notes.md"))
      try fixture.write("{}", to: fixture.repoRoot.appending(path: "plugins/hooks/hooks.json"))

      #expect(try fixture.link(plugins: ["baseline", "hooks"]) == .init(label: "opencode", linked: [], removed: [], total: 0))
    }
  }

  /// The summary names each link added or removed, then gives the total.
  @Test func summarisesChanges() {
    let outcome = PluginSkillLinker.Outcome(label: "opencode", linked: ["swift:testing"], removed: ["swift:gone"], total: 4)
    #expect(
      outcome.summary == """
        opencode: linked swift:testing
        opencode: removed the link to the retired skill swift:gone
        opencode: 4 plugin skills linked
        """
    )
  }

  /// Runs `body` with an empty repository and runtime directory, removed afterwards.
  private func withFixture(_ body: (Fixture) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory).resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: root) }
    try body(
      Fixture(
        repoRoot: root.appending(path: "repo"),
        destination: SkillLinkDestination(label: "opencode", directory: root.appending(path: "opencode/skills"))
      ))
  }
}

extension PluginSkillLinkerTests {
  /// A repository of plugins, and the runtime skill directory that receives links to their skills.
  private struct Fixture {
    /// Root of the repository.
    let repoRoot: URL

    /// The runtime's skill directory.
    let destination: SkillLinkDestination

    /// Links the skills of a marketplace that lists `plugins`.
    func link(plugins: [String]) throws -> PluginSkillLinker.Outcome {
      let entries = plugins.map { #"{"name": "\#($0)", "source": "./plugins/\#($0)"}"# }.joined(separator: ", ")
      let marketplace = try JSONDecoder().decode(PluginMarketplace.self, from: Data(#"{"name": "shop", "plugins": [\#(entries)]}"#.utf8))
      return try PluginSkillLinker(repoRoot: repoRoot, destination: destination).link(marketplace)
    }

    /// Returns the folder of the skill called `name` in `plugin`.
    func skill(_ name: String, in plugin: String) -> URL {
      repoRoot.appending(path: "plugins/\(plugin)/skills/\(name)", directoryHint: .notDirectory)
    }

    /// Adds a skill to a plugin.
    func addSkill(_ name: String, to plugin: String) throws {
      try write("---\nname: \(name)\n---\n", to: skill(name, in: plugin).appending(path: "SKILL.md"))
    }

    /// Adds a link to the runtime's skill directory.
    func addLink(_ name: String, to path: String) throws {
      try FileManager.default.createDirectory(at: destination.directory, withIntermediateDirectories: true)
      try FileManager.default.createSymbolicLink(atPath: destination.directory.appending(path: name).path, withDestinationPath: path)
    }

    /// Returns where a link in the runtime's skill directory points.
    func linkedPath(_ name: String) throws -> String {
      try FileManager.default.destinationOfSymbolicLink(atPath: destination.directory.appending(path: name).path)
    }

    /// Returns everything in the runtime's skill directory, sorted.
    func names() throws -> [String] {
      try FileManager.default.contentsOfDirectory(atPath: destination.directory.path).sorted()
    }

    /// Writes `contents` to `url`, creating its folder.
    func write(_ contents: String, to url: URL) throws {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try contents.write(to: url, atomically: true, encoding: .utf8)
    }
  }
}
