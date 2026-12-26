import Foundation

public struct HarborError: LocalizedError {
  public let errorDescription: String?
  public init(_ message: String) { errorDescription = message }
}

public func tr(_ zh: String, _ en: String) -> String {
  let preference = UserDefaults.standard.string(forKey: "HarborLanguage") ?? "auto"
  let zhUI =
    preference == "zh"
    || (preference == "auto" && Locale.preferredLanguages.first?.hasPrefix("zh") == true)
  return zhUI ? zh : en
}

public func quoted(_ s: String) -> String {
  "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

public enum Agent: String, Codable, CaseIterable {
  case codex = "Codex"
  case claude = "Claude Code"
  case gemini = "Gemini CLI"
  case opencode = "OpenCode"
  case aider = "Aider"
  case shell = "Terminal"
  case custom = "Custom CLI"
  public var binary: String {
    switch self {
    case .codex: return "codex"
    case .claude: return "claude"
    case .gemini: return "gemini"
    case .opencode: return "opencode"
    case .aider: return "aider"
    default: return ""
    }
  }
}
public struct Profile: Identifiable, Codable, Equatable {
  public var id = UUID()
  public var name = ""
  public var lan = ""
  public var mesh = ""
  public var storage = ""
  public var host = ""
  public var remote = "/projects"
  public var mirror = ""
  public var agent: Agent = .codex
  public var binary = ""
  public var arguments = ""
  public var proxyPort = ""
  public var targetPort = "18789"
  public var prefersRemote = true
  public init() {}

  public static func project(_ input: String) throws -> String {
    let s = input.precomposedStringWithCanonicalMapping
    guard (1...100).contains(s.count), s.first?.isLetter == true || s.first?.isNumber == true,
      s.allSatisfy({ $0.isLetter || $0.isNumber || " ._-".contains($0) }),
      !s.hasSuffix(" "), !s.hasSuffix(".")
    else {
      throw HarborError(
        tr(
          "项目名以文字或数字开头，可含空格、点、下划线及短横线。",
          "Start with a letter or digit. Use letters, numbers, spaces, dots, _ or -."))
    }
    return s
  }

  public static func folder(_ input: String) throws -> String {
    guard input.hasPrefix("/"), !input.hasPrefix("//"), input != "/", !input.contains("\n"),
      !input.contains("\r"), !input.utf8.contains(0),
      !input.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    else {
      throw HarborError(
        tr(
          "请填绝对目录路径，不能用根目录或相对路径。", "Enter an absolute directory, excluding root and relative paths."
        ))
    }
    return input.hasSuffix("/") ? String(input.dropLast()) : input
  }

  public static func mountURL(_ text: String) throws -> URL {
    guard let c = URLComponents(string: text), let u = c.url, let scheme = c.scheme?.lowercased(),
      ["smb", "https", "nfs"].contains(scheme), c.host?.isEmpty == false, c.user == nil,
      c.password == nil,
      c.query == nil, c.fragment == nil, !c.path.contains("\n")
    else {
      throw HarborError(
        tr(
          "使用 smb、nfs 或 https 地址，不含账号、密码和查询参数。",
          "Use smb, nfs or https without credentials, query or fragment."))
    }
    return u
  }

  public static func port(_ value: String) throws -> Int {
    guard let n = Int(value), (1024...65535).contains(n) else {
      throw HarborError(tr("端口应为 1024–65535。", "Port must be 1024–65535."))
    }
    return n
  }
  public func validate() throws {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      !host.isEmpty || !storage.isEmpty || !lan.isEmpty || !mesh.isEmpty
    else {
      throw HarborError(
        tr("填写名称及挂载地址、存储目录或 SSH 主机。", "Provide a name and a mount URL, storage path or SSH host."))
    }
    for value in [lan, mesh] where !value.isEmpty { _ = try Self.mountURL(value) }
    for value in [storage, mirror] where !value.isEmpty { _ = try Self.folder(value) }
    if !host.isEmpty {
      guard
        host.range(
          of: "^[a-zA-Z0-9_][a-zA-Z0-9_.-]*(@[a-zA-Z0-9_][a-zA-Z0-9_.-]*)?$",
          options: .regularExpression) != nil, !host.contains("\n")
      else {
        throw HarborError(
          tr(
            "填写 ~/.ssh/config 中的别名或 user@host，端口写在 SSH 配置中。",
            "Use an SSH alias or user@host. Set the port in SSH config."))
      }
      _ = try Self.folder(remote)
    }
    if !proxyPort.isEmpty {
      _ = try Self.port(proxyPort)
      _ = try Self.port(targetPort)
    }
    if agent == .custom {
      guard !binary.isEmpty, !binary.hasPrefix("-"), !binary.contains("\n"),
        binary.hasPrefix("/") || !binary.contains("/")
      else { throw HarborError(tr("填写可执行文件名或绝对路径。", "Enter an executable name or absolute path.")) }
    }
  }

  public func path(_ project: String, remote useSSH: Bool) throws -> String {
    try Self.folder(useSSH ? remote : storage) + "/" + Self.project(project)
  }
  public static let sshBase = [
    "-o", "StrictHostKeyChecking=yes", "-o", "ConnectTimeout=9", "-o", "ServerAliveInterval=20",
    "-o", "ServerAliveCountMax=3", "-o", "ForwardAgent=no",
  ]
  public func ssh(_ command: String) throws -> [String] {
    try validate()
    guard !host.isEmpty else { throw HarborError(tr("请先设置 SSH。", "Configure SSH first.")) }
    return ["-T", "-o", "BatchMode=yes"] + Self.sshBase + [host, command]
  }
  public var executable: String { agent == .custom ? binary : agent.binary }
  public func launch(_ project: String, onSSH: Bool, terminal: Bool = false) throws -> String {
    try validate()
    let directory = try path(project, remote: onSSH)
    let shell = terminal || agent == .shell
    let words = [executable] + arguments.split(separator: "\n").map(String.init)
    var action = shell ? "exec \"$SHELL\" -l" : "exec " + words.map(quoted).joined(separator: " ")
    var args = Self.sshBase
    if onSSH && !proxyPort.isEmpty && !shell {
      let port = try Self.port(targetPort)
      args += [
        "-o", "ExitOnForwardFailure=yes", "-R",
        "127.0.0.1:\(port):127.0.0.1:\(try Self.port(proxyPort))",
      ]
      action =
        "export HTTPS_PROXY=http://127.0.0.1:\(port) https_proxy=http://127.0.0.1:\(port) NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1; "
        + action
    }
    let job = "cd " + quoted(directory) + " && { " + action + "; }"
    if onSSH {
      guard !host.isEmpty else { throw HarborError("SSH") }
      return "exec /usr/bin/ssh -tt " + (args + [host, job]).map(quoted).joined(separator: " ")
    }
    return job
  }
}
