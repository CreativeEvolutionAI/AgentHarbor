import Foundation

public enum Workspace {
  public static func run(_ executable: String, _ args: [String], timeout: TimeInterval = 28) throws
    -> String
  {
    let task = Process()
    let pipe = Pipe()
    task.executableURL = URL(fileURLWithPath: executable)
    task.arguments = args
    task.standardInput = FileHandle.nullDevice
    task.standardOutput = pipe
    task.standardError = pipe
    try task.run()
    let stop = DispatchWorkItem { if task.isRunning { task.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: stop)
    defer { stop.cancel() }
    let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    let text = String(decoding: bytes, as: UTF8.self).trimmingCharacters(
      in: .whitespacesAndNewlines)
    guard task.terminationStatus == 0 else {
      throw HarborError(
        text.isEmpty
          ? tr("操作超时或失败，请检查路径和权限。", "Timeout or failure. Check paths and permissions.")
          : String(text.suffix(1200)))
    }
    return text
  }
  public static func ssh(_ profile: Profile, _ command: String) throws -> String {
    try run("/usr/bin/ssh", profile.ssh(command))
  }
  public static func root(_ path: String) throws -> URL {
    let url = URL(fileURLWithPath: try Profile.folder(path), isDirectory: true)
    let fm = FileManager.default
    let webDAV =
      fm.homeDirectoryForCurrentUser.appendingPathComponent("AgentHarbor-WebDAV").path + "/"
    if url.path.hasPrefix("/Volumes/") || url.path.hasPrefix(webDAV) {
      let volumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []
      guard
        volumes.contains(where: {
          ($0.path.hasPrefix("/Volumes/") || $0.path.hasPrefix(webDAV))
            && (url.path + "/").hasPrefix($0.path + "/")
        })
      else {
        throw HarborError(tr("存储未挂载，请重新连接并检查路径。", "Volume offline. Reconnect and check the path."))
      }
    }
    let v = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard v.isDirectory == true && v.isSymbolicLink != true else {
      throw HarborError(tr("请选择真实目录。", "Choose a real folder."))
    }
    return url
  }

  public static func projects(_ p: Profile, ssh useSSH: Bool) throws -> [String] {
    try p.validate()
    let names: [String]
    if useSSH {
      let command =
        "cd " + quoted(try Profile.folder(p.remote))
        + " && for d in ./*; do if [ -d \"$d\" ] && [ ! -L \"$d\" ]; then printf '%s\\0' \"${d#./}\"; fi; done"
      names = try ssh(p, command).split(separator: "\0").map(String.init)
    } else {
      let urls = try FileManager.default.contentsOfDirectory(
        at: root(p.storage), includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
        options: .skipsHiddenFiles)
      names = urls.compactMap { url in
        guard let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
          v.isDirectory == true, v.isSymbolicLink != true
        else { return nil }
        return url.lastPathComponent
      }
    }
    return names.compactMap { try? Profile.project($0) }.sorted {
      $0.localizedStandardCompare($1) == .orderedAscending
    }
  }

  public static func create(_ p: Profile, name: String, remote: Bool, git: Bool) throws {
    let path = try p.path(name, remote: remote)
    if remote {
      let initGit = git ? "command -v git >/dev/null || { echo 'Git unavailable'; exit 1; }; " : ""
      _ = try ssh(
        p,
        "set -e; " + initGit + "cd " + quoted(try Profile.folder(p.remote)) + "; mkdir "
          + quoted(try Profile.project(name))
          + (git ? "; cd " + quoted(path) + "; git init -q -b main" : ""))
    } else {
      _ = try root(p.storage)
      try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
      if git { _ = try run("/usr/bin/git", ["-C", path, "init", "-q", "-b", "main"]) }
    }
  }
  public static func diagnose(_ p: Profile) throws -> String {
    try p.validate()
    var lines: [String] = []
    if !p.storage.isEmpty {
      do { lines.append("Finder ✓  " + (try root(p.storage)).path) } catch {
        lines.append("Finder ×  " + error.localizedDescription)
      }
    }
    if !p.host.isEmpty {
      let dir = quoted(try Profile.folder(p.remote))
      let tools = ["git", "node", "python3", "codex", "claude", "gemini", "opencode", "aider"]
      var command =
        "set -e; cd " + dir
        + "; echo SSH ✓; hostname; pwd; if test -w .; then echo 'Write ✓'; else echo 'Write ×'; fi; "
      command +=
        "for tool in " + tools.joined(separator: " ") + "; do command -v \"$tool\" || :; done; "
      command +=
        "if command -v codex >/dev/null; then codex --version; if codex login status >/dev/null 2>&1; then echo 'Codex login ✓'; else echo 'Codex login ×'; fi; if codex sandbox -- /bin/echo 'Codex sandbox ✓'; then :; else echo 'Codex sandbox ×'; fi; fi"
      do { lines.append(try ssh(p, command)) } catch {
        lines.append("SSH ×  " + error.localizedDescription)
      }
    }
    return lines.joined(separator: "\n")
  }
  public static func verifyMapping(_ p: Profile) throws {
    let dir = try root(p.storage)
    let nonce = UUID().uuidString
    let file = dir.appendingPathComponent(".harbor-check-" + nonce)
    try Data(nonce.utf8).write(to: file, options: .withoutOverwriting)
    defer { try? FileManager.default.removeItem(at: file) }
    let result = try ssh(
      p, "cat " + quoted(try Profile.folder(p.remote) + "/" + file.lastPathComponent))
    guard result == nonce else { throw HarborError(tr("两端不是同一目录。", "The roots don't match.")) }
  }
}
