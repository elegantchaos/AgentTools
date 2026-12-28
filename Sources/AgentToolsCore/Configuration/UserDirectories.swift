// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// The folders `agt` keeps its own per-user files in, one `agt` folder under each XDG base directory.
///
/// Each kind comes from its XDG variable when that holds an absolute path, and otherwise from the XDG default under
/// the home directory. Callers append their own file names. Files that belong to other tools, or to a project, do not
/// go in these folders. ``configBase(environment:homeDirectory:)`` is the exception to the `agt` folder: it is the
/// shared base directory itself, for finding where another tool keeps its settings.
enum UserDirectories {
  /// Settings: `$XDG_CONFIG_HOME/agt`, by default `~/.config/agt`.
  static func config(environment: [String: String], homeDirectory: URL) -> URL {
    configBase(environment: environment, homeDirectory: homeDirectory).appending(path: "agt", directoryHint: .isDirectory)
  }

  /// The XDG base directory for settings, which also holds other tools' folders: `$XDG_CONFIG_HOME`, by default
  /// `~/.config`.
  static func configBase(environment: [String: String], homeDirectory: URL) -> URL {
    base(environment["XDG_CONFIG_HOME"], default: homeDirectory.appending(path: ".config", directoryHint: .isDirectory))
  }

  /// Persistent data under $XDG_DATA_HOME/agt or ~/.local/share/agt.
  static func data(environment: [String: String], homeDirectory: URL) -> URL {
    directory(environment["XDG_DATA_HOME"], default: homeDirectory.appending(path: ".local/share", directoryHint: .isDirectory))
  }

  /// State that outlives one command, such as logs: `$XDG_STATE_HOME/agt`, by default `~/.local/state/agt`.
  static func state(environment: [String: String], homeDirectory: URL) -> URL {
    directory(environment["XDG_STATE_HOME"], default: homeDirectory.appending(path: ".local/state", directoryHint: .isDirectory))
  }

  /// Returns the `agt` folder in the base directory `variable` names, or in `fallback`.
  private static func directory(_ variable: String?, default fallback: URL) -> URL {
    base(variable, default: fallback).appending(path: "agt", directoryHint: .isDirectory)
  }

  /// Returns the base directory `variable` names, or `fallback` when it is unset, empty or relative, as the XDG base
  /// directory specification requires.
  private static func base(_ variable: String?, default fallback: URL) -> URL {
    variable.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil } ?? fallback
  }
}
