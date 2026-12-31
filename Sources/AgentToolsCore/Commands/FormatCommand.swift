// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Formats and lints every Swift file in the repository in the current directory.
struct FormatCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "format",
    abstract: "Format and lint every Swift file in a repository.",
    discussion: """
      Run from the repository root. Formats every tracked and untracked, non-ignored Swift file in place with \
      swift format, then lints them and fails on any finding that formatting did not fix. Swift files inside a Resources \
      directory under Tests are treated as fixtures and skipped; other files can opt out with a \
      `// swift-format-ignore-file` comment, and paths can be excluded with format.exclude in .agt/config.json. \
      When installed, actionlint checks GitHub Actions workflows, and its findings fail too. With --check, lints without \
      modifying anything.
      """
  )

  /// Whether to lint without modifying files.
  @Flag(help: "Lint without modifying files.")
  var check = false

  /// Terminal output options.
  @OptionGroup var output: OutputOptions

  /// Executes formatting in the working tree holding the current directory.
  mutating func run() async throws {
    let repoPath = try GitQuery.currentWorkingTreeRoot()
    let excluded = try await ProjectConfiguration.load(repoPath: repoPath).format.exclude ?? []
    try FormatTool(repoPath: repoPath, check: check, excluded: excluded, outputMode: output.mode).run()
  }
}
