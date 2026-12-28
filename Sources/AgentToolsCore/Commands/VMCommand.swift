// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import ArgumentParser

/// Parent command for running a macOS app in a throwaway tart clone and driving it from the host.
struct VMCommand: AsyncParsableCommand {
  /// Command metadata and available subcommands.
  static let configuration = CommandConfiguration(
    commandName: "vm",
    abstract: "Run an app in a throwaway tart clone and drive it with agt ui from the host.",
    discussion: """
      start clones the base image, boots the clone with a host folder shared read-only, waits until the guest \
      user owns the console, and warns when the base image's macOS or Xcode is older than this Mac's. launch opens \
      an app from the share, ui runs agt ui in the guest, check lists the guest's pending updates, and stop deletes \
      the clone. Clone names start with agt-; when only one clone is running, the commands use it without --name. \
      The base image and any VM agt did not name are never stopped, deleted or driven. Requires tart (https://tart.run). \
      Settings come from the vm key of the project's .agt/local/config.json and .agt/config.json, then \
      ~/.config/agt/config.json ($XDG_CONFIG_HOME/agt/config.json when set), in that order: home (the folder tart \
      keeps its VMs in, passed as TART_HOME; default tart's own ~/.tart), baseImage (default golden-gate), guestUser (tester), sshKey (~/.tart/ssh/id_ed25519), knownHosts \
      (~/.tart/ssh/known_hosts), guestAgt (/usr/local/bin/agt), scheme (the first validate.schemes) and share \
      (.build/agt/DerivedData/Build/Products/Debug, where agt validate builds). ssh never reads ~/.ssh.
      """,
    subcommands: [VMStartCommand.self, VMLaunchCommand.self, VMUICommand.self, VMTraceCommand.self, VMCheckCommand.self, VMStopCommand.self, VMListCommand.self]
  )
}
