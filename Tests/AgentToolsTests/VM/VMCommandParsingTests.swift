// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests the command-line shapes of the `agt vm` commands, and finding tart.
struct VMCommandParsingTests {
  /// `vm ui` keeps its own `--name` and passes everything from the subcommand on to the guest, options included.
  @Test func uiPassesArgumentsThrough() throws {
    let command = try VMUICommand.parse(["--name", "agt-x", "tree", "--app", "com.example.Bookish", "--depth", "3"])
    #expect(command.clone.name == "agt-x")
    #expect(command.arguments == ["tree", "--app", "com.example.Bookish", "--depth", "3"])
    #expect(try VMUICommand.parse(["screenshot", "a.png"]).clone.name == nil)
  }

  /// Repeated launch options override defaults and preserve empty values and embedded equals signs.
  @Test func launchEnvironment() throws {
    let command = try VMLaunchCommand.parse([
      "--env", "STORE=first", "--env", "STORE=local", "--env", "QUERY=a=b c", "--env", "EMPTY=", "Leaves.app",
      "--", "--env", "GUEST=argument",
    ])

    #expect(command.application == "Leaves.app")
    #expect(command.arguments == ["--env", "GUEST=argument"])
    #expect(
      try command.launchEnvironment(defaults: ["STORE": "cloud", "KEEP": "default"]) == [
        "STORE": "local", "QUERY": "a=b c", "EMPTY": "", "KEEP": "default",
      ])
  }

  /// Launch rejects malformed assignments without echoing their values.
  @Test(arguments: ["NAME", "=value", "BAD NAME=value", "NAME=value\0tail"])
  func invalidLaunchEnvironment(assignment: String) throws {
    let command = try VMLaunchCommand.parse(["--env", assignment, "Leaves.app"])
    #expect(throws: ToolError.self) { try command.launchEnvironment(defaults: [:]) }
  }

  /// The name `agt` keeps its own list of session variables under is refused, naming it, from configuration or options.
  @Test(arguments: [(["\(VMSessionEnvironment.namesVariable)=OTHER"], [:]), ([], [VMSessionEnvironment.namesVariable: "OTHER"])])
  func reservedLaunchEnvironment(assignments: [String], defaults: [String: String]) throws {
    let command = try VMLaunchCommand.parse(assignments.flatMap { ["--env", $0] } + ["Leaves.app"])
    let error = #expect(throws: ToolError.self) { try command.launchEnvironment(defaults: defaults) }
    #expect(error?.description.contains(VMSessionEnvironment.namesVariable) == true)
  }

  /// `vm start` boots headless with the configured share unless told otherwise.
  @Test func startDefaults() throws {
    let plain = try VMStartCommand.parse([])
    #expect(plain.name == nil)
    #expect(!plain.window)
    #expect(!plain.build)
    #expect(plain.share == nil)
    let custom = try VMStartCommand.parse(["--name", "agt-mine", "--window", "--build", "--scheme", "App", "--share", "/b"])
    #expect(custom.name == "agt-mine")
    #expect(custom.window && custom.build)
    #expect(custom.scheme == "App")
    #expect(custom.share == "/b")
  }

  /// tart is found on `PATH` first, then in the usual install locations, and its absence is a clear error.
  @Test func locatingTart() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "agt-tart-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let home = root.appending(path: "home")
    let app = home.appending(path: "Applications/tart.app/Contents/MacOS")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

    #expect(throws: ToolError.self) { try Tart.locate(environment: ["PATH": root.path], homeDirectory: home, rootDirectory: root, tartHome: nil) }

    let bundled = app.appending(path: "tart")
    try Data("#!/bin/sh\n".utf8).write(to: bundled)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundled.path)
    #expect(try Tart.locate(environment: [:], homeDirectory: home, rootDirectory: root, tartHome: nil).executable == bundled)

    let onPath = root.appending(path: "tart")
    try FileManager.default.copyItem(at: bundled, to: onPath)
    #expect(try Tart.locate(environment: ["PATH": root.path], homeDirectory: home, rootDirectory: root, tartHome: nil).executable == onPath)
  }

  /// A configured tart home must exist, so an unmounted volume is reported instead of tart creating a new home.
  @Test func locatingTartWithHome() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "agt-tart-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let tart = root.appending(path: "tart")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data("#!/bin/sh\n".utf8).write(to: tart)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tart.path)
    let missing = root.appending(path: "missing").path

    #expect(throws: ToolError.self) { try Tart.locate(environment: ["PATH": root.path], homeDirectory: root, rootDirectory: root, tartHome: missing) }
    #expect(try Tart.locate(environment: ["PATH": root.path], homeDirectory: root, rootDirectory: root, tartHome: root.path).home == root.path)
  }

  /// `vm check` acts on the only running clone unless given `--name`.
  @Test func checkOptions() throws {
    #expect(try VMCheckCommand.parse([]).clone.name == nil)
    #expect(try VMCheckCommand.parse(["--name", "agt-x"]).clone.name == "agt-x")
  }
}
