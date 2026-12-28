// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 26/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation
import Testing

@testable import AgentToolsCore

/// Exercises simulator selection and scenario naming without accessing a running device.
struct RecordCommandTests {
  /// A recording names its scenario, simulator and duration explicitly.
  @Test func acceptsScenario() throws {
    #expect(throws: Never.self) { try AgentToolsCommand.parseAsRoot(["record", "Open Shelf", "--simulator", UUID().uuidString, "--seconds", "3"]) }
  }

  /// Ambiguous devices, path traversal and zero duration must fail before recording.
  @Test(arguments: [["../Test", "--simulator", UUID().uuidString], ["Sample", "--simulator", "booted"], ["Sample", "--simulator", UUID().uuidString, "--seconds", "0"]])
  func rejectsInvalidSelection(_ arguments: [String]) throws {
    var command = try RecordCommand.parse(["Sample", "--simulator", UUID().uuidString])
    command.scenario = arguments[0]
    command.simulator = arguments[2]
    if arguments.count > 3 { command.seconds = 0 }
    #expect(throws: ValidationError.self) { try command.validate() }
  }

  /// A signal stops the recorder and waits for it to finish before the command exits.
  ///
  /// The stand-in recorder signals the command once it has started. It runs until it is interrupted or the test process has gone, for a minute
  /// at most, because other tests can hold up the interrupt for several seconds.
  /// Serialised because signal handlers belong to the whole process.
  @Test(.serialized, arguments: TerminationSignals.handled)
  func signalStopsRecorder(_ number: Int32) async throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appending(path: "agt-record-\(UUID().uuidString)")
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: directory) }
    let command = try RecordCommand.parse(["Sample", "--simulator", UUID().uuidString])
    let script = """
      trap 'sleep 0.2; touch "$0/stopped"; exit 0' INT
      echo "Recording started" >&2
      kill -\(number) $PPID
      for _ in $(seq 1200); do kill -0 $PPID 2>/dev/null || exit 1; sleep 0.05; done
      """
    await #expect(throws: ExitCode(128 + number)) {
      try await TerminationSignals.cancelling {
        try await command.capture(to: directory.appending(path: "Sample.mov"), with: ["/bin/sh", "-c", script, directory.path])
      }
    }
    #expect(files.fileExists(atPath: directory.appending(path: "stopped").path))
  }
}
