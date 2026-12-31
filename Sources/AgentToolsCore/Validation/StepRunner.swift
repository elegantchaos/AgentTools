// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Runs logged command steps, records PASS/FAIL/SKIP/STOP results, and prints the summary.
final class StepRunner {
  /// Subprocess runner rooted at the repository.
  let process: ValidationProcess
  /// Terminal output mode.
  private let outputMode: ValidateOutputMode
  /// Whether to list steps instead of running them.
  private let planOnly: Bool
  /// Steps recorded so far, in order.
  private var steps: [ValidationStepRecord] = []
  /// Commands listed so far in plan mode, in order.
  private(set) var plannedCommands: [[String]] = []
  /// Checked while a step runs; when it returns `true`, the step's command is interrupted.
  var shouldStop: (() -> Bool)?
  /// Judges the warnings of steps that build our code. Runners that only format, lint or resolve dependencies have none.
  var warnings: WarningGate?

  /// Creates a runner for commands in `repoPath`; with `planOnly`, steps are listed instead of run.
  init(repoPath: String, outputMode: ValidateOutputMode, planOnly: Bool = false) {
    self.process = ValidationProcess(workingDirectory: repoPath)
    self.outputMode = outputMode
    self.planOnly = planOnly
  }

  /// Runs one logged step, recording PASS or FAIL and throwing on failure. A command that succeeds still fails the step
  /// when `warnings` finds some in our own code. A step that fails after `shouldStop` asked it to stop is recorded as
  /// STOP instead.
  ///
  /// `display` replaces the arguments when echoing the command, for commands whose full argument list is too long to show.
  ///
  /// `workingDirectory` runs the command in a directory other than the repository.
  func run(title: String, summary: String, arguments: [String], display: [String]? = nil, workingDirectory: String? = nil, logPath: String) throws {
    let command = (display ?? arguments).joined(separator: " ")
    if planOnly {
      plannedCommands.append(arguments)
      print("\(plannedCommands.count). \(summary)")
      if let workingDirectory {
        print("   in \(workingDirectory)")
      }
      print("   + /usr/bin/env \(command)")
      return
    }

    print("== \(title)")
    print("+ /usr/bin/env \(command)")

    let process = workingDirectory.map { ValidationProcess(workingDirectory: $0) } ?? self.process
    if let workingDirectory {
      print("  in \(workingDirectory)")
    }
    if try warnings?.stepWillStart() == true {
      print("Building from scratch: earlier build products could hide warnings, which compilers do not repeat.")
    }
    let result = try process.runLogged(arguments, logPath: logPath, outputMode: outputMode, shouldStop: shouldStop)
    let review: WarningReview
    do {
      review = try warnings?.stepDidFinish(output: result.output) ?? WarningReview()
    } catch {
      print("Cannot tell whether this project allows the warnings: \(error)")
      guard result.status != 0 || warnings?.failsSteps != true else {
        print("log: \(logPath)")
        record(summary, status: .fail, warningsPresent: result.warningsPresent, logPath: logPath)
        throw error
      }
      review = WarningReview()
    }

    guard result.status == 0 else {
      if shouldStop?() == true {
        record(summary, status: .stopped, logPath: logPath)
        throw ToolError("Stopped because a newer validation replaced this one: /usr/bin/env \(command)")
      }
      if outputMode != .raw {
        for line in ValidationOutput.failureDiagnostics(result.output) {
          print(line)
        }
      } else {
        for line in ValidationOutput.dependencyPreparationAdvice(result.output) {
          print(line)
        }
      }
      print("log: \(logPath)")
      record(summary, status: .fail, warningsPresent: result.warningsPresent, logPath: logPath)
      throw ToolError("Command failed with exit code \(result.status): /usr/bin/env \(command)")
    }

    guard review.failures.isEmpty || warnings?.failsSteps != true else {
      throw failure(review, summary: summary, logPath: logPath)
    }

    for line in review.allowedLines {
      print(line)
    }
    record(summary, status: .pass, warningsPresent: result.warningsPresent, logPath: logPath)
    if result.warningsPresent || outputMode == .quiet {
      print("log: \(logPath)")
    }
  }

  /// Fails when output captured before the first step, such as from reading manifests, has warnings in our own code.
  ///
  /// Records a step only for a failure, and saves the output as its log.
  func checkWarnings(in output: String, summary: String, logPath: String) throws {
    guard let review = try warnings?.check.review(output), !review.failures.isEmpty else { return }
    try Data(output.utf8).write(to: URL(filePath: logPath))
    throw failure(review, summary: summary, logPath: logPath)
  }

  /// Lists the warnings to fix, records the step as failed because of them, and returns the error to throw.
  private func failure(_ review: WarningReview, summary: String, logPath: String) -> ToolError {
    for line in review.failureLines(relativeTo: process.workingDirectory) {
      print(line)
    }
    print("log: \(logPath)")
    record(summary, status: .fail, warningsPresent: true, logPath: logPath)
    let count = review.failures.count
    return ToolError("\(count) warning\(count == 1 ? "" : "s") in this project's own code, which must build without any.")
  }

  /// Records a step result and prints its status line.
  func record(_ summary: String, status: ValidationStepStatus, warningsPresent: Bool = false, logPath: String? = nil) {
    steps.append(ValidationStepRecord(summary: summary, status: status, warningsPresent: warningsPresent, logPath: logPath))

    var line = "\(status.rawValue) \(summary)"
    if warningsPresent {
      line += " [warnings]"
    }
    if status != .pass, let logPath {
      line += " (\(logPath))"
    }
    print(line)
  }

  /// Only a completed command without warnings may supply reusable evidence.
  var lastStepPassedCleanly: Bool {
    steps.last?.status == .pass && steps.last?.warningsPresent == false
  }

  /// Adopts the steps recorded by validation in a paired checkout.
  func copySummary(from runner: StepRunner) {
    steps = runner.steps
  }

  /// Prints every recorded step, with log paths for failures, or the number of planned steps.
  func printSummary() {
    if planOnly {
      print("== Plan: \(plannedCommands.count) step\(plannedCommands.count == 1 ? "" : "s")")
      return
    }
    guard !steps.isEmpty else { return }
    print("== Summary")
    for line in summaryLines {
      print(line)
    }
  }

  /// One line per recorded step, with log paths for failures.
  var summaryLines: [String] {
    steps.map { step in
      var line = "\(step.status.rawValue) \(step.summary)"
      if step.warningsPresent {
        line += " [warnings]"
      }
      if step.status == .fail, let logPath = step.logPath {
        line += " -> \(logPath)"
      }
      return line
    }
  }
}
