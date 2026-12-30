// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Picks out the warnings in build output that are about this checkout's own code.
///
/// Our code is every file in the checkout, including submodules, and the projects and packages there. Dependencies that a
/// build fetches live under `.build`, and are not ours to fix.
struct WarningCheck {
  /// Checkout that holds our code.
  let repoPath: String
  /// Directories of the checkout's own packages.
  let packageDirs: [String]
  /// Returns the exceptions that the package in a directory makes. Asked only when a warning might need one.
  var exceptions: (_ packageDir: String) throws -> [WarningException] = { _ in [] }

  /// Sorts the warnings about our own code into those that an exception allows and those that must be fixed.
  func review(_ output: String) throws -> WarningReview {
    var review = WarningReview()
    var known: [String: [WarningException]] = [:]
    for warning in BuildWarning.all(in: output) where isOurs(warning) {
      if let exception = try exception(for: warning, known: &known) {
        review.allowed[exception, default: 0] += 1
      } else {
        review.failures.append(warning)
      }
    }
    return review
  }

  /// Whether a warning is about a file or package that belongs to this checkout.
  private func isOurs(_ warning: BuildWarning) -> Bool {
    switch warning.subject {
      case .file(let path, _):
        guard let relative = ValidationPaths.path(path, relativeTo: repoPath) else { return false }
        return !relative.split(separator: "/").contains(".build")
      case .target(_, let project):
        return isOurPackage(project) || ValidationDiscovery.projectNames(repoPath: repoPath).contains(project)
      case .package(let identity):
        return isOurPackage(identity)
    }
  }

  /// Whether a package in this checkout has a name. SwiftPM names a package after its directory, in lower case.
  private func isOurPackage(_ name: String) -> Bool {
    packageDirs.contains { URL(filePath: $0).lastPathComponent.lowercased() == name.lowercased() }
  }

  /// Returns the exception that covers a warning, reading each package's exceptions once into `known`.
  private func exception(for warning: BuildWarning, known: inout [String: [WarningException]]) throws -> WarningException? {
    guard let group = warning.group, case .file(let path, _) = warning.subject, let package = packageDirectory(of: path) else { return nil }
    let candidates = try known[package] ?? exceptions(package)
    known[package] = candidates
    return candidates.first { $0.group == group && ValidationPaths.path(path, relativeTo: $0.directory) != nil }
  }

  /// Returns the directory of the package that holds a file, which is the nearest one above it with a manifest.
  private func packageDirectory(of path: String) -> String? {
    var directory = URL(filePath: path).deletingLastPathComponent()
    while ValidationPaths.path(directory.appending(path: "Package.swift").path, relativeTo: repoPath) != nil {
      if FileManager.default.fileExists(atPath: directory.appending(path: "Package.swift").path) { return directory.path }
      directory.deleteLastPathComponent()
    }
    return nil
  }
}
