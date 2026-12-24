// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

/// The environment variables `agt vm launch` gives a clone's desktop session, so an app keeps them when it is reopened
/// there from Finder, the Dock or a crash dialog.
///
/// Every app opened in the session inherits its variables, so each launch replaces the ones the launch before it set.
/// Their names are kept in the session itself, under `namesVariable`, and go with it when the user logs out.
///
/// `launchctl setenv` changes the session of the process that runs it, which over ssh is not the desktop's. `script`
/// therefore has the desktop session's launchd run `commands` as a one-off job.
struct VMSessionEnvironment {
  /// Variable names, which must be shell identifiers, and their literal values.
  let variables: [String: String]

  /// The session variable listing the names the latest launch set, separated by spaces. `variables` must not hold it.
  static let namesVariable = "AGT_VM_ENVIRONMENT"

  /// Seconds to wait for the desktop session to run the job.
  private static let timeout = 10

  /// The shell commands that replace the variables an earlier launch set with these ones, stopping at the first that
  /// fails. They must run in the desktop session. The names are recorded before the values are set, so that a launch
  /// that fails part of the way through is still cleared by the next.
  var commands: String {
    let assignments = variables.sorted { $0.key < $1.key }
    var lines = [
      "set -e",
      "for name in $(launchctl getenv \(Self.namesVariable)); do launchctl unsetenv \"$name\"; done",
    ]
    if assignments.isEmpty {
      lines.append("launchctl unsetenv \(Self.namesVariable)")
    } else {
      let names = assignments.map(\.key).joined(separator: " ")
      lines.append("launchctl setenv \(Self.namesVariable) \(VMGuest.quote(names))")
      lines += assignments.map { "launchctl setenv \($0.key) \(VMGuest.quote($0.value))" }
    }
    return lines.joined(separator: "\n")
  }

  /// The shell script that runs `commands` in the desktop session of the user it runs as, and exits with their status.
  ///
  /// The job reports its status through a named pipe. Its files are readable only by the user, since values can be
  /// private, and are deleted along with the job however the script ends.
  var script: String {
    """
    folder=$(mktemp -d) || exit 1
    domain="gui/$(id -u)"
    label="com.elegantchaos.agt.vm-environment.$$"
    trap 'launchctl bootout "$domain/$label" 2>/dev/null; rm -rf "$folder"' EXIT
    mkfifo "$folder/status" || exit 1
    printf %s \(VMGuest.quote(commands)) > "$folder/commands" || exit 1
    cat > "$folder/job.plist" <<END || exit 1
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>$label</string>
      <key>RunAtLoad</key><true/>
      <key>ProgramArguments</key>
      <array>
        <string>/bin/sh</string><string>-c</string>
        <string>/bin/sh "\\$0/commands" 2&gt; "\\$0/errors"; echo \\$? &gt; "\\$0/status"</string>
        <string>$folder</string>
      </array>
    </dict>
    </plist>
    END
    launchctl bootstrap "$domain" "$folder/job.plist" || exit 1
    if ! read -r -t \(Self.timeout) status <> "$folder/status"; then
      echo "The desktop session did not respond." >&2
      exit 1
    fi
    cat "$folder/errors" >&2
    exit "$status"
    """
  }
}
