// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// The macOS and Xcode versions of one machine, as dotted version strings, either of which may be unknown.
///
/// `host()` reads them for this Mac, taking Xcode from the developer directory `xcode-select` selects. A clone's
/// come from running `guestScript` in it and passing the output to `init(guestOutput:)`. `BaseImageCheck` compares
/// the two.
struct SoftwareVersions: Equatable {
  /// The macOS product version, such as `27.3`, or `nil` when it could not be read.
  var macOS: String?

  /// The Xcode short version, such as `27.3`, or `nil` when there is no Xcode.
  var xcode: String?
}

extension SoftwareVersions {
  /// A guest shell command that prints `macOS=<version>` and `xcode=<version>` lines, leaving a value empty when it
  /// cannot be read. `xcode` is the app to read, which in a guest is always `/Applications/Xcode.app`.
  static func guestScript(xcode: String = "/Applications/Xcode.app") -> String {
    "echo \"macOS=$(sw_vers -productVersion 2>/dev/null)\"; "
      + "plist='\(xcode)/Contents/Info.plist'; "
      + "echo \"xcode=$([ -f \"$plist\" ] && /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \"$plist\" 2>/dev/null)\""
  }

  /// Reads the versions from the output of `guestScript`.
  init(guestOutput: String) {
    var values: [Substring: String] = [:]
    for line in guestOutput.split(whereSeparator: \.isNewline) {
      let parts = line.split(separator: "=", maxSplits: 1)
      if parts.count == 2 {
        values[parts[0]] = parts[1].trimmingCharacters(in: .whitespaces)
      }
    }
    self.init(macOS: values["macOS"], xcode: values["xcode"])
  }

  /// Returns this Mac's versions: the running macOS, and the Xcode that `xcode-select -p` selects, if any.
  static func host() -> SoftwareVersions {
    let system = ProcessInfo.processInfo.operatingSystemVersion
    let macOS = system.patchVersion == 0 ? "\(system.majorVersion).\(system.minorVersion)" : "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
    let selected = try? ValidationProcess(workingDirectory: FileManager.default.currentDirectoryPath).capture(["xcode-select", "-p"])
    let app = selected.flatMap { $0.status == 0 ? xcodeApp(developerDirectory: $0.stdout) : nil }
    return SoftwareVersions(macOS: macOS, xcode: app.flatMap(shortVersion))
  }

  /// Returns the app bundle holding `developerDirectory`, the `Contents/Developer` folder `xcode-select -p` prints,
  /// or `nil` when it is not inside an app, as with the Command Line Tools.
  static func xcodeApp(developerDirectory: String) -> URL? {
    let developer = URL(fileURLWithPath: developerDirectory.trimmingCharacters(in: .whitespacesAndNewlines), isDirectory: true)
    let app = developer.deletingLastPathComponent().deletingLastPathComponent()
    return app.pathExtension == "app" ? app.standardizedFileURL : nil
  }

  /// Returns the `CFBundleShortVersionString` of the app at `app`, or `nil` when it cannot be read.
  private static func shortVersion(of app: URL) -> String? {
    guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
      let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    else { return nil }
    return info["CFBundleShortVersionString"] as? String
  }
}
