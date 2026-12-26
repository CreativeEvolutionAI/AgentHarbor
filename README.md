# AgentHarbor

**用 Windows 或 Mac 管理 NAS 项目，让编程 Agent 在文件所在的机器上运行。**

[下载 Windows x64 / ARM64](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.2.0) · [下载 macOS 版](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.1.0) · [绿联与 Docker 部署](deploy/README.md) · [English](#english) · [MIT](LICENSE)

在家用资源管理器或 Finder 拖入素材，出门通过私有网络连回 NAS。在 AgentHarbor 选择同一项目，可以让本机编辑器直接打开它，也可以把 Codex 或其他命令行 Agent 启动在远端，编译、测试和生成的文件留在 NAS。喜欢离线开发的用户还可以保留一份本地副本。

![AgentHarbor 中文界面，显示示例工作空间和 SSH 项目](docs/workspace.png)

macOS 截图使用虚构的离线示例。首次安装默认没有连接。

## 选一种工作方式

| 方式 | 需要填写 | 数据和程序在哪里 |
| --- | --- | --- |
| 直接编辑共享盘 | 存储根目录 | 文件在共享盘，本机编辑器或 CLI 在本机运行 |
| 纯 SSH 开发 | SSH 别名、远端根目录 | 文件、Agent、构建都在远端，不要求挂载 |
| 共享盘 + SSH | 两个指向相同目录的根路径 | 本机和远端访问同一份代码，无须再同步 |
| 双向副本 | 存储根目录、本地副本根目录 | 本机与存储各有一份，可预览差异再同步 |

## Windows 11 快速开始

1. Intel 或 AMD 电脑下载 x64，ARM 电脑下载 ARM64。对照 SHA256SUMS-Windows 核对下载，解压后运行 `AgentHarbor.exe`。便携包内置 .NET，未做 Authenticode 签名。
2. 在“添加连接”中填入 SMB 共享地址，例如 `\\nas.local\Studio`。选择空闲盘符，在“连接”中映射，回到配置填写项目根目录，如 `Z:\Projects`。外出时先连入私网，再选择私网共享地址。
3. 远程开发可独立启用 Windows OpenSSH 客户端，配置并验证 SSH 别名，填写远程根目录。若 Windows 和 Mac 指向同一个 NAS 项目，两个设备都能打开最新代码。使用独立副本时先预览差异，确认后再同步。

[Windows 完整指南、Agent 启动、同步与源码构建](windows/README.md)

## macOS 快速开始

1. 使用 macOS 14 或更新系统。Apple Silicon 用户可在 [Releases](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.1.0) 下载 ZIP 和 SHA256SUMS，在同一目录执行 `shasum -a 256 -c SHA256SUMS`。将解压后的应用拖到“应用程序”。发布包使用本地临时签名，未做 Apple 公证。如系统拦截，建议按下文从源码构建。
2. 点击 **添加连接**。如果 NAS 已挂载，在“存储”里选择项目的上级目录，例如 `/Volumes/Studio/Projects`。也可以先只填挂载地址，保存后在“连接”里点“挂载”，再编辑根目录。密码在系统提示中输入。
3. 远程开发时，先在终端执行 `ssh studio-nas`，与设备管理界面核对主机指纹，配置密钥登录。确认 `ssh -o BatchMode=yes studio-nas 'cd /projects && pwd'` 成功。在应用中填写别名 `studio-nas` 和根目录 `/projects`。自定义端口、用户、密钥及跳板机由 `~/.ssh/config` 管理。
4. 如果两条路径应指向同一目录，点击 **连接 → 验证共享目录**。应用会从 Finder 写入一个随机标记，经 SSH 读回并清理。检测失败时先检查路径、权限和挂载状态。
5. 选择 **SSH 远程 → 新建项目**。可选 Git 初始化，使用 main 分支。选择项目后点击“远程启动 Codex”，或直接打开终端。首次使用请先在远端安装工具并完成其官方登录。使用 Codex 桌面版时点击“Codex 远程设置”，启用相同 SSH 主机，再把复制的项目路径添加到 Codex。应用不会改写 Codex 的内部数据库。
6. 验证网页服务时，在远程项目终端运行 `python3 -m http.server 3000 --bind 127.0.0.1`，只在非敏感目录使用。输入 3000，点击“转发预览”，等 SSH 建立后点击“浏览器”。按 Control+C 分别停止转发和服务。

## macOS 能力与边界

- **存储**。手动选择局域网或远程地址。通过 macOS 打开 SMB、NFS 地址。HTTPS WebDAV 通过交互式 `mount_webdav` 挂到 `~/AgentHarbor-WebDAV/<主机>`。也可直接选择已挂载的 USB、NAS、网络磁盘或云盘目录。厂商不限，前提是系统能访问文件。S3、对象存储和专有网盘需要先用独立客户端挂载。切换网络前请等传输完成并从 Finder 弹出旧卷。
- **连接**。可保存多个配置、切换 SSH 和 Finder 视图、搜索项目、检查登录和路径写权限，检测常用命令与 Codex Linux 沙箱。支持 SSH 别名或 user@host。适用于绿联、群晖、威联通、TrueNAS、Linux 服务器及开发容器等提供兼容协议的设备。应用不要求 NAS 管理员权限。外网访问可使用预先配置的 Tailscale 或 VPN，无须把 SMB 暴露到公网。
- **Agent 与编辑器**。预设 Codex、Claude Code、Gemini CLI、OpenCode、Aider、终端和自定义 CLI。填写命令名或绝对路径，参数每行一个。程序需在选中的运行环境里可用。可执行远端命令的 SSH 非交互环境可能与交互终端的 PATH 不同，此时请用绝对路径。Finder 视图支持 Codex、VS Code 和 Cursor。SSH 视图可用 VS Code Remote SSH 别名。不会自动购买、安装或登录第三方服务，也不负责不同 Agent 的会话和记忆迁移。
- **同步**。按项目同名目录进行 SHA-256 内容比较。先预览，确认后双向复制。首次预览可能创建空的本地项目目录。首轮两边内容不同、双边同时修改或基线后单边删除均按冲突保留，手动协调内容再同步。相同文件也需第一次点击“应用同步”记录基线。覆盖前在目标项目的 `.harbor-backups/<批次>/` 留存旧版，请在 Git 中忽略该目录并定期清理。同步不传播删除，不复制空目录和符号链接，不处理文件锁或多人实时合并。
- **自动同步**。预览无冲突后可开启，每 60 秒对当前项目检查一次。切换项目、刷新列表、遇到冲突或失败会暂停。退出应用即停止。选择 SSH 视图时，执行同步还会验证挂载路径映射。纯 SSH 模式没有副本同步。大项目优先用纯 SSH 或同一份共享文件，内容校验会读取文件数据。
- **排除项**。默认跳过 .git、node_modules、.venv、build、dist、.env、部分密钥与缓存等，完整列表在 [Sync.swift](Sources/HarborCore/Sync.swift)。文件名过滤不能识别所有凭据。避免同步家目录、密钥目录、在线数据库、备份卷或相互嵌套的目录。请保留独立备份，断电或异常退出时可能只有部分文件完成同步。
- **可选代理**。默认关闭。在“Agent”中填入 Mac 本地 HTTP 代理端口后，远程 CLI 可经 SSH 反向转发使用它。启动时再次确认。终端、Finder、同步和 Codex 桌面会话不会被应用设置此代理。CLI 子进程可能继承环境变量，远端其他本机进程也可能使用此端口。只在可信独立主机上使用，确保 SSH 服务端关闭 GatewayPorts 并限制 PermitListen。已有独立代理时保持留空。应用不会更改系统路由，也无法保证第三方 VPN 的流量策略。
- **隐私**。应用不收集遥测。连接信息保存在 `~/Library/Application Support/AgentHarbor/connections.json`，同步摘要在同目录的 Sync 下。参数以明文保存，不要填写令牌或密码。使用 SSH Agent、系统钥匙串或各工具的登录机制。仅打开信任的项目，Agent 可能把代码发给其模型服务。删除配置不会删除项目、旧版本或同步摘要。

## macOS 从源码构建与测试

需要 macOS 14+ 和包含 Swift 5.9+ 的 Xcode 或兼容工具链。没有外部 Swift 包依赖。

```sh
git clone https://github.com/CreativeEvolutionAI/AgentHarbor.git
cd AgentHarbor
swift test
./script/build_and_run.sh
# 打包到 dist
./script/build_and_run.sh --release
```

已验证 Apple Silicon Mac、绿联 ARM64、SMB、SSH、Git 与 Codex 沙箱之间的项目创建及往返同步。其他品牌、第三方 Agent、NFS、WebDAV 和 Intel 构建未逐一实机验证。测试方法和兼容性说明见 [部署指南](deploy/README.md)。GitHub 发行版不含个人配置、密钥、订阅、商业软件或模型。

---

## English

**Manage NAS projects from Windows and macOS and run coding agents where the files live.**

[Windows x64 / ARM64](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.2.0) · [macOS](https://github.com/CreativeEvolutionAI/AgentHarbor/releases/tag/v0.1.0) · [UGREEN and Docker setup](deploy/README.md#english) · [MIT license](LICENSE)

AgentHarbor is a native desktop app for using File Explorer or Finder alongside SSH development environments and coding agents. Edit a mounted folder directly, build on a remote host, or keep a second working copy for offline development. The macOS screenshot above uses a fictional offline profile. A fresh install starts empty.

### Choose a workflow

| Workflow | Configure | Execution and files |
| --- | --- | --- |
| Mounted files | Storage root | Local editor or CLI, files on storage |
| SSH only | SSH host and remote root | Remote files, tools and builds, no mount required |
| Shared storage + SSH | Two roots for the same directory | Both machines use the same files, no sync needed |
| Local mirror | Storage and local mirror roots | Separate copies with preview and two-way sync |

### Windows 11 quick start

1. Choose x64 for Intel or AMD, or ARM64 for Windows on Arm. Check SHA256SUMS-Windows, extract the archive and run `AgentHarbor.exe`. The .NET runtime is bundled. The executable has no Authenticode signature.
2. Add an SMB share such as `\\nas.local\Studio`. Map an unused drive in Connections and set the storage root to an existing folder such as `Z:\Projects`. For off-site access, connect to your private network first.
3. For remote development, enable Windows OpenSSH Client, verify your SSH alias and enter a remote project root. Windows and Mac can work directly on the same NAS project. For separate copies, preview changes before syncing.

[Windows setup, agent launch, sync and build guide](windows/README.md#english)

### macOS quick start

1. Use macOS 14 or later. On Apple Silicon, download the ZIP and SHA256SUMS from Releases and run `shasum -a 256 -c SHA256SUMS` in the download directory. Unzip and move the app to Applications. Binaries are ad-hoc signed and not Apple notarized. If blocked, build from source using the commands above.
2. Add a connection. Choose a mounted parent folder such as `/Volumes/Studio/Projects`. Alternatively, enter a mount URL, save, click **Connections → Mount**, then edit the root. Enter passwords only in system prompts.
3. For SSH, connect once using `ssh studio-nas`, verify the host fingerprint against your device and configure key authentication. Test `ssh -o BatchMode=yes studio-nas 'cd /projects && pwd'`. Enter `studio-nas` and `/projects` in the app. Use `~/.ssh/config` for ports, identity files, users and jump hosts.
4. If using both paths, choose **Check shared folder**. A temporary random marker is written through the mount, read over SSH and removed. Resolve mismatched paths or permissions before syncing.
5. Select **SSH host → New project**. Optionally initialize Git on main. Open Terminal or launch the remote CLI after installing and signing in to it on that host. To use the Codex desktop app, open Codex remote settings, enable the same host and add the copied remote folder. AgentHarbor leaves the desktop app’s private database untouched.
6. For a web preview, run `python3 -m http.server 3000 --bind 127.0.0.1` inside a non-sensitive project folder. Enter 3000 and start forwarding, then open the browser. Stop the server and tunnel separately with Control+C.

### macOS features and limits

- **Storage and connectivity.** Choose LAN or private-network endpoints manually. macOS handles SMB and NFS URLs. Interactive HTTPS WebDAV mounts under `~/AgentHarbor-WebDAV/<host>`. Existing USB drives, cloud folders, NAS shares and third-party mounts work as directories. S3 and proprietary services require an external mount client. Wait for transfers to finish and eject the old volume before switching. Use a preconfigured private network such as Tailscale for off-site access. Keep SMB off the public internet.
- **Profiles and diagnostics.** Switch between SSH and Finder, filter projects and check write access, tool availability, Codex login and Linux sandbox operation. Use an SSH alias or user@host. Protocol-compatible UGREEN, Synology, QNAP, TrueNAS, Linux servers and containers can be configured without giving the app NAS admin access.
- **Agent harnesses.** Launch Codex, Claude Code, Gemini CLI, OpenCode, Aider, a shell or a custom executable. Use one argument per line. Supply an absolute path if non-interactive SSH has a different PATH. Finder projects can open in Codex, VS Code or Cursor. SSH aliases can open in VS Code Remote SSH. Install and authenticate each tool separately. Agent sessions and memory are not migrated.
- **Sync.** Compare same-named project directories with SHA-256. Preview may create an empty local directory. Apply the first plan to record a baseline even for identical files. Divergent initial copies, concurrent edits and one-sided deletions after a baseline remain conflicts. Reconcile manually and rescan. No deletion propagation, symlink traversal, empty-folder transfer, locking or live collaborative merge. Previous file versions are saved under the destination’s `.harbor-backups/<batch>/`. Exclude backups from Git and prune them as appropriate. Transfers are per file and may be partial after a failure.
- **Scheduling.** Opt into 60-second checks after a clean preview. Changing projects, reloading, errors or conflicts pause syncing. Quitting stops it. SSH view verifies the mapping before sync. SSH-only connections have no mirror. Hashing reads file contents, so use SSH or shared files for large trees.
- **Exclusions and safety.** See [Sync.swift](Sources/HarborCore/Sync.swift) for the exact list, including .git, node_modules, .env, selected keys and build caches. File names cannot identify every secret. Avoid home directories, private keys, live databases, backup volumes and nested roots. Keep independent backups.
- **Optional proxy.** Disabled by default. An explicitly confirmed remote CLI session can reverse-forward a Mac HTTP proxy over SSH. Its children may inherit the variables and other processes on the remote host can potentially access the port. Use a trusted, dedicated host with GatewayPorts disabled and PermitListen restricted. Leave blank if a separate proxy is already configured. The app does not set this proxy for plain shells, Finder, sync or Codex desktop sessions, or change system routing. External VPN policies still apply.
- **Privacy.** No app telemetry. Profiles live in `~/Library/Application Support/AgentHarbor/connections.json` with sync fingerprints in Sync alongside it. Arguments are plaintext. Use SSH Agent, Keychain and official sign-in flows instead of pasting credentials. Open only trusted projects. Agents may transmit code to their model provider. Removing a profile leaves projects, versions and sync history intact.

Build with Swift 5.9+ and Xcode or compatible tools on macOS 14+. See the build commands above. There are no third-party Swift packages. The verified setup uses an Apple Silicon Mac, ARM64 UGREEN NAS, SMB, SSH, Git and a remote Codex sandbox. Other vendors, third-party agents, WebDAV, NFS and Intel builds have not been individually validated. No personal configuration, credentials, subscriptions, proprietary apps or models are distributed.
