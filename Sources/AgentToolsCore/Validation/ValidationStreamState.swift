// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Thread-safe aggregation state for streamed validation output.
final class ValidationStreamState: @unchecked Sendable {
  /// Lock protecting the mutable buffers.
  private let lock = NSLock()
  /// Complete raw subprocess output.
  private var combinedData = Data()
  /// Terminal output waiting to form a complete line. Held as bytes, since a chunk can end partway through a character.
  private var bufferedTerminalData = Data()
  /// Whether the stream has completed.
  private var sawEOF = false

  /// Appends raw output to the combined buffer and, in filtered mode, the line buffer.
  func append(_ data: Data, outputMode: ValidateOutputMode) {
    lock.withLock {
      combinedData.append(data)
      if outputMode == .filtered { bufferedTerminalData.append(data) }
    }
  }

  /// Returns complete filtered lines accumulated since the last drain.
  func drainFilteredLines() -> [String] {
    lock.withLock {
      guard let end = bufferedTerminalData.lastIndex(of: UInt8(ascii: "\n")) else { return [] }
      let lines = String(decoding: bufferedTerminalData[..<end], as: UTF8.self).components(separatedBy: .newlines)
      bufferedTerminalData = Data(bufferedTerminalData[(end + 1)...])
      return lines.compactMap(ValidationOutput.filteredLine)
    }
  }

  /// Returns the final trailing filtered line after a stream completes.
  func flushTrailingFilteredLine() -> String? {
    lock.withLock {
      defer { bufferedTerminalData = Data() }
      return ValidationOutput.filteredLine(String(decoding: bufferedTerminalData, as: UTF8.self))
    }
  }

  /// Returns the full combined process output as a string, replacing any bytes that are not text.
  func outputString() -> String {
    lock.withLock { String(decoding: combinedData, as: UTF8.self) }
  }

  /// Marks the stream as complete, returning `true` only on the first EOF.
  func markEOF() -> Bool {
    lock.withLock {
      guard !sawEOF else { return false }
      sawEOF = true
      return true
    }
  }
}
