// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser
import Foundation

/// Reports whether the base image is behind the host, and what updates the guest has pending.
struct VMCheckCommand: AsyncParsableCommand {
  /// Command metadata.
  static let configuration = CommandConfiguration(
    commandName: "check",
    abstract: "Compare a clone's macOS and Xcode with this Mac's, and list the updates it has pending.",
    discussion: """
      Reports on the clone itself, which may come from an older base image than the one configured now. The \
      comparison is the one start makes; the list comes from softwareupdate --list in the guest, which needs the \
      network and can take a while, and downloads nothing.
      """
  )

  /// The clone to check.
  @OptionGroup var clone: VMCloneOptions

  /// Prints both machines' versions and any warnings, then the guest's pending updates.
  mutating func run() async throws {
    let settings = try await VMSettings.load()
    let tart = try Tart.current(settings: settings)
    let name = try clone.resolve(tart: tart, settings: settings, running: true)
    let guest = try clone.guest(tart: tart, settings: settings)
    let host = SoftwareVersions.host()
    let versions = try guest.softwareVersions()
    print("macOS: \(versions.macOS ?? "unknown") in \(name), \(host.macOS ?? "unknown") on this Mac.")
    print("Xcode: \(versions.xcode ?? "none") in \(name), \(host.xcode ?? "none") on this Mac.")
    let warnings = BaseImageCheck(subject: .clone(name), host: host, guest: versions).warnings
    for warning in warnings {
      print("Warning: \(warning)")
    }
    print("Pending updates in \(name):")
    // The guest's output goes straight to this process's, so send ours first.
    fflush(stdout)
    let status = try guest.run(["softwareupdate", "--list"])
    if status != 0 { throw ExitCode(status) }
  }
}
