// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests that warnings in our own code fail a step, and that reusing build products cannot hide them.
final class WarningGateTests {
  /// Checkout that the steps claim to build.
  private let repo: URL

  /// Validation's locations in the checkout, which start out empty.
  private let paths: ValidationPaths

  /// The summary of the last step run, which is kept even when the step throws.
  private var lastSummary: [String] = []

  /// Creates an empty checkout.
  init() throws {
    repo = FileManager.default.temporaryDirectory.appending(path: "AgentTools-Gate-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    paths = try ValidationPaths.prepare(repoPath: repo.path, clean: false)
  }

  /// Removes the checkout.
  deinit {
    try? FileManager.default.removeItem(at: repo)
  }

  /// A warning about a file in the checkout.
  private var ownWarning: String { "\(repo.path)/A.swift:1:1: warning: unused" }

  /// A file standing in for everything that earlier builds left behind.
  private var product: URL { URL(filePath: paths.debugProductsPath).appending(path: "product") }

  /// Whether the products of earlier builds are still there.
  private var productsAreKept: Bool { FileManager.default.fileExists(atPath: product.path) }

  /// Leaves a build product, as a build would.
  private func makeProduct() throws {
    try FileManager.default.createDirectory(at: product.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data().write(to: product)
  }

  /// Runs a step that prints one line, leaves a product and exits with `status`. Steps fail on warnings as they do in
  /// validation, or only take note of them as `agt build` does.
  private func runStep(printing line: String, status: Int = 0, failsSteps: Bool = true, exceptions: @escaping (String) throws -> [WarningException] = { _ in [] }) throws {
    let runner = StepRunner(repoPath: repo.path, outputMode: .quiet)
    runner.warnings = WarningGate(paths: paths, check: WarningCheck(repoPath: repo.path, exceptions: exceptions), failsSteps: failsSteps)
    defer { lastSummary = runner.summaryLines }
    // Echoing the line here would mark the run of these tests as having warnings.
    try runner.run(
      title: "Build", summary: "build", arguments: ["sh", "-c", "mkdir -p \"$1\"; touch \"$1/built\"; echo \"$0\"; exit \(status)", line, paths.debugProductsPath],
      display: ["build"], logPath: paths.logPath("build")
    )
  }

  /// A warning about our own code fails a command that succeeded.
  @Test func aWarningInOurCodeFailsTheStep() throws {
    #expect(throws: ToolError.self) { try runStep(printing: ownWarning) }
    #expect(lastSummary == ["FAIL build [warnings] -> \(paths.logPath("build"))"])
  }

  /// Dependencies are not ours to fix, and a test may print anything.
  @Test(arguments: ["/elsewhere/A.swift:1:1: warning: unused", "CoreData: warning: Migration was completed by another client"])
  func otherWarningsAreOnlyMarked(line: String) throws {
    try runStep(printing: line)
    #expect(lastSummary == ["PASS build [warnings]"])
    try makeProduct()
    try runStep(printing: "Build complete!")
    #expect(productsAreKept)
  }

  /// A second build of the same products prints nothing, whether the first one passed, failed or did not check. Another
  /// build that does not check changes nothing.
  @Test(arguments: [(0, true), (1, true), (0, false)])
  func productsBuiltWithWarningsAreDiscarded(status: Int, failsSteps: Bool) throws {
    // A failed step prints the lines around its first error, which must not include the warning.
    let output = status == 0 ? ownWarning : "\(ownWarning)\nCompiling\nerror: made up by a test"
    _ = try? runStep(printing: output, status: status, failsSteps: failsSteps)
    try makeProduct()

    try runStep(printing: "Build complete!", failsSteps: false)
    #expect(productsAreKept)
    try runStep(printing: "Build complete!")
    #expect(productsAreKept == false)

    try makeProduct()
    try runStep(printing: "Build complete!")
    #expect(productsAreKept)
  }

  /// A failure without warnings, such as a failing test, keeps the products, so that repeated runs stay quick.
  @Test func otherFailuresKeepTheProducts() throws {
    #expect(throws: ToolError.self) { try runStep(printing: "1 test failed", status: 1) }
    try makeProduct()
    try runStep(printing: "Build complete!")
    #expect(productsAreKept)
  }

  /// Nothing says what a killed build printed. The compiler can go on after `agt` dies, and its log can lack lines that
  /// were on their way, so even a log without warnings proves nothing.
  @Test func productsOfAKilledBuildAreDiscarded() throws {
    let gate = WarningGate(paths: paths, check: WarningCheck(repoPath: repo.path), failsSteps: true)
    _ = try gate.stepWillStart()
    try Data("Compiling".utf8).write(to: URL(filePath: paths.logPath("build")))
    try makeProduct()

    try runStep(printing: "Build complete!")
    #expect(productsAreKept == false)
  }

  /// An older version may have built these products and passed them with warnings.
  @Test func productsWithoutARecordAreDiscarded() throws {
    try FileManager.default.removeItem(atPath: paths.root)
    try makeProduct()
    _ = try ValidationPaths.prepare(repoPath: repo.path, clean: false)

    try runStep(printing: "Build complete!")
    #expect(productsAreKept == false)
  }

  /// A manifest that cannot be read leaves the warnings undecided. That fails the step, and the next one can recover.
  @Test func anUndecidedWarningFailsTheStep() throws {
    try Data().write(to: repo.appending(path: "Package.swift"))
    let grouped = ownWarning + " [#DeprecatedDeclaration]"
    #expect(throws: ToolError.self) { try runStep(printing: grouped, exceptions: { _ in throw ToolError("Broken manifest") }) }
    #expect(lastSummary == ["FAIL build [warnings] -> \(paths.logPath("build"))"])

    try runStep(printing: "Build complete!")
    #expect(lastSummary == ["PASS build"])
  }

  /// Manifests are read before any step runs, and their warnings fail the run in the same way.
  @Test func warningsFromBeforeTheFirstStepFailTheRun() throws {
    let runner = StepRunner(repoPath: repo.path, outputMode: .quiet)
    runner.warnings = WarningGate(paths: paths, check: WarningCheck(repoPath: repo.path), failsSteps: true)
    let log = paths.logPath("manifests")

    try runner.checkWarnings(in: "Compiling", summary: "manifests", logPath: log)
    #expect(runner.summaryLines.isEmpty)
    #expect(throws: ToolError.self) { try runner.checkWarnings(in: ownWarning, summary: "manifests", logPath: log) }
    #expect(runner.summaryLines == ["FAIL manifests [warnings] -> \(log)"])
    #expect(try String(contentsOfFile: log, encoding: .utf8) == ownWarning)
  }

  /// Someone may point a directory in the build folder elsewhere. What it points at is not ours to delete.
  @Test func discardingProductsLeavesLinkedDirectoriesAlone() throws {
    let owned = repo.appending(path: "Owned")
    let kept = owned.appending(path: "kept")
    try FileManager.default.createDirectory(at: owned, withIntermediateDirectories: true)
    try Data().write(to: kept)
    try FileManager.default.removeItem(atPath: paths.derivedDataPath)
    try FileManager.default.createSymbolicLink(atPath: paths.derivedDataPath, withDestinationPath: owned.path)

    try paths.discardProducts()

    #expect(FileManager.default.fileExists(atPath: kept.path))
    #expect(FileManager.default.fileExists(atPath: paths.derivedDataPath) == false)
  }

  /// The whole build folder can be a link too, and then nothing in it is known to be ours.
  @Test func aLinkedBuildFolderIsNotCleaned() throws {
    let owned = repo.appending(path: "Owned")
    try FileManager.default.moveItem(atPath: paths.root, toPath: owned.path)
    try FileManager.default.createSymbolicLink(atPath: paths.root, withDestinationPath: owned.path)
    try makeProduct()

    #expect(throws: ToolError.self) { try paths.discardProducts() }
    #expect(productsAreKept)
  }
}
