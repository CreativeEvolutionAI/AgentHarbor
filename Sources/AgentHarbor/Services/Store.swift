import HarborCore
import SwiftUI

@MainActor final class Store: ObservableObject {
  @Published var profiles: [Profile] = []
  @Published var selected: UUID?
  @Published var ssh = false
  @Published var busy = false
  @Published var projects: [String] = []
  @Published var project = ""
  @Published var message = tr("请先添加连接", "Add a connection to get started")
  @Published var details = ""
  @Published var editor: Profile?
  @Published var plan: SyncPlan?
  @Published var auto = false
  @Published var log: [String] = []
  @Published var tab = 0
  @Published var showLog = false
  @Published var newName = ""
  @Published var newGit = true
  @Published var creating = false
  @Published var port = "3000"
  @Published var forwarding = false
  static let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/AgentHarbor", isDirectory: true)
  static let file = home.appendingPathComponent("connections.json")
  var current: Profile? { profiles.first(where: { $0.id == selected }) }
  let sample = ProcessInfo.processInfo.arguments.contains("--sample")
  private var locked = false
  init() {
    if sample {
      var p = Profile()
      p.name = "Studio NAS"
      p.host = "studio-nas"
      p.storage = "/Volumes/Studio/Projects"
      p.mirror = "~/Developer"
      profiles = [p]
      selected = p.id
      ssh = true
      projects = ["Atlas", "Harbor Notes", "Orbit-Web", "Pixel Lab"]
      project = "Atlas"
      message = tr("演示配置 · 未连接", "Demo profile · offline")
      return
    }
    if FileManager.default.fileExists(atPath: Self.file.path) {
      do {
        profiles = try JSONDecoder().decode([Profile].self, from: Data(contentsOf: Self.file))
      } catch {
        locked = true
        message = tr("配置读取失败，已停止覆盖。", "Cannot read profiles. Saving disabled.")
      }
    }
    if let p = profiles.first { select(p.id) }
  }
  func note(_ s: String) {
    message = s
    log.insert(Date().formatted(date: .omitted, time: .standard) + "   " + s, at: 0)
    log = Array(log.prefix(80))
  }
  func attempt(_ action: () throws -> Void) {
    do { try action() } catch { note(error.localizedDescription) }
  }
  func work<T>(_ label: String, _ body: @escaping () throws -> T, _ accept: @escaping (T) -> Void) {
    guard !busy, !sample else { return }
    busy = true
    message = label
    Task {
      do {
        let result = try await Task.detached(priority: .userInitiated, operation: body).value
        busy = false
        accept(result)
      } catch {
        busy = false
        auto = false
        plan = nil
        note(error.localizedDescription)
      }
    }
  }
  func update(_ list: [Profile]) throws {
    guard !sample, !locked else { throw HarborError(tr("无法保存此配置。", "Cannot save this profile.")) }
    let fm = FileManager.default
    try fm.createDirectory(
      at: Self.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(list).write(to: Self.file, options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
    profiles = list
  }
  func save(_ p: Profile) throws {
    try p.validate()
    var all = profiles
    if let i = all.firstIndex(where: { $0.id == p.id }) { all[i] = p } else { all.append(p) }
    try update(all)
    editor = nil
    select(p.id)
  }
  func remove(_ p: Profile) {
    attempt {
      try update(profiles.filter { $0.id != p.id })
      selected = nil
      auto = false
      plan = nil
      projects = []
      project = ""
      if let first = profiles.first { select(first.id) }
    }
  }
  func select(_ id: UUID) {
    guard !busy, !sample else { return }
    selected = id
    guard let p = current else { return }
    ssh = !p.host.isEmpty && (p.prefersRemote || p.storage.isEmpty)
    project = ""
    projects = []
    tab = 0
    details = ""
    auto = false
    plan = nil
    if p.storage.isEmpty && p.host.isEmpty {
      tab = 2
      note(tr("先挂载存储，再编辑配置选择存储根目录。", "Mount the volume, then edit the storage root."))
    } else {
      reload()
    }
  }
  func reload(choose: String? = nil) {
    guard let p = current, !busy, !sample else { return }
    let remote = ssh
    let desired = choose ?? project
    projects = []
    project = ""
    plan = nil
    auto = false
    work(tr("正在读取项目…", "Loading projects…"), { try Workspace.projects(p, ssh: remote) }) { list in
      self.projects = list
      self.project = list.contains(desired) ? desired : list.first ?? ""
      self.note(tr("已读取 \(list.count) 个项目", "Loaded \(list.count) projects"))
    }
  }
  func create() {
    guard let p = current else { return }
    let name = newName
    let remote = ssh
    let git = newGit
    creating = false
    work(
      tr("正在创建…", "Creating…"), { try Workspace.create(p, name: name, remote: remote, git: git) }
    ) { _ in
      self.note(tr("已创建 ", "Created ") + name)
      self.reload(choose: name)
    }
  }
  func diagnose(_ p: Profile) {
    tab = 2
    work(tr("正在检测 SSH 与存储…", "Checking SSH and storage…"), { try Workspace.diagnose(p) }) { s in
      self.details = s
      self.note(tr("检测结束，请查看各项状态。", "Check finished. Review the results."))
    }
  }
  func verify(_ p: Profile) {
    work(tr("正在核对目录…", "Comparing directories…"), { try Workspace.verifyMapping(p) }) { _ in
      self.note(tr("已确认 Finder 和 SSH 指向相同目录。", "Finder and SSH point to the same directory."))
    }
  }
  func openLocal(_ p: Profile, project name: String = "", app: String? = nil) {
    work(
      tr("正在打开…", "Opening…"),
      {
        _ = try Workspace.root(p.storage)
        return try Workspace.root(name.isEmpty ? p.storage : p.path(name, remote: false))
      }
    ) { (url: URL) in
      self.attempt {
        if let app {
          if app == "codex" {
            var c = URLComponents(string: "codex://new")!
            c.queryItems = [URLQueryItem(name: "path", value: url.path)]
            try Launch.deepLink(c.url!.absoluteString)
          } else {
            guard let program = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
            else { throw HarborError(tr("应用未安装。", "App not installed.")) }
            NSWorkspace.shared.open(
              [url], withApplicationAt: program, configuration: NSWorkspace.OpenConfiguration())
          }
        } else {
          NSWorkspace.shared.open(url)
        }
        self.note(url.path)
      }
    }
  }
  func sync(apply: Bool = false, automatic: Bool = false) {
    guard let p = current, !project.isEmpty, !busy else { return }
    let remote = ssh
    let name = project
    let last = plan
    let history = Self.home.appendingPathComponent("Sync")
    work(
      tr("正在比较文件内容…", "Comparing file contents…"),
      {
        _ = try Workspace.root(p.storage)
        if remote { try Workspace.verifyMapping(p) }
        let right = try Workspace.root(p.path(name, remote: false))
        let parent = try Workspace.root(p.mirror)
        let left = parent.appendingPathComponent(try Profile.project(name), isDirectory: true)
        guard
          !right.resolvingSymlinksInPath().path.hasPrefix(left.resolvingSymlinksInPath().path + "/")
        else { throw HarborError("Nested folders") }
        let engine = try Sync(local: left, storage: right, history: history)
        if !FileManager.default.fileExists(atPath: left.path) {
          guard !automatic && !apply else {
            throw HarborError(tr("本地目录缺失。", "Local folder missing."))
          }
          try FileManager.default.createDirectory(at: left, withIntermediateDirectories: false)
        }
        var plan = try engine.preview()
        var copied = 0
        if apply || (automatic && plan.conflicts == 0) {
          guard automatic || last == plan else {
            throw HarborError(tr("文件已变化，请重新预览。", "Files changed. Preview again."))
          }
          copied = try engine.apply(plan)
          plan = try engine.preview()
        }
        return (plan, copied)
      }
    ) { result in
      let plan = result.0
      self.plan = plan
      if plan.conflicts > 0 { self.auto = false }
      self.note(
        tr(
          "已复制 \(result.1) · 待复制 \(plan.count) · 冲突 \(plan.conflicts)",
          "Copied \(result.1) · Pending \(plan.count) · Conflicts \(plan.conflicts)"))
    }
  }
}
