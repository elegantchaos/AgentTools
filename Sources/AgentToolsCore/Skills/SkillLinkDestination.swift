// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 23/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// A runtime skill directory that receives links to discovered skills.
struct SkillLinkDestination: Equatable {
  /// Short runtime name used in status output.
  let label: String

  /// Directory that holds one symlink per skill.
  let directory: URL

  /// Returns every runtime's skill directory, honouring their home overrides.
  static func defaults(environment: [String: String], homeDirectory: URL) -> [SkillLinkDestination] {
    AgentRuntime.allCases.map { SkillLinkDestination(runtime: $0, environment: environment, homeDirectory: homeDirectory) }
  }
}

extension SkillLinkDestination {
  /// Creates the destination for a runtime's skill directory, honouring its home override.
  init(runtime: AgentRuntime, environment: [String: String], homeDirectory: URL) {
    self.init(
      label: runtime.rawValue,
      directory: runtime.home(environment: environment, homeDirectory: homeDirectory).appendingPathComponent("skills")
    )
  }
}
