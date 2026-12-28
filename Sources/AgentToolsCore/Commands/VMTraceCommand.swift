// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Records an Instruments trace inside a running clone.
struct VMTraceCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(commandName: "trace", abstract: "Record a guest process and copy its Instruments trace to the host.")

  /// Guest selection.
  @OptionGroup var clone: VMCloneOptions

  /// Guest PID or process name.
  @Option(help: "Guest process name or PID.") var attach: String

  /// Instruments recording configuration.
  @Option(help: "Guest Instruments template.") var template = "Time Profiler"

  /// Duration in seconds.
  @Option(help: "Recording time in seconds.") var seconds = 10

  /// Destination on this Mac.
  @Argument(help: "New .trace bundle on the host.") var output: String

  /// Check inputs before contacting the clone.
  func validate() throws {
    guard seconds > 0, !attach.isEmpty, !template.isEmpty, output.hasSuffix(".trace") else {
      throw ValidationError("Supply a process, a template, a positive duration and a .trace destination.")
    }
  }

  /// Returns the non-interactive guest command.
  func recordArguments(path: String) -> [String] {
    ["xcrun", "xctrace", "record", "--template", template, "--attach", attach, "--time-limit", "\(seconds)s", "--output", path, "--no-prompt"]
  }

  /// Stage the bundle beside its destination so an interrupted transfer never publishes a partial trace.
  mutating func run() async throws {
    let files = FileManager.default
    let destination = URL(fileURLWithPath: output).standardizedFileURL
    guard !files.fileExists(atPath: destination.path) else { throw ToolError("Already exists: \(destination.path)") }
    let settings = try await VMSettings.load(directory: files.currentDirectoryPath)
    let guest = try clone.guest(tart: try Tart.current(settings: settings), settings: settings)
    let name = "agt-vm-\(UUID().uuidString)"
    let staging = destination.deletingLastPathComponent().appendingPathComponent(name)
    try files.createDirectory(at: staging, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: staging) }
    let path = "/tmp/\(name).trace"
    defer { _ = try? guest.capture(["rm", "-rf", path]) }
    let status = try guest.run(recordArguments(path: path))
    guard status == 0 else { throw ExitCode(status) }
    let staged = staging.appendingPathComponent("recording.trace")
    let copy = try VMGuest.capture(guest.copyArguments(from: path, to: staged.path, recursive: true))
    guard copy.status == 0 else { throw ToolError("Could not copy trace: \(copy.stderr)") }
    try files.moveItem(at: staged, to: destination)
    print(destination.path)
  }
}
