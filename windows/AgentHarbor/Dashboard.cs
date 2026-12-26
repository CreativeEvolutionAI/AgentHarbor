using Harbor;
using static AgentHarbor.Design;

namespace AgentHarbor;

internal sealed class Dashboard : Form
{
    readonly Preferences prefs;
    readonly Panel surface = new() { Dock = DockStyle.Fill };
    readonly ListBox spaces = new() { Dock = DockStyle.Fill, BorderStyle = BorderStyle.None, BackColor = Surface, Font = Face(11, true), IntegralHeight = false };
    readonly ListBox projects = new() { Dock = DockStyle.Fill, BorderStyle = BorderStyle.None, IntegralHeight = false, Font = Face(11) };
    readonly Label status = Design.Label("", 1000, 44);
    readonly Label heading = Design.Label("", 530, 48, 18, true), path = Design.Label("", 540, 34), syncTitle = Design.Label("", 720, 50, 15, true);
    readonly TextBox search = new() { Dock = DockStyle.Top }, port = new() { Width = 80, Text = "3000", Margin = new Padding(4, 8, 4, 4) };
    readonly TextBox report = new() { Width = 694, Height = 205, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, BackColor = Surface, BorderStyle = BorderStyle.None };
    readonly ComboBox transport = new() { Dock = DockStyle.Top, DropDownStyle = ComboBoxStyle.DropDownList };
    readonly CheckBox auto = new() { Width = 204, Height = 36, Enabled = false };
    readonly ListView diff = new() { Width = 714, Height = 290, View = View.Details, FullRowSelect = true };
    readonly TabControl tabs = new() { Dock = DockStyle.Fill, Padding = new Point(20, 8) };
    readonly System.Windows.Forms.Timer timer = new() { Interval = 60000 };
    readonly Button apply, launch;
    readonly FlowLayoutPanel details, sshActions, previewActions, localActions;
    readonly List<string> activity = [];
    string[] names = [];
    bool busy, changing;
    Plan? plan;
    Profile? Selected => spaces.SelectedItem as Profile;
    Profile Current => Selected ?? throw new InvalidOperationException(L("请先添加连接", "Add a connection first"));
    bool Remote => transport.SelectedItem?.ToString() == "SSH";
    string Project => projects.SelectedItem?.ToString() ?? throw new InvalidOperationException(L("请先选择项目", "Select a project"));
    string L(string zh, string en) => prefs.Chinese ? zh : en;
    public bool SmokePassed { get; private set; }

    public Dashboard(Preferences settings)
    {
        prefs = settings; Font = Face(); Text = "AgentHarbor"; BackColor = Surface;
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleMode = AutoScaleMode.Dpi; StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(1120, 730); MinimumSize = new Size(1090, 700);
        var side = new Panel { Dock = DockStyle.Left, Width = 232, Padding = new Padding(18, 18, 14, 10), BackColor = Surface };
        var brand = Design.Label("AgentHarbor", 196, 62, 18, true); brand.ForeColor = Blue; brand.Dock = DockStyle.Top;
        var caption = Design.Label(L("工作空间", "WORKSPACES"), 194); caption.Dock = DockStyle.Top;
        var leftBottom = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 144 };
        Add(leftBottom, L("＋  添加连接", "+  Add connection"), 180, () => Edit(true), true);
        Add(leftBottom, L("操作记录", "Activity"), 180, History);
        Add(leftBottom, prefs.Chinese ? "English" : "简体中文", 180, () =>
        {
            prefs.Chinese = !prefs.Chinese; prefs.Save(); Application.Restart();
        });
        side.Controls.AddRange([spaces, caption, brand, leftBottom]);
        var main = new Panel { Dock = DockStyle.Fill, Padding = new Padding(18, 16, 18, 10), BackColor = Color.White };
        var bar = Row(806, 60); bar.Dock = DockStyle.Top;
        var title = Design.Label(L("项目工作台", "Workspace"), 450, 46, 17, true);
        bar.Controls.Add(title);
        Add(bar, L("检测", "Check"), 90, Check);
        Add(bar, L("配置", "Edit"), 90, () => Edit(false));
        Add(bar, L("刷新", "Refresh"), 90, () => Reload());
        status.Dock = DockStyle.Bottom; status.Padding = new Padding(14, 0, 0, 0);
        main.Controls.Add(tabs); main.Controls.Add(bar);
        surface.Controls.Add(main); surface.Controls.Add(side);
        Controls.Add(surface); Controls.Add(status);

        var page = Page(L("项目", "Projects"));
        var listPanel = new Panel { Dock = DockStyle.Left, Width = 254, Padding = new Padding(12, 16, 12, 12), BackColor = Surface };
        search.PlaceholderText = L("搜索项目", "Search projects");
        var gap = new Panel { Dock = DockStyle.Top, Height = 11 };
        var gap2 = new Panel { Dock = DockStyle.Top, Height = 14 };
        var create = Add(listPanel, L("＋  新建项目", "+  New project"), 190, Create, true);
        create.Dock = DockStyle.Bottom;
        listPanel.Controls.AddRange([projects, gap2, search, gap, transport]);
        details = Stack();
        details.Controls.AddRange([heading, path]);
        var row = Row(524);
        launch = Add(row, "Agent", 207, () => StartAgent(false), true);
        Add(row, L("终端", "Terminal"), 108, () => StartAgent(true));
        Add(row, L("复制路径", "Copy path"), 121, () => Clipboard.SetText(Current.PathFor(Project, Remote)));
        details.Controls.Add(row);
        sshActions = Row(524);
        Add(sshActions, L("Codex 远程设置", "Codex SSH settings"), 194, () => Desktop.Open("codex://settings/connections/ssh"));
        Add(sshActions, "VS Code · SSH", 160, () =>
        {
            if (Current.Host.Contains('@')) throw new ArgumentException(L("请使用 SSH 别名", "Use an SSH alias"));
            Desktop.Open("vscode://vscode-remote/ssh-remote+" + Current.Host + string.Join("/", Current.PathFor(Project, true).Split('/').Select(Uri.EscapeDataString)));
        });
        details.Controls.Add(sshActions);
        localActions = Row(524);
        foreach (string editor in new[] { "Codex", "VS Code", "Cursor" })
            Add(localActions, editor, 134, () =>
            {
                string folder = Workspace.Root(Current.PathFor(Project, false));
                Desktop.Open(editor == "Codex" ? "codex://new?path=" + Uri.EscapeDataString(folder) :
                    (editor == "Cursor" ? "cursor" : "vscode") + "://file/" + string.Join("/", folder.Replace('\\', '/').Split('/').Select(x => x.EndsWith(':') ? x : Uri.EscapeDataString(x))));
            });
        details.Controls.Add(localActions);
        Add(details, L("在资源管理器打开", "Open in Explorer"), 225, () => Desktop.Folder(Current.PathFor(Project, false)));
        previewActions = Row(526);
        previewActions.Controls.Add(port);
        Add(previewActions, L("转发预览", "Forward port"), 148, () =>
        {
            int n = Profile.Port(port.Text);
            Desktop.Ssh([.. Workspace.Options(), "-N", "-o", "ExitOnForwardFailure=yes", "-L", $"127.0.0.1:{n}:127.0.0.1:{n}", Current.Host]);
            Note(L("在终端按 Ctrl+C 停止转发", "Stop forwarding with Ctrl+C in the terminal"));
        });
        Add(previewActions, L("浏览器", "Browser"), 125, () => Desktop.Open($"http://127.0.0.1:{Profile.Port(port.Text)}/"));
        details.Controls.Add(previewActions);
        details.Controls.Add(Design.Label(L("SSH 模式在远端启动 CLI。使用 Codex 桌面版时，请在连接设置中选择同一主机，再添加上方项目路径。",
            "SSH mode launches the remote CLI. In Codex desktop, enable the same SSH host and add the project path above."), 462, 92));
        page.Controls.Add(details); page.Controls.Add(listPanel);

        var sync = Stack();
        sync.Controls.Add(syncTitle);
        sync.Controls.Add(Design.Label(L("本地副本 ↔ 存储目录。先预览，再确认。保留冲突，不传播删除。切换项目或遇到错误时停止自动同步。",
            "Local mirror ↔ storage. Preview first. No deletion propagation. Conflicts, errors and project changes stop automatic sync."), 712, 62));
        var actions = Row(718);
        Add(actions, L("预览差异", "Preview"), 128, () => Sync(false, false));
        apply = Add(actions, L("应用同步", "Apply sync"), 140, () => Sync(true, false), true);
        apply.Enabled = false;
        auto.Text = L("每分钟自动同步", "Sync every minute");
        actions.Controls.Add(auto); sync.Controls.Add(actions);
        diff.Columns.Add(L("方向", "Action"), 120); diff.Columns.Add(L("相对路径", "Relative path"), 560);
        sync.Controls.Add(diff);
        Page(L("同步", "Sync")).Controls.Add(sync);
        var connections = Stack();
        connections.Controls.Add(Design.Label(L("共享盘与 SSH", "Storage and SSH"), 566, 45, 16, true));
        var drives = Row(730);
        Add(drives, L("映射局域网盘", "Map LAN drive"), 152, () => Map(false));
        Add(drives, L("映射私网盘", "Map private drive"), 156, () => Map(true));
        Add(drives, L("断开映射", "Disconnect"), 135, () =>
        {
            if (Ask(this, L("确认断开此共享盘？请先结束传输。", "Disconnect this share? Finish transfers first.") + " " + Current.Drive))
            {
                ResetSync(); Desktop.Unmap(Current); Note(L("已断开", "Disconnected"));
            }
        });
        Add(drives, L("存储根目录", "Storage root"), 146, () => Desktop.Folder(Current.Folder));
        connections.Controls.Add(drives);
        var tools = Row(730);
        Add(tools, L("连接 SSH", "SSH terminal"), 136, () =>
        {
            if (Current.Host == "") throw new ArgumentException("SSH");
            Desktop.Ssh([.. Workspace.Options(true), Current.Host]);
        });
        Add(tools, L("验证共享目录", "Verify mapping"), 170, () => Run(async p => { await Workspace.Verify(p); Note(L("两个根目录指向同一位置", "Mapping verified")); }));
        Add(tools, L("检测", "Check"), 120, Check);
        Add(tools, L("移除连接", "Remove profile"), 154, Remove);
        connections.Controls.Add(tools); connections.Controls.Add(report);
        connections.Controls.Add(Design.Label(L("映射盘符使用 Windows 凭据提示。更换网络前，请等待传输完成，再断开旧映射。",
            "Windows handles credentials. Finish transfers before disconnecting or switching networks."), 712, 62));
        Page(L("连接", "Connections")).Controls.Add(connections);

        spaces.SelectedIndexChanged += (_, _) => { if (!changing) SelectProfile(); };
        transport.SelectedIndexChanged += (_, _) => { if (!changing) Reload(); };
        search.TextChanged += (_, _) => Filter();
        projects.SelectedIndexChanged += (_, _) => SetProject();
        timer.Tick += (_, _) => { if (auto.Checked && !busy && Enabled) Sync(true, true); };
        timer.Start();
        FormClosed += (_, _) => timer.Dispose();
        Shown += (_, _) => Populate(0);
    }

    TabPage Page(string title)
    {
        var page = new TabPage(title) { BackColor = Color.White, Padding = new Padding(10) };
        tabs.TabPages.Add(page); return page;
    }
    Button Add(Control parent, string text, int width, Action action, bool accent = false)
    {
        var b = Design.Button(text, width, accent);
        b.Click += (_, _) => { try { action(); } catch (Exception e) { Fail(e); } };
        parent.Controls.Add(b); return b;
    }
    void Note(string value)
    {
        status.Text = value.ReplaceLineEndings("  ");
        activity.Insert(0, $"{DateTime.Now:T}  {value}");
        if (activity.Count > 80) activity.RemoveAt(80);
    }
    void Fail(Exception e)
    {
        ResetSync(); Note(e.Message);
        MessageBox.Show(this, e.Message, "AgentHarbor", MessageBoxButtons.OK, MessageBoxIcon.Warning);
    }
    void History()
    {
        using var popup = new Form { Text = L("操作记录", "Activity"), Size = new Size(670, 460), StartPosition = FormStartPosition.CenterParent };
        popup.Controls.Add(new TextBox
        {
            Dock = DockStyle.Fill,
            Multiline = true,
            ReadOnly = true,
            ScrollBars = ScrollBars.Vertical,
            Text = string.Join("\r\n\r\n", activity).ReplaceLineEndings("\r\n")
        });
        popup.ShowDialog(this);
    }
    async void Run(Func<Profile, Task> operation)
    {
        if (busy) return;
        busy = true; surface.Enabled = false; UseWaitCursor = true;
        status.Text = L("处理中…", "Working…");
        try { await operation(Current); }
        catch (Exception ex) { if (!IsDisposed) Fail(ex); }
        finally { busy = false; if (!IsDisposed) { surface.Enabled = true; UseWaitCursor = false; } }
    }
    void Populate(int index)
    {
        changing = true;
        spaces.Items.Clear();
        foreach (var p in prefs.Profiles) spaces.Items.Add(p);
        if (spaces.Items.Count > 0) spaces.SelectedIndex = Math.Clamp(index, 0, spaces.Items.Count - 1);
        changing = false;
        SelectProfile();
    }
    void SelectProfile()
    {
        changing = true; transport.Items.Clear(); report.Clear();
        if (Selected is Profile p)
        {
            if (p.Host != "") transport.Items.Add("SSH");
            if (p.Folder != "") transport.Items.Add(L("资源管理器", "Explorer"));
            report.Text = $"{p.Host}  {p.Remote}\r\n{p.Folder}\r\n{p.Lan}\r\n{p.Mesh}";
        }
        if (transport.Items.Count > 0) transport.SelectedIndex = 0;
        changing = false; tabs.SelectedIndex = Selected != null && transport.Items.Count == 0 ? 2 : 0; Reload();
    }
    void Reload(string? select = null)
    {
        ResetSync(); names = []; search.Clear(); Filter();
        if (Selected == null || transport.SelectedIndex < 0)
        {
            Note(L("添加连接或配置存储根目录", "Add a connection or configure a storage root")); return;
        }
        Run(async p => await LoadProjects(p, select));
    }
    async Task LoadProjects(Profile p, string? select)
    {
        bool remote = Remote;
        names = await Task.Run(() => Workspace.Projects(p, remote));
        search.Clear(); Filter();
        if (select != null && projects.Items.Contains(select)) projects.SelectedItem = select;
        Note(L($"已读取 {names.Length} 个项目", $"Loaded {names.Length} projects"));
    }
    void Filter()
    {
        projects.Items.Clear();
        foreach (string n in names.Where(n => n.Contains(search.Text, StringComparison.OrdinalIgnoreCase))) projects.Items.Add(n);
        if (projects.Items.Count > 0) projects.SelectedIndex = 0;
        SetProject();
    }
    void SetProject()
    {
        ResetSync();
        sshActions.Visible = previewActions.Visible = Remote; localActions.Visible = !Remote;
        heading.Text = syncTitle.Text = projects.SelectedItem as string ?? L("选择或新建项目", "Select or create a project");
        launch.Text = (Remote ? L("远程启动 ", "Remote ") : L("本机启动 ", "Local ")) + (Selected?.Agent ?? "Agent");
        path.Text = projects.SelectedItem is string n ? (Remote ? Current.Remote.TrimEnd('/') + "/" + n : Path.Combine(Current.Folder, n)) : "";
        details.Enabled = projects.SelectedItem != null;
    }
    void Edit(bool add)
    {
        using var dialog = new Editor(add ? new Profile() : Current, prefs.Chinese);
        if (dialog.ShowDialog(this) != DialogResult.OK || dialog.Result is not Profile value) return;
        int index = add ? prefs.Profiles.Count : spaces.SelectedIndex;
        if (add) prefs.Profiles.Add(value); else prefs.Profiles[index] = value;
        prefs.Save(); Populate(index);
    }
    void Remove()
    {
        var p = Current;
        if (!Ask(this, L("移除配置，保留所有项目？", "Remove profile and keep files?") + " " + p.Name)) return;
        prefs.Profiles.Remove(p); prefs.Save(); Populate(0);
    }
    void Check()
    {
        tabs.SelectedIndex = 2;
        Run(async p => { report.Text = (await Task.Run(() => Workspace.Check(p))).ReplaceLineEndings("\r\n"); Note(L("检测完成", "Checks complete")); });
    }
    void Map(bool mesh)
    {
        var p = Current;
        string share = mesh ? p.Mesh : p.Lan;
        Profile.Share(share);
        if (!Ask(this, L("映射共享盘", "Map drive") + " " + p.Drive + " → " + share)) return;
        ResetSync(); Desktop.Map(Handle, p, share); Note(p.Drive + " → " + share);
        if (!Remote && transport.Items.Count > 0) Reload();
    }
    void Create()
    {
        if (Selected == null || transport.SelectedIndex < 0) throw new IOException(L("请先配置工作空间", "Configure a workspace first"));
        using var dialog = new Form
        {
            Text = L("新建项目", "New project"),
            ClientSize = new Size(415, 215),
            Font = Font,
            StartPosition = FormStartPosition.CenterParent,
            FormBorderStyle = FormBorderStyle.FixedDialog,
            MaximizeBox = false,
            MinimizeBox = false
        };
        var contents = Stack();
        contents.Controls.Add(Design.Label(Remote ? Current.Remote : Current.Folder, 368));
        var newName = new TextBox { Width = 360, PlaceholderText = L("新项目名称", "Project name") };
        var git = new CheckBox { Text = L("初始化 Git", "Initialize Git"), Checked = true, Width = 355, Height = 38 };
        contents.Controls.AddRange([newName, git]);
        var ok = Design.Button(L("创建", "Create"), 140, true); ok.DialogResult = DialogResult.OK;
        contents.Controls.Add(ok); dialog.AcceptButton = ok; dialog.Controls.Add(contents);
        if (dialog.ShowDialog(this) != DialogResult.OK) return;
        var n = Profile.Project(newName.Text); bool rem = Remote, init = git.Checked;
        Run(async p => { await Task.Run(() => Workspace.Create(p, n, rem, init)); await LoadProjects(p, n); });
    }
    void StartAgent(bool shell)
    {
        if (!shell && Remote && Current.Proxy != "" && !Ask(this, L("转发本地代理？远端其他进程也可访问该端口。", "Forward proxy? Other remote processes may access the port."))) return;
        Desktop.Launch(Current, Project, Remote, shell);
    }
    void ResetSync() { plan = null; diff.Items.Clear(); auto.Checked = auto.Enabled = apply.Enabled = false; }
    void Sync(bool save, bool scheduled)
    {
        if (save && !scheduled && !Ask(this, L("复制非冲突文件并保存基线？", "Copy non-conflicting files and save baseline?"))) return;
        Run(async p =>
        {
            string name = Project;
            bool ssh = Remote;
            var old = plan;
            var result = await Task.Run(async () =>
            {
                if (ssh) await Workspace.Verify(p);
                var shared = Workspace.Root(p.PathFor(name, false));
                var mirrorRoot = Workspace.Root(p.Mirror);
                Mirror.NoLinks(mirrorRoot);
                string local = Path.Combine(mirrorRoot, name);
                var pair = new Mirror(local, shared, Path.Combine(Preferences.Home, "Sync"));
                if (!save) Directory.CreateDirectory(local);
                var next = pair.Preview();
                int copied = 0;
                if (save && !(scheduled && next.Conflicts > 0))
                {
                    copied = pair.Apply(scheduled ? next : old ?? throw new IOException("Preview first"));
                    next = pair.Preview();
                }
                return (next, copied);
            });
            plan = result.next; diff.BeginUpdate(); diff.Items.Clear();
            foreach (var item in plan.Changes)
                diff.Items.Add(new ListViewItem(new[]{item.Kind switch{
                    ActionKind.Upload=>L("上传","Upload"),ActionKind.Download=>L("下载","Download"),_=>L("冲突","Conflict")},item.Path}));
            diff.EndUpdate(); apply.Enabled = true; auto.Enabled = plan.Conflicts == 0;
            if (!auto.Enabled) auto.Checked = false;
            Note(L($"已复制 {result.copied}  ·  差异 {plan.Changes.Count}  ·  冲突 {plan.Conflicts}",
                $"Copied {result.copied}  ·  Changes {plan.Changes.Count}  ·  Conflicts {plan.Conflicts}"));
        });
    }
    public void Smoke()
    {
        try
        {
            using var profile = new Editor(new Profile(), prefs.Chinese);
            profile.Show(this); profile.Refresh(); profile.Close();
            foreach (TabPage page in tabs.TabPages) { tabs.SelectedTab = page; Refresh(); }
            SmokePassed = IsHandleCreated && tabs.TabCount == 3 && spaces.Items.Count == 0;
        }
        finally { Close(); }
    }
}
