import Foundation

/// Judges the warnings of each step that builds our code, and remembers when the build products could be hiding some.
///
/// A compiler reports a warning only when it compiles the file. A later build that reuses the result says nothing, so it
/// would look clean. The gate keeps a record beside the products of whether every build that made them finished and was
/// free of warnings that need fixing. Steps call `stepWillStart` and `stepDidFinish` around each command.
struct WarningGate {
  /// Locations of the build products and of the record about them.
  let paths: ValidationPaths

  /// Decides which warnings are about our own code.
  let check: WarningCheck

  /// Whether warnings in our own code fail the step. Building a product to run it only records them.
  let failsSteps: Bool

  /// Notes that a command is about to add to the build products.
  ///
  /// Reusing products that could hide a warning would defeat a step that fails on them, so those products are discarded
  /// first. Returns whether they were.
  func stepWillStart() throws -> Bool {
    let areTrusted = paths.productRecord == .checked
    if areTrusted || failsSteps {
      if !areTrusted { try paths.discardProducts() }
      try paths.save(.building)
    } else {
      try paths.save(.untrusted)
    }
    return failsSteps && !areTrusted
  }

  /// Reviews a finished command's output, and records whether the build products can still be trusted.
  ///
  /// A command that failed or was interrupted has still printed the warnings of every file it compiled.
  func stepDidFinish(output: String) throws -> WarningReview {
    let review = try check.review(output)
    if !review.failures.isEmpty {
      try paths.save(.untrusted)
    } else if paths.productRecord == .building {
      try paths.save(.checked)
    }
    return review
  }
}

extension WarningGate {
  /// Creates a gate that asks SwiftPM, through `process`, which warnings the checkout's packages allow.
  init(paths: ValidationPaths, process: ValidationProcess, disableSandbox: Bool, failsSteps: Bool) {
    let check = WarningCheck(repoPath: paths.repoPath) { packageDir in
      // Read afresh, since the discovery cache does not notice new source files.
      func read(_ arguments: [String]) throws -> Data {
        let command = ValidationTool.swiftPMArguments(["package"], packageDir: packageDir, paths: paths, disableSandbox: disableSandbox)
        let result = try process.capture(command + arguments)
        guard result.status == 0 else { throw ToolError("Failed to read the settings of the Swift package at \(packageDir):\n\(result.stderr)") }
        return Data(result.stdout.utf8)
      }
      return try WarningException.all(manifest: read(["dump-package"]), description: read(["describe", "--type", "json"]), packageDir: packageDir)
    }
    self.init(paths: paths, check: check, failsSteps: failsSteps)
  }
}
