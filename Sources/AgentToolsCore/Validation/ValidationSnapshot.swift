// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 06/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Pins the source and change-selection inputs for a committed validation request.
struct ValidationSnapshot: Codable {
  /// Commit to build.
  let commit: String

  /// Baseline for change-scoped validation.
  let baseline: String?

  /// Describes the pinned comparison in foreground output and background logs.
  let baselineReport: String

  /// Resolved options, including machine-local settings from the development worktree.
  let config: ValidationConfig

  /// Captures the commit before checking cleanliness, and refuses a checkout that moves during admission.
  init(process: ValidationProcess, config: ValidationConfig) throws {
    let commit = try Self.git(["rev-parse", "HEAD"], using: process)
    guard try Self.currentCleanCommit(using: process) == commit else {
      throw ToolError("Commit your changes, including submodule changes, before validation. Use --target to check live edits.")
    }
    try Self.checkSubmoduleCommitsArePushed(using: process)
    self.commit = commit
    self.config = config
    // Full validation uses the baseline only to find submodules this branch moved, so it can do without one.
    let candidates = ["refs/heads/main", "refs/remotes/origin/main"]
    if let ref = try candidates.first(where: { try process.capture(["git", "rev-parse", "--verify", "--quiet", $0]).status == 0 }) {
      let base = try Self.git(["merge-base", ref, commit], using: process)
      baseline = base
      if ref == candidates[0],
        let remote = try? Self.git(["merge-base", candidates[1], commit], using: process),
        remote != base, try process.capture(["git", "merge-base", "--is-ancestor", ref, candidates[1]]).status == 0
      {
        baselineReport = "Baseline: \(base) (main). Local main is behind origin/main. Comparing with origin/main would use \(remote)."
      } else {
        baselineReport = "Baseline: \(base) (\(ref == candidates[0] ? "main" : "origin/main"))."
      }
    } else if config.full {
      baseline = nil
      baselineReport = "No baseline available. The changed submodule policy includes every submodule."
    } else {
      throw ToolError("Change-scoped validation needs a local main or origin/main branch to compare against. Use --full or --target instead.")
    }
  }

  /// Refuses submodule commits that no remote-tracking branch contains. The validation worktree fetches submodules
  /// from their remotes, so it cannot reproduce a commit that exists only in the development worktree.
  static func checkSubmoduleCommitsArePushed(using process: ValidationProcess) throws {
    let unpushed = try unpushedSubmodules(using: process)
    guard unpushed.isEmpty else {
      throw ToolError(
        "Push the committed changes in these submodules before validation, so the validation worktree can fetch them: \(unpushed.joined(separator: ", ")). Use --target to check them locally.")
    }
  }

  /// Returns the paths of submodules pinned to a commit that no remote-tracking branch contains.
  static func unpushedSubmodules(using process: ValidationProcess) throws -> [String] {
    let paths = try git(
      ["submodule", "foreach", "--quiet", "--recursive", #"git branch -r --contains "$sha1" 2>/dev/null | grep -q . || echo "$displaypath""#],
      using: process
    )
    return paths.split(separator: "\n").map(String.init)
  }

  /// Returns the currently applicable commit, or nil when there are local changes.
  static func currentCleanCommit(using process: ValidationProcess) throws -> String? {
    let changes = try git(["--no-optional-locks", "status", "--porcelain", "--untracked-files=all", "--ignore-submodules=none"], using: process)
    guard changes.isEmpty else { return nil }
    return try git(["rev-parse", "HEAD"], using: process)
  }

  /// Returns changed paths, including both sides of renames as deletion and addition.
  func changedPaths(using process: ValidationProcess) throws -> [String] {
    guard let baseline else { return [] }
    return try GitChange.between(baseline, commit, using: process).filter { change in
      guard config.full, config.testSubmodules == .changed, change.movesSubmodule else { return true }
      return !Self.onlySchemeUpgrades(in: change, using: process)
    }.map(\.path)
  }

  /// A moved gitlink still needs tests unless both revisions are available and every edit is an Xcode stamp.
  private static func onlySchemeUpgrades(in submodule: GitChange, using process: ValidationProcess) -> Bool {
    guard let changes = try? GitChange.between(submodule.ids.old, submodule.ids.new, in: submodule.path, using: process), !changes.isEmpty else { return false }
    return changes.allSatisfy { change in
      guard change.modes == ("100644", "100644"), change.status == "M", change.path.hasSuffix(".xcscheme"),
        let before = schemeWithoutStamp(submodule.path, blob: change.ids.old, using: process),
        let after = schemeWithoutStamp(submodule.path, blob: change.ids.new, using: process)
      else { return false }
      return before.utf8.elementsEqual(after.utf8)
    }
  }

  /// Compare committed blobs, keeping even whitespace outside the root scheme's numeric stamp significant.
  private static func schemeWithoutStamp(_ path: String, blob: String, using process: ValidationProcess) -> String? {
    guard let result = try? process.capture(["git", "-C", path, "cat-file", "blob", blob]),
      result.status == 0, !result.stdout.contains("\u{FFFD}"),
      let match = result.stdout.firstMatch(of: /^\s*(?:<\?xml[^>]*\?>\s*)?<Scheme\s+LastUpgradeVersion\s*=\s*"([0-9]+)"/)
    else { return nil }
    return result.stdout.replacingCharacters(in: match.1.startIndex..<match.1.endIndex, with: "")
  }

  /// Runs a Git command and preserves its diagnostic on failure.
  static func git(_ arguments: [String], using process: ValidationProcess) throws -> String {
    let result = try process.capture(["git"] + arguments)
    guard result.status == 0 else {
      throw ToolError("git \(arguments.joined(separator: " ")) failed in \(process.workingDirectory): \(result.stderr)")
    }
    // NUL-delimited file names may begin or end with whitespace.
    return result.stdout.contains("\0") ? result.stdout : result.stdout.trimmingCharacters(in: .newlines)
  }
}
