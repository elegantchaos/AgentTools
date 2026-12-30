// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Judges the warnings of each step that builds our code, and remembers when the build products could be hiding some.
///
/// A compiler reports a warning only when it compiles the file. A later build that reuses the result says nothing, so it
/// would look clean. The gate keeps a record beside the products of whether every build that made them was free of
/// warnings that need fixing. Validation calls `discardProductsHidingWarnings` before it starts. Steps call `stepWillStart` and `stepDidFinish` around each command.
struct WarningGate {
  /// Locations of the build products and of the record about them.
  let paths: ValidationPaths
  /// Decides which warnings are about our own code.
  let check: WarningCheck
  /// Whether warnings in our own code fail the step. Building a product to run it only records them.
  let failsSteps: Bool

  /// Whether reusing the build products could hide a warning.
  ///
  /// Products with no record count, since nothing says that their build was checked. A build that was killed is judged by
  /// the log it left.
  func productsMayHideWarnings() throws -> Bool {
    switch paths.productRecord {
      case .checked: false
      case .warned, nil: true
      case .building(let log): try !review(logPath: log).failures.isEmpty
    }
  }

  /// Discards the build products if reusing them could hide a warning, and returns whether it did.
  func discardProductsHidingWarnings() throws -> Bool {
    guard try productsMayHideWarnings() else { return false }
    try paths.discardProducts()
    try paths.save(.checked)
    return true
  }

  /// Notes that a command is about to add to the build products, writing its output to `logPath`.
  func stepWillStart(logPath: String) throws {
    try paths.save(productsMayHideWarnings() ? .warned : .building(log: logPath))
  }

  /// Reviews a finished command's output, and records whether the build products can still be trusted.
  func stepDidFinish(output: String) throws -> WarningReview {
    let review = try check.review(output)
    if !review.failures.isEmpty {
      try paths.save(.warned)
    } else if case .building = paths.productRecord {
      try paths.save(.checked)
    }
    return review
  }

  /// Reviews the output that a killed build left in its log. A build killed before it wrote anything leaves none.
  private func review(logPath: String) throws -> WarningReview {
    guard let log = FileManager.default.contents(atPath: logPath) else { return WarningReview() }
    return try check.review(String(decoding: log, as: UTF8.self))
  }
}
