// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// A warning from a build that says which file, target or package it is about.
struct BuildWarning: Hashable {
  /// The file, target or package at fault.
  let subject: Subject
  /// The explanation, without the diagnostic group.
  let message: String
  /// The compiler's name for this kind of warning, such as `DeprecatedDeclaration`, when it gives one.
  let group: String?

  /// Returns each distinct warning in build output, in order.
  ///
  /// Warnings that name no file, target or package, such as the linker's, are left out. So is text that a running test
  /// prints, which can contain `warning:` without being a diagnostic.
  static func all(in output: String) -> [BuildWarning] {
    var seen: Set<BuildWarning> = []
    return ValidationOutput.plainText(output)
      .split(whereSeparator: \.isNewline)
      .filter { $0.contains("warning: ") }
      .compactMap { BuildWarning(line: $0) }
      .filter { seen.insert($0).inserted }
  }

  /// Reads a warning from one line of plain output, or returns `nil` when the line is something else.
  private init?(line: Substring) {
    if let match = line.wholeMatch(of: /(\/.+?)((?::\d+){0,2}): warning: (.+?)(?: \[#(\w+)\])?/) {
      self.init(subject: .file(String(match.1), position: String(match.2)), message: String(match.3), group: match.4.map(String.init))
    } else if let match = line.wholeMatch(of: /warning: (.+) \(in target '([^']+)' from project '([^']+)'\)/) {
      self.init(subject: .target(String(match.2), project: String(match.3)), message: String(match.1), group: nil)
    } else if let match = line.wholeMatch(of: /warning: '([^']+)': (.+)/) {
      self.init(subject: .package(String(match.1)), message: String(match.2), group: nil)
    } else {
      return nil
    }
  }

  /// Creates a warning from its parts.
  init(subject: Subject, message: String, group: String?) {
    self.subject = subject
    self.message = message
    self.group = group
  }
}

extension BuildWarning {
  /// What a warning is about.
  enum Subject: Hashable {
    /// A file, by absolute path, with its line and column written as `:2:24` when the warning gives them.
    case file(String, position: String)
    /// A target's settings in an Xcode project, or in a package that Xcode built.
    case target(String, project: String)
    /// A Swift package, by SwiftPM's identity for it.
    case package(String)
  }
}
