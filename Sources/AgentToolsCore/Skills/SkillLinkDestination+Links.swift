// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Adding and removing the links in a runtime's skill directory.
///
/// The directory belongs to the runtime and can hold the user's own skills, so only symlinks are ever replaced or
/// removed.
extension SkillLinkDestination {
  /// Links `name` to the skill in `folder`, creating the directory when needed, and returns whether anything changed.
  ///
  /// Throws when something other than a symlink already has the name.
  @discardableResult
  func link(_ name: String, to folder: URL) throws -> Bool {
    let fileManager = FileManager.default
    let path = directory.appending(path: name, directoryHint: .notDirectory).path
    let current = try? fileManager.destinationOfSymbolicLink(atPath: path)
    guard current != folder.path else { return false }

    if current != nil {
      try fileManager.removeItem(atPath: path)
    } else if fileManager.fileExists(atPath: path) {
      throw ToolError("Refusing to replace runtime skill path because it is not a symlink: \(path)")
    }
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    try fileManager.createSymbolicLink(atPath: path, withDestinationPath: folder.path)
    return true
  }

  /// Removes the links for which `isRetired`, given a link's name and the path it points at, returns true.
  ///
  /// Returns the names removed, sorted. A directory that does not exist has no links.
  func removeLinks(where isRetired: (_ name: String, _ target: String) -> Bool) throws -> [String] {
    let fileManager = FileManager.default
    guard fileManager.fileExists(atPath: directory.path) else { return [] }
    return try fileManager.contentsOfDirectory(atPath: directory.path).sorted().filter { name in
      let path = directory.appending(path: name, directoryHint: .notDirectory).path
      guard let target = try? fileManager.destinationOfSymbolicLink(atPath: path), isRetired(name, target) else { return false }
      try fileManager.removeItem(atPath: path)
      return true
    }
  }
}
