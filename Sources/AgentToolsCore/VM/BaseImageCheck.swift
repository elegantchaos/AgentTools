// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Decides, from a clone's macOS and Xcode versions and the host's, whether the base image has fallen behind.
///
/// A clone is a copy of the base image, so its versions are the base image's. Versions are compared numerically,
/// component by component, with missing components counting as zero, so `27.3` equals `27.3.0` and is older than
/// `27.10`. Each problem becomes one line of `warnings`; nothing here fails, since a stale image still runs.
struct BaseImageCheck {
  /// The base image's name, for the warnings.
  let base: String

  /// This Mac's versions.
  let host: SoftwareVersions

  /// The clone's versions.
  let guest: SoftwareVersions

  /// The problems found, each a sentence saying what to update; empty when the base image is current.
  var warnings: [String] {
    var warnings: [String] = []
    if let guestMacOS = guest.macOS {
      if let hostMacOS = host.macOS, Self.isVersion(guestMacOS, olderThan: hostMacOS) {
        warnings.append("The base image \(base) has macOS \(guestMacOS), older than this Mac's \(hostMacOS); update the base image.")
      }
    } else {
      warnings.append("Could not read the macOS version of the base image \(base).")
    }
    if let guestXcode = guest.xcode {
      if let hostXcode = host.xcode, Self.isVersion(guestXcode, olderThan: hostXcode) {
        warnings.append("The base image \(base) has Xcode \(guestXcode), older than this Mac's \(hostXcode); update the base image.")
      }
    } else {
      warnings.append("The base image \(base) has no /Applications/Xcode.app; install Xcode \(host.xcode.map { "\($0) " } ?? "")in it.")
    }
    return warnings
  }
}

extension BaseImageCheck {
  /// Returns `true` when `version` is numerically older than `reference`. Each dot-separated component counts by its
  /// leading digits, and missing components count as zero.
  private static func isVersion(_ version: String, olderThan reference: String) -> Bool {
    let left = components(version)
    let right = components(reference)
    let count = max(left.count, right.count)
    let padded = { (values: [Int]) in values + Array(repeating: 0, count: count - values.count) }
    return padded(left).lexicographicallyPrecedes(padded(right))
  }

  /// Returns the numeric components of a dotted version, such as `[27, 3]` for `27.3`.
  private static func components(_ version: String) -> [Int] {
    version.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
  }
}
