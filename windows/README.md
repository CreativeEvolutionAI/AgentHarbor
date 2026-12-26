# AgentHarbor · Windows

[下载 Windows 版本](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.2.0) · [English](#english) · [NAS / Docker](../deploy/README.md)

## 简体中文

Windows 11 桌面应用，提供 x64、ARM64 两个独立的便携包。请按“设置 → 系统 → 系统信息”里的处理器架构选择。安装包自带 .NET 运行时，解压后运行 AgentHarbor.exe，无须管理员权限。应用尚未进行 Authenticode 签名，请核对发布来源及 SHA256SUMS-Windows。也可以从源码构建。

### 从共享盘开始

1. 选“添加连接”，填写名称。共享地址按以下格式填写。局域网和私网可以只填一项。若外出，请先通过 Tailscale 等方式连入私网。
2. 设置空闲盘符，例如 Z:。在“连接”中选择“映射局域网盘”或“映射私网盘”，由 Windows 处理凭据。应用不保存 SMB 密码。不会强制断开占用中的盘符，也不会要求 Windows 重启后自动重连。
3. 在“配置”填写实际存在的项目根目录，例如下面的第三行。也可直接用 UNC 文件夹、本地目录、外接盘或其他客户端已经挂载的存储。NFS、WebDAV、S3 需先用系统或其他工具挂载。在资源管理器检查访问后刷新列表。

~~~text
\\nas.local\Studio
\\studio-nas\Studio
Z:\Projects
~~~

### SSH 和 Agent

在 Windows 可选功能中启用 [OpenSSH 客户端](https://learn.microsoft.com/windows-server/administration/openssh/openssh_install_firstuse)。在用户目录的 .ssh/config 文件配置用户名、密钥、端口或跳板。示例使用虚构地址，请替换成实际配置。Windows 有独立的用户密钥与已知主机记录，首次连接要核对指纹。如需添加公钥，请仅将该电脑的公钥交给 NAS 管理员。

~~~sshconfig
Host studio-nas
    HostName nas.example.net
    User dev
    Port 22
    IdentityFile ~/.ssh/studio_ed25519
    IdentitiesOnly yes
    ForwardAgent no
~~~

在 PowerShell 中依次测试 SSH 交互登录和无交互密钥认证。远端需提供 POSIX shell 和现有的项目目录。SSH 可以单独使用，无需映射盘符。

~~~powershell
ssh studio-nas
# Exit the remote shell before the second command
ssh -o BatchMode=yes studio-nas 'cd /projects && pwd'
~~~

- 配置 SSH 别名 studio-nas，远程根目录 /projects。若与存储目录映射到同一份数据，点击“验证共享目录”。它会写入、核对并清理一个随机标记。
- 选择 SSH 或资源管理器视图，新建项目时可选择初始化 Git main 分支。仅列出可用作 Windows 文件夹的项目名。检测按钮检查 SSH 访问、目录写权限、CLI、Codex 登录和远端 Linux 沙箱。
- CLI 下拉框支持 codex、claude、gemini、opencode、aider，也能输入其他程序名或绝对路径。每行一个参数。Agent 需自行安装和登录。远端 CLI 使用 SSH，Windows 本地 CLI 使用 Windows PowerShell。传递参数时请使用 exe 或受信任的 PowerShell 脚本，程序不向 cmd/bat 启动器传递参数。
- “Codex 远程设置”调用协议链接。若客户端不支持该链接，请直接在 Codex 连接设置中选择主机并添加项目路径。VS Code 远程打开需 Remote SSH 扩展。资源管理器模式可用已安装的 Codex、VS Code、Cursor。
- 远端服务监听回环端口后，点击“转发预览”并用“浏览器”访问同号本地端口。Ctrl+C 停止隧道。可选的 HTTP 代理仅为远程 Agent CLI 会话设置。远端其他进程可能使用其回环监听端口，子进程也可能继承代理。只在可信专用主机上使用，并限制 GatewayPorts 和 PermitListen。已有代理的环境请保持留空。

### 同步与隐私

直接访问同一个共享目录无需同步。离线副本模式要求配置两个独立根目录。选择项目并预览，会在本地根目录创建同名目录。确认“应用同步”记录 SHA-256 基线，复制非冲突文件，目标端旧文件保存在 .harbor-backups。首次内容不同、双边同时修改、基线后单边删除时保留冲突，人工协调后再次预览。不会自动删除文件。每分钟同步默认关闭，只在应用运行时有效，出现冲突、异常或切换项目会暂停。

不要将同一位置的盘符和 UNC 别名作为同步两端。链接与重解析点会被跳过或拒绝，云盘占位文件应先下载。排除列表见 [Mirror.cs](Core/Mirror.cs)。文件名过滤不能保证移除敏感信息。不要同步密钥目录、用户主目录或运行中的数据库，保留独立备份。参数以明文保存在 %LOCALAPPDATA%\AgentHarbor\connections.json，请勿填写口令或令牌。仅连接可信设备与项目。

---

## English

Portable Windows 11 builds are available for x64 and ARM64. Verify the download against SHA256SUMS-Windows, extract the archive and start AgentHarbor.exe. The runtime is included. No administrator access is required for the app. The executables have no Authenticode signature.

1. Add a profile. Enter a local or private SMB share as shown above, pick an unused drive letter, and map it from Connections. Windows prompts for credentials. The app does not store SMB passwords, request persistent mappings or force disconnection. Finish transfers before switching networks.
2. Set an existing storage root, such as the Projects folder on Z:, a UNC path or a local drive. Mount NFS, WebDAV or object storage separately first. For off-site access, set up private routing such as Tailscale before connecting.
3. For SSH, enable Windows OpenSSH Client, configure your alias in %USERPROFILE%\.ssh\config, verify the fingerprint and test key authentication using the example above. Use your own Windows key pair. The remote host needs a POSIX shell. SSH works without a drive mapping. With both roots, verify the mapping via a temporary marker.
4. Switch between SSH and Explorer, create projects and optionally initialize Git. Diagnostics check folder access, common tools, Codex login and Linux sandbox startup. Install and authenticate each CLI separately. Choose Codex, Claude Code, Gemini CLI, OpenCode, Aider or type another executable with one argument per line. Local launch uses Windows PowerShell. Arguments to cmd/bat launchers are blocked. Use an executable or trusted PowerShell shim.
5. Codex settings and editor buttons use registered URI handlers. If the installed app does not handle a link, add the host and path manually. VS Code SSH requires Remote SSH. Forward a remote loopback service to the same local port and stop with Ctrl+C. An optional HTTP reverse forward is scoped to remote agent CLI launches. Other remote processes may still reach the port and children may inherit proxy settings. Use only with a dedicated trusted host, GatewayPorts disabled and PermitListen restricted.
6. Shared files need no mirror. For separate copies use independent local and storage roots. Preview creates a missing local project folder. Apply records a SHA-256 baseline, backs up overwritten files in .harbor-backups and copies non-conflicting changes. Reconcile different initial copies, concurrent edits and one-sided deletions manually. No deletion propagation. Optional checks run every minute while the app is open, pausing on errors, conflicts and project changes. Do not use aliases of the same folder. Links and reparse points are skipped or rejected. Keep independent backups. Review exclusions in Core/Mirror.cs.
7. Profile arguments are plaintext in %LOCALAPPDATA%\AgentHarbor\connections.json. Never include credentials. Only connect to trusted hosts and repositories.

### 构建与检查 / Build and verify

Windows x64 + .NET 10 SDK + PowerShell 7. Run in the windows directory. SmokeTest opens the x64 main window, tabs and profile editor with empty in-memory preferences. The ARM64 package is cross-built.

~~~powershell
dotnet run -c Release --project Tests
./build.ps1 -SmokeTest
Get-FileHash out/*.zip -Algorithm SHA256
~~~

可选集成测试会在映射到同一文件夹的 SSH 与 SMB 端创建并清理一个随机命名的项目。需要远端 Codex CLI、Python 和可用的工作区沙箱。请使用专用测试目录。

The optional integration test creates and cleans up a random project on a dedicated share. It requires working remote Codex sandbox and Python.

~~~powershell
$env:HARBOR_TEST_HOST='studio-nas'
$env:HARBOR_TEST_ROOT='/projects'
$env:HARBOR_TEST_STORAGE='Z:\Projects'
dotnet run -c Release --project Tests
~~~
