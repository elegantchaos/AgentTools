// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// The warnings in one step's output that concern this checkout's own code.
struct WarningReview: Equatable {
  /// Warnings that nothing excuses.
  var failures: [BuildWarning] = []
  /// How many warnings each exception allowed.
  var allowed: [WarningException: Int] = [:]

  /// The most failures listed in full. The log has the rest.
  private static let maximumFailureLines = 20

  /// One line for each failure, with paths shown relative to the checkout.
  func failureLines(relativeTo repoPath: String) -> [String] {
    let lines = failures.prefix(Self.maximumFailureLines).map { warning in
      let subject =
        switch warning.subject {
          case .file(let path, let position): (ValidationPaths.path(path, relativeTo: repoPath) ?? path) + position
          case .target(let target, let project): "target \(target) in \(project)"
          case .package(let identity): "package \(identity)"
        }
      return "\(subject): \(warning.message)" + (warning.group.map { " [\($0)]" } ?? "")
    }
    let hidden = failures.count - lines.count
    return ["Warnings to fix:"] + lines + (hidden > 0 ? ["and \(hidden) more, in the log"] : [])
  }

  /// One line for each exception that allowed a warning, so that the reason for it can be checked and reported.
  var allowedLines: [String] {
    allowed
      .map { "Allowed by \($0.key.target)'s settings: \($0.key.group) (\($0.value) warning\($0.value == 1 ? "" : "s"))" }
      .sorted()
  }
}
