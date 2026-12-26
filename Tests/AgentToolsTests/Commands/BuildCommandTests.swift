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
  /// Launch arguments after the terminator belong to the app.
  @Test(arguments: [["build", "--scheme", "Sample", "--configuration", "Release"], ["run", "--scheme", "Example", "--", "-Flag", "two words"]])
  func productCommands(_ arguments: [String]) throws {
    #expect(throws: Never.self) { try AgentToolsCommand.parseAsRoot(arguments) }
  }

  /// Product names and arguments need not match the scheme or be shell-safe.
  @Test func launchesSelectedApp() throws {
    let settings = #"[{"target":"Library","buildSettings":{"FULL_PRODUCT_NAME":"Library.framework"}},{"target":"Sample","buildSettings":{"FULL_PRODUCT_NAME":"My App.app","TARGET_BUILD_DIR":"/Build Products","PRODUCT_BUNDLE_IDENTIFIER":"test.sample"}}]"#
    let product = try BuiltProduct(settings: settings, scheme: "Demo")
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
    #expect(throws: ToolError.self) { try BuiltProduct(settings: "[]", scheme: "Missing") }
  }
}
