// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests where the user's own configuration file lives.
struct ConfigurationFilesTests {
  /// The user's file is `config.json` in `agt`'s XDG configuration folder.
  @Test func userPath() {
    let path = ConfigurationFiles.userPath(environment: ["XDG_CONFIG_HOME": "/Volumes/Config"], homeDirectory: URL(fileURLWithPath: "/Users/someone"))
    #expect(path == "/Volumes/Config/agt/config.json")
  }
}
