// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Links the shared plugins' skills into a runtime that cannot install the plugins themselves.
///
/// Each skill is linked into the runtime's skill directory as `plugin:skill`, such as `swift:language`. That is the
/// name the shared guidance uses, and the one Claude Code and Codex give a plugin's skills. OpenCode takes a skill's
/// identity from the name of its folder and keeps one skill for each name, so the plugin's name in the link is also
/// what keeps the several `language` skills apart.
///
/// The links follow the marketplace: linking again adds new skills, and removes the links to skills it no longer
/// provides. Only links made here are removed.
struct PluginSkillLinker {
  /// Root of the Agents repository.
  let repoRoot: URL

  /// The runtime skill directory that receives the links.
  let destination: SkillLinkDestination

  /// Links every skill of the plugins that `marketplace` lists, then removes the links to retired ones.
  ///
  /// The marketplace is Claude Code's, which gives each plugin's folder relative to the repository.
  func link(marketplace: Data) throws -> Outcome {
    let skills = try skills(in: JSONDecoder().decode(Marketplace.self, from: marketplace))
    let linked = try skills.sorted { $0.key < $1.key }.filter { try destination.link($0.key, to: $0.value) }.map(\.key)
    let removed = try removeRetiredLinks(keeping: Set(skills.keys))
    return Outcome(label: destination.label, linked: linked, removed: removed, total: skills.count)
  }

  /// Returns the folder of every skill in the marketplace's plugins, by its full name.
  ///
  /// Throws when a plugin's folder is missing, since its links would otherwise be taken for retired ones.
  private func skills(in marketplace: Marketplace) throws -> [String: URL] {
    let fileManager = FileManager.default
    var skills: [String: URL] = [:]
    for plugin in marketplace.plugins {
      let folder = repoRoot.appending(path: plugin.source).standardizedFileURL
      guard fileManager.fileExists(atPath: folder.path) else {
        throw ToolError("The marketplace lists the plugin \(plugin.name), but \(folder.path) does not exist.")
      }
      let skillsFolder = folder.appending(path: "skills")
      guard fileManager.fileExists(atPath: skillsFolder.path) else { continue }
      for name in try fileManager.contentsOfDirectory(atPath: skillsFolder.path) {
        let skill = skillsFolder.appending(path: name, directoryHint: .notDirectory)
        guard fileManager.fileExists(atPath: skill.appending(path: "SKILL.md").path) else { continue }
        skills["\(plugin.name):\(name)"] = skill
      }
    }
    return skills
  }

  /// Removes the links made here whose names are not in `names`, returning the names removed.
  ///
  /// A link counts as made here when it has a full name and points into the repository's plugins.
  private func removeRetiredLinks(keeping names: Set<String>) throws -> [String] {
    let plugins = repoRoot.appending(path: "plugins").standardizedFileURL.path + "/"
    return try destination.removeLinks { name, target in
      name.contains(":") && target.hasPrefix(plugins) && !names.contains(name)
    }
  }
}

extension PluginSkillLinker {
  /// What linking changed.
  struct Outcome: Equatable {
    /// Short name of the runtime.
    let label: String

    /// Names of the links that were added, or pointed somewhere new.
    let linked: [String]

    /// Names of the links that were removed.
    let removed: [String]

    /// How many skills are linked in all.
    let total: Int

    /// A description for terminal output: a line for each change, then the total.
    var summary: String {
      (linked.map { "\(label): linked \($0)" }
        + removed.map { "\(label): removed the link to the retired skill \($0)" }
        + ["\(label): \(total) plugin skills linked"])
        .joined(separator: "\n")
    }
  }

  /// The parts of Claude Code's marketplace file that linking needs.
  private struct Marketplace: Decodable {
    /// The plugins it lists.
    let plugins: [Plugin]
  }

  /// A plugin listed in the marketplace file.
  private struct Plugin: Decodable {
    /// The plugin's name.
    let name: String

    /// The plugin's folder, relative to the repository.
    let source: String
  }
}
