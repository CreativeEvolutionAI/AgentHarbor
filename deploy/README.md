# 绿联 NAS 与其他 SSH 主机

[English](#english)

已有 SSH 主机可跳过容器部署。只需能用密钥登录、写入项目目录，并且在远端安装要使用的 CLI。Windows 主机请通过提供 POSIX shell 的环境接入。

## 在已有 NAS 上配置

1. 在 NAS 上建立专用开发共享目录，将读写权限只授予开发账号。不要使用整个个人空间或备份卷。示例中的共享名为 Studio。
2. 在 Mac 的 Finder 中用“前往 → 连接服务器”连接 `smb://nas.local/Studio`，或在应用里配置这个地址。若远端使用容器，假设容器把共享内 Projects 目录映射到了 `/projects`。
3. 在 Mac 的 `~/.ssh/config` 中追加自己的主机配置。下例的主机名、端口和密钥路径都需替换。第一次连接时比对管理员或容器日志提供的指纹，保留严格主机校验。

```sshconfig
Host studio-nas
    HostName nas.example.net
    User dev
    Port 22
    IdentityFile ~/.ssh/studio_ed25519
    IdentitiesOnly yes
    ForwardAgent no
    ServerAliveInterval 20
    ServerAliveCountMax 3
```

4. 先测试 `ssh studio-nas`，再运行 `ssh -o BatchMode=yes studio-nas 'cd /projects && test -w . && pwd'`。确认真实共享路径。打开 AgentHarbor，添加以下配置。

| 字段 | 示例 |
| --- | --- |
| 存储根目录 | /Volumes/Studio/Projects |
| SSH 主机 | studio-nas |
| 远端根目录 | /projects |
| 本地副本根目录，可选 | 用选择器指定另一个已存在的独立目录 |
| Agent | Codex 或已安装的 CLI |
| 代理 | 默认留空 |

5. 在远端终端完成 `codex login`，再运行 `codex login status`。连接检测会尝试 `codex sandbox -- /bin/echo`。通过“验证共享目录”后，任选一个视图创建项目。两端使用同一份内容时无须另建副本。Finder 偶尔会缓存新目录，稍后刷新即可。
6. 外出时先确保两端已接入同一私有网络，检查路由和访问控制。若 NAS 使用 Tailscale 用户态容器，只有它能够到达的服务才可通过转发访问。宿主机的回环地址不会自动出现在另一个容器内。请勿公开容器管理接口或 SMB。

## 可选 Docker 模板

在 NAS 上用 Docker Compose v2 操作本目录。绿联用户可以经共享目录复制模板，在已提供 Docker 与终端的设备上执行。先确定本机已有对应私钥，**只复制公钥**到 `authorized_keys`。项目路径为本目录下的 data/projects，需允许容器 UID 1000 写入。仅共享项目目录，不要把整个部署目录交给普通用户修改。

```sh
mkdir -p data/projects
# authorized_keys must contain your OpenSSH public key
test -s authorized_keys
docker compose config -q
docker compose up -d --build
docker compose logs workspace
```

该模板用 Node Debian 镜像安装 Python、Git、OpenSSH 与 Codex CLI。主机密钥和开发用户主目录使用独立卷，后者可能包含登录凭据。不要执行带 `-v` 的删除操作，除非确实要丢弃这些数据。开发用户没有 Docker 套接字或 NAS 管理权限。模板只发布到 **NAS 回环地址 127.0.0.1:22282**，默认无法从 Mac 直接访问。可经已授权的 NAS 宿主 SSH 跳板连接，示例如下。宿主别名 studio-gateway 需已配置，并允许转发到指定回环端口。

```sshconfig
Host studio-dev
    HostName 127.0.0.1
    Port 22282
    HostKeyAlias studio-dev
    User dev
    ProxyJump studio-gateway
    IdentityFile ~/.ssh/studio_ed25519
    IdentitiesOnly yes
    ForwardAgent no
```

改用 studio-dev 作为应用的 SSH 主机，存储根目录选实际挂载的 data/projects。已有私网转发的用户可用自己的别名。模板限制反向代理监听到容器回环 18789，其他端口需要服务端允许。不要把未受限制的私人代理共享给多用户主机。

## ARM64 上的嵌套沙箱

若出现 `bwrap: No permissions to create a new namespace`，先确认内核支持非特权用户命名空间。以下可选配置只适用于可信的专用 ARM64 开发容器。它在固定版本的 [Moby seccomp 默认配置](https://github.com/moby/profiles/blob/9ee3204f0d0cfa19ca2c6a7b0fcf5a2b353954ae/seccomp/default.json) 上增加特定 clone 和 unshare 参数，以及 mount、umount2 和 pivot_root。这会扩大容器可调用的内核接口。请先阅读脚本并评估风险。它不启用特权模式，不关闭 seccomp，也不修改 NAS 全局设置。

```sh
python3 profile.py
docker compose -f compose.yaml -f arm64.yaml config -q
docker compose -f compose.yaml -f arm64.yaml up -d --build
```

这个覆盖文件会重建开发容器。恢复默认配置可从同一目录运行 `docker compose -f compose.yaml up -d --force-recreate`。保留原卷。主机内核、AppArmor 或不同的 bubblewrap 版本可能仍有限制。参见 [OpenAI 沙箱说明](https://learn.chatgpt.com/docs/agent-approvals-security) 和 [Docker seccomp 文档](https://docs.docker.com/engine/security/seccomp/)。

## 验证范围

通过真实绿联 ARM64 的现有容器验证了工作区写入、跨目录保护、Git、SSH 和 SMB 往返同步。生成的 ARM64 规则与实机验证的配置完全相同。全新 Debian 镜像只通过静态检查，尚未从零构建测试。以下可选集成测试要求 SSH 和挂载盘指向同一可写目录，将创建并清理一个随机命名的临时 Git 项目。请在仓库根目录执行。

```sh
HARBOR_TEST_HOST=studio-nas \
HARBOR_TEST_ROOT=/projects \
HARBOR_TEST_STORAGE=/Volumes/Studio/Projects \
swift test --filter IntegrationTests
```

## English

### Existing NAS or host

Use a dedicated development share with restricted access. A POSIX SSH shell with key-based login, write access and your CLI installed is sufficient. Mount the share in Finder or via the app, for example `smb://nas.local/Studio`. Use the first SSH config example above with your own settings. Check the fingerprint against the administrator’s or container’s record. Try `ssh studio-nas` followed by `ssh -o BatchMode=yes studio-nas 'cd /projects && test -w . && pwd'`.

Use `/Volumes/Studio/Projects` for the storage root, `studio-nas` for SSH, and `/projects` for the remote root. Pick an independent local directory only if you want a second copy. Leave proxy fields empty by default. Run `codex login` and `codex login status` in the remote terminal. Check the mapping before editing. Finder may briefly cache new directories. For off-site use, configure private networking and ACLs first. A userspace Tailscale container needs explicit reachability to each service. Loopback addresses are local to their network namespace.

### Optional container

Use Compose v2 on the NAS. Create data/projects writable by UID 1000. Put **only your public key** in authorized_keys. Share only the projects directory with developers. From this directory run `docker compose config -q`, `docker compose up -d --build` and `docker compose logs workspace`. The image provides Node, Python, Git, OpenSSH and Codex. The home and host key volumes are persistent. Do not discard them during upgrades. The home volume may contain credentials. No Docker socket is supplied.

The default port is available only at **127.0.0.1:22282 on the NAS**. Use the studio-dev ProxyJump example above with an existing trusted gateway that can forward to this port, or supply a private network forward. Use the corresponding alias and the mounted data/projects directory in the app. Do not expose SMB or the container management API publicly. Reverse proxy listening is limited to 127.0.0.1:18789 in this template. Avoid forwarding unrestricted proxies to shared hosts.

### Optional ARM64 sandbox profile and tests

For namespace errors, first verify kernel support for unprivileged user namespaces. On a dedicated, trusted ARM64 container, review profile.py before using the ARM64 commands above. It verifies a pinned Moby profile and permits specific clone and unshare flag combinations plus mount, umount2 and pivot_root. This increases kernel attack surface. It keeps seccomp and no-new-privileges, with no privileged mode or host-wide changes. To roll back, run `docker compose -f compose.yaml up -d --force-recreate` in the same directory. Keep the volumes. Other kernels, AppArmor policies and bubblewrap versions can differ.

The real-device tests used an existing UGREEN ARM64 environment. The generated policy is byte-identical to the tested policy. The fresh Debian template was statically checked only. The optional integration command above uses an existing SSH alias and a writable share mapped to the same project root. Run from the repository root. It creates and cleans up a unique temporary Git project.
