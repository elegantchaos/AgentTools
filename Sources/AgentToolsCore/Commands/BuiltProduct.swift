// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Resolves the build product using Xcode's paths, including apps named differently from their scheme.
struct BuiltProduct {
  /// Absolute product path reported after building.
  let path: String

  /// Bundle identifier used to launch an installed simulator app.
  private let identifier: String?

  /// Prefer the scheme's own target, then a unique app, then a single unambiguous product.
  init(settings: String, scheme: String) throws {
    let entries = try JSONDecoder().decode([XcodeDestinations.BuildSettingsEntry].self, from: Data(settings.utf8))
    let products = entries.filter { $0.buildSettings["FULL_PRODUCT_NAME"]?.isEmpty == false }
    let matches = products.filter { $0.target == scheme }
    let apps = products.filter { $0.buildSettings["FULL_PRODUCT_NAME"]?.hasSuffix(".app") == true }
    let choices = matches.isEmpty ? (apps.isEmpty ? products : apps) : matches
    guard choices.count == 1, let values = choices.first?.buildSettings, let name = values["FULL_PRODUCT_NAME"],
      let directory = values["TARGET_BUILD_DIR"], directory.hasPrefix("/")
    else { throw ToolError("Cannot identify one product for scheme \(scheme). Choose a scheme with a single product.") }
    path = URL(fileURLWithPath: directory).appending(path: name).path
    identifier = values["PRODUCT_BUNDLE_IDENTIFIER"]
  }

  /// Keep every application argument separate and address only the selected simulator.
  func launchCommands(simulator: String?, arguments: [String]) throws -> [[String]] {
    guard path.hasSuffix(".app") else { throw ToolError("The product at \(path) is not an app.") }
    guard let simulator else { return [["open", "-n", path] + (arguments.isEmpty ? [] : ["--args"] + arguments)] }
    guard let identifier, !identifier.isEmpty else { throw ToolError("No bundle identifier for \(path).") }
    return [["xcrun", "simctl", "install", simulator, path], ["xcrun", "simctl", "launch", simulator, identifier] + arguments]
  }
}
