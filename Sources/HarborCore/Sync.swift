import CryptoKit
import Foundation

public struct SyncPlan: Equatable {
  public enum Direction: String { case push, pull, conflict }
  public struct Change: Equatable, Identifiable {
    public let path: String
    public let direction: Direction
    public var id: String { path }
  }
  public let changes: [Change]
  public var count: Int { changes.filter { $0.direction != .conflict }.count }
  public var conflicts: Int { changes.count - count }
  fileprivate let local, storage, base: [String: String]
}

public struct Sync {
  let left, right, state: URL
  private let fm = FileManager.default
  private static let excluded: Set<String> = [
    ".git", ".hg", ".svn", ".ssh", ".aws", ".gnupg", ".codex", ".DS_Store", ".venv", "venv",
    "node_modules", ".build", "__pycache__", ".next", "dist", "build", "target", "#recycle",
    ".harbor-backups", "id_rsa", "id_ed25519", ".npmrc", ".netrc", ".env",
  ]
  public init(local: URL, storage: URL, history: URL) throws {
    left = local.standardizedFileURL
    right = storage.standardizedFileURL
    let a = left.resolvingSymlinksInPath().path + "/"
    let b = right.resolvingSymlinksInPath().path + "/"
    guard !a.hasPrefix(b), !b.hasPrefix(a), left.path != "/", right.path != "/" else {
      throw HarborError(tr("不能同步相同或嵌套的目录。", "Choose separate, non-nested folders."))
    }
    state = history.appendingPathComponent(
      Self.hex(SHA256.hash(data: Data((a + "\0" + b).utf8))) + ".json")
  }
  static func hex(_ data: SHA256.Digest) -> String {
    data.map { String(format: "%02x", $0) }.joined()
  }
  static func digest(_ url: URL) throws -> String {
    let f = try FileHandle(forReadingFrom: url)
    defer { try? f.close() }
    var hash = SHA256()
    while let data = try f.read(upToCount: 1024 * 1024), !data.isEmpty { hash.update(data: data) }
    return hex(hash.finalize())
  }
  private func requireDir(_ url: URL) throws {
    let v = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard v.isDirectory == true, v.isSymbolicLink != true else {
      throw HarborError(tr("路径不是普通目录", "Not a regular directory") + " · " + url.path)
    }
  }
  private func scan(_ root: URL) throws -> [String: String] {
    try requireDir(root)
    var files: [String: String] = [:]
    let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey]
    func walk(_ directory: URL, _ prefix: String) throws {
      for url in try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
      {
        let name = url.lastPathComponent
        let rel = prefix + name
        if Self.excluded.contains(name) || name.hasPrefix(".env.") || name.hasPrefix(".harbor-")
          || name.hasPrefix("._")
          || ["pem", "key", "p12", "pfx"].contains(url.pathExtension.lowercased())
        {
          continue
        }
        let v = try url.resourceValues(forKeys: keys)
        if v.isSymbolicLink == true { continue }
        if v.isDirectory == true {
          try walk(url, rel + "/")
        } else if v.isRegularFile == true {
          files[rel] = try Self.digest(url)
        }
      }
    }
    try walk(root, "")
    return files
  }
  public func preview() throws -> SyncPlan {
    let l = try scan(left)
    let r = try scan(right)
    let base =
      try fm.fileExists(atPath: state.path)
      ? JSONDecoder().decode([String: String].self, from: Data(contentsOf: state)) : [:]
    var changes: [SyncPlan.Change] = []
    let paths = Set(l.keys).union(r.keys)
    let variants = Dictionary(grouping: paths, by: { $0.lowercased() })
    for path in paths.sorted() {
      let x = l[path]
      let y = r[path]
      let old = base[path]
      guard x != y else { continue }
      let direction: SyncPlan.Direction
      if variants[path.lowercased()]!.count > 1 {
        direction = .conflict
      } else if x != nil && y == old {
        direction = .push
      } else if y != nil && x == old {
        direction = .pull
      } else {
        direction = .conflict
      }
      changes.append(.init(path: path, direction: direction))
    }
    return SyncPlan(changes: changes, local: l, storage: r, base: base)
  }
  private func directory(_ base: URL, _ components: [String]) throws -> URL {
    var dir = base
    try requireDir(dir)
    for name in components {
      guard name != ".", name != "..", !name.isEmpty else { throw HarborError("Invalid path") }
      dir.appendPathComponent(name, isDirectory: true)
      if !fm.fileExists(atPath: dir.path) {
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
      }
      try requireDir(dir)
    }
    return dir
  }
  private func check(_ url: URL, hash: String?) throws {
    if !fm.fileExists(atPath: url.path) && hash == nil
      && (try? fm.destinationOfSymbolicLink(atPath: url.path)) == nil
    {
      return
    }
    let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
    guard values.isSymbolicLink != true, values.isRegularFile == true, try Self.digest(url) == hash
    else { throw HarborError(tr("文件已变化或有链接，请重新预览。", "File changed or is a link. Preview again.")) }
  }
  @discardableResult public func apply(_ plan: SyncPlan) throws -> Int {
    guard try preview() == plan else {
      throw HarborError(tr("目录已变化，请重新预览。", "Changes detected. Preview again."))
    }
    let batch = UUID().uuidString
    var next = plan.base
    for (path, x) in plan.local where plan.storage[path] == x { next[path] = x }
    for path in plan.base.keys where plan.local[path] == nil && plan.storage[path] == nil {
      next[path] = nil
    }
    for item in plan.changes where item.direction != .conflict {
      let push = item.direction == .push
      let path = item.path
      let parts = path.split(separator: "/").map(String.init)
      let destRoot = push ? right : left
      let parent = try directory(destRoot, Array(parts.dropLast()))
      let file = parts.last!
      let from = (push ? left : right).appendingPathComponent(path)
      let dest = parent.appendingPathComponent(file)
      let temp = parent.appendingPathComponent(".harbor-" + UUID().uuidString)
      let before = (push ? plan.storage : plan.local)[path]
      let after = (push ? plan.local : plan.storage)[path]!
      try check(from, hash: after)
      try fm.copyItem(at: from, to: temp)
      defer { try? fm.removeItem(at: temp) }
      try check(temp, hash: after)
      try check(dest, hash: before)
      if before != nil {
        let backups = try directory(destRoot, [".harbor-backups", batch] + Array(parts.dropLast()))
        let backup = backups.appendingPathComponent(file)
        try fm.copyItem(at: dest, to: backup)
        try check(backup, hash: before)
        try check(dest, hash: before)
        guard rename(temp.path, dest.path) == 0 else {
          throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
      } else {
        try fm.moveItem(at: temp, to: dest)
      }
      try check(dest, hash: after)
      next[path] = after
    }
    try fm.createDirectory(at: state.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(next).write(to: state, options: .atomic)
    return plan.count
  }
}
