// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// A Swift package in the repository, as validation sees it.
struct LocalPackage: Equatable {
  /// The package directory.
  let directory: String
  /// The package name.
  let name: String
  /// Whether the package defines test targets.
  let hasTests: Bool
  /// The scheme that tests the package in the root container, or `nil` when the container has none with a test action
  /// for it.
  let scheme: String?
  /// The repository-relative path of the git submodule containing the package, or `nil` for packages in the repository.
  let submodule: String?
  /// Whether that submodule differs from the commit the repository records.
  let submoduleChanged: Bool
  /// Whether the product uses the package: the workspace or a project references it, it is the root package of a
  /// Swift package product, or it is a local dependency of one of those.
  var inProduct = true
  /// The scheme that tests the package when `xcodebuild` opens the package directory itself, used on platforms other
  /// than macOS when the root container has no scheme for it.
  var packageScheme: String?
  /// The names of the package's test targets.
  var testTargets: [String] = []
  /// The platforms the package's manifest declares, or none when it leaves them open.
  var platforms: [ApplePlatform] = []
  /// The product scheme that already runs all of the package's tests, so the package needs no test step of its own, or
  /// `nil` when none does.
  var coveredBy: String?

  /// Returns whether to test the package on `platform`: its manifest declares that platform, or declares none.
  ///
  /// SwiftPM gives an undeclared platform a default minimum version, so a package that needs a newer one, or that is
  /// meant for other platforms only, does not build there.
  func supports(_ platform: ApplePlatform) -> Bool {
    platforms.isEmpty || platforms.contains(platform)
  }

  /// Returns the package's scheme among `schemes`: its all-targets scheme when there is one, otherwise the scheme of
  /// one of its products, or of the package name.
  static func scheme(for package: SwiftPackageDescription, in schemes: [String]) -> String? {
    let candidates = ["\(package.name)-Package"] + package.products.map(\.name) + [package.name]
    return candidates.first(where: schemes.contains)
  }
}
