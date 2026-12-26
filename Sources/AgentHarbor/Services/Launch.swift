import AppKit
import HarborCore

enum Launch {
  static func terminal(_ command: String) throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("AgentHarbor-" + UUID().uuidString)
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    let script = dir.appendingPathComponent("AgentHarbor.command")
    let text =
      "#!/bin/zsh\n/bin/rm -f -- \"$0\"\n/bin/rmdir \"\u{24}{0:h}\" 2>/dev/null || true\n" + command
      + "\n"
    try Data(text.utf8).write(to: script, options: .withoutOverwriting)
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
    guard NSWorkspace.shared.open(script) else { throw HarborError("Terminal") }
  }
  static func mount(_ address: String) throws {
    let url = try Profile.mountURL(address)
    if url.scheme?.lowercased() == "https" {
      try terminal(
        "/sbin/mount_webdav -i " + quoted(url.absoluteString) + " " + quoted(try webFolder(url)))
    } else if !NSWorkspace.shared.open(url) {
      throw HarborError("Finder")
    }
  }
  private static func webFolder(_ url: URL) throws -> String {
    guard let host = url.host, host != ".", host != "..", !host.contains("/") else {
      throw HarborError("WebDAV host")
    }
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "AgentHarbor-WebDAV"
    ).appendingPathComponent(host)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty else {
      throw HarborError(tr("WebDAV 挂载点非空。", "WebDAV mount point is not empty."))
    }
    return dir.path
  }
  static func deepLink(_ raw: String) throws {
    guard let url = URL(string: raw), NSWorkspace.shared.open(url) else {
      throw HarborError(tr("找不到对应应用。", "No matching app installed."))
    }
  }
}
