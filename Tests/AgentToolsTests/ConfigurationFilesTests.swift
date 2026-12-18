// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests where the user's own configuration file lives.
struct ConfigurationFilesTests {
  /// The user's file follows the XDG base directory convention: `$XDG_CONFIG_HOME/agt/config.json` when that is an
  /// absolute path, otherwise `~/.config/agt/config.json`.
  @Test(arguments: [
    ([String: String](), "/Users/someone/.config/agt/config.json"),
    (["XDG_CONFIG_HOME": ""], "/Users/someone/.config/agt/config.json"),
    (["XDG_CONFIG_HOME": "relative/config"], "/Users/someone/.config/agt/config.json"),
    (["XDG_CONFIG_HOME": "/Volumes/Config"], "/Volumes/Config/agt/config.json"),
  ])
  func userPath(environment: [String: String], expected: String) {
    #expect(ConfigurationFiles.userPath(environment: environment, homeDirectory: URL(fileURLWithPath: "/Users/someone")) == expected)
  }
}
