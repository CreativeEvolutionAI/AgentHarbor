import HarborCore
import SwiftUI

struct Editor: View {
  @EnvironmentObject var store: Store
  @State var p: Profile
  @State private var error = ""
  @State private var tab = 0
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tr("连接配置", "Connection profile")).font(.title2.bold())
      TextField(tr("连接名称", "Connection name"), text: $p.name).textFieldStyle(.roundedBorder)
      Picker("", selection: $tab) {
        Text(tr("存储", "Storage")).tag(0)
        Text("SSH").tag(1)
        Text("Agent").tag(2)
      }.pickerStyle(.segmented).labelsHidden()
      Form {
        if tab == 0 {
          Section(tr("Finder 挂载 · 可选", "Finder mounts · optional")) {
            TextField(
              tr("局域网", "Local network"), text: $p.lan, prompt: Text("smb://nas.local/projects"))
            TextField(
              tr("远程网络", "Private network"), text: $p.mesh, prompt: Text("smb://my-nas/projects"))
            Text(
              tr(
                "支持 SMB、NFS、HTTPS WebDAV。不要填写密码。已挂载的磁盘可跳过。",
                "SMB, NFS, HTTPS WebDAV. No passwords. Skip for an existing mount.")
            ).font(.caption).foregroundStyle(.secondary)
          }
          Section(tr("选择已有项目的上级目录", "Choose the parent of your projects")) {
            folder(tr("存储根目录", "Storage root"), $p.storage)
            folder(tr("本地副本根目录", "Local mirror root"), $p.mirror)
            Text(
              tr(
                "直接在共享盘开发时无需副本。SSH 独立使用时两项都可留空。",
                "No mirror needed for shared files. Leave both empty for SSH only.")
            ).font(.caption).foregroundStyle(.secondary)
          }
        } else if tab == 1 {
          Section("OpenSSH") {
            TextField(tr("主机别名", "Host alias"), text: $p.host, prompt: Text("studio-nas"))
            TextField(tr("远端根目录", "Remote root"), text: $p.remote)
            Toggle(tr("优先从 SSH 加载项目", "Prefer projects over SSH"), isOn: $p.prefersRemote)
            Text(
              tr(
                "复用 ~/.ssh/config。请先在终端核对主机指纹并配置密钥登录。端口、身份文件和跳板机由 SSH 管理。",
                "Uses ~/.ssh/config. Verify the host key and set up key login first. Configure port, identity and jumps in SSH."
              )
            ).font(.callout).foregroundStyle(.secondary)
          }
        } else {
          Section(tr("命令行工具", "Command line tool")) {
            Picker("Agent", selection: $p.agent) {
              ForEach(Agent.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if p.agent == .custom { TextField(tr("程序路径或命令名", "Path or binary"), text: $p.binary) }
            TextField(
              tr("启动参数，每行一个，不填密钥", "Arguments, one per line. No secrets."), text: $p.arguments,
              axis: .vertical
            ).lineLimit(1...3)
          }
          Section(tr("可选 · 仅远程 CLI 会话", "Optional · remote CLI session only")) {
            TextField(
              tr("Mac HTTP 代理端口", "Mac HTTP proxy port"), text: $p.proxyPort,
              prompt: Text(tr("留空即关闭", "Blank to disable")))
            if !p.proxyPort.isEmpty {
              TextField(tr("远端回环端口", "Remote loopback port"), text: $p.targetPort)
            }
            Text(
              tr(
                "仅在可信独立主机使用。SSH 反向转发期间，远端其他进程也能使用此端口，子进程可能继承代理。已有代理请留空。",
                "Trusted dedicated hosts only. Other remote processes can access the forwarded port and children may inherit proxy settings. Leave blank for existing proxies."
              )
            ).font(.caption).foregroundStyle(.secondary)
          }
        }
      }.formStyle(.grouped)
      HStack {
        Text(error).font(.callout).foregroundStyle(.red)
        Spacer()
        Button(tr("取消", "Cancel")) { store.editor = nil }.keyboardShortcut(.cancelAction)
        Button(tr("保存连接", "Save connection")) {
          do { try store.save(p) } catch { self.error = error.localizedDescription }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 600, height: 545)
  }
  func folder(_ label: String, _ value: Binding<String>) -> some View {
    HStack {
      TextField(label, text: value)
      Button(tr("选择…", "Choose…")) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK { value.wrappedValue = panel.url?.path ?? "" }
      }
    }
  }
}
