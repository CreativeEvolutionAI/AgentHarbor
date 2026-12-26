import HarborCore
import SwiftUI

struct ProjectPanel: View {
  @EnvironmentObject var s: Store
  let p: Profile
  @State private var prompt = false
  func launch(_ shell: Bool = false) {
    s.attempt { try Launch.terminal(p.launch(s.project, onSSH: s.ssh, terminal: shell)) }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Image(systemName: "folder.fill").font(.system(size: 40)).symbolRenderingMode(
            .hierarchical
          ).foregroundStyle(.indigo)
          Spacer()
          Label(s.ssh ? "SSH" : "Finder", systemImage: s.ssh ? "network" : "externaldrive")
            .font(.caption.bold()).foregroundStyle(.indigo).padding(.horizontal, 10).padding(
              .vertical, 5
            ).background(.indigo.opacity(0.10), in: Capsule())
        }
        VStack(alignment: .leading, spacing: 7) {
          Text(s.project).font(.title.bold()).lineLimit(2)
          Text((try? p.path(s.project, remote: s.ssh)) ?? "").font(
            .system(.callout, design: .monospaced)
          ).textSelection(.enabled).foregroundStyle(.secondary)
        }
        HStack {
          Button {
            if s.ssh && !p.proxyPort.isEmpty && p.agent != .shell {
              prompt = true
            } else {
              launch()
            }
          } label: {
            Label(
              (s.ssh ? tr("远程启动 ", "Remote ") : tr("本机启动 ", "Local ")) + p.agent.rawValue,
              systemImage: "play.fill")
          }.buttonStyle(.borderedProminent)
          Button {
            launch(true)
          } label: {
            Label(tr("终端", "Terminal"), systemImage: "terminal")
          }
        }.controlSize(.large)
        Divider()
        if s.ssh {
          Button {
            s.attempt { try Launch.deepLink("codex://settings/connections/ssh") }
          } label: {
            Label(
              tr("Codex 远程设置", "Codex remote settings"),
              systemImage: "rectangle.connected.to.line.below")
          }
          Text(
            tr(
              "在 Codex 选择 SSH 主机和上方路径。立即启动按钮使用远端 CLI。",
              "Select this SSH host and path in Codex. The launch button uses its remote CLI.")
          ).font(.callout).foregroundStyle(.secondary)
          HStack {
            Button(tr("复制路径", "Copy path")) {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(
                (try? p.path(s.project, remote: true)) ?? "", forType: .string)
            }
            if !p.host.contains("@") {
              Button("VS Code · SSH") {
                s.attempt {
                  var c = URLComponents()
                  c.scheme = "vscode"
                  c.host = "vscode-remote"
                  c.path = "/ssh-remote+" + p.host + (try p.path(s.project, remote: true))
                  guard let u = c.url else { throw HarborError("URL") }
                  try Launch.deepLink(u.absoluteString)
                }
              }
            }
          }
          Divider()
          HStack {
            TextField(tr("服务端口", "Port"), text: $s.port).textFieldStyle(.roundedBorder).frame(
              width: 80)
            Button(tr("转发预览", "Forward preview")) {
              s.attempt {
                let n = try Profile.port(s.port)
                let cmd =
                  Profile.sshBase + [
                    "-N", "-o", "ExitOnForwardFailure=yes", "-L", "127.0.0.1:\(n):127.0.0.1:\(n)",
                    p.host,
                  ]
                try Launch.terminal("exec /usr/bin/ssh " + cmd.map(quoted).joined(separator: " "))
                s.note(tr("预览转发在终端运行，Control+C 可停止。", "Forward in Terminal. Stop with Control+C."))
              }
            }
            Button(tr("浏览器", "Browser")) {
              s.attempt { try Launch.deepLink("http://127.0.0.1:\(try Profile.port(s.port))/") }
            }
          }
        } else {
          HStack {
            Button("Codex") { s.openLocal(p, project: s.project, app: "codex") }
            Button("VS Code") { s.openLocal(p, project: s.project, app: "com.microsoft.VSCode") }
            Button("Cursor") {
              s.openLocal(p, project: s.project, app: "com.todesktop.230313mzl4w4u92")
            }
          }
        }
        if !p.storage.isEmpty {
          Button {
            s.openLocal(p, project: s.project)
          } label: {
            Label(tr("在 Finder 中打开", "Show in Finder"), systemImage: "folder")
          }
        }
        Spacer()
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
    }.alert(tr("开启此会话的代理转发？", "Forward proxy for this session?"), isPresented: $prompt) {
      Button(tr("取消", "Cancel"), role: .cancel) {}
      Button(tr("转发并启动", "Forward and launch")) { launch() }
    } message: {
      Text(
        tr(
          "远端主机上能访问回环端口的其他进程也能使用 Mac 代理。仅在受信任的专用主机使用。",
          "Other processes with access to the remote loopback port can use your Mac proxy. Use only on a trusted dedicated host."
        ))
    }
  }
}
