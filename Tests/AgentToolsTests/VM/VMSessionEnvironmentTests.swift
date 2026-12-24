// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests the shell commands that set a guest's session environment, run by a real shell against a stand-in
/// `launchctl` that keeps each variable in a file.
struct VMSessionEnvironmentTests {
  /// Values reach the session literally, whatever shell characters they hold.
  @Test func setsLiteralValues() throws {
    let session = try StubSession()
    defer { session.remove() }

    try session.apply(["QUERY": "it's $HOME=a", "EMPTY": "", "LINES": "one\ntwo"])

    #expect(try session.value("QUERY") == "it's $HOME=a")
    #expect(try session.value("EMPTY") == "")
    #expect(try session.value("LINES") == "one\ntwo")
  }

  /// A launch replaces the variables an earlier launch set, so none of its settings leak into the new one.
  @Test func replacesEarlierLaunch() throws {
    let session = try StubSession()
    defer { session.remove() }

    try session.apply(["DATABASE": "samples", "WELCOME": "never"])
    try session.apply(["STORE": "local", "WELCOME": "always"])

    #expect(try session.value("DATABASE") == nil)
    #expect(try session.value("STORE") == "local")
    #expect(try session.value("WELCOME") == "always")
  }

  /// A launch without variables clears an earlier launch's, and leaves variables `agt` did not set alone.
  @Test func clearsOnlyItsOwnVariables() throws {
    let session = try StubSession()
    defer { session.remove() }
    try session.set("OTHER", to: "kept")

    try session.apply(["DATABASE": "samples"])
    try session.apply([:])

    #expect(try session.names() == ["OTHER"])
  }

  /// A variable the session refuses fails the launch instead of opening the app without it.
  @Test func reportsFailure() throws {
    let session = try StubSession()
    defer { session.remove() }

    #expect(throws: StubSession.Failure.self) { try session.apply(["REFUSED": "value"]) }
  }
}

/// A desktop session's variables, kept as files that a stand-in `launchctl` reads and writes.
private struct StubSession {
  /// The folder holding the stand-in command and the variables.
  private let root: URL

  /// The folder with a file for each variable.
  private var variables: URL { root.appending(path: "variables") }

  /// Creates an empty session with its own `launchctl`, which refuses to set `REFUSED`.
  init() throws {
    root = URL.temporaryDirectory.appending(path: "vm-session-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: variables, withIntermediateDirectories: true)
    let launchctl = root.appending(path: "launchctl")
    let script = """
      #!/bin/sh
      cd "$(dirname "$0")/variables" || exit 1
      case "$1" in
        getenv) [ -f "$2" ] && cat "$2" ;;
        setenv) [ "$2" != REFUSED ] && printf %s "$3" > "$2" ;;
        unsetenv) rm -f "$2" ;;
        *) exit 64 ;;
      esac
      """
    try script.write(to: launchctl, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launchctl.path)
  }

  /// Runs the commands for a launch with `environment`, throwing when they fail.
  func apply(_ environment: [String: String]) throws {
    let process = Process()
    process.executableURL = URL(filePath: "/bin/sh")
    process.arguments = ["-c", VMSessionEnvironment(variables: environment).commands]
    process.environment = ["PATH": "\(root.path):/usr/bin:/bin"]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw Failure(status: process.terminationStatus) }
  }

  /// Sets a variable as something other than `agt` would.
  func set(_ name: String, to value: String) throws {
    try value.write(to: variables.appending(path: name), atomically: true, encoding: .utf8)
  }

  /// Returns a variable's value, or nil when it is unset.
  func value(_ name: String) throws -> String? {
    guard try names().contains(name) else { return nil }
    return try String(contentsOf: variables.appending(path: name), encoding: .utf8)
  }

  /// The names of the variables that are set.
  func names() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: variables.path)
  }

  /// Deletes the session's files.
  func remove() {
    try? FileManager.default.removeItem(at: root)
  }

  /// The commands exited with a failure status.
  struct Failure: Error {
    /// The shell's exit status.
    let status: Int32
  }
}
