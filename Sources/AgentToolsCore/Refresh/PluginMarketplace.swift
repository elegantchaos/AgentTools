// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// The Agents repository's list of shared plugins, as read from one of its marketplace files.
///
/// Claude Code and Codex each have a file in their own format. OpenCode has no marketplaces, so linking the plugins'
/// skills into it uses Claude Code's.
struct PluginMarketplace: Decodable {
  /// The marketplace's name, which qualifies plugin names.
  let name: String

  /// The plugins it lists.
  let plugins: [Plugin]

  /// Returns the repository-relative path of the marketplace file to use for the runtime.
  static func path(for runtime: AgentRuntime) -> String {
    switch runtime {
      case .claude, .opencode: ".claude-plugin/marketplace.json"
      case .codex: ".agents/plugins/marketplace.json"
    }
  }
}

extension PluginMarketplace {
  /// Reads the marketplace file for the runtime from the Agents repository at `repoRoot`.
  init(for runtime: AgentRuntime, repoRoot: URL) throws {
    let data = try Data(contentsOf: repoRoot.appending(path: Self.path(for: runtime)))
    self = try JSONDecoder().decode(PluginMarketplace.self, from: data)
  }

  /// A plugin listed in a marketplace file.
  struct Plugin: Decodable {
    /// The plugin's name.
    let name: String

    /// The plugin's folder, relative to the repository.
    ///
    /// Only Claude Code's file gives it in this form. It is `nil` for Codex's, which describes the source in an object.
    let folder: String?

    /// Creates a plugin from its marketplace entry.
    init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      name = try container.decode(String.self, forKey: .name)
      folder = try? container.decode(String.self, forKey: .source)
    }

    /// The entry's keys.
    private enum CodingKeys: String, CodingKey {
      /// The plugin's name.
      case name

      /// Where the plugin comes from.
      case source
    }
  }
}
