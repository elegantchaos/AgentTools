// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-
//  Created by Sam Deane on 25/09/2026.
//  Copyright © 2026 Elegant Chaos Limited. All rights reserved.
// -=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

import Foundation
import Testing

@testable import AgentToolsCore

/// Tests the clean commit check, the background status record, and the background options.
struct BackgroundValidationTests {
  @Test func currentCommitRequiresAWorktreeWithoutLocalEdits() throws {
    let repo = try makeRepo()
    defer { try? FileManager.default.removeItem(at: repo) }
    let process = ValidationProcess(workingDirectory: repo.path)
    let tracked = repo.appendingPathComponent("Tracked.swift")
    let initial = try #require(try ValidationSnapshot.currentCleanCommit(using: process))

    try "ignored\n".write(to: repo.appendingPathComponent("build.log"), atomically: true, encoding: .utf8)
    #expect(try ValidationSnapshot.currentCleanCommit(using: process) == initial)

    try "let a = 2\n".write(to: tracked, atomically: true, encoding: .utf8)
    #expect(try ValidationSnapshot.currentCleanCommit(using: process) == nil)
    _ = try git(["restore", "Tracked.swift"], in: repo)

    try "let b = 1\n".write(to: repo.appendingPathComponent("New.swift"), atomically: true, encoding: .utf8)
    #expect(try ValidationSnapshot.currentCleanCommit(using: process) == nil)
    #expect(try git(["status", "--porcelain"], in: repo).contains("?? New.swift"))
  }

  @Test func statusRecordsRoundTripAndDescribeThemselves() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = BackgroundStatusStore(directory: root.appendingPathComponent(".build/agt/background").path)
    #expect(store.load() == nil)

    let started = Date(timeIntervalSinceReferenceDate: 800_000_000)
    var status = BackgroundStatus(state: .running, pid: 123, commit: "abc", started: started)
    try store.save(status)
    #expect(store.load() == status)

    status.state = .failed
    status.finished = started.addingTimeInterval(95)
    status.steps = ["PASS build App (macOS)", "FAIL test App (macOS)"]
    try store.save(status)

    #expect(store.load()?.state == .failed)
    #expect(status.headline(currentCommit: "abc") == "Full validation failed after 1m 35s, for the current clean commit.")
    #expect(status.headline(currentCommit: "xyz") == "Full validation failed after 1m 35s, for a different checkout state.")
    #expect(BackgroundStatus(state: .running, pid: 1, commit: "abc", started: started).headline(currentCommit: "abc") == "Full validation is running.")
  }

  @Test(arguments: [
    (BackgroundStatus.State.passed, "abc", true),
    (.passed, "xyz", false),
    (.failed, "abc", false),
    (.running, "abc", false),
  ])
  func onlyAPassForTheCurrentTreeCanBeReused(state: BackgroundStatus.State, current: String, expected: Bool) {
    let status = BackgroundStatus(state: state, pid: 1, commit: "abc", started: .now)
    #expect(status.isCurrentPass(currentCommit: current) == expected)
  }

  @Test(
    arguments: [
      (BackgroundStatus.State.passed, true, "abc", false, true),
      (.passed, true, "abc", true, true),
      (.passed, false, "abc", false, true),
      (.passed, false, "abc", true, false),
      (.passed, true, "xyz", false, false),
      (.passed, true, nil, false, false),
      (.empty, false, "abc", false, false),
      (.failed, true, "abc", false, false),
      (.cancelled, true, "abc", false, false),
    ] as [(BackgroundStatus.State, Bool, String?, Bool, Bool)])
  func waitAcceptsOnlyAPassOfTheRequiredScopeForTheCurrentCommit(
    state: BackgroundStatus.State, full: Bool, current: String?, requireFull: Bool, satisfied: Bool
  ) {
    let status = BackgroundStatus(state: state, pid: 1, commit: "abc", started: .now, full: full)
    #expect((status.waitFailure(currentCommit: current, requireFull: requireFull) == nil) == satisfied)
  }

  @Test func anEmptyChangeScopeIsReportedAsNothingValidated() {
    let status = BackgroundStatus(state: .empty, pid: 1, commit: "abc", started: .now, full: false)
    #expect(status.headline(currentCommit: "abc") == "Change-scoped validation found nothing to build or test, for the current clean commit.")
    #expect(!status.isCurrentPass(currentCommit: "abc"))
    #expect(status.waitFailure(currentCommit: "abc", requireFull: false)?.contains("nothing to build or test") == true)
  }

  @Test(arguments: [["--full"], ["--background"]])
  func targetedValidationRejectsCommittedOptions(options: [String]) throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let config = try ValidateCommand.parse(["--target", "Core"] + options).config(repoPath: root.path)
    #expect(throws: ToolError.self) { try ValidationTool(config: config, repoPath: root.path).run() }
  }

  /// Fetch the upstream change before selecting the branch's own files, without advancing local main.
  @Test(arguments: [false, true])
  func pinsFetchedBaseline(full: Bool) throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let remote = root.appending(path: ".build/upstream")
    let initial = try git(["rev-parse", "HEAD"], in: root)
    _ = try git(["clone", "-q", root.path, remote.path], in: root)
    _ = try git(["remote", "add", "origin", remote.path], in: root)
    _ = try git(["fetch", "origin"], in: root)
    _ = try git(["switch", "-qc", "feature/test"], in: root)
    try "let a = 2\n".write(to: root.appending(path: "Tracked.swift"), atomically: true, encoding: .utf8)
    let upstream = try commitAll(in: root)
    _ = try git(["fetch", root.path, "feature/test"], in: remote)
    _ = try git(["merge", "--ff-only", "FETCH_HEAD"], in: remote)
    try "Notes".write(to: root.appending(path: "Notes.md"), atomically: true, encoding: .utf8)
    _ = try commitAll(in: root)

    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse(full ? ["--full"] : []).config(repoPath: root.path)
    let snapshot = try ValidationSnapshot(process: source, config: config)
    #expect(snapshot.baseline == upstream)
    #expect(snapshot.baselineReport.contains("(origin/main)"))
    #expect(try git(["rev-parse", "main"], in: root) == initial)
    #expect(try git(["rev-parse", "origin/main"], in: root) == upstream + "\n")
    _ = try git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: root)
    #expect(try snapshot.changedPaths(using: source) == ["Notes.md"])
  }

  /// Local history wins when the remote is equal, behind or on another line of development.
  @Test func respectsLocalMain() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    _ = try git(["update-ref", "refs/remotes/origin/main", "HEAD"], in: root)
    #expect(try ValidationSnapshot(process: source, config: config).baselineReport.contains("(main)"))
    let local = try commitAll(in: root)
    #expect(try ValidationSnapshot(process: source, config: config).baseline == local)
    _ = try git(["switch", "-qc", "other", "HEAD^"], in: root)
    try "Other".write(to: root.appending(path: "Other.md"), atomically: true, encoding: .utf8)
    let other = try commitAll(in: root)
    _ = try git(["update-ref", "refs/remotes/origin/main", other], in: root)
    _ = try git(["switch", "-q", "main"], in: root)
    #expect(try ValidationSnapshot(process: source, config: config).baseline == local)
  }

  /// An unreachable origin leaves cached history usable and gives a visible warning.
  @Test func warnsWhenFetchFails() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    _ = try git(["remote", "add", "origin", root.appending(path: "missing").path], in: root)
    _ = try git(["switch", "-qc", "feature/test"], in: root)
    let cached = try commitAll(in: root)
    _ = try git(["update-ref", "refs/remotes/origin/main", cached], in: root)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    let snapshot = try ValidationSnapshot(process: ValidationProcess(workingDirectory: root.path), config: config)
    #expect(snapshot.baseline == cached)
    #expect(snapshot.baselineReport.contains("Warning"))
    #expect(snapshot.baselineReport.contains("/missing"), "The warning gives Git's reason")
  }

  /// A connection that never answers, or that is suspended while asking for a passphrase, is abandoned like a failed fetch.
  @Test(.timeLimit(.minutes(1)), arguments: ["sleep 5 #", "kill -STOP $$ #"])
  func abandonsAStalledFetch(ssh: String) throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    _ = try git(["remote", "add", "origin", "ssh://example.invalid/repository.git"], in: root)
    _ = try git(["config", "core.sshCommand", ssh], in: root)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    let snapshot = try ValidationSnapshot(process: ValidationProcess(workingDirectory: root.path), config: config, fetchTimeout: .milliseconds(500))
    #expect(snapshot.baseline == snapshot.commit)
    #expect(snapshot.baselineReport.contains("timed out"))
  }

  /// Fetching main into a shallow clone supplies a ref that shares no history with the requested commit.
  @Test func shallowCloneHasNoBaseline() throws {
    let upstream = try makeRepo()
    defer { try? FileManager.default.removeItem(at: upstream) }
    _ = try git(["switch", "-qc", "feature/test"], in: upstream)
    _ = try commitAll(in: upstream)
    let clone = upstream.appending(path: ".build/clone")
    _ = try git(["clone", "-q", "--depth", "1", "--branch", "feature/test", upstream.absoluteString, clone.path], in: upstream)
    let source = ValidationProcess(workingDirectory: clone.path)

    let full = try ValidateCommand.parse(["--full"]).config(repoPath: clone.path)
    let snapshot = try ValidationSnapshot(process: source, config: full)
    #expect(snapshot.baseline == nil)
    #expect(snapshot.baselineReport.contains("No baseline available"))

    let changed = try ValidateCommand.parse([]).config(repoPath: clone.path)
    let error = #expect(throws: ToolError.self) { try ValidationSnapshot(process: source, config: changed) }
    #expect(error?.description.contains("shares history") == true)
  }

  /// A checkout that cannot be validated is refused before waiting for the network.
  @Test func refusesLocalEditsBeforeFetching() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    _ = try git(["remote", "add", "origin", root.path], in: root)
    try "let a = 2\n".write(to: root.appending(path: "Tracked.swift"), atomically: true, encoding: .utf8)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    #expect(throws: ToolError.self) { try ValidationSnapshot(process: ValidationProcess(workingDirectory: root.path), config: config) }
    #expect(try git(["for-each-ref", "refs/remotes"], in: root).isEmpty)
  }

  /// A remote-only baseline is sufficient. Change-scoped validation requires at least one ref.
  @Test func changeScopeFallsBackToOriginMainAndFailsClearlyWithoutEither() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    let initial = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    _ = try git(["branch", "-m", "main", "feature/test"], in: root)
    _ = try git(["update-ref", "refs/remotes/origin/main", initial], in: root)
    try "let a = 2\n".write(to: root.appendingPathComponent("Tracked.swift"), atomically: true, encoding: .utf8)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Change source"], in: root)
    #expect(try ValidationSnapshot(process: source, config: config).baseline == initial)

    _ = try git(["update-ref", "-d", "refs/remotes/origin/main"], in: root)
    let error = #expect(throws: ToolError.self) { try ValidationSnapshot(process: source, config: config) }
    #expect(error?.description.contains("local main or origin/main") == true)
  }

  /// Preparation warms a committed package without moving or building the development checkout.
  @Test func preparesBothCheckouts() async throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    try addPackage(to: root)
    _ = try git(["remote", "add", "origin", root.path], in: root)
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    try await PrepareCommand.prepare(repoPath: root.path, plan: true)
    #expect(FileManager.default.fileExists(atPath: paired.path) == false)
    try await PrepareCommand.prepare(repoPath: root.path)
    #expect(FileManager.default.fileExists(atPath: paired.path + "/.build/agt/swiftpm/root"))
    let tree = URL(fileURLWithPath: paired.path)
    let metadata = try git(["rev-parse", "--absolute-git-dir"], in: tree).trimmingCharacters(in: .newlines)
    let indexLock = URL(fileURLWithPath: metadata).appending(path: "index.lock")
    try Data().write(to: indexLock, options: .withoutOverwriting)
    let pinned = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    try paired.materialise(commit: pinned)
    #expect(FileManager.default.fileExists(atPath: indexLock.path))
    #expect(try git(["status", "--porcelain"], in: root).isEmpty)
    #expect(try git(["for-each-ref", "refs/remotes"], in: root).isEmpty, "Preparation does not refresh the baseline")
  }

  /// The live checkout is still prepared when its validation checkout cannot be, because nobody asked for validation yet.
  @Test func preparationSkipsAnUnavailablePair() async throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    try addPackage(to: root)
    let sub = root.appending(path: "Sub")
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let live = root.appending(path: ".build/agt/swiftpm/root")

    /// Prepares the checkout from scratch and expects only the live one to be ready.
    func prepareLiveOnly() async throws {
      try? FileManager.default.removeItem(at: live)
      try await PrepareCommand.prepare(repoPath: root.path)
      #expect(FileManager.default.fileExists(atPath: live.path))
      #expect(!FileManager.default.fileExists(atPath: paired.path))
    }

    try "local\n".write(to: sub.appending(path: "file.txt"), atomically: true, encoding: .utf8)
    try await prepareLiveOnly()

    _ = try commitAll(in: sub)
    _ = try commitAll(in: root)
    try await prepareLiveOnly()

    _ = try git(["push", "--quiet", "origin", "HEAD:refs/heads/main"], in: sub)
    let lock = try RepositoryOperationLock(repoPath: root.path, paths: paired.lockPaths)
    try await prepareLiveOnly()
    withExtendedLifetime(lock) {}
  }

  /// A checkout already at the requested commit is left alone only when its submodules are pristine too.
  @Test func pairedCheckoutCleansStraySubmoduleFiles() throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let commit = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    // Git refuses to clone a submodule from a local path unless told otherwise, so finish the first checkout here.
    #expect(throws: ToolError.self) { try paired.materialise(commit: commit) }
    let tree = URL(fileURLWithPath: paired.path)
    _ = try git(["-c", "protocol.file.allow=always", "submodule", "--quiet", "update", "--init"], in: tree)
    let stray = tree.appending(path: "Sub/stray.log")
    try Data().write(to: stray)
    try paired.materialise(commit: commit)
    #expect(!FileManager.default.fileExists(atPath: stray.path))
  }

  @Test func pairedCheckoutRefusesACheckoutItDidNotCreate() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let foreign = URL(fileURLWithPath: paired.path)
    try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: true)
    _ = try git(["init", "--quiet"], in: foreign)
    let precious = foreign.appendingPathComponent("precious.txt")
    try "keep\n".write(to: precious, atomically: true, encoding: .utf8)
    let commit = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)

    #expect(throws: ToolError.self) { try paired.materialise(commit: commit) }
    #expect(FileManager.default.fileExists(atPath: precious.path))
  }

  @Test func pairedCheckoutRefusesACheckoutMovedOntoABranch() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let commit = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    try paired.materialise(commit: commit)
    _ = try git(["switch", "--quiet", "-c", "someone-elses-work"], in: URL(fileURLWithPath: paired.path))

    #expect(throws: ToolError.self) { try paired.materialise(commit: commit) }
  }

  @Test func pairedCheckoutRefusesRedirectedState() throws {
    let root = try makeRepo()
    let elsewhere = try makeRepo()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: elsewhere)
    }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    try FileManager.default.createDirectory(at: root.appendingPathComponent(".build"), withIntermediateDirectories: true)
    try paired.checkLocation()

    try FileManager.default.createSymbolicLink(atPath: paired.directory, withDestinationPath: elsewhere.path)
    #expect(throws: ToolError.self) { try paired.checkLocation() }
  }

  @Test func pairedCheckoutAcceptsASourceUnderPrivate() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    // The shell reports temporary directories as /private/var, while Foundation strips /private from existing paths.
    let real = try #require(realpath(root.path, nil))
    defer { free(real) }
    let source = ValidationProcess(workingDirectory: String(cString: real))
    let paired = ValidationCheckout(source: source)
    let commit = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)

    try paired.checkLocation()
    try paired.materialise(commit: commit)
    #expect(try paired.snapshotPath("Tracked.swift").hasSuffix("/.build/agt-validation/root (validation)/Tracked.swift"))
  }

  @Test func snapshotPathsMapIntoTheCheckoutAndCannotEscapeIt() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    try paired.materialise(commit: try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines))
    let checkout = URL(fileURLWithPath: paired.path).resolvingSymlinksInPath()

    #expect(try paired.snapshotPath("Tracked.swift") == checkout.appendingPathComponent("Tracked.swift").path)
    #expect(try paired.snapshotPath(root.appendingPathComponent("Tracked.swift").path) == checkout.appendingPathComponent("Tracked.swift").path)
    #expect(throws: ToolError.self) { try paired.snapshotPath("../outside") }
    #expect(throws: ToolError.self) { try paired.snapshotPath("/usr/bin") }
  }

  @Test func aRunningStepStopsPromptlyWhenAsked() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let started = Date.now
    let result = try ValidationProcess(workingDirectory: root.path).runLogged(
      ["sleep", "30"],
      logPath: root.appendingPathComponent("sleep.log").path,
      outputMode: .quiet,
      shouldStop: { Date.now.timeIntervalSince(started) > 0.5 }
    )
    #expect(result.status != 0)
    #expect(Date.now.timeIntervalSince(started) < 5)
  }

  @Test func anInterruptedStepIsRecordedAsStopped() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let runner = StepRunner(repoPath: root.path, outputMode: .quiet)
    runner.shouldStop = { true }
    #expect(throws: (any Error).self) {
      try runner.run(title: "Sleep", summary: "sleep", arguments: ["sleep", "30"], logPath: root.appendingPathComponent("sleep.log").path)
    }
    #expect(runner.summaryLines == ["STOP sleep"])
  }

  /// An older version may have passed with warnings that now fail, and earlier records do not name their version.
  @Test func aPassFromAnotherVersionDoesNotSatisfyAWait() throws {
    let current = BackgroundStatus(state: .passed, pid: 1, commit: "abc", started: .now)
    #expect(current.waitFailure(currentCommit: "abc", requireFull: true) == nil)

    var saved = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(current)) as? [String: Any])
    for version in ["AgentTools v4.10.0.", nil] {
      saved["tool"] = version
      let status = try JSONDecoder().decode(BackgroundStatus.self, from: JSONSerialization.data(withJSONObject: saved))
      #expect(status.waitFailure(currentCommit: "abc", requireFull: true) != nil)
    }
  }

  @Test func onlyTheTokenHolderOwnsARunningValidation() {
    var status = BackgroundStatus(state: .running, pid: 1, commit: "abc", started: .now, token: "mine")
    #expect(status.isOwned(byToken: "mine"))
    #expect(!status.isOwned(byToken: "theirs"))
    status.state = .cancelled
    #expect(!status.isOwned(byToken: "mine"))
  }

  @Test func backgroundOptionsParse() throws {
    let command = try ValidateCommand.parse(["--full", "--background"])
    #expect(throws: (any Error).self) { try ValidateCommand.parse(["--fast"]) }
    #expect(command.background)
    #expect(try ValidateCommand.parse(["--status"]).status)
    #expect(try ValidateCommand.parse(["--wait"]).wait)
    #expect(try ValidateCommand.parse(["--background-worker"]).backgroundWorker)
  }

  @Test func workerArgumentsReplaceBackgroundWithTheWorkerFlag() {
    #expect(
      BackgroundLauncher.workerArguments(from: ["validate", "--full", "--background", "--platforms", "macOS"])
        == ["validate", "--full", "--platforms", "macOS", "--background-worker"]
    )
  }

  /// Committed validation should identify an ignored local package before asking Xcode to resolve it.
  @Test(arguments: ["project.xcproj", "project.pbxproj"])
  func ignoredLocalPackage(_ format: String) throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = root.appending(path: "Lab.xcodeproj")
    let local = root.appending(path: "Dependencies/Kit")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
    try Data().write(to: local.appending(path: "Package.swift"))
    try ".build/\nDependencies/\n".write(to: root.appending(path: ".gitignore"), atomically: true, encoding: .utf8)
    let contents =
      format == "project.xcproj"
      ? #"{"packages":[{"kind":"local","path":"Dependencies/Kit"},{"kind":"remote","path":"Ignored"}]}"#
      : "isa = XCLocalSwiftPackageReference; relativePath = Dependencies/Kit;"
    try contents.write(to: project.appending(path: format), atomically: true, encoding: .utf8)
    _ = try git(["add", "."], in: root)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Lab"], in: root)
    #expect(ValidationDiscovery.project(override: nil, repoPath: root.path) != nil)
    #expect(ValidationDiscovery.fingerprintFiles(repoPath: root.path).contains("Lab.xcodeproj/\(format)"))
    #expect(ValidationDiscovery.referencedPackages(container: ["-project", project.path]) == [local.path])
    let config = try ValidateCommand.parse(["--full", "--plan"]).config(repoPath: root.path)
    let error = try #require(throws: ToolError.self) { try ValidationTool(config: config, repoPath: root.path).run() }
    #expect(error.description.contains("Lab.xcodeproj"))
    #expect(error.description.contains("Dependencies/Kit"))
    #expect(error.description.contains("--target"))
    #expect(FileManager.default.fileExists(atPath: local.appending(path: "Package.swift").path))

    // A change to app source builds the same project, so it needs the same explanation.
    _ = try git(["switch", "--quiet", "-c", "feature/test"], in: root)
    try "let a = 2\n".write(to: root.appending(path: "Tracked.swift"), atomically: true, encoding: .utf8)
    _ = try commitAll(in: root)
    let changed = try ValidateCommand.parse(["--plan"]).config(repoPath: root.path)
    let scoped = try #require(throws: ToolError.self) { try ValidationTool(config: changed, repoPath: root.path).run() }
    #expect(scoped.description.contains("Dependencies/Kit"))
  }

  /// Old Xcode and SwiftPM bundles must not survive a resource move in either direction, but downloaded dependencies must.
  @Test func movingResourcesInvalidatesProducts() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let files = FileManager.default
    let outputs = ["DerivedData", "packages/Kits/One/DerivedData", "root/DerivedData", "swiftpm/root", "swiftpm/packages/Kits/One"]
    let dependencies = outputs.map { $0.hasPrefix("swiftpm") ? "\($0)/checkouts/Dep" : "\($0)/SourcePackages/checkouts/Dep" }
    let cache = URL(fileURLWithPath: paired.path).appending(path: ".build/agt")

    /// Commit the resource in the package that owns it at this revision.
    func revision(_ owner: String) throws -> String {
      let directory = root.appending(path: "Sources/\(owner)/Seeds")
      try files.createDirectory(at: directory, withIntermediateDirectories: true)
      try Data().write(to: directory.appending(path: "seed.txt"))
      _ = try git(["add", "Sources"], in: root)
      _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", owner], in: root)
      return try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    }

    let first = try revision("One")
    try files.removeItem(at: root.appending(path: "Sources/One"))
    let second = try revision("Two")
    try paired.materialise(commit: first)
    for next in [second, first] {
      let products = outputs.map { cache.appending(path: "\($0)/Build/Products/Old.bundle") }
      for directory in products + dependencies.map({ cache.appending(path: $0) }) {
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
      }
      for scratch in outputs where scratch.hasPrefix("swiftpm") {
        try Data().write(to: cache.appending(path: "\(scratch)/workspace-state.json"))
      }
      try paired.materialise(commit: next)
      for product in products {
        #expect(files.fileExists(atPath: product.path) == false)
      }
      for dependency in dependencies {
        #expect(files.fileExists(atPath: cache.appending(path: dependency).path), "\(dependency)")
      }
    }
  }

  /// Deleting source or ordinary documentation keeps warm products; deleting a possible resource does not.
  @Test(arguments: [("Old.swift", false), ("Docs/Old.md", false), ("Sources/One/Resources/Old.md", true), ("Old.json", true), ("Kit/Package.swift", true)])
  func onlyRemovedResourcesClearProducts(path: String, clears: Bool) throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let file = root.appending(path: path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data().write(to: file)
    let before = try commitAll(in: root)
    try FileManager.default.removeItem(at: file)
    let after = try commitAll(in: root)

    try paired.materialise(commit: before)
    let product = URL(fileURLWithPath: paired.path).appending(path: ".build/agt/DerivedData/Build/Products/App")
    try FileManager.default.createDirectory(at: product, withIntermediateDirectories: true)
    try paired.materialise(commit: after)
    #expect(FileManager.default.fileExists(atPath: product.path) != clears)
  }

  /// A resource that leaves a submodule only shows in the parent as a new submodule commit.
  @Test func submoduleResourceMovesClearProducts() throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    let sub = root.appending(path: "Sub")
    let paired = ValidationCheckout(source: ValidationProcess(workingDirectory: root.path))
    let start = try commitAll(in: root)

    try "let b = 1\n".write(to: sub.appending(path: "New.swift"), atomically: true, encoding: .utf8)
    _ = try commitAll(in: sub)
    let edited = try commitAll(in: root)
    #expect(!paired.mayRemoveResources(from: start, to: edited))

    try FileManager.default.createDirectory(at: sub.appending(path: "Two"), withIntermediateDirectories: true)
    _ = try git(["mv", "file.txt", "Two/file.txt"], in: sub)
    _ = try commitAll(in: sub)
    let moved = try commitAll(in: root)
    #expect(paired.mayRemoveResources(from: edited, to: moved))
    #expect(paired.mayRemoveResources(from: moved, to: edited))

    // A commit this checkout does not have cannot be compared, so assume the worst.
    _ = try git(["update-index", "--cacheinfo", "160000,\(String(repeating: "1", count: 40)),Sub"], in: root)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Unknown"], in: root)
    let unknown = try git(["rev-parse", "HEAD"], in: root).trimmingCharacters(in: .newlines)
    #expect(paired.mayRemoveResources(from: moved, to: unknown))
  }

  @Test func pairedCheckoutReusesBuildsAndTestsThePinnedCommit() throws {
    let root = try makeRepo()
    defer { try? FileManager.default.removeItem(at: root) }
    let source = ValidationProcess(workingDirectory: root.path)
    let paired = ValidationCheckout(source: source)
    let config = try ValidateCommand.parse([]).config(repoPath: root.path)
    let initial = try ValidationSnapshot(process: source, config: config)
    _ = try git(["switch", "-c", "feature/test"], in: root)
    let tracked = root.appendingPathComponent("Tracked.swift")
    try "let a = 2\n".write(to: tracked, atomically: true, encoding: .utf8)
    #expect(throws: ToolError.self) { try ValidationSnapshot(process: source, config: config) }
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Change source"], in: root)
    let updated = try ValidationSnapshot(process: source, config: config)
    #expect(updated.baseline == initial.commit)
    #expect(try updated.changedPaths(using: source) == ["Tracked.swift"])

    try paired.materialise(commit: initial.commit)
    let checkout = URL(fileURLWithPath: paired.path)
    let build = checkout.appendingPathComponent(".build/agt")
    try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
    let cached = build.appendingPathComponent("cached")
    let generated = checkout.appendingPathComponent("generated.log")
    try Data().write(to: cached)
    try Data().write(to: generated)
    try paired.materialise(commit: updated.commit)
    #expect(FileManager.default.fileExists(atPath: cached.path))
    #expect(!FileManager.default.fileExists(atPath: generated.path))
    #expect(try String(contentsOf: checkout.appendingPathComponent("Tracked.swift"), encoding: .utf8) == "let a = 2\n")

    let other = root.appendingPathComponent(".build/other")
    _ = try git(["worktree", "add", "--detach", other.path, initial.commit], in: root)
    let otherPair = ValidationCheckout(source: ValidationProcess(workingDirectory: other.path))
    try otherPair.materialise(commit: initial.commit)
    try paired.materialise(commit: initial.commit)
    #expect(otherPair.path == other.appendingPathComponent(".build/agt-validation/other (validation)").path)
    #expect(paired.path != otherPair.path)
    #expect(try git(["rev-parse", "HEAD"], in: other) == initial.commit + "\n")
    #expect(try git(["rev-parse", "HEAD"], in: root) == updated.commit + "\n")
    #expect(try String(contentsOf: checkout.appendingPathComponent("Tracked.swift"), encoding: .utf8) == "let a = 1\n")
  }

  @Test func committedValidationRefusesDirtyAndUnpushedSubmodules() throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse(["--full"]).config(repoPath: root.path)
    let sub = root.appendingPathComponent("Sub")
    #expect(throws: Never.self) { try ValidationSnapshot(process: source, config: config) }

    try "dirty\n".write(to: sub.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
    #expect(throws: ToolError.self) { try ValidationSnapshot(process: source, config: config) }

    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Local only"], in: sub)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Bump"], in: root)
    let unpushed = #expect(throws: ToolError.self) { try ValidationSnapshot(process: source, config: config) }
    #expect(unpushed?.description.contains("Push the committed changes in these submodules") == true)
    #expect(unpushed?.description.contains("Sub") == true)

    _ = try git(["push", "--quiet", "origin", "HEAD:refs/heads/integration/app"], in: sub)
    #expect(throws: Never.self) { try ValidationSnapshot(process: source, config: config) }
  }

  /// Only the scheme's upgrade stamp may change without requiring another submodule test.
  @Test func submoduleSchemeSelection() throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    let sub = root.appending(path: "Sub")
    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse(["--full"]).config(repoPath: root.path)

    /// Publishes a scheme revision and records its gitlink in the parent.
    func record(_ version: Int, action: String = "Debug") throws {
      let scheme = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Scheme
           LastUpgradeVersion = "\(version)"
           version = "1.7">
           <TestAction buildConfiguration="\(action)"/>
        </Scheme>
        """
      try scheme.write(to: sub.appending(path: "Example.xcscheme"), atomically: true, encoding: .utf8)
      _ = try git(["add", "Example.xcscheme"], in: sub)
      for repo in [sub, root] {
        _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Update scheme"], in: repo)
      }
      _ = try git(["push", "--quiet", "origin", "HEAD:refs/heads/main"], in: sub)
    }

    try record(2700)
    _ = try git(["switch", "--quiet", "-c", "feature/test"], in: root)
    try record(2720)
    let upgrade = try ValidationSnapshot(process: source, config: config)
    #expect(try upgrade.changedPaths(using: source).isEmpty)
    try record(2730, action: "Release")
    #expect(try ValidationSnapshot(process: source, config: config).changedPaths(using: source) == ["Sub"])
  }

  @Test func fullValidationFindsSubmodulesTheBranchMoved() throws {
    let (root, remote) = try makeRepoWithSubmodule()
    defer {
      try? FileManager.default.removeItem(at: root)
      try? FileManager.default.removeItem(at: remote)
    }
    let source = ValidationProcess(workingDirectory: root.path)
    let config = try ValidateCommand.parse(["--full"]).config(repoPath: root.path)
    _ = try git(["switch", "--quiet", "-c", "feature/test"], in: root)
    #expect(try ValidationSnapshot(process: source, config: config).changedPaths(using: source).isEmpty)

    let sub = root.appendingPathComponent("Sub")
    try "two\n".write(to: sub.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Change"], in: sub)
    _ = try git(["push", "--quiet", "origin", "HEAD:refs/heads/main"], in: sub)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qam", "Bump"], in: root)
    #expect(try ValidationSnapshot(process: source, config: config).changedPaths(using: source) == ["Sub"])
  }

  /// Creates a repository with a submodule `Sub` cloned from a bare remote, both at a pushed commit.
  private func makeRepoWithSubmodule() throws -> (root: URL, remote: URL) {
    let remote = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AgentTools-SubRemote-\(UUID().uuidString).git")
    _ = try git(["init", "--quiet", "--bare", "--initial-branch=main", remote.path], in: URL(fileURLWithPath: NSTemporaryDirectory()))
    let seed = try makeRepo()
    defer { try? FileManager.default.removeItem(at: seed) }
    try "one\n".write(to: seed.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
    _ = try git(["add", "file.txt"], in: seed)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Seed"], in: seed)
    _ = try git(["push", "--quiet", remote.path, "HEAD:refs/heads/main"], in: seed)

    let root = try makeRepo()
    _ = try git(["-c", "protocol.file.allow=always", "submodule", "--quiet", "add", remote.path, "Sub"], in: root)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-qm", "Add submodule"], in: root)
    return (root, remote)
  }

  /// Creates a git repository with one committed file and an ignore rule for logs.
  private func makeRepo() throws -> URL {
    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AgentTools-Background-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    _ = try git(["init", "--quiet", "--initial-branch=main"], in: url)
    try "*.log\n.build/\n".write(to: url.appendingPathComponent(".gitignore"), atomically: true, encoding: .utf8)
    try "let a = 1\n".write(to: url.appendingPathComponent("Tracked.swift"), atomically: true, encoding: .utf8)
    _ = try git(["add", "."], in: url)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", "Initial"], in: url)
    return url
  }

  /// Commits a manifest that makes the repository a Swift package with no dependencies.
  private func addPackage(to root: URL) throws {
    let manifest = """
      // swift-tools-version: 6.2
      import PackageDescription
      let package = Package(name: "Example", targets: [.target(name: "Example", path: ".", sources: ["Tracked.swift"])])
      """
    try manifest.write(to: root.appending(path: "Package.swift"), atomically: true, encoding: .utf8)
    _ = try commitAll(in: root)
  }

  /// Commits everything in a repository, even when nothing changed, and returns the new commit.
  private func commitAll(in directory: URL) throws -> String {
    _ = try git(["add", "--all"], in: directory)
    _ = try git(["-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--allow-empty", "-qm", "Change"], in: directory)
    return try git(["rev-parse", "HEAD"], in: directory).trimmingCharacters(in: .newlines)
  }

  /// Runs a git command in a directory and returns its output.
  private func git(_ arguments: [String], in directory: URL) throws -> String {
    let result = try ValidationProcess(workingDirectory: directory.path).capture(["git"] + arguments)
    #expect(result.status == 0)
    return result.stdout
  }
}
