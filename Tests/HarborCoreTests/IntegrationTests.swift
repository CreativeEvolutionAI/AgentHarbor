import XCTest

@testable import HarborCore

final class IntegrationTests: XCTestCase {
  // Explicitly opt in. Only creates a unique temporary project under a known mapped share.
  func testMappedSSH() throws {
    let env = ProcessInfo.processInfo.environment
    guard let alias = env["HARBOR_TEST_HOST"], let storage = env["HARBOR_TEST_STORAGE"],
      let remote = env["HARBOR_TEST_ROOT"]
    else { throw XCTSkip("Supply mapped SSH integration environment") }
    var p = Profile()
    p.name = "Integration"
    p.host = alias
    p.remote = remote
    p.storage = storage
    try p.validate()
    try Workspace.verifyMapping(p)
    let name = "HarborTest-" + UUID().uuidString
    let remoteProject = try p.path(name, remote: true)
    let local = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    let dir = URL(fileURLWithPath: try p.path(name, remote: false))
    let fm = FileManager.default
    try fm.createDirectory(at: local, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: local) }
    try Workspace.create(p, name: name, remote: true, git: true)
    defer {
      let command =
        "cd " + quoted(remoteProject)
        + " && test -d .git && test ! -L .git && test -z \"$(git ls-files)\" && rm -rf .git && rm -f hello.py result.txt && cd .. && rmdir "
        + quoted(name)
      _ = try? Workspace.ssh(p, command)
    }
    XCTAssertTrue(try Workspace.projects(p, ssh: true).contains(name))
    for _ in 0..<35 {
      if fm.fileExists(atPath: dir.path) { break }
      Thread.sleep(forTimeInterval: 1)
    }
    let sync = try Sync(
      local: local, storage: dir,
      history: local.deletingLastPathComponent().appendingPathComponent(name + "-state"))
    defer {
      try? fm.removeItem(
        at: local.deletingLastPathComponent().appendingPathComponent(name + "-state"))
    }
    try Data("print(sum(range(101)))".utf8).write(to: local.appendingPathComponent("hello.py"))
    XCTAssertEqual(try sync.apply(sync.preview()), 1)
    let out = try Workspace.ssh(
      p,
      "cd " + quoted(remoteProject)
        + " && codex -c 'sandbox_mode=\"workspace-write\"' sandbox -- sh -c 'python3 hello.py > result.txt && cat result.txt'"
    )
    XCTAssertEqual(out, "5050")
    for _ in 0..<35 {
      if fm.fileExists(atPath: dir.appendingPathComponent("result.txt").path) { break }
      Thread.sleep(forTimeInterval: 1)
    }
    XCTAssertEqual(try sync.apply(sync.preview()), 1)
    XCTAssertEqual(try String(contentsOf: local.appendingPathComponent("result.txt")), "5050\n")
  }
}
