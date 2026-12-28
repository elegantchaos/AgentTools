// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser

/// Runs the selected product from live sources.
struct RunCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(commandName: "run", abstract: "Build and launch an app on macOS or a booted iOS simulator. Pass app arguments after --.")

  /// Selection shared by build and run.
  @OptionGroup var product: ProductOptions

  /// Forward arguments verbatim, including leading dashes.
  @Argument(parsing: .postTerminator) var arguments: [String] = []

  /// Builds the working checkout and launches the result.
  mutating func run() async throws {
    try await product.build(launchArguments: arguments)
  }
}
