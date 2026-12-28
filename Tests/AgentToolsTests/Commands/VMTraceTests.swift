// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Testing

@testable import AgentToolsCore

/// Exercises guest trace recording without requiring a VM.
struct VMTraceTests {
  /// Preserve multi-word names and limit capture time.
  @Test func recording() throws {
    let args = ["vm", "trace", "--attach", "My App", "--template", "Time Profiler", "--seconds", "3", "result.trace"]
    let command = try #require(try AgentToolsCommand.parseAsRoot(args) as? VMTraceCommand)
    #expect(
      command.recordArguments(path: "/tmp/a.trace") == [
        "xcrun", "xctrace", "record", "--template", "Time Profiler", "--attach", "My App", "--time-limit", "3s", "--output", "/tmp/a.trace", "--no-prompt",
      ])
  }

  /// Reject bad host names and durations before connecting.
  @Test(arguments: [["--seconds", "0", "out.trace"], ["out.png"]])
  func invalid(options: [String]) {
    #expect(throws: (any Error).self) {
      _ = try AgentToolsCommand.parseAsRoot(["vm", "trace", "--attach", "Finder"] + options)
    }
  }
}
