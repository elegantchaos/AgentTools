// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// An agent runtime that `agt` maintains: its name, command, and home directory.
///
/// Each runtime keeps its user configuration, skills, and any plugins in a home directory, which an environment
/// variable can override.
enum AgentRuntime: String, CaseIterable {
  /// OpenAI's Codex.
  case codex

  /// Anthropic's Claude Code.
  case claude

  /// OpenCode, which runs models from any provider.
  case opencode

  /// Environment variable that overrides the runtime's home directory.
  var homeVariable: String {
    switch self {
      case .codex: "CODEX_HOME"
      case .claude: "CLAUDE_CONFIG_DIR"
      case .opencode: "OPENCODE_CONFIG_DIR"
    }
  }

  /// Returns the runtime's home directory, honouring its environment override unless that is empty.
  ///
  /// OpenCode keeps its configuration in the XDG configuration directory. The others use a folder in the user's home.
  func home(environment: [String: String], homeDirectory: URL) -> URL {
    if let override = environment[homeVariable], !override.isEmpty {
      return URL(fileURLWithPath: override)
    }
    return switch self {
      case .codex: homeDirectory.appendingPathComponent(".codex")
      case .claude: homeDirectory.appendingPathComponent(".claude")
      case .opencode: UserDirectories.configBase(environment: environment, homeDirectory: homeDirectory).appendingPathComponent("opencode")
    }
  }
}
