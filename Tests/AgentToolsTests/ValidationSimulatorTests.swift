// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 25/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests how validation chooses, describes, and creates the simulators that run tests.
struct ValidationSimulatorTests {
  @Test func theValidationDeviceForTheNewestRuntimeIsPreferred() throws {
    let simulators = XcodeDestinations.simulators(
      fromShowDestinations: destinations(
        "{ platform:iOS Simulator, id:A, OS:27.2, name:iPad (A16) }",
        "{ platform:iOS Simulator, id:FOREGROUND, OS:27.2, name:Test iPhone 27.2 }",
        "{ platform:iOS Simulator, id:B, OS:27.0, name:Validation iPhone 27.0 }",
        "{ platform:iOS Simulator, id:C, OS:27.2, name:Validation iPad 27.2 }",
        "{ platform:iOS Simulator, id:D, OS:27.2, name:Validation iPhone 27.2 }",
      ),
      newestOS: [.iOS: "27.2"]
    )
    let iOS = try #require(simulators[.iOS])
    #expect(iOS.destination == "platform=iOS Simulator,id=D")
    #expect(iOS.id == "D")
    #expect(iOS.isCurrentDevice)
    #expect(iOS.note == nil)
  }

  @Test func theSecondFamilyIsUsedWhenTheFirstHasNoValidationDevice() {
    let simulators = XcodeDestinations.simulators(
      fromShowDestinations: destinations(
        "{ platform:iOS Simulator, id:A, OS:27.2, name:iPhone 18 Pro }",
        "{ platform:iOS Simulator, id:B, OS:27.2, name:Validation iPad 27.2 }",
      ))
    #expect(simulators[.iOS]?.destination == "platform=iOS Simulator,id=B")
    #expect(simulators[.iOS]?.isCurrentDevice == true)
  }

  @Test func anOlderValidationDeviceIsUsedAndReportedWhenTheNewestHasNone() {
    let simulators = XcodeDestinations.simulators(
      fromShowDestinations: destinations(
        "{ platform:iOS Simulator, id:A, OS:27.2, name:iPad (A16) }",
        "{ platform:iOS Simulator, id:B, OS:26.5, name:Validation iPhone 26.5 }",
        "{ platform:iOS Simulator, id:C, OS:27.0, name:Validation iPhone 27.0 }",
        "{ platform:iOS Simulator, id:D, OS:27.3, name:Validation iPhone 27.3 }",
      ),
      newestOS: [.iOS: "27.2"]
    )
    #expect(simulators[.iOS]?.destination == "platform=iOS Simulator,id=C")
    #expect(simulators[.iOS]?.isCurrentDevice == false)
    #expect(simulators[.iOS]?.note == "iOS tests run on Validation iPhone 27.0 with iOS 27.0: there is no simulator named Validation iPhone 27.2 or Validation iPad 27.2.")
  }

  @Test func validationHasNoDestinationWhenOnlyForegroundAndDefaultSimulatorsExist() {
    let simulators = XcodeDestinations.simulators(
      fromShowDestinations: destinations(
        "{ platform:tvOS Simulator, id:A, OS:27.0, name:Test TV 27.0 }",
        "{ platform:tvOS Simulator, id:B, OS:27.0, name:Apple TV 4K (3rd generation) }",
      ))
    #expect(simulators[.tvOS] == nil)
  }

  @Test func platformsWithoutACurrentValidationDeviceAreListed() {
    let simulators = XcodeDestinations.simulators(
      fromShowDestinations: destinations(
        "{ platform:iOS Simulator, id:A, OS:27.2, name:Validation iPhone 27.2 }",
        "{ platform:tvOS Simulator, id:B, OS:27.0, name:Validation TV 26.5 }",
      ))
    #expect(ValidationSimulators.missingCurrentDevices(for: [.macOS, .iOS, .tvOS, .watchOS], in: simulators) == [.tvOS, .watchOS])
  }

  @Test func currentDeviceNamesComeFromSimctl() throws {
    let devices = #"{"devices": {"iOS-27-2": [{"name": "Validation iPhone 27.2", "udid": "CURRENT"}]}}"#
    #expect(try ValidationSimulators.deviceNames(devicesJSON: devices) == ["CURRENT": "Validation iPhone 27.2"])
  }

  @Test func newestRuntimesAreFoundForEachPlatform() throws {
    #expect(try ValidationSimulators.newestOS(runtimesJSON: runtimes) == [.iOS: "27.2", .tvOS: "27.0", .watchOS: "27.0"])
  }

  @Test(arguments: [
    (ApplePlatform.iOS, ValidationSimulators.NewDevice(name: "Validation iPhone 27.2", deviceType: "iPhone-18-Pro-Max", deviceTypeName: "iPhone 18 Pro Max", runtime: "iOS-27-2", runtimeName: "iOS 27.2")),
    (.tvOS, ValidationSimulators.NewDevice(name: "Validation TV 27.0", deviceType: "Apple-TV-4K-3rd-4K", deviceTypeName: "Apple TV 4K (3rd generation)", runtime: "tvOS-27-0", runtimeName: "tvOS 27.0")),
    (.watchOS, ValidationSimulators.NewDevice(name: "Validation Watch 27.0", deviceType: "Ultra-4", deviceTypeName: "Apple Watch Ultra 4 (49mm)", runtime: "watchOS-27-0", runtimeName: "watchOS 27.0")),
  ])
  func aNewValidationDeviceIsTheScreenshotDeviceOnTheNewestRuntime(platform: ApplePlatform, expected: ValidationSimulators.NewDevice) throws {
    #expect(try ValidationSimulators.newDevice(for: platform, runtimesJSON: runtimes, devicesJSON: #"{"devices": {}}"#) == expected)
  }

  /// A foreground simulator leaves the dedicated validation device to be created.
  @Test func aForegroundTestDeviceDoesNotPreventCreation() throws {
    let devices = #"{"devices": {"iOS-27-2": [{"name": "Test iPhone 27.2"}]}}"#
    let device = try ValidationSimulators.newDevice(for: .iOS, runtimesJSON: runtimes, devicesJSON: devices)
    #expect(device?.name == "Validation iPhone 27.2")
  }

  @Test func runtimesNewerThanTheSelectedXcodesSDKAreIgnored() throws {
    #expect(
      try ValidationSimulators.newestOS(runtimesJSON: runtimes, sdkVersions: [.iOS: "27.1", .tvOS: "26.0"])
        == [.iOS: "27.0", .watchOS: "27.0"]
    )
  }

  @Test func aNewValidationDeviceUsesTheNewestRuntimeTheSDKSupports() throws {
    #expect(
      try ValidationSimulators.newDevice(for: .iOS, runtimesJSON: runtimes, devicesJSON: #"{"devices": {}}"#, sdkVersions: [.iOS: "27.1"])
        == ValidationSimulators.NewDevice(
          name: "Validation iPhone 27.0", deviceType: "iPhone-17-Pro-Max", deviceTypeName: "iPhone 17 Pro Max", runtime: "iOS-27-0", runtimeName: "iOS 27.0")
    )
  }

  @Test(arguments: [("27.2", "27.2", true), ("27.2.1", "27.2", true), ("27.3", "27.2", false), ("26.5", "27.2", true), ("28.0", "27.2", false)])
  func aRuntimeIsSupportedUpToTheSDKVersion(runtime: String, sdk: String, isSupported: Bool) {
    #expect(ValidationSimulators.version(runtime, isSupportedBy: sdk) == isSupported)
  }

  @Test func anExistingValidationDeviceIsNotCreatedAgain() throws {
    let devices = #"{"devices": {"iOS-27-2": [{"name": "Validation iPhone 27.2"}]}}"#
    #expect(try ValidationSimulators.newDevice(for: .iOS, runtimesJSON: runtimes, devicesJSON: devices) == nil)
    #expect(try ValidationSimulators.newDevice(for: .visionOS, runtimesJSON: runtimes, devicesJSON: devices) == nil)
    #expect(
      ValidationSimulators.NewDevice(name: "Validation TV 27.0", deviceType: "T", deviceTypeName: "TV", runtime: "R", runtimeName: "tvOS").arguments
        == ["xcrun", "simctl", "create", "Validation TV 27.0", "T", "R"]
    )
  }

  /// `simctl list -j runtimes` output, with device types newest first as `simctl` lists them.
  private let runtimes = """
    {"runtimes": [
      {"platform": "iOS", "version": "27.0", "name": "iOS 27.0", "identifier": "iOS-27-0", "isAvailable": true,
       "supportedDeviceTypes": [{"productFamily": "iPhone", "name": "iPhone 17 Pro Max", "identifier": "iPhone-17-Pro-Max"}]},
      {"platform": "iOS", "version": "27.2", "name": "iOS 27.2", "identifier": "iOS-27-2", "isAvailable": true,
       "supportedDeviceTypes": [
         {"productFamily": "iPhone", "name": "iPhone 18 Pro", "identifier": "iPhone-18-Pro"},
         {"productFamily": "iPhone", "name": "iPhone 18 Pro Max", "identifier": "iPhone-18-Pro-Max"},
         {"productFamily": "iPhone", "name": "iPhone 17 Pro Max", "identifier": "iPhone-17-Pro-Max"},
         {"productFamily": "iPad", "name": "iPad Pro 13-inch (M5)", "identifier": "iPad-Pro-13-M5"}
       ]},
      {"platform": "iOS", "version": "27.4", "name": "iOS 27.4", "identifier": "iOS-27-4", "isAvailable": false,
       "supportedDeviceTypes": [{"productFamily": "iPhone", "name": "iPhone 19 Pro Max", "identifier": "iPhone-19-Pro-Max"}]},
      {"platform": "tvOS", "version": "27.0", "name": "tvOS 27.0", "identifier": "tvOS-27-0", "isAvailable": true,
       "supportedDeviceTypes": [
         {"productFamily": "Apple TV", "name": "Apple TV 4K (3rd generation) (at 1080p)", "identifier": "Apple-TV-4K-3rd-1080p"},
         {"productFamily": "Apple TV", "name": "Apple TV 4K (3rd generation)", "identifier": "Apple-TV-4K-3rd-4K"}
       ]},
      {"platform": "watchOS", "version": "27.0", "name": "watchOS 27.0", "identifier": "watchOS-27-0", "isAvailable": true,
       "supportedDeviceTypes": [
         {"productFamily": "Apple Watch", "name": "Apple Watch Series 12 (46mm)", "identifier": "Series-12"},
         {"productFamily": "Apple Watch", "name": "Apple Watch Ultra 4 (49mm)", "identifier": "Ultra-4"}
       ]}
    ]}
    """

  /// Returns `xcodebuild -showdestinations` output listing `lines`.
  private func destinations(_ lines: String...) -> String {
    (["Available destinations for the \"App\" scheme:", "\t\t{ platform:macOS, arch:arm64, id:0000, name:My Mac }"] + lines.map { "\t\t\($0)" })
      .joined(separator: "\n")
  }
}
