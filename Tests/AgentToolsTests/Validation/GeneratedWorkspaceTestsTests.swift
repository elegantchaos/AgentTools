// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 08/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

struct GeneratedWorkspaceTestsTests {
  /// Routes only explicitly selected tests of packages in the workspace.
  @Test func planContainsOnlySelectedWorkspaceTests() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let workspace = root.appending(path: "Product.xcworkspace")
    try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    try #"<Workspace><FileRef location = "group:Packages/First"/></Workspace>"#
      .write(to: workspace.appending(path: "contents.xcworkspacedata"), atomically: true, encoding: .utf8)
    let first = root.appending(path: "Packages/First").path
    let second = root.appending(path: "Packages/Second").path
    let package = URL(fileURLWithPath: first, isDirectory: true)
    try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
    try Data().write(to: package.appending(path: "Package.swift"))
    let selected = [
      PackageTarget(packageDirectory: first, name: "FirstTests"),
      PackageTarget(packageDirectory: second, name: "SecondTests"),
    ]
    let result = try GeneratedWorkspaceTests.create(workspace: workspace.path, tests: selected, paths: ValidationPaths(repoPath: root.path))
    let generated = try #require(result)
    let generatedScheme = "\(generated.workspace)/xcshareddata/xcschemes/Package Tests.xcscheme"
    let tests = try #require(SchemeTests.read(schemeFile: generatedScheme) { try? String(contentsOfFile: $0, encoding: .utf8) })
    #expect(tests.targets(in: first).map(\.name) == ["FirstTests"])
    #expect(tests.targets(in: second).isEmpty)
  }
}
