// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Runs validation subprocesses through `/usr/bin/env` in the repository directory.
struct ValidationProcess {
  /// Directory that commands run in.
  let workingDirectory: String

  /// Runs a command to completion and captures its separate output streams, adding `environment` to the inherited one.
  /// `input`, when given, is the command's standard input. It is read from a temporary file rather than a pipe, so a
  /// command that exits without reading it cannot raise SIGPIPE here.
  ///
  /// `timeout`, when given, stops the command and everything it started once that long has passed, and throws `TimedOut`.
  func capture(_ arguments: [String], environment: [String: String] = [:], input: Data? = nil, timeout: Duration? = nil) throws -> CommandResult {
    let process = makeProcess(arguments)
    if !environment.isEmpty {
      process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
    }
    let inputURL = input.map { _ in FileManager.default.temporaryDirectory.appendingPathComponent("agt-input-\(UUID().uuidString)") }
    defer { inputURL.map { try? FileManager.default.removeItem(at: $0) } }
    if let input, let inputURL {
      try input.write(to: inputURL)
      process.standardInput = try FileHandle(forReadingFrom: inputURL)
    }
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe

    let started = ContinuousClock.now
    try process.run()
    // This call blocks its thread, so a task might never get one to run on. The watchdog has a thread of its own.
    let watchdog = timeout.map { limit in
      Thread { [pid = process.processIdentifier] in
        Thread.sleep(forTimeInterval: limit / .seconds(1))
        guard !Thread.current.isCancelled else { return }
        // Foundation makes each command lead its own process group. A child left running would hold the pipes open, and a
        // suspended one, such as `ssh` asking for a passphrase, acts on the first signal only once it is resumed.
        killpg(pid, SIGTERM)
        killpg(pid, SIGCONT)
      }
    }
    watchdog?.start()
    defer { watchdog?.cancel() }
    let stdout = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
    let stderr = stderrPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    if let timeout, process.terminationStatus != 0, started.duration(to: .now) >= timeout {
      throw TimedOut(limit: timeout)
    }

    return CommandResult(
      status: process.terminationStatus,
      stdout: String(decoding: stdout, as: UTF8.self),
      stderr: String(decoding: stderr, as: UTF8.self)
    )
  }

  /// Runs a command with merged output written to a log, streaming it to the terminal according to the output mode.
  ///
  /// While it runs, `shouldStop` is checked about twice a second; when it returns `true`, the command is interrupted
  /// as if by Control-C, so tools such as `xcodebuild` can stop cleanly, and terminated if it has not exited ten
  /// seconds later.
  func runLogged(_ arguments: [String], logPath: String, outputMode: ValidateOutputMode, shouldStop: (() -> Bool)? = nil) throws -> ValidationCommandResult {
    let process = makeProcess(arguments)
    let outputPipe = Pipe()
    process.standardOutput = outputPipe
    process.standardError = outputPipe

    let logURL = URL(fileURLWithPath: logPath)
    try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: logPath, contents: nil)
    let logHandle = try FileHandle(forWritingTo: logURL)
    defer { try? logHandle.close() }

    let readHandle = outputPipe.fileHandleForReading
    let group = DispatchGroup()
    group.enter()

    let state = ValidationStreamState()
    readHandle.readabilityHandler = { handle in
      let data = handle.availableData
      if data.isEmpty {
        if state.markEOF() {
          group.leave()
        }
        return
      }

      state.append(data, outputMode: outputMode)
      try? logHandle.write(contentsOf: data)

      switch outputMode {
        case .quiet:
          break
        case .raw:
          // Flush buffered `print` output first so raw chunks stay in order when stdout is a pipe.
          fflush(stdout)
          FileHandle.standardOutput.write(data)
        case .filtered:
          for line in state.drainFilteredLines() {
            print(line)
          }
      }
    }

    try process.run()
    var ticks = 0
    var interrupted: Date?
    while process.isRunning {
      usleep(100_000)
      ticks += 1
      if let interrupted {
        if Date.now.timeIntervalSince(interrupted) > 10 {
          process.terminate()
        }
      } else if ticks % 5 == 0, shouldStop?() == true {
        process.interrupt()
        interrupted = .now
      }
    }
    process.waitUntilExit()
    group.wait()
    readHandle.readabilityHandler = nil

    let output = state.outputString()
    if outputMode == .filtered, let trailing = state.flushTrailingFilteredLine() {
      print(trailing)
    }

    return ValidationCommandResult(
      status: process.terminationStatus,
      output: output,
      warningsPresent: ValidationOutput.containsWarnings(output)
    )
  }

  /// Creates a process for an `env`-resolved command in the working directory.
  private func makeProcess(_ arguments: [String]) -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
    return process
  }
}

extension ValidationProcess {
  /// Thrown when a command was stopped for taking longer than its caller allowed.
  struct TimedOut: Error, CustomStringConvertible {
    /// How long the command was allowed.
    let limit: Duration

    /// Says how long the command was given.
    var description: String { "timed out after \(limit.formatted(.units(allowed: [.seconds, .milliseconds], width: .wide)))" }
  }
}
