// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser

/// Brings this machine's agent runtimes up to date with the shared Agents repository.
struct RefreshCommand: ParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "refresh",
    abstract: "Sync and link skills, configure sandboxes, and set up the shared plugins in Claude Code, Codex and OpenCode.",
    discussion: """
      Runs `agt skills sync --all`, `agt skills link` and `agt sandbox configure`, then installs or refreshes \
      every plugin in the repository's marketplace files. OpenCode cannot install the plugins, so their skills are \
      linked into its `skills` directory instead, under names such as `swift:language`, and links to skills that \
      have gone are removed. Each runtime is found on `PATH`, or else in its usual install locations, including the \
      copies bundled with the Claude and ChatGPT apps; a runtime that is not installed is skipped. Every step is safe to repeat. It does not update `agt` itself; run \
      `mint install elegantchaos/AgentTools` for that.
      """
  )

  /// Executes the refresh command.
  mutating func run() throws {
    try RefreshTool.current().run()
  }
}
