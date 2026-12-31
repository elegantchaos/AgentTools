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
  /// Warnings that name no file, target or package, such as the linker's, are left out. So is everything after the first
  /// test starts: building has finished by then, and a test can print anything.
  static func all(in output: String) -> [BuildWarning] {
    let lines = ValidationOutput.plainText(output)
      .split(whereSeparator: \.isNewline)
      .prefix { $0.prefixMatch(of: /Testing started|Test Suite '|\S\s+Test run started\./) == nil }
    var seen: Set<BuildWarning> = []
    return lines.indices
      .filter { lines[$0].contains("warning:") }
      .compactMap { BuildWarning(macroLine: lines[$0], followedBy: lines[($0 + 1)...]) ?? BuildWarning(line: lines[$0]) }
      .filter { seen.insert($0).inserted }
  }

  /// Reads a warning about code that a macro wrote, or returns `nil` when the line is something else.
  ///
  /// The line names only the macro. Those after it lead back, through any macros between, to the file that used it.
  private init?(macroLine line: Substring, followedBy next: ArraySlice<Substring>) {
    guard let warning = line.wholeMatch(of: /(macro expansion .+?)((?::\d+){1,2}): warning: ?(.*?)(?: \[#(\w+)\])?/) else { return nil }
    let origin = next.prefix { $0.hasPrefix("`- ") }
      .lazy.compactMap { $0.wholeMatch(of: /`- (\/.+?)((?::\d+){1,2}): note: .*/) }.first
    self.init(
      subject: .file(String(origin?.1 ?? warning.1), position: String(origin?.2 ?? warning.2)),
      message: String(warning.3), group: warning.4.map(String.init)
    )
  }

  /// Reads a warning from one line of plain output, or returns `nil` when the line is something else.
  ///
  /// A relative path must have a line number, which tells it from the name of a tool or framework. SwiftPM puts the
  /// package's name before a warning about its manifest.
  private init?(line: Substring) {
    let file = /(?:warning: '[^']+': )?(\/.+?|(?!\d+:)[^\s:]+(?=:\d))((?::\d+){0,2}): warning: ?(.*?)(?: \[#(\w+)\])?/
    if let match = line.wholeMatch(of: file) {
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
    /// A file, with its line and column written as `:2:24` when the warning gives them. The path is absolute unless the
    /// source gave its own name, with `#sourceLocation`.
    case file(String, position: String)

    /// A target's settings in an Xcode project, or in a package that Xcode built.
    case target(String, project: String)

    /// A Swift package, by SwiftPM's identity for it.
    case package(String)
  }
}
