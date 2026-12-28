// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 28/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Dispatch
import Foundation

/// Turns the signals that stop a command into task cancellation, so the command can clean up before it exits.
///
/// Use it around work that owns something a dead process would leave behind, such as a child process that keeps running.
enum TerminationSignals {
  /// Ctrl-C, a request to terminate, and a closed terminal.
  static let handled = [SIGINT, SIGTERM, SIGHUP]

  /// Runs `operation`, cancelling it when a handled signal arrives.
  ///
  /// The operation finishes cleaning up before this throws `ExitCode` with the status a shell reports for that signal.
  /// Only one call can be active in a process, because signal handlers belong to the whole process.
  static func cancelling<Output: Sendable>(_ operation: @escaping @Sendable () async throws -> Output) async throws -> Output {
    let (received, continuation) = AsyncStream.makeStream(of: Int32.self)
    // An empty handler stops the default action. Ignoring the signals would do that too, but child processes inherit an ignored signal.
    let previous = handled.map { ($0, signal($0) { _ in }) }
    let sources = handled.map { number in
      let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
      source.setEventHandler { continuation.yield(number) }
      source.activate()
      return source
    }
    defer {
      for source in sources { source.cancel() }
      for (number, handler) in previous { signal(number, handler) }
    }

    return try await withThrowingTaskGroup(of: Output?.self) { group in
      defer { group.cancelAll() }
      group.addTask { try await operation() }
      group.addTask {
        for await number in received { throw ExitCode(128 + number) }
        return nil
      }
      while let finished = try await group.next() {
        if let finished { return finished }
      }
      throw CancellationError()
    }
  }
}
