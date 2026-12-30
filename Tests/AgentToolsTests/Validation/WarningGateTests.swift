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

  /// A gate for the checkout, as validation uses it, or as `agt build` does when it does not fail steps.
  private func gate(failsSteps: Bool = true) -> WarningGate {
    WarningGate(paths: paths, check: WarningCheck(repoPath: repo.path, packageDirs: []), failsSteps: failsSteps)
  }

  /// Runs a step that prints one line and exits with `status`, returning the runner that recorded it.
  @discardableResult
  private func runStep(printing line: String, status: Int = 0, failsSteps: Bool = true) throws -> StepRunner {
    let runner = StepRunner(repoPath: repo.path, outputMode: .quiet)
    runner.warnings = gate(failsSteps: failsSteps)
    defer { lastSummary = runner.summaryLines }
    // Echoing the line here would mark the run of these tests as having warnings.
    try runner.run(
      title: "Build", summary: "build", arguments: ["sh", "-c", "echo \"$0\"; exit \(status)", line], display: ["build"], logPath: paths.logPath("build")
    )
    return runner
  }

  /// The summary of the last step run, which is kept even when the step throws.
  private var lastSummary: [String] = []

  /// A warning about a file in the checkout.
  private var ownWarning: String { "\(repo.path)/A.swift:1:1: warning: unused" }

  @Test func aWarningInOurCodeFailsTheStep() throws {
    #expect(throws: ToolError.self) { try runStep(printing: ownWarning) }
    #expect(lastSummary == ["FAIL build [warnings] -> \(paths.logPath("build"))"])
  }

  /// Dependencies are not ours to fix, and a test may print anything.
  @Test(arguments: ["/elsewhere/A.swift:1:1: warning: unused", "CoreData: warning: Migration was completed by another client"])
  func otherWarningsAreOnlyMarked(line: String) throws {
    try runStep(printing: line)
    #expect(lastSummary == ["PASS build [warnings]"])
    #expect(try gate().productsMayHideWarnings() == false)
  }

  /// A second build of the same products prints nothing, whether the first one passed, failed or did not check.
  @Test(arguments: [(0, true), (1, true), (0, false)])
  func productsBuiltWithWarningsAreNotTrusted(status: Int, failsSteps: Bool) throws {
    // A failed step prints the lines around its first error, which must not include the warning.
    let output = status == 0 ? ownWarning : "\(ownWarning)\nCompiling\nerror: made up by a test"
    _ = try? runStep(printing: output, status: status, failsSteps: failsSteps)
    #expect(try gate().productsMayHideWarnings())

    try runStep(printing: "Build complete!", failsSteps: false)
    #expect(try gate().productsMayHideWarnings())
  }

  /// A failure without warnings, such as a failing test, keeps the products, so that repeated runs stay quick.
  @Test func otherFailuresKeepTheProducts() throws {
    #expect(throws: ToolError.self) { try runStep(printing: "1 test failed", status: 1) }
    #expect(try gate().productsMayHideWarnings() == false)
  }

  /// Being killed leaves no result, so the log decides.
  @Test(arguments: [true, false])
  func aKilledBuildIsJudgedByItsLog(warned: Bool) throws {
    let log = paths.logPath("build")
    try gate().stepWillStart(logPath: log)
    try Data((warned ? ownWarning : "Compiling").utf8).write(to: URL(filePath: log))
    #expect(try gate().productsMayHideWarnings() == warned)
  }

  /// An older version may have built these products and not failed on their warnings.
  @Test func productsWithoutARecordAreNotTrusted() throws {
    try FileManager.default.removeItem(atPath: paths.root)
    try FileManager.default.createDirectory(atPath: paths.debugProductsPath, withIntermediateDirectories: true)
    _ = try ValidationPaths.prepare(repoPath: repo.path, clean: false)
    #expect(try gate().productsMayHideWarnings())

    _ = try ValidationPaths.prepare(repoPath: repo.path, clean: true)
    #expect(try gate().productsMayHideWarnings() == false)
  }

  /// Discarding the products is what earns their trust back.
  @Test func discardingProductsHidesNothing() throws {
    #expect(throws: ToolError.self) { try runStep(printing: ownWarning) }
    try FileManager.default.createDirectory(atPath: paths.debugProductsPath, withIntermediateDirectories: true)

    #expect(try gate().discardProductsHidingWarnings())
    #expect(FileManager.default.fileExists(atPath: paths.debugProductsPath) == false)
    #expect(try gate().discardProductsHidingWarnings() == false)
  }
}
