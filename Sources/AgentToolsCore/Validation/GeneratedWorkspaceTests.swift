// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 08/12/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Runs a selection of package test targets in an AgentTools-owned Xcode workspace.
/// Each scope uses the same workspace path and DerivedData so later runs can reuse compatible outputs.
struct GeneratedWorkspaceTests {
  /// Name of the generated scheme and its only plan.
  static let name = "Package Tests"

  /// Workspace written under validation's output root.
  let workspace: String

  /// Name of the test plan attached to the generated scheme.
  let planName: String

  /// Package test targets represented by the generated plan.
  let tests: [PackageTarget]

  /// Writes a workspace and plan for selected tests that the original workspace lists as package members.
  /// Package references point at the real sources so targeted runs see uncommitted edits.
  static func create(workspace source: String, tests requested: [PackageTarget], paths: ValidationPaths, planName: String = name, completePackages: Set<String> = []) throws -> Self? {
    let members = ValidationDiscovery.workspaceMemberPackages(container: ["-workspace", source])
    let checkout = ValidationPaths.canonical(paths.repoPath)
    let packagePaths = Set(members.map(ValidationPaths.canonical)).filter { path in
      (path.hasPrefix(checkout + "/") || path == checkout) && FileManager.default.fileExists(atPath: "\(path)/Package.swift")
    }
    let candidates = requested.filter { packagePaths.contains(ValidationPaths.canonical($0.packageDirectory)) }
    let byName = Dictionary(grouping: candidates, by: \.name)
    let unambiguous = candidates.filter { byName[$0.name]?.count == 1 }
    let missingPackages = Set(Set(requested).subtracting(unambiguous).map(\.packageDirectory))
    let partialPackages = completePackages.intersection(missingPackages)
    let tests = unambiguous.filter { !partialPackages.contains($0.packageDirectory) }
    guard !tests.isEmpty else { return nil }

    let root = URL(fileURLWithPath: paths.root, isDirectory: true)
    let workspace = root.appending(path: "PackageTests.xcworkspace")
    let schemeDirectory = workspace.appending(path: "xcshareddata/xcschemes")
    try FileManager.default.createDirectory(at: schemeDirectory, withIntermediateDirectories: true)

    let workspaceData = XMLElement(name: "Workspace")
    workspaceData.setAttributesWith(["version": "1.0"])
    for member in packagePaths.sorted() {
      let ref = XMLElement(name: "FileRef")
      ref.setAttributesWith(["location": "group:\(reference(to: member, checkout: checkout))"])
      workspaceData.addChild(ref)
    }
    let document = XMLDocument(rootElement: workspaceData)
    try write(document.xmlData(options: [.nodePrettyPrint]), to: workspace.appending(path: "contents.xcworkspacedata"))

    let testTargets = tests.map { test in
      ["target": ["containerPath": "container:\(reference(to: test.packageDirectory, checkout: checkout))", "identifier": test.name, "name": test.name]]
    }
    let plan: [String: Any] = [
      "version": 1,
      "configurations": [["id": "D44C9843-6DE3-4901-A15A-0F0A5F0ACFFA", "name": "Default", "options": [:]]],
      "defaultOptions": [:],
      "testTargets": testTargets,
    ]
    try write(JSONSerialization.data(withJSONObject: plan, options: [.prettyPrinted, .sortedKeys]), to: root.appending(path: "\(planName).xctestplan"))
    let scheme = """
      <?xml version="1.0" encoding="UTF-8"?>
      <Scheme version="1.7">
        <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
          <BuildActionEntries/>
        </BuildAction>
        <TestAction buildConfiguration="Debug"
          selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB"
          selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB"
          shouldUseLaunchSchemeArgsEnv="NO">
          <TestPlans>
            <TestPlanReference reference="container:\(planName).xctestplan" default="YES"/>
          </TestPlans>
        </TestAction>
      </Scheme>
      """
    try write(Data(scheme.utf8), to: schemeDirectory.appending(path: "\(name).xcscheme"))
    return Self(workspace: workspace.path, planName: planName, tests: tests)
  }

  /// Determines whether this plan runs every test target in the package.
  func covers(_ package: LocalPackage) -> Bool {
    let directory = ValidationPaths.canonical(package.directory)
    let selected = Set(tests.filter { ValidationPaths.canonical($0.packageDirectory) == directory }.map(\.name))
    return !selected.isEmpty && selected.isSuperset(of: package.testTargets)
  }

  /// Builds and runs only the test targets in the generated plan.
  func step(platform: ApplePlatform, destination: String, paths: ValidationPaths, sandbox: EnclosingSandbox, quiet: Bool) -> PlannedStep {
    let arguments = ValidationPlan.xcodebuildArguments(
      container: ["-workspace", workspace], scheme: Self.name, testPlan: planName, destination: destination,
      action: "test", derivedDataPath: "\(paths.root)/PackageTestsDerivedData", paths: paths, sandbox: sandbox, quiet: quiet
    )
    return PlannedStep(
      title: "Test workspace packages on \(platform.rawValue)",
      summary: "test workspace packages (\(platform.rawValue))",
      arguments: arguments,
      logName: "test_workspace_packages_\(platform.rawValue)",
      expectedTestBundles: Set(tests.map(\.name))
    )
  }

  /// Relates a package to the workspace's parent, which is the checkout's .build/agt directory.
  private static func reference(to path: String, checkout: String) -> String {
    "../.." + ValidationPaths.canonical(path).dropFirst(checkout.count)
  }

  /// Keeps the modification date on unchanged workspace inputs.
  private static func write(_ bytes: Data, to path: URL) throws {
    if (try? Data(contentsOf: path)) != bytes {
      try bytes.write(to: path, options: .atomic)
    }
  }
}

extension GeneratedWorkspaceTests {
  /// Returns the test bundle names recorded by xcresulttool.
  static func recordedBundles(in report: Data) throws -> Set<String> {
    let object = try JSONSerialization.jsonObject(with: report) as? [String: Any]
    func bundles(_ nodes: [[String: Any]]) -> [String] {
      nodes.flatMap { node -> [String] in
        if let type = node["nodeType"] as? String, type == "Unit test bundle" || type == "UI test bundle",
          let name = node["name"] as? String
        {
          return [name]
        }
        return bundles(node["children"] as? [[String: Any]] ?? [])
      }
    }
    return Set(bundles(object?["testNodes"] as? [[String: Any]] ?? []))
  }
}
