// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Builds a single scheme using the live checkout's lock and DerivedData. Committed validation
/// runs in another checkout and never shares these products.
struct ProductOptions: ParsableArguments {
  /// Explicit scheme, otherwise use a single configured scheme or the repository name.
  @Option(help: "Product scheme.") var scheme: String?

  /// Optional workspace relative to the repository.
  @Option(help: "Workspace path.") var workspace: String?

  /// Explicit project selection takes precedence over automatic workspace discovery.
  @Option(help: "Project path.") var project: String?

  /// Requested Xcode build configuration.
  @Option(help: "Xcode configuration.") var configuration = "Debug"

  /// A simulator implies iOS when the platform is omitted.
  @Option(help: "Platform, defaulting to macOS or iOS with --simulator.") var platform: String?

  /// A specific simulator avoids launching into an unrelated booted device.
  @Option(help: "Booted iOS simulator UDID. Required for iOS run.") var simulator: String?

  /// Uses a generic destination for builds unless a simulator is explicitly selected.
  func destination(launch: Bool) throws -> String {
    let name = platform ?? (simulator == nil ? "macOS" : "iOS")
    guard let selected = ApplePlatform(name: name) else { throw ToolError("Unknown platform: \(name)") }
    if let simulator {
      guard selected == .iOS, UUID(uuidString: simulator) != nil else { throw ToolError("Use --simulator with an iOS simulator UDID.") }
      return "platform=iOS Simulator,id=\(simulator)"
    }
    guard !launch || selected == .macOS else { throw ToolError("Run supports macOS or iOS with --simulator <UDID>.") }
    return selected.buildDestination
  }

  /// Resolves the requested container without silently building a different product.
  func container(in root: String) throws -> [String] {
    guard workspace == nil || project == nil else { throw ToolError("Choose either --workspace or --project.") }
    if project == nil, let path = ValidationDiscovery.workspace(override: workspace, repoPath: root) { return ["-workspace", path] }
    if workspace == nil, let path = ValidationDiscovery.project(override: project, repoPath: root) { return ["-project", path] }
    if workspace != nil || project != nil { throw ToolError("Cannot find the requested Xcode workspace or project.") }
    throw ToolError(
      "There is no Xcode workspace or project in \(root), and this command builds only their products. Pass --workspace or --project if it is in a subfolder. For a Swift package, use `swift run`, or `agt validate --target <target>` to build and test a target."
    )
  }

  /// Uses the same settings for the build and product lookup, then launches only a successful build.
  func build(launchArguments: [String]?) async throws {
    let root = try GitQuery.currentWorkingTreeRoot()
    let destination = try destination(launch: launchArguments != nil)
    let container = try container(in: root)
    let schemes = try await ProjectConfiguration.load(repoPath: root).validate.schemes ?? []
    guard scheme != nil || schemes.count <= 1 else { throw ToolError("Choose one configured scheme with --scheme.") }
    let selected = scheme ?? schemes.first ?? ValidationDiscovery.repoName(root)
    let lock = try RepositoryOperationLock(repoPath: root, operation: "product build", wait: false)
    defer { withExtendedLifetime(lock) {} }
    let paths = try ValidationPaths.prepare(repoPath: root, clean: false)
    let runner = StepRunner(repoPath: root, outputMode: .filtered)
    let sandbox = try EnclosingSandbox.detect(using: runner.process)
    // Validation reuses these products, so it needs to know about any warnings that this build prints.
    runner.warnings = WarningGate(paths: paths, process: runner.process, disableSandbox: sandbox.isNested, failsSteps: false)
    /// Returns the command that builds the scheme, signed when the product can run here or in a simulator.
    func command(quiet: Bool) -> [String] {
      ValidationPlan.xcodebuildArguments(
        container: container,
        scheme: selected,
        configuration: configuration,
        destination: destination,
        action: "build",
        signed: !destination.hasPrefix("generic/") || destination == ApplePlatform.macOS.buildDestination,
        paths: paths,
        sandbox: sandbox,
        quiet: quiet
      )
    }
    let settings = try runner.process.capture(command(quiet: false) + ["-showBuildSettings", "-json"])
    guard settings.status == 0 else { throw ToolError("Cannot read build settings for \(selected): \(settings.stderr)") }
    let product = try BuiltProduct(settings: settings.stdout, scheme: selected, launching: launchArguments != nil)
    let commands = try launchArguments.map { try product.launchCommands(simulator: simulator, arguments: $0) } ?? []
    try runner.run(title: "Build \(selected)", summary: "build \(selected)", arguments: command(quiet: true), logPath: paths.logPath("build-product"))
    guard FileManager.default.fileExists(atPath: product.path) else { throw ToolError("Missing build product at \(product.path).") }
    for arguments in commands {
      let result = try runner.process.capture(arguments)
      guard result.status == 0 else { throw ToolError("Cannot launch \(product.path): \(result.stderr)") }
      if !result.stdout.isEmpty { print(result.stdout, terminator: "") }
    }
    print(product.path)
  }
}
