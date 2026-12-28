// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// The folders `agt` keeps its own per-user files in, one `agt` folder under each XDG base directory.
///
/// Each kind comes from its XDG variable when that holds an absolute path, and otherwise from the XDG default under
/// the home directory. Callers append their own file names. Files that belong to other tools, or to a project, do not
/// go here.
enum UserDirectories {
  /// Settings: `$XDG_CONFIG_HOME/agt`, by default `~/.config/agt`.
  static func config(environment: [String: String], homeDirectory: URL) -> URL {
    directory(environment["XDG_CONFIG_HOME"], default: homeDirectory.appending(path: ".config", directoryHint: .isDirectory))
  }

  /// Persistent data under $XDG_DATA_HOME/agt or ~/.local/share/agt.
  static func data(environment: [String: String], homeDirectory: URL) -> URL {
    directory(environment["XDG_DATA_HOME"], default: homeDirectory.appending(path: ".local/share", directoryHint: .isDirectory))
  }

  /// State that outlives one command, such as logs: `$XDG_STATE_HOME/agt`, by default `~/.local/state/agt`.
  static func state(environment: [String: String], homeDirectory: URL) -> URL {
    directory(environment["XDG_STATE_HOME"], default: homeDirectory.appending(path: ".local/state", directoryHint: .isDirectory))
  }

  /// Returns the `agt` folder in the base directory `variable` names, or in `fallback` when it is unset, empty or
  /// relative, as the XDG base directory specification requires.
  private static func directory(_ variable: String?, default fallback: URL) -> URL {
    let base = variable.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil } ?? fallback
    return base.appending(path: "agt", directoryHint: .isDirectory)
  }
}
