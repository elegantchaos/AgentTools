// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 30/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Testing

@testable import AgentToolsCore

/// Tests how warnings are recognised in the output of the tools that validation runs.
struct BuildWarningTests {
  /// SwiftPM colours its output and links each group to its documentation, even when nothing is reading from a terminal.
  @Test func colouredSwiftPMWarning() {
    let output =
      "/repo/Lib.swift:2:24: \u{1B}[1;33mwarning: \u{1B}[1;39m'old()' is deprecated: use new() \u{1B}[0;0m"
      + "[#\u{1B}]8;;https://docs.swift.org/compiler/documentation/diagnostics/deprecated-declaration\u{1B}\\DeprecatedDeclaration\u{1B}]8;;\u{1B}\\]\n"

    #expect(
      BuildWarning.all(in: output) == [
        BuildWarning(subject: .file("/repo/Lib.swift", position: ":2:24"), message: "'old()' is deprecated: use new()", group: "DeprecatedDeclaration")
      ])
  }

  /// Tools give a location in different amounts of detail, or name a target or package instead.
  @Test(arguments: [
    ("/repo/Lib.swift:3:28: warning: never used [#NoUsage]", BuildWarning(subject: .file("/repo/Lib.swift", position: ":3:28"), message: "never used", group: "NoUsage")),
    ("/repo/My App/View.swift:3:28: warning: never used", BuildWarning(subject: .file("/repo/My App/View.swift", position: ":3:28"), message: "never used", group: nil)),
    ("/repo/Info.plist:7: warning: old key", BuildWarning(subject: .file("/repo/Info.plist", position: ":7"), message: "old key", group: nil)),
    ("/repo/App.xcodeproj: warning: old setting", BuildWarning(subject: .file("/repo/App.xcodeproj", position: ""), message: "old setting", group: nil)),
    ("warning: old setting (in target 'Tool' from project 'App')", BuildWarning(subject: .target("Tool", project: "App"), message: "old setting", group: nil)),
    ("warning: 'core': found 1 file(s) which are unhandled", BuildWarning(subject: .package("core"), message: "found 1 file(s) which are unhandled", group: nil)),
  ])
  func locatedWarning(line: String, expected: BuildWarning) {
    #expect(BuildWarning.all(in: "Compiling\n\(line)\nBuild complete!\n") == [expected])
  }

  /// These lines contain `warning:`, but do not report a warning about a file or package.
  @Test(arguments: [
    "  |                        `- warning: 'old()' is deprecated: use new() [#DeprecatedDeclaration]",
    "CoreData: warning: Migration was completed by another client",
    "ld: warning: object file was built for a newer macOS version",
    "2026-09-25 appintentsmetadataprocessor[1:2] warning: Metadata extraction skipped.",
    "◇ Test case passing 1 argument line → \"/repo/A.swift:1:1: warning: unused\" started.",
    "/repo/A.swift:1:1: error: no such module",
  ])
  func otherText(line: String) {
    #expect(BuildWarning.all(in: line).isEmpty)
  }

  /// Building for several platforms or architectures repeats each warning.
  @Test func repeatedWarningsCountOnce() {
    let first = "/repo/A.swift:1:1: warning: first"
    let second = "/repo/A.swift:2:1: warning: second"
    let messages = BuildWarning.all(in: [first, second, first].joined(separator: "\n")).map(\.message)
    #expect(messages == ["first", "second"])
  }
}
