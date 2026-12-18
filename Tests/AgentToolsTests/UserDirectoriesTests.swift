// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests the XDG base directories `agt` keeps its own files in.
struct UserDirectoriesTests {
  /// The home directory the defaults are made from.
  private let home = URL(fileURLWithPath: "/Users/someone")

  /// State lives in `$XDG_STATE_HOME/agt` when that is an absolute path, otherwise in `~/.local/state/agt`.
  @Test(arguments: [
    ([String: String](), "/Users/someone/.local/state/agt"),
    (["XDG_STATE_HOME": ""], "/Users/someone/.local/state/agt"),
    (["XDG_STATE_HOME": "relative/state"], "/Users/someone/.local/state/agt"),
    (["XDG_STATE_HOME": "/Volumes/State"], "/Volumes/State/agt"),
  ])
  func state(environment: [String: String], expected: String) {
    #expect(UserDirectories.state(environment: environment, homeDirectory: home).path == expected)
  }

  /// Settings live in `$XDG_CONFIG_HOME/agt`, by default `~/.config/agt`.
  @Test func config() {
    #expect(UserDirectories.config(environment: [:], homeDirectory: home).path == "/Users/someone/.config/agt")
    #expect(UserDirectories.config(environment: ["XDG_CONFIG_HOME": "/Volumes/Config"], homeDirectory: home).path == "/Volumes/Config/agt")
  }
}
