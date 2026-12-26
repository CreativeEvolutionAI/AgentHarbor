using Harbor;
namespace AgentHarbor;

internal static class Design
{
    public static readonly Color Ink = Color.FromArgb(26, 35, 58), Blue = Color.FromArgb(74, 69, 199),
        Muted = Color.FromArgb(86, 100, 125), Surface = Color.FromArgb(244, 246, 251);
    public static Font Face(float size = 10, bool bold = false) => new("Segoe UI", size, bold ? FontStyle.Bold : FontStyle.Regular);
    public static Label Label(string text, int w, int h = 34, float size = 10, bool bold = false) => new()
    {
        Text = text,
        Width = w,
        Height = h,
        TextAlign = ContentAlignment.MiddleLeft,
        Font = Face(size, bold),
        ForeColor = bold ? Ink : Muted,
        AutoEllipsis = true,
        Margin = new(3, 4, 3, 4),
        UseMnemonic = false
    };
    public static Button Button(string title, int width, bool accent = false)
    {
        var b = new Button
        {
            Text = title,
            Width = width,
            Height = 36,
            BackColor = accent ? Blue : Color.White,
            ForeColor = accent ? Color.White : Ink,
            FlatStyle = FlatStyle.Flat,
            Cursor = Cursors.Hand,
            Font = Face(9.5f, true),
            Margin = new(3, 5, 5, 5),
            UseMnemonic = false
        };
        b.FlatAppearance.BorderColor = accent ? Blue : Color.FromArgb(210, 217, 233);
        return b;
    }
    public static FlowLayoutPanel Row(int width, int height = 47) => new() { Width = width, Height = height, WrapContents = false, Margin = Padding.Empty };
    public static FlowLayoutPanel Stack() => new() { Dock = DockStyle.Fill, AutoScroll = true, FlowDirection = FlowDirection.TopDown, WrapContents = false, Padding = new Padding(18), BackColor = Color.White };
    public static bool Ask(IWin32Window owner, string text) => MessageBox.Show(owner, text, "AgentHarbor", MessageBoxButtons.OKCancel, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.OK;
}

internal sealed class Editor : Form
{
    readonly Dictionary<string, Control> fields = new();
    public Profile? Result { get; private set; }
    public Editor(Profile original, bool zh)
    {
        string L(string a, string b) => zh ? a : b;
        Font = Design.Face(); AutoScaleMode = AutoScaleMode.Dpi;
        Text = L("连接配置", "Connection settings");
        ClientSize = new Size(640, 548); StartPosition = FormStartPosition.CenterParent;
        FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = MinimizeBox = false; MinimizeBox = false;
        BackColor = Design.Surface; Padding = new Padding(14);
        var pages = new TabControl { Dock = DockStyle.Fill };
        FlowLayoutPanel Page(string title)
        {
            var page = new TabPage(title); var body = Design.Stack(); page.Controls.Add(body);
            pages.TabPages.Add(page); return body;
        }
        void Add(FlowLayoutPanel body, string key, string label, string value, bool folder = false, string[]? items = null, bool multi = false)
        {
            var row = Design.Row(553, multi ? 78 : 46);
            row.Controls.Add(Design.Label(label, 161));
            Control input;
            if (items != null)
            {
                var pick = new ComboBox { DropDownStyle = key == "Drive" ? ComboBoxStyle.DropDownList : ComboBoxStyle.DropDown };
                pick.Items.AddRange(items);
                if (key == "Drive") pick.SelectedItem = value; else pick.Text = value;
                input = pick;
            }
            else input = new TextBox { Text = value, Multiline = multi, Height = multi ? 64 : 28 };
            input.Width = folder ? 304 : 373; input.Margin = new(3, 8, 3, 3);
            fields.Add(key, input); row.Controls.Add(input);
            if (folder)
            {
                var choose = Design.Button("…", 60);
                choose.Click += (_, _) =>
                {
                    using var picker = new FolderBrowserDialog { InitialDirectory = input.Text };
                    if (picker.ShowDialog(this) == DialogResult.OK) input.Text = picker.SelectedPath;
                };
                row.Controls.Add(choose);
            }
            body.Controls.Add(row);
        }
        string Get(string key) => fields[key].Text.Trim();
        var storage = Page(L("存储", "Storage"));
        Add(storage, "Name", L("连接名称", "Name"), original.Name);
        Add(storage, "Folder", L("项目根目录", "Storage root"), original.Folder, true);
        Add(storage, "Mirror", L("本地副本根目录", "Local mirror root"), original.Mirror, true);
        Add(storage, "Lan", L("局域网共享", "LAN share"), original.Lan);
        Add(storage, "Mesh", L("私网共享", "Private share"), original.Mesh);
        Add(storage, "Drive", L("盘符", "Drive"), original.Drive, items: Enumerable.Range('D', 23).Select(c => (char)c + ":").ToArray());
        storage.Controls.Add(Design.Label(L(@"共享地址使用 \\server\share。项目根目录可填 Z:\Projects、UNC 子目录或本机路径。纯 SSH 模式只需填写名称和 SSH 页。",
            @"Use \\server\share. A storage root can be Z:\Projects, UNC or a local path. For SSH only, enter a name and complete the SSH tab."), 540, 84));
        var ssh = Page("SSH");
        Add(ssh, "Host", L("SSH 主机别名", "SSH alias"), original.Host);
        Add(ssh, "Remote", L("远端根目录", "Remote root"), original.Remote);
        ssh.Controls.Add(Design.Label(L(@"在 %USERPROFILE%\.ssh\config 设置用户、端口和密钥。请先核对指纹，配置密钥登录。远端需要 POSIX shell。",
            @"Set the user, port and key in %USERPROFILE%\.ssh\config. Verify the fingerprint and configure key authentication. Requires a POSIX remote shell."), 540, 90));
        var agent = Page("Agent");
        Add(agent, "Agent", L("命令或绝对路径", "Executable"), original.Agent, items: ["codex", "claude", "gemini", "opencode", "aider"]);
        Add(agent, "Arguments", L("参数，每行一个", "One arg per line"), original.Arguments, multi: true);
        Add(agent, "Proxy", L("本机 HTTP 代理端口", "Local proxy port"), original.Proxy);
        Add(agent, "Listen", L("远端回环端口", "Remote port"), original.Listen);
        agent.Controls.Add(Design.Label(L("代理留空即关闭。仅在可信专用主机启用。转发时远端其他进程也可能访问该端口。参数以明文保存，请勿填写密码或令牌。",
            "Leave proxy blank to disable. Only forward on a trusted dedicated host. Other processes may access the port. Arguments are plaintext. Do not enter secrets."), 540, 100));
        var actions = Design.Row(594, 54); actions.Dock = DockStyle.Bottom; actions.FlowDirection = FlowDirection.RightToLeft;
        var save = Design.Button(L("保存", "Save"), 100, true); var cancel = Design.Button(L("取消", "Cancel"), 94);
        cancel.DialogResult = DialogResult.Cancel; CancelButton = cancel;
        save.Click += (_, _) =>
        {
            try
            {
                var value = original with
                {
                    Name = Get("Name"),
                    Folder = Get("Folder"),
                    Mirror = Get("Mirror"),
                    Lan = Get("Lan"),
                    Mesh = Get("Mesh"),
                    Drive = Get("Drive"),
                    Host = Get("Host"),
                    Remote = Get("Remote"),
                    Agent = Get("Agent"),
                    Arguments = Get("Arguments"),
                    Proxy = Get("Proxy"),
                    Listen = Get("Listen")
                };
                value.Validate(); Result = value; DialogResult = DialogResult.OK;
            }
            catch (Exception e) { MessageBox.Show(this, e.Message, Text); }
        };
        actions.Controls.AddRange([save, cancel]); Controls.Add(pages); Controls.Add(actions);
    }
}
