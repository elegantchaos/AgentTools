// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// The commands that install, or refresh, every plugin in the Agents repository's marketplace.
///
/// Only Claude Code and Codex can install the plugins. ``PluginSkillLinker`` serves a runtime that cannot.
enum PluginInstallPlan {
  /// Returns the arguments for each `claude` command, in order.
  ///
  /// Claude Code loads plugins in place, so it registers the marketplace, updates it, then installs and updates each
  /// plugin to record its current version.
  static func claudeCommands(for marketplace: PluginMarketplace, repoRoot: URL) -> [[String]] {
    [
      ["plugin", "marketplace", "add", repoRoot.path],
      ["plugin", "marketplace", "update", marketplace.name],
    ] + names(in: marketplace).flatMap { [["plugin", "install", $0], ["plugin", "update", $0]] }
  }

  /// Returns the arguments for each `codex` command, in order.
  ///
  /// Codex runs plugins from a cached copy, which `plugin add` replaces.
  static func codexCommands(for marketplace: PluginMarketplace, repoRoot: URL) -> [[String]] {
    [["plugin", "marketplace", "add", repoRoot.path]] + names(in: marketplace).map { ["plugin", "add", $0] }
  }

  /// Returns each plugin's name, qualified by its marketplace.
  private static func names(in marketplace: PluginMarketplace) -> [String] {
    marketplace.plugins.map { "\($0.name)@\(marketplace.name)" }
  }
}
