// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests finding the root of the git working tree that holds a directory.
struct GitQueryTests {
  /// A temporary directory, removed when the test ends.
  private let root = FileManager.default.temporaryDirectory.appending(path: "agt-git-query-\(UUID().uuidString)")

  /// Creates the temporary directory; each test removes it.
  init() throws {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  /// A subdirectory of a repository resolves to the repository's top level.
  @Test func workingTreeRootFromSubdirectory() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let repo = root.appending(path: "repo")
    let nested = repo.appending(path: "Sources/Nested")
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    let initialise = try ValidationProcess(workingDirectory: repo.path).capture(["git", "init", "--quiet"])
    try #require(initialise.status == 0, "git init failed: \(initialise.stderr)")

    let found = try #require(try GitQuery(workingDirectory: nested.path).workingTreeRoot())

    #expect(URL(fileURLWithPath: found).resolvingSymlinksInPath() == repo.resolvingSymlinksInPath())
  }

  /// Only Git's line terminator is removed, so a root whose name ends in a space is kept exactly.
  @Test func workingTreeRootKeepsTrailingSpace() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    let repo = root.appending(path: "repo ")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    let initialise = try ValidationProcess(workingDirectory: repo.path).capture(["git", "init", "--quiet"])
    try #require(initialise.status == 0, "git init failed: \(initialise.stderr)")

    let found = try #require(try GitQuery(workingDirectory: repo.path).workingTreeRoot())

    #expect(found.hasSuffix("/repo "))
  }

  /// Outside any repository there is no working tree root.
  @Test func noWorkingTreeRootOutsideRepository() throws {
    defer { try? FileManager.default.removeItem(at: root) }
    #expect(try GitQuery(workingDirectory: root.path).workingTreeRoot() == nil)
  }
}
