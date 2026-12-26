import XCTest

@testable import HarborCore

final class SyncTests: XCTestCase {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  var l: URL { root.appendingPathComponent("local") }
  var r: URL { root.appendingPathComponent("store") }
  var h: URL { root.appendingPathComponent("state") }
  var sync: Sync!
  override func setUpWithError() throws {
    for u in [l, r] {
      try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    }
    sync = try Sync(local: l, storage: r, history: h)
  }
  override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
  func write(_ text: String, _ url: URL) throws { try Data(text.utf8).write(to: url) }
  func testRoundTrip() throws {
    let a = l.appendingPathComponent("hello.txt")
    let b = r.appendingPathComponent("hello.txt")
    try write("one", a)
    XCTAssertEqual(try sync.apply(sync.preview()), 1)
    XCTAssertEqual(try String(contentsOf: b), "one")
    try write("two", b)
    XCTAssertEqual(try sync.apply(sync.preview()), 1)
    XCTAssertEqual(try String(contentsOf: a), "two")
    XCTAssertTrue(
      FileManager.default.fileExists(atPath: l.appendingPathComponent(".harbor-backups").path))
    XCTAssertEqual(try sync.preview().changes.count, 0)
    try write("3", a)
    try write("4", b)
    XCTAssertEqual(try sync.preview().conflicts, 1)
    XCTAssertEqual(try sync.apply(sync.preview()), 0)
    XCTAssertEqual(try String(contentsOf: a), "3")
    try FileManager.default.removeItem(at: a)
    XCTAssertEqual(try sync.preview().conflicts, 1)
    XCTAssertEqual(try String(contentsOf: b), "4")
  }
  func testStaleAndExclusions() throws {
    try write("a", l.appendingPathComponent("a"))
    let old = try sync.preview()
    try write("b", l.appendingPathComponent("a"))
    XCTAssertThrowsError(try sync.apply(old))
    for excluded in [".env", ".env.qa", "id_rsa", "cert.pem", "foo.key", ".DS_Store"] {
      try write("x", l.appendingPathComponent(excluded))
    }
    XCTAssertEqual(try sync.preview().count, 1)
    XCTAssertThrowsError(try Sync(local: l, storage: l.appendingPathComponent("b"), history: h))
    try FileManager.default.removeItem(at: r)
    XCTAssertThrowsError(try sync.preview())
  }
  func testSymlink() throws {
    let fm = FileManager.default
    let dir = l.appendingPathComponent("sub")
    try fm.createDirectory(at: dir, withIntermediateDirectories: false)
    try write("test", dir.appendingPathComponent("x"))
    try fm.createSymbolicLink(at: r.appendingPathComponent("sub"), withDestinationURL: root)
    XCTAssertThrowsError(try sync.apply(sync.preview()))
    XCTAssertFalse(fm.fileExists(atPath: root.appendingPathComponent("x").path))
  }
  func testWorkspace() throws {
    var p = Profile()
    p.name = "demo"
    p.storage = l.path
    try Workspace.create(p, name: "项目 One", remote: false, git: false)
    XCTAssertEqual(try Workspace.projects(p, ssh: false), ["项目 One"])
    XCTAssertThrowsError(try Workspace.create(p, name: "项目 One", remote: false, git: false))
    XCTAssertThrowsError(try Workspace.root("/Volumes/nonexistent-" + UUID().uuidString))
  }
  func testAgent() throws {
    var p = Profile()
    p.name = "Test"
    p.host = "studio"
    p.agent = .custom
    p.binary = "tool"
    p.arguments = "one two\n'$(id)"
    let s = try p.launch("Example", onSSH: true)
    XCTAssertTrue(s.contains("StrictHostKeyChecking=yes"))
    XCTAssertFalse(s.contains("HTTPS_PROXY"))
    p.proxyPort = "8080"
    XCTAssertTrue(try p.launch("Example", onSSH: true).contains("127.0.0.1:18789:127.0.0.1:8080"))
    XCTAssertFalse(try p.launch("Example", onSSH: true, terminal: true).contains("HTTPS_PROXY"))
  }
}
