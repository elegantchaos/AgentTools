// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 09/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Places a linked checkout at its repository-local destination and prepares it for development.
struct WorktreePrepareCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "prepare",
    abstract: "Move a linked worktree to .worktrees/<name> if needed and prepare it.",
    discussion: """
      Run from a checkout of the same Git repository. If the worktree needs moving, leave its submodules uninitialised. +      This command moves the worktree before initialising submodules and resolving dependencies. +      After success, the last output line is the final absolute path. On failure after moving, retry with the retained path. +      Preparation evaluates manifests and may require Git metadata writes. It does not build or test.
      """
  )

  /// Semantic name used for the destination directory.
  @Argument(help: "Name passed to agt worktree path.")
  var name: String

  /// Actual path where the runtime created the linked checkout.
  @Argument(help: "Path to the existing linked worktree.")
  var path: String

  /// Terminal output options.
  @OptionGroup var output: OutputOptions

  /// Prepares the requested checkout using its configuration after relocation.
  mutating func run() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let setup = WorktreeSetup(repoPath: FileManager.default.currentDirectoryPath, outputMode: output.mode)
    let destination = try await setup.prepare(name: name, path: path) { destination in
      try await PrepareCommand.prepare(repoPath: destination, output: output)
    }
    print(destination)
  }
}
