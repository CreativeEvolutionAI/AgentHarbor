import HarborCore
import SwiftUI

struct Connections: View {
  @EnvironmentObject var s: Store
  let p: Profile
  @Binding var deleting: Bool
  var body: some View {
    Form {
      if !p.storage.isEmpty || !p.lan.isEmpty || !p.mesh.isEmpty {
        Section(tr("存储", "Storage")) {
          if !p.lan.isEmpty { mount(tr("局域网", "LAN"), p.lan) }
          if !p.mesh.isEmpty { mount(tr("私有网络", "Private network"), p.mesh) }
          if !p.storage.isEmpty {
            LabeledContent("Finder", value: p.storage)
            HStack {
              Button(tr("打开目录", "Open folder")) { s.openLocal(p) }
              if !p.host.isEmpty { Button(tr("验证共享目录", "Check shared folder")) { s.verify(p) } }
            }
          }
        }
      }
      if !p.host.isEmpty {
        Section("SSH") {
          LabeledContent(tr("主机", "Host"), value: p.host)
          LabeledContent(tr("远端目录", "Remote root"), value: p.remote)
          HStack {
            Button(tr("连接终端", "Connect in Terminal")) {
              s.attempt {
                try Launch.terminal(
                  "exec /usr/bin/ssh -o ForwardAgent=no -o StrictHostKeyChecking=ask "
                    + quoted(p.host))
              }
            }
            Button(tr("Codex 连接设置", "Codex connections")) {
              s.attempt { try Launch.deepLink("codex://settings/connections/ssh") }
            }
            Button(tr("打开 Tailscale", "Open Tailscale")) {
              if let url = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: "io.tailscale.ipn.macos")
                ?? NSWorkspace.shared.urlForApplication(
                  withBundleIdentifier: "io.tailscale.ipn.macsys")
              {
                NSWorkspace.shared.open(url)
              } else {
                s.note(tr("请先安装 Tailscale。", "Install Tailscale first."))
              }
            }
          }
        }
      }
      if !s.details.isEmpty {
        Section(tr("检测报告", "Report")) {
          Text(s.details).font(.system(.body, design: .monospaced)).textSelection(.enabled)
        }
      }
      Button(tr("移除连接", "Remove profile"), role: .destructive) { deleting = true }
    }.formStyle(.grouped)
  }
  func mount(_ label: String, _ url: String) -> some View {
    HStack {
      Text(label)
      Text(url).foregroundStyle(.secondary).lineLimit(1)
      Spacer()
      Button(tr("挂载", "Mount")) {
        s.attempt {
          try Launch.mount(url)
          s.note(tr("请完成系统挂载并刷新项目。", "Complete the mount, then reload projects."))
        }
      }
    }
  }
}

struct SyncView: View {
  @EnvironmentObject var s: Store
  let p: Profile
  @State private var confirm = false
  var body: some View {
    if p.mirror.isEmpty || p.storage.isEmpty || s.project.isEmpty {
      ContentUnavailableView {
        Label(tr("设置本地副本", "Set up a local mirror"), systemImage: "arrow.triangle.2.circlepath")
      } description: {
        Text(
          tr(
            "选择项目并配置两个根目录。若直接编辑同一存储，无需同步。",
            "Select a project and specify both roots. Shared files need no mirroring."))
      } actions: {
        Button(tr("配置", "Edit")) { s.editor = p }
      }
    } else {
      VStack(alignment: .leading, spacing: 14) {
        Text(s.project).font(.title2.bold())
        Label(p.mirror + "/" + s.project, systemImage: "laptopcomputer")
        Label(p.storage + "/" + s.project, systemImage: "externaldrive")
        Text(
          tr(
            "预览会创建缺失的本地项目目录。双向复制，不同步删除，不覆盖冲突。旧版保存在目标端 .harbor-backups。",
            "Preview creates a missing local project directory. No delete propagation or conflict overwrites. Backups in .harbor-backups at destination."
          )
        ).font(.callout).foregroundStyle(.secondary)
        HStack {
          Button(tr("预览差异", "Preview")) { s.sync() }
          Button(tr("应用同步", "Apply sync")) { confirm = true }.buttonStyle(.borderedProminent)
            .disabled(s.plan == nil)
          Spacer()
          Toggle(tr("每分钟同步", "Sync every minute"), isOn: $s.auto).toggleStyle(.switch).disabled(
            s.plan == nil || s.plan?.conflicts != 0)
        }
        if let plan = s.plan {
          Text(
            tr(
              "待复制 \(plan.count) · 冲突 \(plan.conflicts)",
              "Pending \(plan.count) · Conflicts \(plan.conflicts)"))
          List(plan.changes) { item in
            HStack {
              Text(
                item.direction == .push
                  ? tr("上传", "Upload")
                  : item.direction == .pull ? tr("下载", "Download") : tr("冲突", "Conflict")
              )
              .foregroundStyle(item.direction == .conflict ? Color.orange : Color.indigo).frame(
                width: 90, alignment: .leading)
              Text(item.path).textSelection(.enabled)
            }
          }
        } else {
          Spacer()
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
        .alert(
          tr("复制所有非冲突文件并记录基线？", "Copy non-conflicting files and record baseline?"),
          isPresented: $confirm
        ) {
          Button(tr("取消", "Cancel"), role: .cancel) {}
          Button(tr("同步", "Sync")) { s.sync(apply: true) }
        }
    }
  }
}
