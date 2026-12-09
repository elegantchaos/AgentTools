// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 29/10/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Places development worktrees under the main checkout and prepares them in place. If submodule or dependency setup
/// fails, the checkout and branch stay at their final location so the caller can retry preparation.
struct WorktreeSetup {
  /// Existing checkout used to identify the repository and resolve revisions.
  let repoPath: String

  /// Output mode for Git setup steps.
  var outputMode: ValidateOutputMode = .filtered

  /// Reports setup notes without requiring a particular terminal or runtime.
  var report: (String) -> Void = { print($0) }

  /// Creates the worktree and returns its absolute path after preparation succeeds.
  func create(name: String, base: String, prepare: (String) async throws -> Void) async throws -> String {
    let location = try WorktreeLocation.resolve(name: name, repoPath: repoPath)
    try checkDestinationAvailable(location.path)
    let process = ValidationProcess(workingDirectory: repoPath)
    let branch = try process.capture(["git", "show-ref", "--verify", "--quiet", "refs/heads/\(location.branch)"])
    guard branch.status == 1 else {
      throw ToolError(branch.status == 0 ? "Branch already exists: \(location.branch)" : "Cannot check branch availability: \(branch.stderr)")
    }
    let revision = try GitQuery(workingDirectory: repoPath)
      .output(["rev-parse", "--verify", "--end-of-options", "\(base)^{commit}"]).trimmingCharacters(in: .whitespacesAndNewlines)
    try warnIfNotIgnored(mainCheckout: location.mainCheckout)
    let runner = StepRunner(repoPath: repoPath, outputMode: outputMode)
    let paths = try ValidationPaths.prepare(repoPath: repoPath, clean: false)
    try runner.run(
      title: "Create \(location.branch)", summary: "create worktree \(location.path)",
      arguments: ["git", "worktree", "add", "-b", location.branch, location.path, revision], logPath: paths.logPath("worktree_create_\(name)")
    )
    try await prepareCheckout(location.path, name: name, prepare: prepare)
    report("Ready: \(location.path) (\(location.branch)). Preparation completed; validation has not run.")
    return location.path
  }

  /// Moves an existing linked checkout when needed and returns its final path after preparation.
  func prepare(name: String, path: String, prepare: (String) async throws -> Void) async throws -> String {
    let location = try WorktreeLocation.resolve(name: name, repoPath: repoPath)
    let source = URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: repoPath, isDirectory: true)).resolvingSymlinksInPath().path
    try checkSource(source, mainCheckout: location.mainCheckout)
    try warnIfNotIgnored(mainCheckout: location.mainCheckout)
    if source != location.path {
      try checkDestinationAvailable(location.path)
      let parent = URL(fileURLWithPath: location.path).deletingLastPathComponent()
      try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
      let paths = try ValidationPaths.prepare(repoPath: location.mainCheckout, clean: false)
      let runner = StepRunner(repoPath: location.mainCheckout, outputMode: outputMode)
      try runner.run(
        title: "Move worktree", summary: "move worktree to \(location.path)",
        arguments: ["git", "worktree", "move", "--", source, location.path], logPath: paths.logPath("worktree_move_\(name)")
      )
    }
    try await prepareCheckout(location.path, name: name, prepare: prepare)
    return location.path
  }

  /// Verifies that the path names a linked checkout of this repository and points to its root.
  private func checkSource(_ path: String, mainCheckout: String) throws {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
      throw ToolError("Worktree path is not a directory: \(path)")
    }
    let git = GitQuery(workingDirectory: path)
    let root = try gitPath(["rev-parse", "--show-toplevel"], using: git)
    let mainGit = GitQuery(workingDirectory: mainCheckout)
    let commonDirectory = ["rev-parse", "--path-format=absolute", "--git-common-dir"]
    guard path == root, path != mainCheckout,
      try gitPath(commonDirectory, using: git) == gitPath(commonDirectory, using: mainGit)
    else {
      throw ToolError("Expected the root of a linked worktree of \(mainCheckout): \(path)")
    }
  }

  /// Rejects collisions, including dangling symbolic links.
  private func checkDestinationAvailable(_ path: String) throws {
    let files = FileManager.default
    guard !files.fileExists(atPath: path), (try? files.destinationOfSymbolicLink(atPath: path)) == nil else {
      throw ToolError("Worktree destination already exists: \(path)")
    }
  }

  /// Reports when a nested worktree will appear as untracked in the main checkout.
  private func warnIfNotIgnored(mainCheckout: String) throws {
    let process = ValidationProcess(workingDirectory: mainCheckout)
    let ignored = try process.capture(["git", "check-ignore", "--quiet", "--", ".worktrees/"])
    if ignored.status == 1 {
      report("Warning: .worktrees/ is not ignored in \(mainCheckout); the new checkout will appear as untracked there. Add an ignore rule if appropriate.")
    } else if ignored.status != 0 {
      throw ToolError("Cannot check whether .worktrees/ is ignored: \(ignored.stderr)")
    }
  }

  /// Initialises submodules and prepares dependencies at the final path, keeping the checkout on failure.
  private func prepareCheckout(_ path: String, name: String, prepare: (String) async throws -> Void) async throws {
    report("Worktree: \(path)")
    do {
      let paths = try ValidationPaths.prepare(repoPath: path, clean: false)
      let runner = StepRunner(repoPath: path, outputMode: outputMode)
      try runner.run(
        title: "Initialise submodules", summary: "initialise worktree submodules",
        arguments: ["git", "submodule", "update", "--init", "--recursive"], logPath: paths.logPath("worktree_submodules_\(name)")
      )
      try await prepare(path)
    } catch {
      throw ToolError("Worktree retained at \(path).\nRetry `agt worktree prepare \(name) <retained-path>` using that path.\n\(error)")
    }
  }

  /// Reads a Git path, removing only the trailing separator and resolving filesystem aliases.
  private func gitPath(_ arguments: [String], using git: GitQuery) throws -> String {
    let output = try git.output(arguments)
    let path = output.hasSuffix("\n") ? String(output.dropLast()) : output
    return URL(fileURLWithPath: path).resolvingSymlinksInPath().path
  }
}
