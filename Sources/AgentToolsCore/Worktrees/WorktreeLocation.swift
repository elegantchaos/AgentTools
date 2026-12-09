// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/10/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Enforces the directory and feature-branch conventions for a new worktree.
struct WorktreeLocation {
  /// Absolute root of the main checkout, also when invoked from a linked worktree.
  let mainCheckout: String

  /// Absolute destination under the main checkout.
  let path: String

  /// New branch created for the worktree.
  let branch: String

  /// Validates a semantic name before deriving paths or passing it to Git.
  init(name: String, mainCheckout: String) throws {
    guard name.count <= 64, name.range(of: "^[a-z0-9]+(?:-[a-z0-9]+)*$", options: .regularExpression) != nil else {
      throw ToolError("Invalid worktree name '\(name)'. Use lowercase letters, digits and single hyphens between words, up to 64 characters.")
    }
    self.mainCheckout = mainCheckout
    path = "\(mainCheckout)/.worktrees/\(name)"
    branch = "feature/\(name)"
  }

  /// Resolves the canonical destination using Git's NUL-delimited listing.
  static func resolve(name: String, repoPath: String) throws -> Self {
    let listing = try GitQuery(workingDirectory: repoPath).output(["worktree", "list", "--porcelain", "-z"])
    let mainEntry = listing.split(separator: "\0", omittingEmptySubsequences: false).prefix(while: { !$0.isEmpty })
    let prefix = "worktree "
    guard let main = mainEntry.first, main.hasPrefix(prefix) else {
      throw ToolError("Cannot locate the main Git checkout.")
    }
    guard !mainEntry.contains("bare") else {
      throw ToolError("Worktree setup requires a non-bare main checkout, including when invoked from a linked checkout.")
    }
    let mainCheckout = URL(fileURLWithPath: String(main.dropFirst(prefix.count))).resolvingSymlinksInPath().path
    let location = try Self(name: name, mainCheckout: mainCheckout)
    let parent = URL(fileURLWithPath: location.path).deletingLastPathComponent()
    guard (try? FileManager.default.destinationOfSymbolicLink(atPath: parent.path)) == nil else {
      throw ToolError("The .worktrees directory must not redirect setup through a symbolic link: \(parent.path)")
    }
    return location
  }
}
