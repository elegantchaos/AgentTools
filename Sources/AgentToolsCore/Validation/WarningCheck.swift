// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Picks out the warnings in build output that are about this checkout's own code.
///
/// Our code is every file in the checkout, including submodules, and the projects and packages there. Dependencies that a
/// build fetches live under `.build`, and are not ours to fix. The packages that a run was asked to validate make no
/// difference.
struct WarningCheck {
  /// Checkout that holds our code.
  let repoPath: String

  /// Returns the exceptions that the package in a directory makes. Asked only when a warning might need one.
  var exceptions: (_ packageDir: String) throws -> [WarningException] = { _ in [] }

  /// Sorts the warnings about our own code into those that an exception allows and those that must be fixed.
  func review(_ output: String) throws -> WarningReview {
    var review = WarningReview()
    var known: [String: [WarningException]] = [:]
    lazy var packages = packageNames
    lazy var projects = ValidationDiscovery.projectNames(repoPath: repoPath)
    for warning in BuildWarning.all(in: output) {
      let isOurs =
        switch warning.subject {
          case .file(let path, _): isOurs(path: path)
          case .target(_, let project): projects.contains(project) || packages.contains(project.lowercased())
          case .package(let identity): packages.contains(identity.lowercased())
        }
      guard isOurs else { continue }
      if let exception = try exception(for: warning, known: &known) {
        review.allowed[exception, default: 0] += 1
      } else {
        review.failures.append(warning)
      }
    }
    return review
  }

  /// Whether a file belongs to this checkout. Tools give a relative path only for our own sources, since they silence
  /// the warnings in fetched packages.
  private func isOurs(path: String) -> Bool {
    guard path.hasPrefix("/") else { return true }
    guard let relative = ValidationPaths.path(path, relativeTo: repoPath) else { return false }
    return !relative.split(separator: "/").contains(".build")
  }

  /// The names of every package in the checkout. SwiftPM names a package after its directory, in lower case.
  private var packageNames: Set<String> {
    Set(
      ValidationDiscovery.packageDirectories(repoPath: repoPath, overrides: nil, recursive: true)
        .map { URL(filePath: $0).lastPathComponent.lowercased() }
    )
  }

  /// Returns the exception that covers a warning, reading each package's exceptions once into `known`.
  private func exception(for warning: BuildWarning, known: inout [String: [WarningException]]) throws -> WarningException? {
    guard let group = warning.group, case .file(let path, _) = warning.subject, let package = packageDirectory(of: path) else { return nil }
    let candidates = try known[package] ?? exceptions(package)
    known[package] = candidates
    return candidates.first { $0.covers(group: group, path: path) }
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
