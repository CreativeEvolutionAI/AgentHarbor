import XCTest

@testable import HarborCore

final class CoreTests: XCTestCase {
  func testValidation() throws {
    var p = Profile()
    p.name = "Test"
    p.host = "dev-box"
    XCTAssertNoThrow(try p.validate())
    for host in ["-oProxyCommand=touch x", "bad\n", "me@host:2200", "-a", "name;foo"] {
      p.host = host
      XCTAssertThrowsError(try p.validate())
    }
    for value in [
      "file:///tmp", "smb://dev:secret@example.org/files", "https://example.org/share?secret=a",
    ] {
      XCTAssertThrowsError(try Profile.mountURL(value))
    }
    for name in [".", "..", "dir/file", "../demo", "test\n", "a;echo", "-x"] {
      XCTAssertThrowsError(try Profile.project(name))
    }
    XCTAssertEqual(try Profile.project("绿联 01"), "绿联 01")
    XCTAssertEqual(quoted("a'b"), "'a'\\''b'")
  }
}
