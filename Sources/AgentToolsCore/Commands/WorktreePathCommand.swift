// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 09/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Prints the repository-local destination for a named worktree without making changes.
struct WorktreePathCommand: ParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "path",
    abstract: "Print the absolute .worktrees/<name> path under the main checkout.",
    discussion: "Run from any checkout of the repository. Names use lowercase letters, digits and single hyphens between words, up to 64 characters."
  )

  /// Semantic name used for the directory.
  @Argument(help: "Semantic name, for example dependency-preparation.")
  var name: String

  /// Writes only the destination path to standard output.
  func run() throws {
    let location = try WorktreeLocation.resolve(name: name, repoPath: FileManager.default.currentDirectoryPath)
    print(location.path)
  }
}
