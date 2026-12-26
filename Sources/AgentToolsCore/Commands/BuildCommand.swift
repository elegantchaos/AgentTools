// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser

/// Builds the selected product from live sources.
struct BuildCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(commandName: "build", abstract: "Build a live Xcode scheme and print its product path.")

  /// Selection shared by build and run.
  @OptionGroup var product: ProductOptions

  /// Builds the working checkout.
  mutating func run() async throws {
    try await product.build(launchArguments: nil)
  }
}
