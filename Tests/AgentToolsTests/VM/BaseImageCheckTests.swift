// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 18/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Testing

@testable import AgentToolsCore

/// Tests deciding when a clone shows that its base image has fallen behind the host.
struct BaseImageCheckTests {
  /// The host the clones are compared with.
  private let host = SoftwareVersions(macOS: "27.3", xcode: "27.3")

  /// Returns the warnings for a clone with `guest` versions.
  private func warnings(_ guest: SoftwareVersions, host: SoftwareVersions? = nil) -> [String] {
    BaseImageCheck(subject: .baseImage("golden-gate"), host: host ?? self.host, guest: guest).warnings
  }

  /// Matching or newer versions give no warning, whatever their number of components.
  @Test(arguments: [
    SoftwareVersions(macOS: "27.3", xcode: "27.3"),
    SoftwareVersions(macOS: "27.3.0", xcode: "27.3.0"),
    SoftwareVersions(macOS: "27.4", xcode: "28.0"),
  ])
  func upToDate(guest: SoftwareVersions) {
    #expect(warnings(guest).isEmpty)
  }

  /// An older macOS is named with both versions, and says the base image needs updating.
  @Test func olderMacOS() {
    #expect(warnings(SoftwareVersions(macOS: "27.2.1", xcode: "27.3")) == ["The base image golden-gate has macOS 27.2.1, older than this Mac's 27.3; update the base image."])
  }

  /// An older Xcode is compared numerically, not as text.
  @Test func olderXcode() {
    #expect(warnings(SoftwareVersions(macOS: "27.3", xcode: "27.3"), host: SoftwareVersions(macOS: "27.3", xcode: "27.10")) == ["The base image golden-gate has Xcode 27.3, older than this Mac's 27.10; update the base image."])
  }

  /// A guest without Xcode is a warning, naming the host's version when there is one.
  @Test func missingGuestXcode() {
    #expect(warnings(SoftwareVersions(macOS: "27.3", xcode: nil)) == ["The base image golden-gate has no /Applications/Xcode.app; install Xcode 27.3 in the base image."])
    #expect(warnings(SoftwareVersions(macOS: "27.3", xcode: nil), host: SoftwareVersions(macOS: "27.3", xcode: nil)) == ["The base image golden-gate has no /Applications/Xcode.app; install Xcode in the base image."])
  }

  /// A running clone is named as itself, since it may have been cloned from an older base image than the one
  /// configured now.
  @Test func cloneSubject() {
    let check = BaseImageCheck(subject: .clone("agt-old"), host: host, guest: SoftwareVersions(macOS: "27.2", xcode: "27.3"))
    #expect(check.warnings == ["The clone agt-old has macOS 27.2, older than this Mac's 27.3; update the base image."])
  }

  /// A guest whose macOS version could not be read says so instead of passing silently.
  @Test func unreadableGuestMacOS() {
    #expect(warnings(SoftwareVersions(macOS: nil, xcode: "27.3")) == ["Could not read the macOS version of the base image golden-gate."])
  }

  /// A host without a selected Xcode skips the Xcode comparison.
  @Test func hostWithoutXcode() {
    #expect(warnings(SoftwareVersions(macOS: "27.3", xcode: "26.0"), host: SoftwareVersions(macOS: "27.3", xcode: nil)).isEmpty)
  }

  /// The guest script's labelled lines become versions, with empty values meaning missing.
  @Test func parsingGuestOutput() {
    #expect(SoftwareVersions(guestOutput: "macOS=27.3\nxcode=27.3\n") == SoftwareVersions(macOS: "27.3", xcode: "27.3"))
    #expect(SoftwareVersions(guestOutput: "macOS=27.2\nxcode=\n") == SoftwareVersions(macOS: "27.2", xcode: nil))
    #expect(SoftwareVersions(guestOutput: "") == SoftwareVersions(macOS: nil, xcode: nil))
  }

  /// The guest script reports no Xcode when the app is missing, without taking PlistBuddy's complaint for a version.
  @Test func guestScriptWithoutXcode() throws {
    let result = try VMGuest.capture(["/bin/sh", "-c", SoftwareVersions.guestScript(xcode: "/nonexistent/Xcode.app")])
    #expect(SoftwareVersions(guestOutput: result.stdout).xcode == nil)
  }

  /// The selected Xcode is the app two levels above the developer directory `xcode-select -p` prints; Command Line
  /// Tools have no app.
  @Test(arguments: [
    ("/Applications/Xcodes/Xcode-27.3.0-Release.Candidate.app/Contents/Developer\n", "/Applications/Xcodes/Xcode-27.3.0-Release.Candidate.app"),
    ("/Library/Developer/CommandLineTools\n", nil),
  ])
  func selectedXcode(developerDirectory: String, expected: String?) {
    #expect(SoftwareVersions.xcodeApp(developerDirectory: developerDirectory)?.path == expected)
  }
}
