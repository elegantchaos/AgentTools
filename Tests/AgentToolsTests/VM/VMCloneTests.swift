// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 04/11/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Testing

@testable import AgentToolsCore

/// Tests naming clones and refusing to remove anything else.
struct VMCloneTests {
  /// Generated names carry the clone prefix and the base image's name, and differ each time.
  @Test func generatedNames() {
    let first = VMClone.generatedName(base: "golden-gate")
    let second = VMClone.generatedName(base: "golden-gate")
    #expect(first.hasPrefix("agt-golden-gate-"))
    #expect(first != second)
    #expect(VMClone.isClone(first))
  }

  /// Only names with the clone prefix that are not the base image are disposable.
  @Test(arguments: [
    ("agt-golden-gate-1a2b3c", "golden-gate", true),
    ("golden-gate", "golden-gate", false),
    ("agt-base", "agt-base", false),
    ("my-vm", "golden-gate", false),
    ("agt-", "golden-gate", false),
  ])
  func disposable(name: String, base: String, expected: Bool) {
    let accepted = (try? VMClone.requireDisposable(name, base: base)) != nil
    #expect(accepted == expected, "\(name) with base \(base)")
  }

  /// Listing finds prefixed VMs, leaving out a base image that itself has the prefix.
  @Test func listingClones() {
    let machines = [("agt-base", "stopped"), ("agt-base-1a2b3c", "running"), ("other", "running")].map { Tart.Machine(name: $0.0, state: $0.1) }
    #expect(VMClone.clones(in: machines, base: "agt-base").map(\.name) == ["agt-base-1a2b3c"])
  }

  /// A clone is made only from a base image that exists and is stopped, since copying a running image's disk can
  /// catch it mid-write.
  @Test(arguments: [
    ([("golden-gate", "stopped")], true),
    ([("golden-gate", "running")], false),
    ([("other", "stopped")], false),
  ])
  func clonable(machines: [(String, String)], expected: Bool) {
    let list = machines.map { Tart.Machine(name: $0.0, state: $0.1) }
    let accepted = (try? VMClone.requireClonable(base: "golden-gate", machines: list)) != nil
    #expect(accepted == expected, "\(machines)")
  }
}
