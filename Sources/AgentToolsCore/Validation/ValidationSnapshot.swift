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
  ///
  /// Refreshes `origin/main` once the checkout is accepted, giving up after `fetchTimeout`. Without a timeout, it uses the
  /// refs as they are.
  init(process: ValidationProcess, config: ValidationConfig, fetchTimeout: Duration? = .seconds(30)) throws {
    let commit = try Self.git(["rev-parse", "HEAD"], using: process)
    guard try Self.currentCleanCommit(using: process) == commit else {
      throw ToolError("Commit your changes, including submodule changes, before validation. Use --target to check live edits.")
    }
    try Self.checkSubmoduleCommitsArePushed(using: process)
    self.commit = commit
    self.config = config
    let warning = try fetchTimeout.map { try Self.refreshOriginMain(using: process, timeout: $0) } ?? ""
    // Full validation uses the baseline only to find submodules this branch moved, so it can do without one.
    if let ref = try Self.comparisonRef(using: process), let base = try Self.mergeBase(ref.commit, commit, using: process) {
      baseline = base
      baselineReport = "\(warning)Baseline: \(base) (\(ref.name))."
    } else if config.full {
      baseline = nil
      baselineReport = "\(warning)No baseline available. The changed submodule policy includes every submodule."
    } else {
      throw ToolError(
        "\(warning)Change-scoped validation needs a local main or origin/main branch that shares history with this commit. A shallow clone may need more history. Use --full or --target instead.")
    }
  }

  /// Updates just the tracking ref, leaving other worktrees, tags, submodules and FETCH_HEAD alone. Returns a warning when
  /// it cannot, because validation can continue with the refs it has.
  private static func refreshOriginMain(using process: ValidationProcess, timeout: Duration) throws -> String {
    guard try git(["remote"], using: process).split(separator: "\n").contains("origin") else { return "" }
    let reason: String
    do {
      let fetch = try process.capture(
        ["git", "fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "--no-write-fetch-head", "--refmap=", "origin", "+refs/heads/main:refs/remotes/origin/main"],
        environment: ["GIT_TERMINAL_PROMPT": "0"], timeout: timeout
      )
      if fetch.status == 0 { return "" }
      let message = fetch.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
      reason = message.isEmpty ? "git exit \(fetch.status)" : message
    } catch let error as ValidationProcess.TimedOut {
      reason = error.description
    }
    return "Warning: Could not fetch origin/main, so available refs may be stale: \(reason)\n"
  }

  /// Compare immutable tips so another checkout fetching mid-request cannot change the selected history.
  private static func comparisonRef(using process: ValidationProcess) throws -> (name: String, commit: String)? {
    func tip(_ ref: String) throws -> String? {
      let result = try process.capture(["git", "rev-parse", "--verify", "--quiet", ref])
      return result.status == 0 ? result.stdout.trimmingCharacters(in: .newlines) : nil
    }

    let local = try tip("refs/heads/main")
    let remote = try tip("refs/remotes/origin/main")
    guard let local else { return remote.map { ("origin/main", $0) } }
    if let remote, remote != local, try mergeBase(local, remote, using: process) == local {
      return ("origin/main", remote)
    }
    return ("main", local)
  }

  /// Returns the best common ancestor of two commits, or nil when they share no history, as in a shallow clone.
  private static func mergeBase(_ first: String, _ second: String, using process: ValidationProcess) throws -> String? {
    let result = try process.capture(["git", "merge-base", first, second])
    guard result.status <= 1 else {
      throw ToolError("Cannot compare \(first) and \(second) in \(process.workingDirectory): \(result.stderr)")
    }
    return result.status == 0 ? result.stdout.trimmingCharacters(in: .newlines) : nil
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
