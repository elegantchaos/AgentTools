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
    let unpushed = try git(
      ["submodule", "foreach", "--quiet", "--recursive", #"git branch -r --contains "$sha1" 2>/dev/null | grep -q . || echo "$displaypath""#],
      using: process
    )
    guard unpushed.isEmpty else {
      let paths = unpushed.split(separator: "\n").joined(separator: ", ")
      throw ToolError("Push the committed changes in these submodules before validation, so the validation worktree can fetch them: \(paths). Use --target to check them locally.")
    }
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
    let changes = try Self.git(["diff", "--raw", "--no-abbrev", "--no-renames", "--ignore-submodules=none", "-z", baseline, commit, "--"], using: process)
    var records = changes.split(separator: "\0").makeIterator()
    var paths: [String] = []
    while let header = records.next() {
      guard let path = records.next() else { throw ToolError("Missing path in Git change list.") }
      let fields = header.split(separator: " ")
      if config.full, config.testSubmodules == .changed, fields.count == 5,
        fields[0] == ":160000", fields[1] == "160000",
        Self.onlySchemeUpgrades(in: String(path), from: String(fields[2]), to: String(fields[3]), using: process)
      {
        continue
      }
      paths.append(String(path))
    }
    return paths
  }

  /// A moved gitlink still needs tests unless both revisions are available and every edit is an Xcode stamp.
  private static func onlySchemeUpgrades(in path: String, from old: String, to new: String, using process: ValidationProcess) -> Bool {
    let diff = ["-C", path, "diff", "--raw", "--no-abbrev", "--no-renames", "--ignore-submodules=none", "-z", old, new, "--"]
    guard let changes = try? git(diff, using: process), !changes.isEmpty else { return false }
    var records = changes.split(separator: "\0").makeIterator()
    while let header = records.next() {
      let fields = header.split(separator: " ")
      guard fields.count == 5, fields[0] == ":100644", fields[1] == "100644", fields[4] == "M",
        let file = records.next(), file.hasSuffix(".xcscheme"),
        let before = schemeWithoutStamp(path, blob: fields[2], using: process),
        let after = schemeWithoutStamp(path, blob: fields[3], using: process),
        before.utf8.elementsEqual(after.utf8)
      else { return false }
    }
    return true
  }

  /// Compare committed blobs, keeping even whitespace outside the root scheme's numeric stamp significant.
  private static func schemeWithoutStamp(_ path: String, blob: Substring, using process: ValidationProcess) -> String? {
    guard let result = try? process.capture(["git", "-C", path, "cat-file", "blob", String(blob)]),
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
