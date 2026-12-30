// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests which warnings count as being about a checkout's own code, and which its packages allow.
struct WarningCheckTests {
  /// Only a file that belongs to the checkout is ours to fix. A submodule's files do.
  @Test(arguments: [
    ("/repo/Sources/Lib/Lib.swift", true),
    ("/repo/Submodules/Kit/Sources/Kit/Kit.swift", true),
    ("/private/repo/Sources/Lib/Lib.swift", false),
    ("/repo-other/Sources/Lib/Lib.swift", false),
    ("/repo/.build/agt/DerivedData/SourcePackages/checkouts/Dep/Sources/Dep/Dep.swift", false),
    ("/repo/.build/agt/swiftpm/root/checkouts/Dep/Sources/Dep/Dep.swift", false),
    ("/repo/Packages/Core/.build/checkouts/Dep/Sources/Dep/Dep.swift", false),
  ])
  func filesInTheCheckoutAreOurs(path: String, expected: Bool) throws {
    let review = try WarningCheck(repoPath: "/repo", packageDirs: []).review("\(path):1:1: warning: unused")
    #expect(review.failures.isEmpty == !expected)
  }

  /// A checkout in a temporary directory has two spellings, and tools do not agree on which to print.
  @Test func bothSpellingsOfATemporaryPathMatch() throws {
    let review = try WarningCheck(repoPath: "/private/tmp/repo", packageDirs: []).review("/tmp/repo/A.swift:1:1: warning: unused")
    #expect(review.failures.count == 1)
  }

  /// SwiftPM names a package by its directory, in lower case.
  @Test(arguments: [("core", 1), ("dependency", 0)])
  func packagesInTheCheckoutAreOurs(identity: String, expected: Int) throws {
    let check = WarningCheck(repoPath: "/repo", packageDirs: ["/repo", "/repo/Packages/Core"])
    #expect(try check.review("warning: '\(identity)': found 1 file(s) which are unhandled").failures.count == expected)
  }

  /// Xcode names the project whose settings are at fault, or the package when it built one.
  @Test(arguments: [("App", 1), ("Kit", 1), ("Dependency", 0)])
  func projectsInTheCheckoutAreOurs(project: String, expected: Int) throws {
    let checkout = try TemporaryPackage()
    let directory = URL(filePath: checkout.path).appending(path: "App.xcodeproj")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Data().write(to: directory.appending(path: "project.pbxproj"))
    let check = WarningCheck(repoPath: checkout.path, packageDirs: ["\(checkout.path)/Packages/Kit"])
    #expect(try check.review("warning: old setting (in target 'Tool' from project '\(project)')").failures.count == expected)
  }

  /// Paths are shown relative to the checkout, whichever way the tool spelled them.
  @Test func failuresAreListedByRelativePath() throws {
    let check = WarningCheck(repoPath: "/private/tmp/repo", packageDirs: ["/private/tmp/repo"])
    let review = try check.review(
      """
      warning: 'repo': found 1 file(s) which are unhandled
      /tmp/repo/A.swift:1:2: warning: old [#DeprecatedDeclaration]
      """)
    #expect(
      review.failureLines(relativeTo: "/private/tmp/repo") == [
        "Warnings to fix:", "package repo: found 1 file(s) which are unhandled", "A.swift:1:2: old [DeprecatedDeclaration]",
      ])
  }

  /// A project with hundreds of warnings must not flood the terminal, but has to say that there are more.
  @Test func longListsOfFailuresAreCut() throws {
    let output = (1...25).map { "/repo/A.swift:\($0):1: warning: unused" }.joined(separator: "\n")
    let lines = try WarningCheck(repoPath: "/repo", packageDirs: []).review(output).failureLines(relativeTo: "/repo")
    #expect(lines.count == 22)
    #expect(lines.last == "and 5 more, in the log")
  }

  /// An exception covers one group in one target. The same group elsewhere, or another group in that target, still fails.
  @Test func exceptionsCoverOneGroupInOneTarget() throws {
    let package = try TemporaryPackage()
    let allowed = WarningException(target: "Legacy", directory: "\(package.path)/Sources/Legacy", group: "DeprecatedDeclaration")
    let check = WarningCheck(repoPath: package.path, packageDirs: [package.path]) { directory in
      #expect(directory == package.path)
      return [allowed]
    }

    let review = try check.review(
      """
      \(package.path)/Sources/Legacy/A.swift:1:1: warning: old [#DeprecatedDeclaration]
      \(package.path)/Sources/Legacy/A.swift:2:1: warning: old [#DeprecatedDeclaration]
      \(package.path)/Sources/Legacy/A.swift:3:1: warning: unused [#NoUsage]
      \(package.path)/Sources/LegacyTests/B.swift:4:1: warning: old [#DeprecatedDeclaration]
      """)

    #expect(review.allowed == [allowed: 2])
    #expect(review.failures.map(\.message) == ["unused", "old"])
  }

  /// Reading a manifest is slow, so warnings without a group, which no setting can allow, do not cause it.
  @Test func exceptionsAreReadOnlyWhenNeeded() throws {
    let package = try TemporaryPackage()
    let check = WarningCheck(repoPath: package.path, packageDirs: [package.path]) { _ in
      Issue.record("Read a manifest that could not matter")
      return []
    }
    #expect(try check.review("\(package.path)/Sources/Lib/A.swift:1:1: warning: unused").failures.count == 1)
  }

  /// Only a setting that keeps a group as a warning is an exception.
  @Test func exceptionsComeFromTheManifest() throws {
    let manifest = """
      {"name": "Kit", "targets": [
        {"name": "Kit", "settings": [
          {"tool": "swift", "kind": {"treatAllWarnings": {"_0": "error"}}},
          {"tool": "swift", "kind": {"treatWarning": {"_0": "DeprecatedDeclaration", "_1": "warning"}}},
          {"tool": "swift", "kind": {"treatWarning": {"_0": "NoUsage", "_1": "error"}}},
          {"tool": "swift", "kind": {"enableUpcomingFeature": {"_0": "MemberImportVisibility"}}}
        ]},
        {"name": "Plain", "settings": []}
      ]}
      """
    let description = SwiftPackageDescription(targets: [
      .init(name: "Kit", type: "library", path: "Sources/Kit"), .init(name: "Plain", type: "library", path: "Sources/Plain"),
    ])

    let exceptions = try WarningException.all(manifest: Data(manifest.utf8), description: description, packageDir: "/repo")

    #expect(exceptions == [WarningException(target: "Kit", directory: "/repo/Sources/Kit", group: "DeprecatedDeclaration")])
  }
}

extension WarningCheckTests {
  /// A directory holding a manifest, removed when the test ends.
  private final class TemporaryPackage {
    /// The package's directory.
    let path: String

    /// Creates the directory and an empty manifest.
    init() throws {
      let url = FileManager.default.temporaryDirectory.appending(path: "AgentTools-Warnings-\(UUID().uuidString)")
      path = url.path
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      try Data().write(to: url.appending(path: "Package.swift"))
    }

    /// Removes the directory.
    deinit {
      try? FileManager.default.removeItem(atPath: path)
    }
  }
}
