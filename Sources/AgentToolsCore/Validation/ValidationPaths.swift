// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Per-project locations that validation writes to, all under `.build/agt/` in the repository.
///
/// Downloads use SwiftPM's and Xcode's standard caches, so validation shares them with ordinary builds.
struct ValidationPaths {
  /// Repository root.
  let repoPath: String

  /// Explicit output location for worktree coordination.
  var rootOverride: String? = nil

  /// Root of the per-project output.
  var root: String { rootOverride ?? "\(repoPath)/.build/agt" }
  /// Directory for per-step logs.
  var logRoot: String { "\(root)/logs" }
  /// Private DerivedData directory for Xcode validation.
  var derivedDataPath: String { "\(root)/DerivedData" }
  /// Products of macOS Debug builds in `derivedDataPath`, which is what validation builds.
  var debugProductsPath: String { "\(derivedDataPath)/Build/Products/Debug" }
  /// State and output of background validation.
  var backgroundDirectory: String { "\(root)/background" }
  /// Advisory lock and diagnostic metadata, preserved through cleaning.
  var lockPath: String { "\(root)/lock" }
  /// Holds the `ProductRecord` for the build products.
  private var productRecordPath: String { "\(root)/products.json" }

  /// The file in which SwiftPM records the dependencies a build directory has checked out.
  private static let swiftPMState = "workspace-state.json"

  /// Directories in `root` that hold build products and intermediates.
  private static let productDirectories = ["DerivedData", "root", "packages", "swiftpm"]

  /// Resolves the locations for a repository, optionally clearing previous output, and creates them.
  ///
  /// Clearing keeps background validation's state/output and the operation lock's existing inode. A checkout with no build
  /// products yet has none that could hide a warning, so its products are recorded as checked.
  static func prepare(repoPath: String, clean: Bool) throws -> ValidationPaths {
    let paths = ValidationPaths(repoPath: repoPath)
    let fileManager = FileManager.default
    if clean, fileManager.fileExists(atPath: paths.root) {
      try paths.checkNotRedirected()
      let kept = Set([paths.backgroundDirectory, paths.lockPath].map { URL(fileURLWithPath: $0).lastPathComponent })
      for item in (try? fileManager.contentsOfDirectory(atPath: paths.root)) ?? [] where !kept.contains(item) {
        try? fileManager.removeItem(atPath: "\(paths.root)/\(item)")
      }
    }
    let isEmpty = !productDirectories.contains { fileManager.fileExists(atPath: "\(paths.root)/\($0)") }
    for directory in [paths.logRoot, paths.derivedDataPath] {
      try fileManager.createDirectory(atPath: directory, withIntermediateDirectories: true)
    }
    if isEmpty { try paths.save(.checked) }
    return paths
  }

  /// Removes build products and intermediates, keeping the dependencies that Xcode and SwiftPM have already checked out.
  ///
  /// Only recognised dependency state is kept, so a kind of build output this does not know about cannot survive. A
  /// directory that is a symbolic link is unlinked, and what it points at is left alone.
  func discardProducts() throws {
    let files = FileManager.default
    try checkNotRedirected()
    for name in Self.productDirectories {
      let directory = "\(root)/\(name)"
      switch try? files.attributesOfItem(atPath: directory)[.type] as? FileAttributeType {
        case .typeDirectory?: try Self.discardProducts(in: directory)
        case nil: continue
        default: try files.removeItem(atPath: directory)
      }
    }
  }

  /// Refuses to clean output that a symbolic link has put somewhere else, where the files may not be ours.
  private func checkNotRedirected() throws {
    guard Self.resolved(root) == Self.resolved(repoPath) + "/.build/agt" else {
      throw ToolError("Refusing to clean build output redirected by a symbolic link: \(root). Remove the link, or empty that directory yourself.")
    }
  }

  /// Clears one directory of build output and removes it, unless it holds dependencies. Returns whether it was kept.
  @discardableResult
  private static func discardProducts(in directory: String) throws -> Bool {
    let files = FileManager.default
    let items = try files.contentsOfDirectory(atPath: directory)
    let dependencies: Set<String>? =
      if directory.hasSuffix("/DerivedData") {
        ["SourcePackages"]
      } else if items.contains(swiftPMState) {
        ["artifacts", "checkouts", "registry", "repositories", swiftPMState]
      } else {
        nil
      }
    var kept = false
    for item in items {
      let path = "\(directory)/\(item)"
      if let dependencies {
        if dependencies.contains(item) {
          kept = true
        } else {
          try files.removeItem(atPath: path)
        }
      } else if try files.attributesOfItem(atPath: path)[.type] as? FileAttributeType == .typeDirectory {
        // A step on the way to a package's own directory. Links are removed below, never followed.
        if try discardProducts(in: path) { kept = true }
      } else {
        try files.removeItem(atPath: path)
      }
    }
    if !kept { try files.removeItem(atPath: directory) }
    return kept
  }

  /// What is known about the warnings of the builds that made the products, or `nil` when nothing is.
  var productRecord: ProductRecord? {
    FileManager.default.contents(atPath: productRecordPath).flatMap { try? JSONDecoder().decode(ProductRecord.self, from: $0) }
  }

  /// Records what is known about the build products.
  func save(_ record: ProductRecord) throws {
    try JSONEncoder().encode(record).write(to: URL(filePath: productRecordPath), options: .atomic)
  }

  /// Returns the private SwiftPM build directory for a package, keeping the root package apart from nested ones.
  func swiftPMScratchPath(forPackage packageDir: String) -> String {
    "\(root)/swiftpm/\(packageLocation(packageDir))"
  }

  /// Returns the private DerivedData directory for building a package from its own directory with `xcodebuild`.
  func packageDerivedDataPath(forPackage packageDir: String) -> String {
    "\(root)/\(packageLocation(packageDir))/DerivedData"
  }

  /// Returns `root` for the root package, or `packages/` followed by the package's repository-relative path.
  private func packageLocation(_ packageDir: String) -> String {
    guard Self.canonical(packageDir) != Self.canonical(repoPath) else { return "root" }
    return "packages/\(Self.path(packageDir, relativeTo: repoPath) ?? Self.canonical(packageDir))"
  }

  /// Returns the path of something inside `directory` relative to it, or `nil` when `path` is elsewhere.
  static func path(_ path: String, relativeTo directory: String) -> String? {
    let path = canonical(path)
    let prefix = canonical(directory) + "/"
    return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
  }

  /// Returns a path with macOS's `/private` prefix removed from `/private/var`, `/private/tmp`, and `/private/etc`,
  /// so that both spellings of the same location compare equal.
  static func canonical(_ path: String) -> String {
    for directory in ["var", "tmp", "etc"] where path.hasPrefix("/private/\(directory)/") || path == "/private/\(directory)" {
      return String(path.dropFirst("/private".count))
    }
    return path
  }

  /// Resolves symbolic links and canonicalises `/private`, which Foundation strips only from paths that exist.
  static func resolved(_ path: String) -> String {
    canonical(URL(fileURLWithPath: path).resolvingSymlinksInPath().path)
  }

  /// Returns the log file path for a step, using a filesystem-safe form of its name.
  func logPath(_ name: String) -> String {
    "\(logRoot)/\(name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "_", options: .regularExpression)).log"
  }
}

extension ValidationPaths {
  /// Whether the builds that made the products printed warnings that a later build, reusing them, would not repeat.
  enum ProductRecord: String, Codable {
    /// Every build finished, and none left a warning that needs fixing.
    case checked

    /// A build is running. If none is, one was killed, and nothing says which warnings it gave.
    case building

    /// A build left a warning that needs fixing, or added to products that were already in doubt.
    case untrusted
  }
}
