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

  /// Swift allows `#warning("")`, and generated code can use `#sourceLocation` to name its template by a relative path.
  @Test(arguments: [
    ("/repo/A.swift:1:1: warning: ", BuildWarning(subject: .file("/repo/A.swift", position: ":1:1"), message: "", group: nil)),
    ("Mapped.template:3:21: warning: unused", BuildWarning(subject: .file("Mapped.template", position: ":3:21"), message: "unused", group: nil)),
  ])
  func unusualCompilerWarning(line: String, expected: BuildWarning) {
    #expect(BuildWarning.all(in: line + "\n") == [expected])
  }

  /// SwiftPM puts the package's name before a warning from compiling its manifest.
  @Test func manifestWarning() {
    let warnings = BuildWarning.all(in: "warning: 'kit': /repo/Package.swift:4:12: warning: 'old()' is deprecated [#DeprecatedDeclaration]")
    #expect(warnings == [BuildWarning(subject: .file("/repo/Package.swift", position: ":4:12"), message: "'old()' is deprecated", group: "DeprecatedDeclaration")])
  }

  /// A warning in code that a macro wrote names the macro. The file that used the macro follows, after any macros between.
  @Test(arguments: [
    "`- /repo/Model.swift:3:66: note: expanded code originates here",
    "`- macro expansion @Outer:1:2: note: expanded code originates here\n`- /repo/Model.swift:3:66: note: expanded code originates here",
  ])
  func macroWarningIsAboutTheFileThatUsedIt(origin: String) {
    let output = "macro expansion @ObservationTracked:2:20: warning: 'Old' is deprecated [#DeprecatedDeclaration]\n\(origin)\n3 | @Observable class Model {}\n"
    #expect(BuildWarning.all(in: output) == [BuildWarning(subject: .file("/repo/Model.swift", position: ":3:66"), message: "'Old' is deprecated", group: "DeprecatedDeclaration")])
  }

  /// Compiling finishes before the first test starts, and after that a test can print anything.
  @Test(arguments: ["Testing started", "Test Suite 'All tests' started at 2026-12-31 14:22:47.554.", "􀟈  Test run started.", "◇ Test run started."])
  func outputFromTestsIsIgnored(start: String) {
    let output = "/repo/T.swift:1:1: warning: real\nBuild complete! (5.77 secs)\n\(start)\n/repo/T.swift:2:1: warning: printed\n"
    #expect(BuildWarning.all(in: output).map(\.message) == ["real"])
  }

  /// Building for several platforms or architectures repeats each warning.
  @Test func repeatedWarningsCountOnce() {
    let first = "/repo/A.swift:1:1: warning: first"
    let second = "/repo/A.swift:2:1: warning: second"
    let messages = BuildWarning.all(in: [first, second, first].joined(separator: "\n")).map(\.message)
    #expect(messages == ["first", "second"])
  }
}
