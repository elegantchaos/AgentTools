// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 24/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation

/// Reads scheme information from `xcodebuild -list -json` output and scheme files.
enum XcodeSchemes {
  /// The container entry of `xcodebuild -list -json` output.
  private struct Container: Decodable {
    /// Scheme names.
    let schemes: [String]
  }

  /// Returns the schemes listed for a workspace, project, or package.
  static func schemes(fromListJSON output: String) throws -> [String] {
    let containers = try JSONDecoder().decode([String: Container].self, from: Data(output.utf8))
    return containers["workspace"]?.schemes ?? containers["project"]?.schemes ?? []
  }

  /// Returns `true` when a scheme file's test action lists test targets or uses a test plan.
  static func hasTests(schemeFile contents: String) -> Bool {
    contents.contains("<TestableReference") || contents.contains("<TestPlanReference")
  }

  /// Returns the relative paths of the local Swift packages a project file references.
  static func localPackagePaths(fromProjectFile contents: String) -> [String] {
    let pattern = #"isa = XCLocalSwiftPackageReference;\s*relativePath = ("([^"]*)"|[^;]*);"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(contents.startIndex..., in: contents)
    return regex.matches(in: contents, range: range).compactMap { match in
      let quoted = Range(match.range(at: 2), in: contents)
      let plain = Range(match.range(at: 1), in: contents)
      return (quoted ?? plain).map { String(contents[$0]) }
    }
  }

  /// Returns the paths of a workspace's members, such as projects and packages: absolute, or relative to the
  /// workspace's directory.
  ///
  /// Members in groups are included; the groups themselves are not, as Xcode does not open a group as a package.
  static func memberPaths(fromWorkspaceData contents: String) -> [String] {
    guard let workspace = try? XMLDocument(xmlString: contents).rootElement() else { return [] }
    return memberPaths(in: workspace, group: "")
  }

  /// Returns the paths of the members in a workspace or group `element`, whose own path is `group`.
  private static func memberPaths(in element: XMLElement, group: String) -> [String] {
    (element.children ?? []).flatMap { child -> [String] in
      guard let child = child as? XMLElement, let location = child.attribute(forName: "location")?.stringValue,
        let path = path(forLocation: location, in: group)
      else { return [] }
      switch child.name {
        case "FileRef": return [path]
        case "Group": return memberPaths(in: child, group: path)
        default: return []
      }
    }
  }

  /// Returns the path of a workspace `location`: absolute, or relative to the workspace's directory. A `group:` location
  /// is relative to the path of the `group` that contains it. Returns `nil` for kinds that do not name a member.
  private static func path(forLocation location: String, in group: String) -> String? {
    let parts = location.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
    guard parts.count == 2 else { return nil }
    switch parts[0] {
      case "container", "absolute": return parts[1]
      case "group":
        let isNested = !group.isEmpty && !parts[1].hasPrefix("/")
        return isNested ? "\(group)/\(parts[1])" : parts[1]
      default: return nil
    }
  }
}
