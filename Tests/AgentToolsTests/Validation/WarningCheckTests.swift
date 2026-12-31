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
    let review = try WarningCheck(repoPath: "/repo").review("\(path):1:1: warning: unused")
    #expect(review.failures.isEmpty == !expected)
  }

  /// A checkout in a temporary directory has two spellings, and tools do not agree on which to print.
  @Test func bothSpellingsOfATemporaryPathMatch() throws {
    let review = try WarningCheck(repoPath: "/private/tmp/repo").review("/tmp/repo/A.swift:1:1: warning: unused")
    #expect(review.failures.count == 1)
  }

  /// SwiftPM names a package by its directory, in lower case. Every package in the checkout is ours, whichever ones a run
  /// was asked to validate.
  @Test(arguments: [("kit", 1), ("dependency", 0)])
  func packagesInTheCheckoutAreOurs(identity: String, expected: Int) throws {
    let checkout = try TemporaryPackage()
    try checkout.write("", to: "Packages/Kit/Package.swift")
    let check = WarningCheck(repoPath: checkout.path)
    #expect(try check.review("warning: '\(identity)': found 1 file(s) which are unhandled").failures.count == expected)
  }

  /// Tools give a relative path only for our own sources, since they silence warnings in fetched packages.
  @Test func relativePathsAreOurs() throws {
    #expect(try WarningCheck(repoPath: "/repo").review("Mapped.template:3:21: warning: unused").failures.count == 1)
  }

  /// Xcode names the project whose settings are at fault, or the package when it built one.
  @Test(arguments: [("App", 1), ("Kit", 1), ("Dependency", 0)])
  func projectsInTheCheckoutAreOurs(project: String, expected: Int) throws {
    let checkout = try TemporaryPackage()
    try checkout.write("", to: "App.xcodeproj/project.pbxproj")
    try checkout.write("", to: "Packages/Kit/Package.swift")
    let check = WarningCheck(repoPath: checkout.path)
    #expect(try check.review("warning: old setting (in target 'Tool' from project '\(project)')").failures.count == expected)
  }

  /// Paths are shown relative to the checkout, whichever way the tool spelled them.
  @Test func failuresAreListedByRelativePath() throws {
    let review = try WarningCheck(repoPath: "/private/tmp/repo").review("/tmp/repo/A.swift:1:2: warning: old [#DeprecatedDeclaration]")
    #expect(review.failureLines(relativeTo: "/private/tmp/repo") == ["Warnings to fix:", "A.swift:1:2: old [DeprecatedDeclaration]"])
  }

  /// A project with hundreds of warnings must not flood the terminal, but has to say that there are more.
  @Test func longListsOfFailuresAreCut() throws {
    let output = (1...25).map { "/repo/A.swift:\($0):1: warning: unused" }.joined(separator: "\n")
    let lines = try WarningCheck(repoPath: "/repo").review(output).failureLines(relativeTo: "/repo")
    #expect(lines.count == 22)
    #expect(lines.last == "and 5 more, in the log")
  }

  /// Returns the warnings that fail, and the lines about those allowed, for a package whose `Legacy` target allows
  /// deprecations with `setting`. Both targets share a directory, and list the files in it that are theirs.
  private func review(setting: String, _ output: (_ sources: String) -> String) throws -> (failures: [String], allowed: [String]) {
    let package = try TemporaryPackage()
    let manifest = """
      {"name": "Kit", "targets": [
        {"name": "Legacy", "settings": [{"tool": "swift", "kind": {"treatAllWarnings": {"_0": "error"}}}, \(setting)]},
        {"name": "Plain", "settings": []}
      ]}
      """
    let description = """
      {"name": "Kit", "targets": [
        {"name": "Legacy", "type": "library", "path": ".", "sources": ["Sources/A.swift", "Sources/Deep/C.swift"]},
        {"name": "Plain", "type": "library", "path": "Sources", "sources": ["B.swift"]}
      ]}
      """
    let check = WarningCheck(repoPath: package.path) { directory in
      #expect(directory == package.path)
      return try WarningException.all(manifest: Data(manifest.utf8), description: Data(description.utf8), packageDir: directory)
    }
    let review = try check.review(output("\(package.path)/Sources"))
    return (review.failures.map(\.message), review.allowedLines)
  }

  /// A setting that keeps deprecations as warnings.
  private static let allowsDeprecations = #"{"tool": "swift", "kind": {"treatWarning": {"_0": "DeprecatedDeclaration", "_1": "warning"}}}"#

  /// An exception covers one group in one target. The same group elsewhere, or another group in that target, still fails.
  @Test func exceptionsCoverOneGroupInOneTarget() throws {
    let result = try review(setting: Self.allowsDeprecations) { sources in
      """
      \(sources)/A.swift:1:1: warning: old A [#DeprecatedDeclaration]
      \(sources)/Deep/C.swift:2:1: warning: old C [#DeprecatedDeclaration]
      \(sources)/A.swift:3:1: warning: unused A [#NoUsage]
      \(sources)/B.swift:4:1: warning: old B [#DeprecatedDeclaration]
      """
    }
    #expect(result.failures == ["unused A", "old B"])
    #expect(result.allowed == ["Allowed by Legacy's settings: DeprecatedDeclaration (2 warnings)"])
  }

  /// A setting that makes the group an error is no exception. Nor is one with a condition, since the output does not say
  /// which platform or configuration it came from.
  @Test(arguments: [
    #"{"tool": "swift", "kind": {"treatWarning": {"_0": "DeprecatedDeclaration", "_1": "error"}}}"#,
    #"{"tool": "swift", "condition": {"platformNames": ["ios"]}, "kind": {"treatWarning": {"_0": "DeprecatedDeclaration", "_1": "warning"}}}"#,
    #"{"tool": "swift", "kind": {"enableUpcomingFeature": {"_0": "MemberImportVisibility"}}}"#,
  ])
  func otherSettingsAreNotExceptions(setting: String) throws {
    let result = try review(setting: setting) { "\($0)/A.swift:1:1: warning: old [#DeprecatedDeclaration]" }
    #expect(result.failures == ["old"])
    #expect(result.allowed.isEmpty)
  }

  /// Reading a manifest is slow, so warnings without a group, which no setting can allow, do not cause it.
  @Test func exceptionsAreReadOnlyWhenNeeded() throws {
    let package = try TemporaryPackage()
    let check = WarningCheck(repoPath: package.path) { _ in
      Issue.record("Read a manifest that could not matter")
      return []
    }
    #expect(try check.review("\(package.path)/Sources/Lib/A.swift:1:1: warning: unused").failures.count == 1)
  }
}

extension WarningCheckTests {
  /// A directory holding a manifest, removed when the test ends.
  private final class TemporaryPackage {
    /// The package's directory.
    let path: String

    /// Creates the directory and an empty manifest.
    init() throws {
      path = FileManager.default.temporaryDirectory.appending(path: "AgentTools-Warnings-\(UUID().uuidString)").path
      try write("", to: "Package.swift")
    }

    /// Writes a file at a relative path, creating the directories above it.
    func write(_ contents: String, to file: String) throws {
      let url = URL(filePath: path).appending(path: file)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(contents.utf8).write(to: url)
    }

    /// Removes the directory.
    deinit {
      try? FileManager.default.removeItem(atPath: path)
    }
  }
}
