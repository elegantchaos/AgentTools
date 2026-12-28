// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import AVFoundation
import ArgumentParser
import Foundation

/// Records the selected simulator for a fixed interval starting at its first frame.
struct RecordCommand: AsyncParsableCommand {
  /// CLI metadata.
  static let configuration = CommandConfiguration(commandName: "record", abstract: "Record a named scenario on a booted simulator.")

  /// Descriptive file name without a path or extension.
  @Argument(help: "Name for the clip, using letters, numbers, spaces, hyphens or underscores.") var scenario: String

  /// A UDID avoids accidentally recording a different simulator.
  @Option(help: "UDID of a booted simulator, as listed by `xcrun simctl list devices booted`.") var simulator: String

  /// Recording time after simctl reports the first frame.
  @Option(help: "Recording time in seconds, up to 3600, measured from the first frame.") var seconds = 10

  /// Refuse path components and ambiguous device selectors.
  func validate() throws {
    guard UUID(uuidString: simulator) != nil else { throw ValidationError("Supply a booted simulator UDID.") }
    guard (1...3600).contains(seconds) else { throw ValidationError("Specify 1 to 3600 seconds.") }
    guard scenario.wholeMatch(of: /[\p{L}\p{N}][\p{L}\p{N}_ -]{0,99}/) != nil else {
      throw ValidationError("Name the scenario using letters, numbers, spaces, hyphens or underscores.")
    }
  }

  /// Stop the recorder when the command is told to stop, because it would otherwise keep recording on its own.
  mutating func run() async throws {
    let command = self
    try await TerminationSignals.cancelling { try await command.record() }
  }

  /// Write into a unique directory so a repeat never overwrites an earlier take.
  private func record() async throws {
    let root = URL(fileURLWithPath: try GitQuery.currentWorkingTreeRoot())
    let directory = root.appending(path: ".build/recordings/\(UUID().uuidString)")
    let movie = directory.appending(path: "\(scenario).mov")
    let files = FileManager.default
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    do {
      try await capture(to: movie, with: ["/usr/bin/xcrun", "simctl", "io", simulator, "recordVideo", "--codec=h264", movie.path])
      let asset = AVURLAsset(url: movie)
      guard try await asset.load(.isPlayable), try await asset.load(.duration).seconds > 0,
        try await !asset.loadTracks(withMediaType: .video).isEmpty
      else { throw ToolError("The recording did not produce a playable video.") }
      print(movie.path)
    } catch {
      try? files.removeItem(at: directory)
      throw error
    }
  }

  /// Runs `recorder`, an executable path and its arguments, for the chosen time.
  ///
  /// Send it SIGINT so it drains pending frames and closes the container before inspection.
  func capture(to movie: URL, with recorder: [String]) async throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: recorder[0])
    process.arguments = Array(recorder.dropFirst())
    let log = movie.deletingLastPathComponent().appending(path: "simctl.log")
    try Data().write(to: log)
    let handle = try FileHandle(forWritingTo: log)
    defer { try? handle.close() }
    process.standardError = handle
    let (exit, exited) = AsyncStream.makeStream(of: Never.self)
    process.terminationHandler = { _ in exited.finish() }
    try Task.checkCancellation()
    try process.run()
    // The wait must outlast cancellation, so it has its own task. `waitUntilExit` can hang here after the recorder has exited,
    // because this function may have moved to another thread since it started the process.
    let finished = Task { for await _ in exit {} }
    do {
      let deadline = ContinuousClock.now + .seconds(30)
      while true {
        let output = try String(contentsOf: log, encoding: .utf8)
        guard process.isRunning else { throw ToolError("Simulator recording stopped: \(output)") }
        if output.contains("Recording started") { break }
        guard ContinuousClock.now < deadline else { throw ToolError("Timed out waiting for the simulator's first frame: \(output)") }
        try await Task.sleep(for: .milliseconds(100))
      }
      print("Recording \(scenario) for \(seconds) seconds.")
      let end = ContinuousClock.now + .seconds(seconds)
      while ContinuousClock.now < end {
        guard process.isRunning else { throw ToolError("Recording ended early.") }
        try await Task.sleep(for: .milliseconds(100))
      }
    } catch {
      if process.isRunning { process.interrupt() }
      await finished.value
      throw error
    }
    if process.isRunning { process.interrupt() }
    await finished.value
    guard process.terminationStatus == 0 else { throw ToolError(try String(contentsOf: log, encoding: .utf8)) }
    try FileManager.default.removeItem(at: log)
  }
}
