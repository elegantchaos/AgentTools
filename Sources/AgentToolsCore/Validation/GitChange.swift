// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// One path that differs between two commits, with a rename reported as a deletion and an addition.
struct GitChange {
  /// The mode Git gives a submodule's entry.
  private static let submoduleMode = "160000"

  /// File modes before and after the change, `000000` where the path does not exist.
  let modes: (old: String, new: String)

  /// Object IDs before and after the change. A submodule's are the commits it is pinned to.
  let ids: (old: String, new: String)

  /// Git's status letter, such as `M` for modified or `D` for deleted.
  let status: String

  /// Path relative to the repository root.
  let path: String

  /// Whether the path was a submodule before the change.
  var wasSubmodule: Bool { modes.old == Self.submoduleMode }

  /// Whether the path is a submodule on both sides, pinned to different commits.
  var movesSubmodule: Bool { wasSubmodule && modes.new == Self.submoduleMode }

  /// Returns the differences between two commits of the repository in `directory`, or in the process's own directory.
  static func between(_ old: String, _ new: String, in directory: String? = nil, using process: ValidationProcess) throws -> [GitChange] {
    let location = directory.map { ["-C", $0] } ?? []
    let output = try ValidationSnapshot.git(location + ["diff", "--raw", "--no-abbrev", "--no-renames", "--ignore-submodules=none", "-z", old, new, "--"], using: process)
    var records = output.split(separator: "\0").makeIterator()
    var changes: [GitChange] = []
    while let header = records.next() {
      let fields = header.dropFirst().split(separator: " ").map(String.init)
      guard header.hasPrefix(":"), fields.count == 5, let path = records.next() else { throw ToolError("Unexpected entry in Git change list: \(header)") }
      changes.append(GitChange(modes: (fields[0], fields[1]), ids: (fields[2], fields[3]), status: fields[4], path: String(path)))
    }
    return changes
  }
}
