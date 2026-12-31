// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Runs build and test steps for a Swift repository and reports a PASS/FAIL/SKIP summary.
///
/// Full validation discovers the repository's product and local packages, plans the builds and tests with
/// `ValidationPlan`, and runs the plan. Targeted validation builds and tests a single SwiftPM target.
final class ValidationTool {
  /// Validation settings.
  private let config: ValidationConfig
  /// Repository root that validation runs in.
  private let repoPath: String
  /// Pinned request when running in a managed checkout.
  private let snapshot: ValidationSnapshot?
  /// Runs and records validation steps.
  private let runner: StepRunner
  /// The sandbox validation runs in, detected when validation starts.
  private var sandbox = EnclosingSandbox(isNested: false)
  /// Discovery results saved between runs, loaded when validation starts.
  private var cache: DiscoveryCache?
  /// What the compiler said about each package manifest read so far, by the package's canonical directory.
  private var manifestOutput: [String: String] = [:]
  /// The paired checkout's saved passes, set for committed runs.
  private var passes: ValidationPassStore?
  /// Reasons already given for not reusing a saved pass, so that steps sharing one do not repeat it.
  private var reportedMismatches: Set<String> = []

  /// Set when change-scoped selection found nothing to build or test, so the run is not validation evidence.
  private(set) var foundNothingInScope = false

  /// Creates a tool that validates the repository at `repoPath`.
  init(config: ValidationConfig, repoPath: String, snapshot: ValidationSnapshot? = nil) {
    self.config = config
    self.repoPath = repoPath
    self.snapshot = snapshot
    self.runner = StepRunner(repoPath: repoPath, outputMode: config.outputMode, planOnly: config.planOnly)
  }

  /// Returns a `swift` command for a package that builds into validation's private build directory.
  ///
  /// `command` is the subcommand, such as `["build"]` or `["package"]`; its own arguments follow the result.
  static func swiftPMArguments(_ command: [String], packageDir: String, paths: ValidationPaths, disableSandbox: Bool) -> [String] {
    ["swift"] + command + [
      "--package-path", packageDir,
      "--scratch-path", paths.swiftPMScratchPath(forPackage: packageDir),
    ] + (disableSandbox ? ["--disable-sandbox"] : [])
  }

  /// Subprocess runner rooted at the repository.
  private var process: ValidationProcess { runner.process }

  /// Persistent checkout and state paired with this development worktree.
  private var checkout: ValidationCheckout { ValidationCheckout(source: process) }

  /// Background status stays outside the checkout being reset.
  private var backgroundStore: BackgroundStatusStore {
    BackgroundStatusStore(directory: checkout.lockPaths.backgroundDirectory)
  }

  /// Runs local targeted validation or dispatches a committed request to its paired checkout.
  func run(workerSnapshot: ValidationSnapshot? = nil) throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    guard FileManager.default.fileExists(atPath: "\(repoPath)/.git") else {
      throw ToolError("\(repoPath) is not the root of a git working tree.")
    }

    if config.status || config.wait {
      try reportBackground(waiting: config.wait)
    } else if let workerSnapshot {
      print(workerSnapshot.baselineReport)
      try runWorker(workerSnapshot)
    } else if config.target != nil {
      guard !config.full, !config.background else {
        throw ToolError("--target runs locally and cannot be combined with --full or --background.")
      }
      try validate()
    } else {
      try checkout.checkLocation()
      let request = try ValidationSnapshot(process: process, config: config)
      print(request.baselineReport)
      if config.planOnly {
        try validateSnapshot(request)
        return
      }
      // Admission covers only supersession and launch. A foreground run takes the checkout lock before releasing it,
      // so a later background request returns at once and its worker queues behind this run.
      let ownership: RepositoryOperationLock
      do {
        let admission = try admissionLock()
        defer { withExtendedLifetime(admission) {} }
        if BackgroundLauncher.supersede(store: backgroundStore) {
          print("Stopped the background validation that was running for this checkout.")
        }
        if config.background {
          let status = try BackgroundLauncher.start(repoPath: repoPath, snapshot: request, store: backgroundStore)
          print("Validation of \(request.commit) started in the background (process \(status.pid)).")
          print("Check it with `agt validate --status`, or wait with `agt validate --wait`. Output: \(backgroundStore.logPath)")
          return
        }
        ownership = try checkoutLock()
      }
      if try !validateSnapshot(request, holding: ownership) {
        print("Nothing was built or tested, so this is not validation evidence.")
      }
    }
  }

  /// Serialises background launch and supersession separately from checkout ownership.
  private func admissionLock() throws -> RepositoryOperationLock {
    try RepositoryOperationLock(repoPath: repoPath, operation: "validation admission", wait: true, paths: checkout.lockPaths, name: "admission")
  }

  /// Takes ownership of the paired checkout, waiting for the operation that holds it.
  private func checkoutLock() throws -> RepositoryOperationLock {
    try RepositoryOperationLock(
      repoPath: repoPath, operation: config.planOnly ? "validation planning" : "validation", background: config.backgroundWorker,
      wait: true, paths: checkout.lockPaths
    )
  }

  /// Resolves dependencies for targeted and full validation without building targets or starting simulators.
  func prepare() throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    guard FileManager.default.fileExists(atPath: "\(repoPath)/.git") else {
      throw ToolError("\(repoPath) is not the root of a git working tree.")
    }
    let lock = try RepositoryOperationLock(repoPath: repoPath, operation: config.planOnly ? "preparation planning" : "dependency preparation", wait: config.planOnly)
    defer { withExtendedLifetime(lock) {} }
    defer { runner.printSummary() }
    let paths = try ValidationPaths.prepare(repoPath: repoPath, clean: false)
    sandbox = try EnclosingSandbox.detect(using: process)
    print(config.planOnly ? "Planning dependency preparation; discovery may evaluate manifests and resolve Xcode packages." : "Preparing dependencies; no target builds or tests. Git metadata protection may require running `agt prepare` outside the sandbox with user approval.")
    let packages = ValidationDiscovery.packageDirectories(repoPath: repoPath, overrides: config.packageDirsOverride, recursive: config.recursivePackageDiscovery)
    let workspace = ValidationDiscovery.workspace(override: config.workspaceOverride, repoPath: repoPath)
    let project = ValidationDiscovery.project(override: config.projectOverride, repoPath: repoPath)
    let container = workspace.map { ["-workspace", $0] } ?? project.map { ["-project", $0] } ?? []
    guard !packages.isEmpty || !container.isEmpty else {
      print("No Swift packages or Xcode containers to prepare.")
      return
    }
    let discovered = try discoverProject(container: container, packageDirs: packages, paths: paths, preparing: true)
    for step in PreparationPlan.steps(for: discovered, config: config, paths: paths, sandbox: sandbox) {
      try runStep(step, paths: paths)
    }
    if !config.planOnly {
      if snapshot == nil {
        try preparePair()
      }
      print("Dependency preparation completed. Validation has not run.")
    }
  }

  /// Warm the isolated checkout only when the live checkout represents a reproducible commit.
  ///
  /// The caller asked for dependencies, not validation, so reasons that only stop validation are reported without failing.
  private func preparePair() throws {
    guard try ValidationSnapshot.currentCleanCommit(using: process) != nil else {
      print("Only live dependencies prepared. Commit changes and repeat preparation to warm the validation checkout.")
      return
    }
    let unpushed = try ValidationSnapshot.unpushedSubmodules(using: process)
    guard unpushed.isEmpty else {
      print("Only live dependencies prepared. To warm the validation checkout, push the committed changes in these submodules and repeat preparation: \(unpushed.joined(separator: ", ")).")
      return
    }
    var settings = config
    settings.full = true
    let request = try ValidationSnapshot(process: process, config: settings, fetchTimeout: nil)
    try checkout.checkLocation()
    let lock: RepositoryOperationLock
    do {
      lock = try RepositoryOperationLock(repoPath: repoPath, operation: "paired preparation", wait: false, paths: checkout.lockPaths)
    } catch let contention as RepositoryOperationLock.Contention {
      print("Only live dependencies prepared. The validation checkout is held by \(contention.holder) Validation prepares that checkout as it runs.")
      return
    }
    defer { withExtendedLifetime(lock) {} }
    try checkout.materialise(commit: request.commit)
    print("Preparing paired dependencies for `\(request.commit)`.")
    try ValidationTool(config: snapshotSettings(request), repoPath: checkout.path, snapshot: request).prepare()
  }

  /// Resolve development checkout options against the pinned tree for preparation and execution.
  private func snapshotSettings(_ request: ValidationSnapshot) throws -> ValidationConfig {
    var settings = request.config
    settings.workspaceOverride = try settings.workspaceOverride.map(checkout.snapshotPath)
    settings.projectOverride = try settings.projectOverride.map(checkout.snapshotPath)
    settings.packageDirsOverride = try settings.packageDirsOverride?.map(checkout.snapshotPath)
    // Without a baseline, no submodule can be shown to be unchanged, so test them all.
    if settings.full, settings.testSubmodules == .changed, request.baseline == nil {
      settings.testSubmodules = .always
    }
    return settings
  }

  /// Executes a pinned request while holding ownership of the paired checkout, taking it unless `held` is given.
  /// Returns `false` when the request had nothing in scope to build or test.
  @discardableResult
  private func validateSnapshot(_ request: ValidationSnapshot, holding held: RepositoryOperationLock? = nil) throws -> Bool {
    try checkout.checkLocation()
    let lock = try held ?? checkoutLock()
    defer { withExtendedLifetime(lock) {} }
    try checkNotSuperseded()
    try checkout.materialise(commit: request.commit)
    try checkNotSuperseded()
    let settings = try snapshotSettings(request)
    let tool = ValidationTool(config: settings, repoPath: checkout.path, snapshot: request)
    if !settings.planOnly {
      let inputs = try? ValidationPassStore.inputs(for: request, process: tool.process)
      if settings.reuse, inputs == nil { print("Toolchain identity unavailable. Running without reuse.") }
      tool.passes = ValidationPassStore(directory: URL(fileURLWithPath: checkout.directory).appending(path: "passes"), inputs: inputs, reuses: settings.reuse)
    }
    tool.runner.shouldStop = { [unowned self] in !self.ownsBackgroundStatus() }
    print("Validating commit \(request.commit) in \(checkout.path)")
    defer { runner.copySummary(from: tool.runner) }
    try tool.validate()
    return !tool.foundNothingInScope
  }

  /// Runs a pinned background request, recording its result if it still owns the status.
  private func runWorker(_ request: ValidationSnapshot) throws {
    setpgid(0, 0)
    signal(SIGHUP, SIG_IGN)
    // The launcher publishes the PID before the worker can write a result.
    let deadline = Date.now.addingTimeInterval(10)
    var published = backgroundStore.load()
    while published?.isOwned(byToken: workerToken) == true, published?.pid == 0, Date.now < deadline {
      usleep(20_000)
      published = backgroundStore.load()
    }
    guard var status = published, status.isOwned(byToken: workerToken), status.pid == getpid() else { return }
    do {
      status.state = try validateSnapshot(request) ? .passed : .empty
    } catch is Superseded {
      return
    } catch {
      print("Error: \(error)")
      status.state = .failed
    }
    guard ownsBackgroundStatus() else { return }
    status.finished = .now
    status.steps = runner.summaryLines
    try backgroundStore.save(status)
  }

  /// Runs one planned step. A step that fails because a newer validation interrupted it throws `Superseded`.
  private func runStep(_ step: PlannedStep, paths: ValidationPaths) throws {
    if let passes, let snapshot {
      if let reason = try passes.mismatch(for: step), reportedMismatches.insert(reason).inserted {
        print("Saved pass not reused. Changed since then: \(reason).")
      }
      let date = try passes.perform(step) {
        try executeStep(step, paths: paths)
        try checkNotSuperseded()
        return runner.lastStepPassedCleanly
      }
      if let date {
        runner.record("\(step.summary) from \(snapshot.commit) on \(date.ISO8601Format())", status: .reused)
      }
    } else {
      try executeStep(step, paths: paths)
    }
  }

  /// Executes a fresh command and preserves background cancellation semantics.
  private func executeStep(_ step: PlannedStep, paths: ValidationPaths) throws {
    do {
      try runner.run(
        title: step.title,
        summary: step.summary,
        arguments: step.arguments,
        workingDirectory: step.workingDirectory,
        logPath: paths.logPath(step.logName)
      )
    } catch {
      try checkNotSuperseded()
      throw error
    }
  }

  /// Thrown when a newer background validation has replaced this one.
  private struct Superseded: Error {}

  /// The token that identifies this process when it is a background worker.
  private var workerToken: String {
    ProcessInfo.processInfo.environment[BackgroundLauncher.tokenVariable] ?? ""
  }

  /// Returns `true` unless this process is a background worker that a newer validation has replaced or cancelled.
  private func ownsBackgroundStatus() -> Bool {
    if snapshot != nil { return runner.shouldStop?() != true }
    guard config.backgroundWorker else { return true }
    return backgroundStore.load()?.isOwned(byToken: workerToken) ?? false
  }

  /// Throws `Superseded` when a newer background validation has replaced this worker.
  private func checkNotSuperseded() throws {
    if !ownsBackgroundStatus() {
      throw Superseded()
    }
  }

  /// Reports the background validation, first waiting for it to finish when `waiting`. When waiting, fails unless it
  /// passed for the current working tree.
  private func reportBackground(waiting: Bool) throws {
    let store = backgroundStore
    guard var status = store.load() else {
      if waiting {
        throw ToolError("No background validation has run. Start one with `agt validate --background`, or run `agt validate`.")
      }
      print("No background validation has run.")
      return
    }
    while waiting, status.state == .running, BackgroundLauncher.isAlive(status.pid) {
      sleep(2)
      status = store.load() ?? status
    }
    if status.state == .running, !BackgroundLauncher.isAlive(status.pid) {
      status.state = .cancelled
    }

    let commit = try ValidationSnapshot.currentCleanCommit(using: process)
    print(status.headline(currentCommit: commit))
    print("Commit: \(status.commit)")
    for line in status.steps {
      print(line)
    }
    print("Output: \(store.logPath)")
    if waiting, let failure = status.waitFailure(currentCommit: commit, requireFull: config.full) {
      throw ToolError(failure)
    }
  }

  /// Runs the fast phase or full validation in this process, printing the summary whether or not it succeeds.
  private func validate() throws {
    let lock = try RepositoryOperationLock(repoPath: repoPath, operation: config.planOnly ? "validation planning" : "validation", background: config.backgroundWorker, wait: config.planOnly)
    defer { withExtendedLifetime(lock) {} }
    defer { runner.printSummary() }

    let paths = try ValidationPaths.prepare(repoPath: repoPath, clean: config.clean)
    sandbox = try EnclosingSandbox.detect(using: process)
    if sandbox.isNested {
      print("Running inside another sandbox; turning off SwiftPM's and Xcode's own sandboxes.")
    }
    let cache = try loadCache(paths: paths)
    self.cache = cache
    defer {
      try? cache.save()
      print("Discovery: \(cache.reused) cached, \(cache.computed) looked up.")
    }

    let packageDirs = ValidationDiscovery.packageDirectories(
      repoPath: repoPath,
      overrides: config.packageDirsOverride,
      recursive: config.recursivePackageDiscovery
    )
    let workspace = ValidationDiscovery.workspace(override: config.workspaceOverride, repoPath: repoPath)
    let project = ValidationDiscovery.project(override: config.projectOverride, repoPath: repoPath)

    if !config.planOnly {
      runner.warnings = WarningGate(paths: paths, process: process, disableSandbox: config.swiftPMDisableSandbox || sandbox.isNested, failsSteps: true)
    }

    let container = workspace.map { ["-workspace", $0] } ?? project.map { ["-project", $0] } ?? []
    if snapshot != nil, config.full {
      try ValidationDiscovery.checkLocalPackages(container: container, repoPath: repoPath)
    }
    if !config.full || config.target != nil {
      try runFast(container: container, packageDirs: packageDirs, paths: paths)
      return
    }

    let discovered = try discoverProject(container: container, packageDirs: packageDirs, paths: paths)
    for note in discovered.simulatorNotes {
      print(note)
    }
    for warning in discovered.coverageWarnings {
      print("Warning: \(warning)")
    }
    if config.planOnly {
      print("== Packages")
      let summaries = ValidationPlan.packageSummaries(
        for: discovered,
        testSubmodules: config.testSubmodules,
        excludedPackages: config.excludedPackages,
        repoPath: repoPath
      )
      for summary in summaries {
        print(summary)
      }
      print("== Steps")
    }
    try checkManifests(discovered.packages.map(\.directory), paths: paths)
    let steps = ValidationPlan.steps(
      for: discovered,
      testSubmodules: config.testSubmodules,
      excludedPackages: config.excludedPackages,
      paths: paths,
      sandbox: sandbox,
      disableSwiftPMSandbox: config.swiftPMDisableSandbox || sandbox.isNested,
      quiet: config.outputMode != .raw
    )
    let stepsToRun = try steps.filter { try passes?.reusableDate(for: $0) == nil }
    var pendingSimulators = config.planOnly ? [:] : startTestSimulators(project: discovered, steps: stepsToRun)
    for step in steps {
      try checkNotSuperseded()
      if step.skipped {
        runner.record(step.summary, status: .skip)
      } else {
        if step.arguments.last == "test",
          let platform = pendingSimulators.keys.first(where: { step.arguments.contains(discovered.testDestinations[$0] ?? "") }),
          let id = pendingSimulators.removeValue(forKey: platform)
        {
          waitForTestSimulator(id: id, platform: platform)
          try checkNotSuperseded()
        }
        try runStep(step, paths: paths)
      }
    }
  }

  /// Starts selected simulators while product builds run, then returns those that need a readiness check before testing.
  private func startTestSimulators(project: ValidationProject, steps: [PlannedStep]) -> [ApplePlatform: String] {
    var pending: [ApplePlatform: String] = [:]
    for platform in ApplePlatform.hostFirst(project.testPlatforms) where platform != .macOS {
      guard let destination = project.testDestinations[platform], let id = project.simulatorIDs[platform],
        steps.contains(where: { $0.arguments.last == "test" && $0.arguments.contains(destination) })
      else { continue }
      do {
        let result = try process.capture(["xcrun", "simctl", "boot", id])
        if result.status == 0 || result.stderr.contains("current state: Booted") {
          pending[platform] = id
        } else {
          print("Could not pre-boot \(platform.rawValue) simulator: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
      } catch {
        print("Could not pre-boot \(platform.rawValue) simulator: \(error)")
      }
    }
    return pending
  }

  /// Waits for a previously started simulator before its first test step; Xcode can still launch it if this fails.
  private func waitForTestSimulator(id: String, platform: ApplePlatform) {
    do {
      let result = try process.capture(["xcrun", "simctl", "bootstatus", id, "-b"])
      if result.status != 0 {
        print("Could not confirm \(platform.rawValue) simulator readiness: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
      }
    } catch {
      print("Could not confirm \(platform.rawValue) simulator readiness: \(error)")
    }
  }

  /// Discovers the product schemes, their platforms and tests, and the local packages of the root container.
  private func discoverProject(container: [String], packageDirs: [String], paths: ValidationPaths, preparing: Bool = false) throws -> ValidationProject {
    guard !container.isEmpty || FileManager.default.fileExists(atPath: "\(repoPath)/Package.swift") else {
      throw ToolError("No Xcode workspace or project, and no Package.swift, in \(repoPath).")
    }

    let swiftPMOnly = container.isEmpty && config.schemes.isEmpty && (config.platforms + config.testPlatforms).allSatisfy { $0 == .macOS }
    let schemes = try swiftPMOnly ? [] : listSchemes(container)
    let schemeFiles = ValidationDiscovery.fingerprintFiles(repoPath: repoPath).filter { $0.hasSuffix(".xcscheme") }
    func schemeFileHasTests(_ scheme: String) -> Bool {
      guard let file = schemeFiles.first(where: { URL(fileURLWithPath: $0).lastPathComponent == "\(scheme).xcscheme" }),
        let contents = try? String(contentsOfFile: "\(repoPath)/\(file)", encoding: .utf8)
      else { return false }
      return XcodeSchemes.hasTests(schemeFile: contents)
    }
    /// Returns the tests of the shared scheme named `scheme`, or `nil` when it has no scheme file.
    func schemeTests(named scheme: String) -> SchemeTests? {
      guard let file = schemeFiles.first(where: { URL(fileURLWithPath: $0).lastPathComponent == "\(scheme).xcscheme" }) else { return nil }
      return SchemeTests.read(schemeFile: "\(repoPath)/\(file)") { try? String(contentsOfFile: $0, encoding: .utf8) }
    }
    let workspaceMembers = Set(ValidationDiscovery.workspaceMemberPackages(container: container))
    let changedSubmodules = try changedSubmodulePaths()
    var packages: [LocalPackage] = []
    var descriptions: [String: SwiftPackageDescription] = [:]
    var unexamined: [String] = []
    var rootPackage: SwiftPackageDescription?
    /// Describes the package in `packageDir` and adds it to `packages`, recording a skipped step when it cannot be
    /// described.
    func examine(_ packageDir: String, submodule: String?, submoduleChanged: Bool) throws {
      let description: SwiftPackageDescription
      do {
        description = try describePackage(packageDir, paths: paths)
      } catch {
        if preparing || error is DependencyPermissionError { throw error }
        let reason = "\(error)".split(separator: "\n").dropFirst().first.map(String.init) ?? "\(error)"
        runner.record("test \(relativePath(packageDir)) (cannot describe package: \(reason.trimmingCharacters(in: .whitespaces)))", status: .skip)
        return
      }
      descriptions[packageDir] = description
      if submodule == nil, relativePath(packageDir).isEmpty {
        rootPackage = description
      }
      let testTargets = description.targets.filter { $0.type == "test" }.map(\.name)
      packages.append(
        LocalPackage(
          directory: packageDir,
          name: description.name,
          hasTests: description.hasTestTargets,
          scheme: LocalPackage.scheme(for: description, in: schemes).flatMap { scheme in
            ValidationDiscovery.isOpenedDirectly(packageDir: packageDir, container: container, repoPath: repoPath)
              || ValidationDiscovery.schemeTestsPackage(schemeTests(named: scheme), packageDir: packageDir, testTargets: testTargets, workspaceMembers: workspaceMembers) ? scheme : nil
          },
          submodule: submodule,
          submoduleChanged: submoduleChanged,
          testTargets: testTargets,
          platforms: description.declaredPlatforms
        )
      )
    }

    var unexaminedSubmodules: [String: String] = [:]
    for packageDir in packageDirs {
      let submodule = SubmoduleStatus.enclosingSubmodule(of: packageDir, repoPath: repoPath)
      let submoduleChanged = submodule.map(changedSubmodules.contains) ?? false
      if let submodule, config.testSubmodules == .never || (config.testSubmodules == .changed && !submoduleChanged) {
        unexamined.append(packageDir)
        unexaminedSubmodules[packageDir] = submodule
        continue
      }
      try examine(packageDir, submodule: submodule, submoduleChanged: submoduleChanged)
    }

    // Packages in submodules the policy does not test are still examined when the product uses them, so the coverage
    // check can report tests that no product scheme runs. They are not tested separately.
    let roots = (container.isEmpty ? [repoPath] : ValidationDiscovery.referencedPackages(container: container)).map(ValidationPaths.canonical)
    var product: Set<String> = []
    while true {
      let localDependencies = Dictionary(
        packages.map { package in
          (ValidationPaths.canonical(package.directory), descriptions[package.directory]?.localDependencyPaths.map(ValidationPaths.canonical) ?? [])
        },
        uniquingKeysWith: { first, _ in first }
      )
      product = ValidationDiscovery.productPackages(roots: roots, localDependencies: localDependencies)
      let reached = unexamined.filter { product.contains(ValidationPaths.canonical($0)) }
      guard !reached.isEmpty else { break }
      unexamined.removeAll { reached.contains($0) }
      for packageDir in reached {
        try examine(packageDir, submodule: unexaminedSubmodules[packageDir], submoduleChanged: false)
      }
    }
    for index in packages.indices {
      packages[index].inProduct = product.contains(ValidationPaths.canonical(packages[index].directory))
    }

    let productSchemes = try swiftPMOnly ? [] : self.productSchemes(container: container, schemes: schemes, rootPackage: rootPackage)
    let schemesWithTests = Set(productSchemes.filter(schemeFileHasTests))
    let productTests = Dictionary(uniqueKeysWithValues: schemesWithTests.compactMap { scheme in schemeTests(named: scheme).map { (scheme, $0) } })
    var testPlans = productTests.compactMapValues(\.testPlan)
    for scheme in packages.compactMap(\.scheme) where testPlans[scheme] == nil {
      testPlans[scheme] = schemeTests(named: scheme)?.testPlan
    }
    let coverage = TestCoverage.check(
      packages: packages,
      tested: ValidationPlan.testedPackages(packages, testSubmodules: config.testSubmodules, excluded: config.excludedPackages),
      excluded: config.excludedPackages,
      schemeTests: productTests,
      workspaceMembers: workspaceMembers,
      repoPath: repoPath
    )
    for index in packages.indices {
      packages[index].coveredBy = coverage.schemes[ValidationPaths.canonical(packages[index].directory)]
    }

    let buildPlatforms: [ApplePlatform]
    if !config.platforms.isEmpty {
      buildPlatforms = config.platforms
    } else if container.isEmpty {
      buildPlatforms = [.macOS]
    } else {
      var platforms: [ApplePlatform] = []
      for scheme in productSchemes {
        for platform in try supportedPlatforms(container: container, scheme: scheme, paths: paths) where !platforms.contains(platform) {
          platforms.append(platform)
        }
      }
      buildPlatforms = platforms
    }
    let testPlatforms = config.testPlatforms.isEmpty ? buildPlatforms : config.testPlatforms
    let needsSimulators = testPlatforms.contains { $0 != .macOS }
    let simulators = try needsSimulators && !preparing ? self.simulators(container: container, scheme: productSchemes[0], platforms: testPlatforms, paths: paths) : [:]
    let testDestinations = simulators.mapValues(\.destination).merging([.macOS: "platform=macOS"]) { current, _ in current }

    if needsSimulators {
      for index in packages.indices where packages[index].inProduct && packages[index].hasTests && packages[index].scheme == nil && packages[index].coveredBy == nil {
        guard testPlatforms.contains(where: { $0 != .macOS && packages[index].supports($0) }),
          let description = descriptions[packages[index].directory]
        else { continue }
        let packageSchemes = try listSchemes([], in: packages[index].directory)
        packages[index].packageScheme = LocalPackage.scheme(for: description, in: packageSchemes)
      }
    }

    return ValidationProject(
      container: container,
      productSchemes: productSchemes,
      schemesWithTests: schemesWithTests,
      buildPlatforms: buildPlatforms,
      testPlatforms: testPlatforms,
      testDestinations: testDestinations,
      simulatorIDs: simulators.mapValues(\.id),
      simulatorNotes: testPlatforms.compactMap { simulators[$0]?.note },
      packages: packages,
      unexaminedSubmodulePackages: unexamined,
      testPlans: testPlans,
      coverageWarnings: coverage.warnings
    )
  }

  /// Returns a directory's path relative to the repository, or an empty string for the repository itself.
  private func relativePath(_ directory: String) -> String {
    let repo = URL(fileURLWithPath: repoPath).standardizedFileURL.path
    let path = URL(fileURLWithPath: directory).standardizedFileURL.path
    return path == repo ? "" : path.hasPrefix("\(repo)/") ? String(path.dropFirst(repo.count + 1)) : path
  }

  /// Returns the configured product schemes, or by default the scheme named after the repository for an Xcode
  /// container, or the root package's scheme.
  private func productSchemes(container: [String], schemes: [String], rootPackage: SwiftPackageDescription?) throws -> [String] {
    let wanted: [String]
    if !config.schemes.isEmpty {
      wanted = config.schemes
    } else if !container.isEmpty {
      wanted = [ValidationDiscovery.repoName(repoPath)]
    } else if let rootPackage, let scheme = LocalPackage.scheme(for: rootPackage, in: schemes) {
      wanted = [scheme]
    } else {
      wanted = []
    }

    let missing = wanted.filter { !schemes.contains($0) }
    guard !wanted.isEmpty, missing.isEmpty else {
      let names = missing.isEmpty ? "No product scheme was found" : "No scheme named \(missing.joined(separator: ", "))"
      throw ToolError(
        "\(names). Set validate.schemes in .agt/config.json, or pass --schemes. Available schemes: \(schemes.joined(separator: ", "))."
      )
    }
    return wanted
  }

  /// Returns the repository-relative paths of uncommitted changes, including untracked files and changed submodules.
  private func changedPaths() throws -> [String] {
    let result = try process.capture(["git", "status", "--porcelain", "-z", "--untracked-files=all"])
    guard result.status == 0 else {
      throw ToolError("Failed to read git status:\n\(result.stderr)")
    }
    return SubmoduleStatus.changedPaths(fromPorcelainZ: result.stdout)
  }

  /// Returns the repository-relative paths of submodules that changed, when the submodule policy needs them. For a
  /// pinned commit these are the submodules whose commit moved since the baseline; otherwise those with local changes.
  private func changedSubmodulePaths() throws -> Set<String> {
    guard config.testSubmodules == .changed else { return [] }
    if let snapshot {
      return Set(try snapshot.changedPaths(using: process))
    }
    return Set(try changedPaths())
  }

  /// Runs the fast phase: builds what the uncommitted changes, or the named target, touched, and runs the tests that
  /// depend on it.
  private func runFast(container: [String], packageDirs: [String], paths: ValidationPaths) throws {
    let scope: FastScope
    var packages: [(directory: String, description: SwiftPackageDescription)] = []
    if let target = config.target {
      for packageDir in packageDirs {
        do {
          let description = try describePackage(packageDir, paths: paths)
          packages.append((packageDir, description))
        } catch let error as DependencyPermissionError {
          throw error
        } catch {
          // An unrelated package that cannot be described does not prevent locating the requested target.
        }
      }
      scope = FastScope(targets: [target], packages: packages)
    } else {
      guard let snapshot else { throw ToolError("Change-scoped validation requires a pinned request.") }
      let changed = try snapshot.changedPaths(using: process)
      let repo = ValidationPaths.canonical(repoPath)
      for packageDir in packageDirs {
        let path = ValidationPaths.canonical(packageDir)
        let relative = path == repo ? "" : path.hasPrefix("\(repo)/") ? String(path.dropFirst(repo.count + 1)) : path
        let touched = changed.contains { relative.isEmpty || $0 == relative || $0.hasPrefix("\(relative)/") || relative.hasPrefix("\($0)/") }
        if touched {
          packages.append((packageDir, try describePackage(packageDir, paths: paths)))
        }
      }
      scope = FastScope(changedFiles: changed, packages: packages, repoPath: repoPath)
    }

    if config.planOnly, !scope.assignments.isEmpty {
      print("== Changes")
      for assignment in scope.assignments {
        print(assignment)
      }
      print("== Steps")
    }
    guard !scope.isEmpty else {
      foundNothingInScope = true
      print(scope.assignments.isEmpty ? "No changes to validate." : "Nothing to build or test for these changes.")
      return
    }

    if snapshot != nil, !scope.productSources.isEmpty {
      try ValidationDiscovery.checkLocalPackages(container: container, repoPath: repoPath)
    }
    let schemes = scope.productSources.isEmpty && scope.unmatchedTargets.isEmpty || container.isEmpty ? [] : try listSchemes(container)
    let productSchemes = scope.productSources.isEmpty || container.isEmpty ? [] : try self.productSchemes(container: container, schemes: schemes, rootPackage: nil)
    var steps = ValidationPlan.fastSteps(
      for: scope,
      packages: packages,
      container: container,
      productSchemes: productSchemes,
      paths: paths,
      sandbox: sandbox,
      disableSwiftPMSandbox: config.swiftPMDisableSandbox || sandbox.isNested,
      quiet: config.outputMode != .raw
    )
    for name in scope.unmatchedTargets {
      guard !container.isEmpty, schemes.contains(name) else {
        throw ToolError(
          "Target '\(name)' was not found in the repository's Swift packages, and there is no Xcode scheme of that name. Provide --package-dirs, --workspace, or --project."
        )
      }
      let arguments = ValidationPlan.xcodebuildArguments(
        container: container,
        scheme: name,
        destination: ApplePlatform.macOS.buildDestination,
        action: "build",
        paths: paths,
        sandbox: sandbox,
        quiet: config.outputMode != .raw
      )
      steps.append(PlannedStep(title: "Build \(name) for macOS", summary: "build \(name) (macOS)", arguments: arguments, logName: "fast_build_\(name)_macOS"))
    }
    let usesProduct = !scope.productSources.isEmpty || !scope.unmatchedTargets.isEmpty
    let used = scope.wholePackages + (scope.builds + scope.tests).map(\.packageDirectory) + (usesProduct ? ValidationDiscovery.referencedPackages(container: container) : [])
    try checkManifests(used, paths: paths)
    for step in steps {
      try checkNotSuperseded()
      try runStep(step, paths: paths)
    }
  }

  /// Returns a `swift` command for a package, turning off SwiftPM's sandbox when requested or already sandboxed.
  private func swiftPMCommand(_ command: [String], packageDir: String, paths: ValidationPaths) -> [String] {
    Self.swiftPMArguments(command, packageDir: packageDir, paths: paths, disableSandbox: config.swiftPMDisableSandbox || sandbox.isNested)
  }

  /// Loads the discovery cache, keyed by the files discovery reads, the tool version, the selected Xcode, and the
  /// options that change what discovery finds.
  private func loadCache(paths: ValidationPaths) throws -> DiscoveryCache {
    let developerDir = try process.capture(["xcode-select", "--print-path"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    let inputs = [
      ToolVersion.current,
      ProcessInfo.processInfo.environment["DEVELOPER_DIR"] ?? developerDir,
      config.workspaceOverride ?? "",
      config.projectOverride ?? "",
      (config.packageDirsOverride ?? []).joined(separator: ","),
      String(config.recursivePackageDiscovery),
    ]
    return DiscoveryCache(
      path: "\(paths.root)/discovery.json",
      fingerprint: DiscoveryCache.fingerprint(
        root: repoPath, files: ValidationDiscovery.fingerprintFiles(repoPath: repoPath, overrides: config.packageDirsOverride), inputs: inputs
      )
    )
  }

  /// Returns the cached result for `key`, or computes it, caching it only when `isComplete` accepts it.
  private func discovered<T: Codable>(_ key: String, isComplete: (T) -> Bool = { _ in true }, compute: () throws -> T) throws -> T {
    guard let cache else { return try compute() }
    return try cache.value(key, isComplete: isComplete, compute: compute)
  }

  /// Returns the schemes of a workspace, project, or package, failing when `xcodebuild` cannot read it, so validation
  /// never skips it. An empty container means the package in `directory`, which defaults to the repository.
  private func listSchemes(_ container: [String], in directory: String? = nil) throws -> [String] {
    let location = directory ?? repoPath
    return try discovered("schemes \(location) \(container.joined(separator: " "))") {
      let process = directory.map { ValidationProcess(workingDirectory: $0) } ?? self.process
      let paths = ValidationPaths(repoPath: repoPath)
      let derivedData = directory.map { paths.packageDerivedDataPath(forPackage: $0) } ?? paths.derivedDataPath
      let result = try process.capture(["xcodebuild", "-list", "-json"] + container + ["-clonedSourcePackagesDirPath", "\(derivedData)/SourcePackages"] + XcodeDestinations.trustArguments + sandbox.xcodebuildDefaults)
      guard result.status == 0 else {
        let details = ValidationOutput.failureDiagnostics(result.stdout + "\n" + result.stderr).joined(separator: "\n")
        throw ToolError("xcodebuild cannot read \(container.last ?? location):\n\(details)")
      }
      return try XcodeSchemes.schemes(fromListJSON: result.stdout)
    }
  }

  /// Returns the platforms a scheme supports, from its build settings.
  private func supportedPlatforms(container: [String], scheme: String, paths: ValidationPaths) throws -> [ApplePlatform] {
    try discovered("platforms \(container.joined(separator: " ")) \(scheme)") {
      let result = try process.capture(XcodeDestinations.showBuildSettingsArguments(container: container, scheme: scheme, paths: paths, sandbox: sandbox))
      guard result.status == 0 else {
        let details = ValidationOutput.failureDiagnostics(result.stdout + "\n" + result.stderr).joined(separator: "\n")
        throw ToolError("Failed to read supported platforms for scheme '\(scheme)':\n\(details)")
      }
      let platforms = try XcodeDestinations.platforms(fromBuildSettingsJSON: result.stdout)
      guard !platforms.isEmpty else {
        throw ToolError("No supported platforms found for scheme '\(scheme)'. Set validate.platforms in .agt/config.json, or pass --platforms.")
      }
      return platforms
    }
  }

  /// Returns the simulator that runs tests on each simulator platform, choosing from those available to a scheme.
  ///
  /// The newest runtime is the newest installed one that the selected Xcode's simulator SDK can test.
  /// When a platform has no validation device for that runtime, one is created and the destinations are
  /// listed again. Cache entries must still name a dedicated device on the current runtime.
  private func simulators(container: [String], scheme: String, platforms: [ApplePlatform], paths: ValidationPaths) throws -> [ApplePlatform: SimulatorChoice] {
    let simulatorPlatforms = platforms.filter { $0 != .macOS }
    let hasAll = { (simulators: [ApplePlatform: SimulatorChoice]) in simulatorPlatforms.allSatisfy { simulators[$0] != nil } }
    let runtimes = try process.capture(["xcrun", "simctl", "list", "-j", "runtimes"])
    let sdkVersions = try simulatorSDKVersions(for: simulatorPlatforms)
    let newestOS = runtimes.status == 0 ? (try? ValidationSimulators.newestOS(runtimesJSON: runtimes.stdout, sdkVersions: sdkVersions)) ?? [:] : [:]
    let devices = try? process.capture(["xcrun", "simctl", "list", "-j", "devices"])
    let deviceNames = devices?.status == 0 ? try? ValidationSimulators.deviceNames(devicesJSON: devices?.stdout ?? "") : nil
    let isCurrent = { (simulators: [ApplePlatform: SimulatorChoice]) in
      simulatorPlatforms.allSatisfy { platform in
        guard let simulator = simulators[platform], simulator.isCurrentDevice, simulator.os == newestOS[platform] else { return false }
        return deviceNames?[simulator.id] == simulator.name
      }
    }
    return try discovered("simulators \(container.joined(separator: " ")) \(scheme)", isComplete: isCurrent) {
      func list() throws -> [ApplePlatform: SimulatorChoice] {
        var simulators: [ApplePlatform: SimulatorChoice] = [:]
        for _ in 1...2 where !hasAll(simulators) {
          let result = try process.capture(XcodeDestinations.showDestinationsArguments(container: container, scheme: scheme, paths: paths, sandbox: sandbox))
          guard result.status == 0 else {
            throw ToolError("Failed to list destinations for scheme '\(scheme)':\n\(result.stderr)")
          }
          simulators = XcodeDestinations.simulators(fromShowDestinations: result.stdout, newestOS: newestOS)
        }
        return simulators
      }

      let simulators = try list()
      let missing = ValidationSimulators.missingCurrentDevices(for: simulatorPlatforms, in: simulators)
      guard !missing.isEmpty, runtimes.status == 0 else { return simulators }
      var created = false
      for platform in missing {
        created = try createValidationDevice(for: platform, runtimesJSON: runtimes.stdout, sdkVersions: sdkVersions) || created
      }
      return created ? try list() : simulators
    }
  }

  /// Returns the version of the selected Xcode's simulator SDK for each of `platforms`, leaving out any it cannot
  /// report, so validation can choose a runtime compatible with the tools that drive it.
  private func simulatorSDKVersions(for platforms: [ApplePlatform]) throws -> [ApplePlatform: String] {
    var versions: [ApplePlatform: String] = [:]
    for platform in platforms {
      guard let sdk = platform.simulatorSDK else { continue }
      let result = try process.capture(["xcrun", "--sdk", sdk, "--show-sdk-version"])
      let version = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
      if result.status == 0, !version.isEmpty { versions[platform] = version }
    }
    return versions
  }

  /// Creates the validation device for `platform`'s newest compatible runtime, returning `true` on creation.
  private func createValidationDevice(for platform: ApplePlatform, runtimesJSON: String, sdkVersions: [ApplePlatform: String]) throws -> Bool {
    let devices = try process.capture(["xcrun", "simctl", "list", "-j", "devices"])
    guard devices.status == 0, let device = try? ValidationSimulators.newDevice(for: platform, runtimesJSON: runtimesJSON, devicesJSON: devices.stdout, sdkVersions: sdkVersions) else {
      return false
    }
    let result = try process.capture(device.arguments)
    guard result.status == 0 else {
      print("Could not create simulator \(device.name) (\(device.deviceTypeName), \(device.runtimeName)): \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
      return false
    }
    print("Created simulator \(device.name) (\(device.deviceTypeName), \(device.runtimeName)) for \(platform.rawValue) tests.")
    return true
  }

  /// Fails when the manifest of a package in `directories`, or of a package in this checkout that it depends on, has
  /// warnings. Leaving a package out of the ones to validate does not excuse its manifest.
  private func checkManifests(_ directories: [String], paths: ValidationPaths) throws {
    guard !config.planOnly else { return }
    var used: Set<String> = []
    var pending = directories.map(ValidationPaths.canonical)
    while let next = pending.popLast() {
      let isOurs = next == ValidationPaths.canonical(repoPath) || ValidationPaths.path(next, relativeTo: repoPath) != nil
      // A package that cannot be described has no warnings to give. The step that needs it reports what is wrong.
      guard isOurs, used.insert(next).inserted, let description = try? describePackage(next, paths: paths) else { continue }
      pending += description.localDependencyPaths.map(ValidationPaths.canonical)
    }
    let output = used.sorted().compactMap { manifestOutput[$0] }.joined(separator: "\n")
    try runner.checkWarnings(in: output, summary: "check package manifests", logPath: paths.logPath("manifests"))
  }

  /// Reads a package's targets and products with `swift package describe`, and notes what the compiler said about its
  /// manifest.
  ///
  /// SwiftPM caches compiled manifests for the whole user account, and would not repeat the warnings of one that any
  /// earlier command had read.
  private func describePackage(_ packageDir: String, paths: ValidationPaths) throws -> SwiftPackageDescription {
    let described = try discovered("describe \(packageDir)") {
      let result = try process.capture(swiftPMCommand(["package"], packageDir: packageDir, paths: paths) + ["--manifest-cache", "none", "describe", "--type", "json"])
      guard result.status == 0 else {
        let output = result.stdout + "\n" + result.stderr
        let details = ValidationOutput.failureDiagnostics(output).joined(separator: "\n")
        if !ValidationOutput.dependencyPreparationAdvice(output).isEmpty {
          throw DependencyPermissionError(description: "Failed to describe Swift package at \(packageDir):\n\(details)")
        }
        throw ToolError("Failed to describe Swift package at \(packageDir):\n\(details)")
      }
      return DescribedPackage(description: try JSONDecoder().decode(SwiftPackageDescription.self, from: Data(result.stdout.utf8)), manifestOutput: result.stderr)
    }
    manifestOutput[ValidationPaths.canonical(packageDir)] = described.manifestOutput
    return described.description
  }
}
