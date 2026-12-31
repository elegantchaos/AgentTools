// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 31/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// What reading a package found, which the discovery cache saves.
struct DescribedPackage: Codable {
  /// The package's targets, products and dependencies.
  let description: SwiftPackageDescription

  /// What the compiler said about the manifest, which is where its warnings are.
  let manifestOutput: String
}
