// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation
import Testing

@testable import AgentToolsCore

/// Checks live product command routing without starting Xcode or an application.
struct BuildCommandTests {
  /// Building takes the product options.
  @Test func buildOptions() throws {
    let command = try #require(try AgentToolsCommand.parseAsRoot(["build", "--scheme", "Sample", "--configuration", "Release"]) as? BuildCommand)
    #expect(command.product.scheme == "Sample")
    #expect(command.product.configuration == "Release")
  }

  /// Launch arguments after the terminator belong to the app.
  @Test func runArguments() throws {
    let command = try #require(try AgentToolsCommand.parseAsRoot(["run", "--scheme", "Example", "--", "-Flag", "two words"]) as? RunCommand)
    #expect(command.product.scheme == "Example")
    #expect(command.arguments == ["-Flag", "two words"])
  }

  /// A repository with only a Swift package has no Xcode product, whichever scheme is chosen.
  @Test func packageOnlyRepositoryIsExplained() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "agt-build-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try Data().write(to: root.appending(path: "Package.swift"))
    let options = try ProductOptions.parse(["--scheme", "Tool"])
    let error = try #require(throws: ToolError.self) { try options.container(in: root.path) }
    #expect(error.description.contains("swift run"))
    #expect(error.description.contains("agt validate --target"))
  }

  /// A framework named like the scheme is what gets built, but only the app can be run.
  @Test func runPrefersTheAppOverALibraryNamedLikeTheScheme() throws {
    let settings = #"[{"target":"Demo","buildSettings":{"FULL_PRODUCT_NAME":"Demo.framework","TARGET_BUILD_DIR":"/Products"}},{"target":"Host","buildSettings":{"FULL_PRODUCT_NAME":"Host.app","TARGET_BUILD_DIR":"/Products"}}]"#
    #expect(try BuiltProduct(settings: settings, scheme: "Demo", launching: false).path == "/Products/Demo.framework")
    #expect(try BuiltProduct(settings: settings, scheme: "Demo", launching: true).path == "/Products/Host.app")
  }

  /// Product names and arguments need not match the scheme or be shell-safe.
  @Test func launchesSelectedApp() throws {
    let settings = #"[{"target":"Library","buildSettings":{"FULL_PRODUCT_NAME":"Library.framework"}},{"target":"Sample","buildSettings":{"FULL_PRODUCT_NAME":"My App.app","TARGET_BUILD_DIR":"/Build Products","PRODUCT_BUNDLE_IDENTIFIER":"test.sample"}}]"#
    let product = try BuiltProduct(settings: settings, scheme: "Demo", launching: true)
    let arguments = ["-Feature", "two words"]
    #expect(product.path == "/Build Products/My App.app")
    #expect(try product.launchCommands(simulator: nil, arguments: arguments) == [["open", "-n", product.path, "--args"] + arguments])
    let id = UUID().uuidString
    #expect(
      try product.launchCommands(simulator: id, arguments: arguments) == [
        ["xcrun", "simctl", "install", id, product.path], ["xcrun", "simctl", "launch", id, "test.sample"] + arguments,
      ])
  }

  /// A device build cannot be launched as a simulator app.
  @Test func requiresSimulatorForIOSLaunch() throws {
    let options = try ProductOptions.parse(["--platform", "iOS"])
    #expect(throws: ToolError.self) { try options.destination(launch: true) }
    #expect(try options.destination(launch: false) == "generic/platform=iOS")
    #expect(throws: ToolError.self) { try BuiltProduct(settings: "[]", scheme: "Missing", launching: false) }
  }
}
