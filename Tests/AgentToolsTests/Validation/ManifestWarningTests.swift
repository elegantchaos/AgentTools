// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 31/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests, with the real compiler, that a warning in a package manifest fails validation every time.
///
/// SwiftPM caches compiled manifests for the whole user account, so a build repeats such a warning only by chance.
struct ManifestWarningTests {
  /// The run that finds a warning and the one after it must both fail, whichever packages they were asked to look for.
  @Test(arguments: [[], ["--no-recursive-packages"]])
  func aWarningInAUsedManifestAlwaysFails(options: [String]) throws {
    let repo = FileManager.default.temporaryDirectory.appending(path: "AgentTools-Manifest-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: repo) }
    try writePackage(target: "Lib", #"dependencies: [.package(path: "Kit")], targets: [.target(name: "Lib")])"#, in: repo)
    // The text is unique, so that no earlier run can have left this manifest in SwiftPM's cache.
    try writePackage(target: "Kit", #"targets: [.target(name: "Kit")])"# + "\n#warning(\"\(UUID())\")", in: repo.appending(path: "Kit"))

    #expect(try ValidationProcess(workingDirectory: repo.path).capture(["git", "init", "--quiet"]).status == 0)

    let config = try ValidateCommand.parse(["--target", "Lib", "--output", "quiet"] + options).config(repoPath: repo.path)
    for _ in 1...2 {
      let error = try #require(throws: ToolError.self) { try ValidationTool(config: config, repoPath: repo.path).run() }
      #expect(error.description.hasPrefix("1 warning in this project's own code"))
    }
  }

  /// Writes a package with one source file, given everything in its manifest after the package's name.
  private func writePackage(target: String, _ contents: String, in directory: URL) throws {
    let sources = directory.appending(path: "Sources/\(target)")
    try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
    try Data("struct Empty {}\n".utf8).write(to: sources.appending(path: "Empty.swift"))
    let manifest = "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"Package\", \(contents)\n"
    try Data(manifest.utf8).write(to: directory.appending(path: "Package.swift"))
  }
}
