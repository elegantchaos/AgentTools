// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 16/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Runs read-only Git commands in one checkout and returns their standard output unmodified, so NUL-separated
/// listings and file contents survive intact.
struct GitQuery {
  /// Checkout the commands run in.
  let workingDirectory: String

  /// Returns the command's output, or throws with Git's diagnostic when it fails.
  func output(_ arguments: [String]) throws -> String {
    let result = try run(arguments)
    guard result.status == 0 else {
      throw ToolError("Git query failed: \(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    return result.stdout
  }

  /// Returns the command's output, or `nil` when Git reports failure, for queries where failure is an answer.
  func outputIfSuccessful(_ arguments: [String]) throws -> String? {
    let result = try run(arguments)
    return result.status == 0 ? result.stdout : nil
  }

  /// Returns the top level of the working tree holding `workingDirectory`, or `nil` outside one.
  func workingTreeRoot() throws -> String? {
    try outputIfSuccessful(["rev-parse", "--show-toplevel"]).map(Self.line)
  }

  /// Returns a one-line result with only Git's line terminator removed, since a path can end in whitespace.
  static func line(_ output: String) -> String {
    output.hasSuffix("\n") ? String(output.dropLast()) : output
  }

  /// Returns the top level of the working tree holding the current directory, or throws outside one, so commands
  /// that act on a repository work from any of its subdirectories.
  static func currentWorkingTreeRoot() throws -> String {
    let directory = FileManager.default.currentDirectoryPath
    guard let root = try GitQuery(workingDirectory: directory).workingTreeRoot() else {
      throw ToolError("\(directory) is not in a git working tree.")
    }
    return root
  }

  /// Runs Git with pathspecs taken literally, so file names containing glob characters name only themselves.
  private func run(_ arguments: [String]) throws -> CommandResult {
    try ValidationProcess(workingDirectory: workingDirectory).capture(["git", "--literal-pathspecs"] + arguments)
  }
}
