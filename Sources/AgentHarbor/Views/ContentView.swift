import HarborCore
import SwiftUI

struct ContentView: View {
  @EnvironmentObject var s: Store
  @AppStorage("HarborLanguage") var lang = "auto"
  @State private var deleting = false
  @State private var query = ""
  private let clock = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
  var body: some View {
    NavigationSplitView {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) {
          Image(systemName: "square.stack.3d.up.fill").font(.title2).foregroundStyle(.white).frame(
            width: 36, height: 36
          ).background(Color.indigo.gradient, in: RoundedRectangle(cornerRadius: 10))
          Text("AgentHarbor").font(.title3.bold())
        }.padding(.horizontal, 16).padding(.top, 14)
        List(selection: Binding(get: { s.selected }, set: { if let id = $0 { s.select(id) } })) {
          Section(tr("工作空间", "Workspaces")) {
            ForEach(s.profiles) { p in
              HStack {
                Image(systemName: p.host.isEmpty ? "externaldrive" : "server.rack").font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                  Text(p.name).lineLimit(1).fontWeight(.medium)
                  Text(
                    [p.host.isEmpty ? "" : "SSH", p.storage.isEmpty ? "" : "Finder"].filter {
                      !$0.isEmpty
                    }.joined(separator: " + ")
                  ).font(.caption).foregroundStyle(.secondary)
                }
              }.padding(.vertical, 6).tag(p.id)
            }
          }
        }.listStyle(.sidebar)
        Button {
          s.editor = Profile()
        } label: {
          Label(tr("添加连接", "Add connection"), systemImage: "plus.circle")
        }.buttonStyle(.plain).padding(.horizontal, 16)
        Divider()
        HStack {
          Picker("", selection: $lang) {
            Text("简体中文").tag("zh")
            Text("English").tag("en")
            Text(tr("跟随系统", "System")).tag("auto")
          }.labelsHidden().pickerStyle(.menu)
          Spacer()
          Button {
            s.showLog = true
          } label: {
            Image(systemName: "clock.arrow.circlepath")
          }.help(tr("操作记录", "Activity")).buttonStyle(.plain)
        }.padding(.horizontal, 12).padding(.bottom, 14)
      }.navigationSplitViewColumnWidth(min: 196, ideal: 218, max: 280).disabled(s.busy)
    } detail: {
      VStack(spacing: 0) {
        if let p = s.current {
          VStack(alignment: .leading, spacing: 19) {
            HStack {
              VStack(alignment: .leading, spacing: 4) {
                Text(p.name).font(.system(size: 26, weight: .bold))
                Text(s.ssh ? p.host + "  ·  " + p.remote : p.storage).font(
                  .system(.callout, design: .monospaced)
                ).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(
                  .enabled)
              }
              Spacer()
              Button {
                s.diagnose(p)
              } label: {
                Label(tr("检测", "Check"), systemImage: "waveform.path.ecg")
              }
              Button {
                s.editor = p
              } label: {
                Label(tr("配置", "Edit"), systemImage: "slider.horizontal.3")
              }
            }
            HStack {
              Picker("", selection: $s.tab) {
                Text(tr("项目", "Projects")).tag(0)
                Text(tr("同步", "Sync")).tag(1)
                Text(tr("连接", "Connections")).tag(2)
              }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 340)
              Spacer()
              if s.tab == 0 {
                Button {
                  s.reload()
                } label: {
                  Image(systemName: "arrow.clockwise")
                }.keyboardShortcut("r").disabled(p.host.isEmpty && p.storage.isEmpty)
                Button {
                  s.newName = ""
                  s.creating = true
                } label: {
                  Label(tr("新建项目", "New project"), systemImage: "plus")
                }.buttonStyle(.borderedProminent).disabled(p.host.isEmpty && p.storage.isEmpty)
              }
            }
            if s.tab == 0 {
              projects(p)
            } else if s.tab == 1 {
              SyncView(p: p)
            } else {
              Connections(p: p, deleting: $deleting)
            }
          }.padding(24).disabled(s.busy).allowsHitTesting(!s.sample)
        } else {
          Spacer()
          Image(systemName: "externaldrive.connected.to.line.below.fill").font(.system(size: 52))
            .foregroundStyle(.indigo)
          Text(tr("连接你的开发空间", "Connect your workspace")).font(.largeTitle.bold()).padding(.top, 16)
          Text(
            tr("在 Mac、网络存储和 SSH 主机之间开发。", "Develop across your Mac, shared drives and SSH hosts.")
          ).foregroundStyle(.secondary).padding(.vertical, 8)
          Button(tr("添加第一个连接", "Add a connection")) { s.editor = Profile() }.controlSize(.large)
            .buttonStyle(.borderedProminent).padding(.top, 10)
          Spacer()
        }
        Divider()
        HStack(spacing: 8) {
          if s.busy {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: "text.alignleft").foregroundStyle(.secondary)
          }
          Text(s.message).lineLimit(1).truncationMode(.tail).font(.callout).help(s.message)
          Spacer()
          Button(tr("操作记录", "Activity")) { s.showLog = true }.buttonStyle(.link)
        }.padding(.horizontal, 20).frame(height: 40)
      }.navigationTitle("").tint(.indigo)
    }
    .sheet(item: $s.editor) { Editor(p: $0) }
    .sheet(isPresented: $s.showLog) {
      VStack(alignment: .leading) {
        Text(tr("本次操作记录", "Session activity")).font(.title2.bold())
        ScrollView {
          Text(s.log.joined(separator: "\n\n")).font(.system(.body, design: .monospaced))
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        Button(tr("完成", "Done")) { s.showLog = false }.keyboardShortcut(.defaultAction)
      }.padding(24).frame(width: 580, height: 400)
    }
    .sheet(isPresented: $s.creating) {
      VStack(alignment: .leading, spacing: 20) {
        Text(tr("新建项目", "New project")).font(.title2.bold())
        Text(s.ssh ? s.current?.remote ?? "" : s.current?.storage ?? "").foregroundStyle(.secondary)
          .lineLimit(2)
        TextField(tr("项目名称", "Project name"), text: $s.newName).textFieldStyle(.roundedBorder)
        Toggle(tr("初始化 Git 仓库", "Initialize Git repository"), isOn: $s.newGit)
        HStack {
          Spacer()
          Button(tr("取消", "Cancel")) { s.creating = false }.keyboardShortcut(.cancelAction)
          Button(tr("创建", "Create")) {
            s.create()
            query = ""
          }.keyboardShortcut(.defaultAction).disabled((try? Profile.project(s.newName)) == nil)
        }
      }.padding(24).frame(width: 430)
    }
    .alert(
      tr("移除此连接？存储上的文件不受影响。", "Remove profile? Your files will stay in place."),
      isPresented: $deleting
    ) {
      Button(tr("取消", "Cancel"), role: .cancel) {}
      Button(tr("移除", "Remove"), role: .destructive) { if let p = s.current { s.remove(p) } }
    }
    .onReceive(clock) { _ in
      if s.auto && !s.busy && s.editor == nil && !s.creating { s.sync(automatic: true) }
    }
    .onChange(of: s.selected) { _, _ in query = "" }
    .onChange(of: s.project) { _, _ in
      s.plan = nil
      s.auto = false
    }
  }

  func projects(_ p: Profile) -> some View {
    HStack(spacing: 18) {
      VStack(spacing: 10) {
        if !p.host.isEmpty && !p.storage.isEmpty {
          Picker(
            "",
            selection: Binding(
              get: { s.ssh },
              set: {
                s.ssh = $0
                s.reload()
              })
          ) {
            Text(tr("SSH 远程", "SSH host")).tag(true)
            Text("Finder").tag(false)
          }.labelsHidden().pickerStyle(.segmented)
        }
        TextField(tr("搜索项目", "Find projects"), text: $query).textFieldStyle(.roundedBorder)
        List(
          selection: Binding<String?>(get: { s.project }, set: { if let v = $0 { s.project = v } })
        ) {
          ForEach(
            s.projects.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) },
            id: \.self
          ) { name in
            Label(name, systemImage: "folder").padding(.vertical, 5).tag(name)
          }
        }.listStyle(.inset).clipShape(RoundedRectangle(cornerRadius: 9))
      }.frame(minWidth: 190, idealWidth: 232, maxWidth: 280)
      Divider()
      if s.project.isEmpty {
        ContentUnavailableView(
          tr("还没有可用项目", "No projects available"), systemImage: "folder",
          description: Text(tr("请检查连接，或创建项目。", "Check the connection or create a project.")))
      } else {
        ProjectPanel(p: p)
      }
    }
  }
}
