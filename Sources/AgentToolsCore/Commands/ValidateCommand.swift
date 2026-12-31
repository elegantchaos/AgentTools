// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Runs the standard validation flow for the Swift repository in the current directory.
///
/// Full validation builds every product scheme for every supported platform,
/// then runs the tests of the product and its local packages. By default validation
/// selects changes against main. Targeted validation checks live edits.
struct ValidateCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "validate",
    abstract: "Run the standard validation flow for a Swift repository.",
    discussion: """
      Run from the development worktree root. Checks committed changes against main by default. \
      Use --full for complete coverage or --target for live edits. Builds and tests the Xcode workspace, discovered Swift packages, or \
      Xcode project, in that order of preference. Package discovery skips paths that Git ignore rules match, \
      even when some of their files are tracked. A product scheme's test plan named "Full Validation" is \
      used when present. Local packages whose tests the product schemes run need no steps of their own; others are \
      named in a warning and tested separately. Warnings about files, projects or packages in the repository, including \
      its submodules, fail validation, unless the package target's own settings allow that group with \
      .treatWarning(_:as:). Warnings from fetched dependencies do not. Validation never modifies source; run agt format first. \
      Build products and logs are written to .build/agt; downloads use SwiftPM's and Xcode's standard caches. \
      Inside another sandbox, such as an agent's, SwiftPM's and Xcode's own sandboxes are turned off. \
      Discovery results, such as package descriptions and scheme destinations, are cached in .build/agt \
      until a package manifest, Xcode project, or scheme changes.
      """
  )

  /// Whether to validate the complete configured scope.
  @Flag(help: "Build and test the complete configured product, across its supported platforms.")
  var full = false

  /// Whether to run committed validation in the background.
  @Flag(help: "Run the selected committed validation scope in the background. Replaces a background run for this checkout.")
  var background = false

  /// Whether to report the background validation.
  @Flag(help: "Report the state of the background validation, and whether its result applies to the current working tree.")
  var status = false

  /// Whether to wait for the background validation.
  @Flag(help: "Wait for the background validation to finish and report it; fails unless it passed for the current working tree.")
  var wait = false

  /// Whether this process is a background validation started by `--background`.
  @Flag(help: .hidden)
  var backgroundWorker = false

  /// Target for the fast phase.
  @Option(help: "Run the fast phase for this target instead of the changes: build it and run the test targets that depend on it, or build the Xcode scheme of this name when no package defines it.")
  var target: String?

  /// Reuse applies only to committed inputs.
  @Flag(inversion: .prefixedNo, help: "Reuse matching recorded passes for committed steps. Disabled by default. --clean forces execution.")
  var reuse = false

  /// Whether to clear previous validation output.
  @Flag(name: [.customShort("c"), .long], help: "Remove validation's build products and logs in .build/agt before running checks.")
  var clean = false

  /// Package and container selection shared with preparation.
  @OptionGroup var selection: RepositorySelectionOptions

  /// Comma-separated build platforms.
  @Option(help: ArgumentHelp("Platforms to build for: macOS, iOS, tvOS, watchOS, visionOS (default: those the product supports).", valueName: "csv"))
  var platforms: String?

  /// Comma-separated test platforms.
  @Option(help: ArgumentHelp("Platforms to test on (default: the build platforms).", valueName: "csv"))
  var testPlatforms: String?

  /// When to test packages in git submodules.
  @Option(help: "When to test packages in git submodules: changed, when the branch moved the submodule's commit since main; always; or never (default: changed).")
  var testSubmodules: TestSubmodules?

  /// Whether to list the steps instead of running them.
  @Flag(help: "List the steps validation would run, with their commands, without running them. Waits for an active preparation or validation to finish.")
  var plan = false

  /// Terminal output options.
  @OptionGroup var output: OutputOptions

  /// Executes validation in the working tree holding the current directory.
  mutating func run() async throws {
    let repoPath = try GitQuery.currentWorkingTreeRoot()
    if backgroundWorker {
      guard let value = ProcessInfo.processInfo.environment[BackgroundLauncher.snapshotVariable],
        let data = Data(base64Encoded: value)
      else {
        throw ToolError("Background validation requires a pinned request.")
      }
      let request = try JSONDecoder().decode(ValidationSnapshot.self, from: data)
      var settings = request.config
      settings.backgroundWorker = true
      try ValidationTool(config: settings, repoPath: repoPath).run(workerSnapshot: request)
      return
    }
    let file = try await status || wait ? ValidateFileSettings() : ProjectConfiguration.load(repoPath: repoPath).validate
    try ValidationTool(config: config(repoPath: repoPath, file: file), repoPath: repoPath).run()
  }

  /// Resolves the parsed options, over the project's configuration file settings, into validation settings.
  func config(repoPath: String, file: ValidateFileSettings = ValidateFileSettings()) throws -> ValidationConfig {
    var resolved = try selection.configuration(
      file: file, outputMode: output.mode, planOnly: plan,
      platforms: platforms, testPlatforms: testPlatforms, testSubmodules: testSubmodules
    )
    resolved.reuse = reuse && !clean && target == nil
    resolved.clean = clean
    resolved.full = full
    resolved.background = background
    resolved.status = status
    resolved.wait = wait
    resolved.backgroundWorker = backgroundWorker
    resolved.target = target
    return resolved
  }
}
