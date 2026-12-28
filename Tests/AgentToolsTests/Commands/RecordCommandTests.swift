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
}
