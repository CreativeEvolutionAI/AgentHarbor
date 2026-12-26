using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;

namespace Harbor;

public sealed record Profile
{
    public Guid Id { get; init; } = Guid.NewGuid();
    public string Name { get; init; } = "";
    public string Host { get; init; } = "";
    public string Remote { get; init; } = "/projects";
    public string Folder { get; init; } = "";
    public string Mirror { get; init; } = "";
    public string Lan { get; init; } = "";
    public string Mesh { get; init; } = "";
    public string Drive { get; init; } = "Z:";
    public string Agent { get; init; } = "codex";
    public string Arguments { get; init; } = "";
    public string Proxy { get; init; } = "";
    public string Listen { get; init; } = "18789";
    public override string ToString() => Name;

    public static string Project(string value)
    {
        if (!Regex.IsMatch(value, @"\A[\p{L}\p{N}][\p{L}\p{N} _.-]{0,99}\z") ||
            value.EndsWith(' ') || value.EndsWith('.') ||
            Regex.IsMatch(value, @"\A(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)", RegexOptions.IgnoreCase))
            throw new ArgumentException("项目名无效 / Invalid project name");
        return value;
    }

    public static int Port(string value) => int.TryParse(value, out var n) && n is >= 1024 and <= 65535
        ? n : throw new ArgumentException("端口 / Port 1024–65535");

    public static void Share(string path)
    {
        if (!Regex.IsMatch(path, @"\A\\\\[a-zA-Z0-9][a-zA-Z0-9_.-]*\\[^\\/:*?""<>|\p{C}]+\z") ||
            path.EndsWith('.') || path.EndsWith(' '))
            throw new ArgumentException(@"共享路径格式 / Expected \\server\share");
    }

    public void Validate()
    {
        if (string.IsNullOrWhiteSpace(Name) || (Host.Length + Folder.Length + Lan.Length + Mesh.Length == 0))
            throw new ArgumentException("请填写名称及至少一个连接 / Enter a name and connection");
        if (Host != "" && (!Regex.IsMatch(Host, @"\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*(@[a-zA-Z0-9_][a-zA-Z0-9_.-]*)?\z")
            || !Remote.StartsWith('/') || Remote.Trim('/') == "" || Remote.Any(char.IsControl)
            || Remote.Split('/').Any(x => x is "." or "..")))
            throw new ArgumentException("检查 SSH 别名和绝对路径 / Check SSH alias and absolute path");
        foreach (var path in new[] { Folder, Mirror }.Where(x => x != ""))
            if (!Path.IsPathFullyQualified(path) || path.StartsWith(@"\\?\") || path.StartsWith(@"\\.\"))
                throw new ArgumentException("请使用绝对路径 / Use absolute paths");
        foreach (var path in new[] { Lan, Mesh }.Where(x => x != "")) Share(path);
        if (!Regex.IsMatch(Drive, @"\A[D-Z]:\z")) throw new ArgumentException("D: – Z:");
        if (Proxy != "") { Port(Proxy); Port(Listen); }
        if (Agent.Length == 0 || Agent.StartsWith('-') || Agent.Any(char.IsControl) ||
            !(Regex.IsMatch(Agent, @"\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z") || Agent.StartsWith('/') || Path.IsPathFullyQualified(Agent)))
            throw new ArgumentException("命令名或绝对路径 / Use a command name or absolute executable path");
    }
    public string[] Args => Arguments.Split(['\n', '\r'], StringSplitOptions.RemoveEmptyEntries);
    public string PathFor(string name, bool ssh) => ssh ? Remote.TrimEnd('/') + "/" + Project(name) :
        Path.Combine(Workspace.Root(Folder), Project(name));
}

public static class Workspace
{
    public static string Root(string folder)
    {
        if (!Path.IsPathFullyQualified(folder) || !Directory.Exists(folder))
            throw new IOException("目录离线或不存在 / Directory offline or missing: " + folder);
        return Path.TrimEndingDirectorySeparator(Path.GetFullPath(folder));
    }

    public static string Q(string value) => "'" + value.Replace("'", "'\\''") + "'";
    public static string SshPath => OperatingSystem.IsWindows()
        ? Path.Combine(Environment.SystemDirectory, "OpenSSH", "ssh.exe") : "/usr/bin/ssh";
    public static string[] Options(bool trust = false) => ["-o","StrictHostKeyChecking="+(trust?"ask":"yes"),
        "-o","ForwardAgent=no","-o","ConnectTimeout=10","-o","ServerAliveInterval=20","-o","ServerAliveCountMax=3"];

    public static string[] Launch(Profile p, string name, bool shell)
    {
        p.Validate();
        if (p.Host == "") throw new ArgumentException("SSH");
        var args = new List<string>(Options()) { "-tt" };
        string proxy = "";
        if (!shell && p.Proxy != "")
        {
            int port = Profile.Port(p.Listen);
            args.AddRange(["-o", "ExitOnForwardFailure=yes", "-R", $"127.0.0.1:{port}:127.0.0.1:{Profile.Port(p.Proxy)}"]);
            proxy = $"export HTTPS_PROXY=http://127.0.0.1:{port} https_proxy=http://127.0.0.1:{port} NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1; ";
        }
        var command = shell ? "exec \"$SHELL\" -l" : "exec " + string.Join(" ", new[] { p.Agent }.Concat(p.Args).Select(Q));
        return [.. args, p.Host, "cd " + Q(p.PathFor(name, true)) + " && { " + proxy + command + "; }"];
    }

    public static ProcessStartInfo StartInfo(string exe, IEnumerable<string> args, bool interactive = false)
    {
        var start = new ProcessStartInfo(exe) { UseShellExecute = interactive, CreateNoWindow = !interactive };
        foreach (string arg in args) start.ArgumentList.Add(arg);
        return start;
    }
    public static async Task<string> Run(string exe, IEnumerable<string> args)
    {
        var start = StartInfo(exe, args);
        start.RedirectStandardOutput = start.RedirectStandardError = start.RedirectStandardInput = true;
        start.StandardOutputEncoding = start.StandardErrorEncoding = Encoding.UTF8;
        using var process = Process.Start(start) ?? throw new IOException(exe);
        process.StandardInput.Close();
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(40));
        try { await process.WaitForExitAsync(timeout.Token); }
        catch (OperationCanceledException) { if (!process.HasExited) process.Kill(true); throw new TimeoutException("连接超时 / Timed out"); }
        var error = await stderr;
        var output = await stdout;
        if (process.ExitCode != 0) throw new IOException(string.IsNullOrWhiteSpace(error) ? $"Exit {process.ExitCode} {output}" : error.Trim());
        return output.TrimEnd('\r', '\n');
    }
    public static Task<string> Ssh(Profile p, string command)
    {
        p.Validate();
        if (p.Host == "") throw new ArgumentException("SSH");
        return Run(SshPath, ["-T", "-o", "BatchMode=yes", .. Options(), p.Host, command]);
    }
    public static async Task<string[]> Projects(Profile p, bool ssh)
    {
        p.Validate();
        IEnumerable<string> names;
        if (ssh)
        {
            var data = await Ssh(p, "cd " + Q(p.Remote) + " && for d in ./*; do if [ -d \"$d\" ] && [ ! -L \"$d\" ]; then printf '%s\\0' \"${d#./}\"; fi; done");
            names = data.Split('\0', StringSplitOptions.RemoveEmptyEntries);
        }
        else
            names = new DirectoryInfo(Root(p.Folder)).EnumerateDirectories()
                .Where(d => !d.Attributes.HasFlag(FileAttributes.ReparsePoint)).Select(d => d.Name);
        return names.Where(n => { try { Profile.Project(n); return true; } catch (ArgumentException) { return false; } })
            .Order(StringComparer.OrdinalIgnoreCase).ToArray();
    }

    public static async Task Create(Profile p, string name, bool ssh, bool git)
    {
        p.Validate();
        var folder = p.PathFor(name, ssh);
        if (ssh)
        {
            await Ssh(p, "set -e; " + (git ? "command -v git >/dev/null; " : "") + "cd " + Q(p.Remote) + "; mkdir " + Q(name) +
                (git ? "; cd " + Q(folder) + "; git init -q -b main" : ""));
        }
        else
        {
            if (Directory.Exists(folder) || File.Exists(folder)) throw new IOException("同名项目已存在 / Already exists");
            Directory.CreateDirectory(folder);
            if (git) await Run("git", ["-C", folder, "init", "-q", "-b", "main"]);
        }
    }
    public static async Task Verify(Profile p)
    {
        var id = Guid.NewGuid().ToString("N");
        var file = ".harbor-check-" + id;
        var local = Path.Combine(Root(p.Folder), file);
        await File.WriteAllTextAsync(local, id);
        try
        {
            if (await Ssh(p, "cat " + Q(p.Remote.TrimEnd('/') + "/" + file)) != id)
                throw new IOException("目录不匹配 / Folder mismatch");
        }
        finally { File.Delete(local); }
    }
    public static async Task<string> Check(Profile p)
    {
        var report = new List<string>();
        if (p.Folder != "") report.Add((Directory.Exists(p.Folder) ? "OK    " : "OFF   ") + p.Folder);
        if (p.Host != "") report.Add(await Ssh(p, "set -e; cd " + Q(p.Remote) +
            "; hostname; pwd; if test -w .; then echo 'Write OK'; else echo 'Read only'; fi; " +
            "for t in git python3 node codex claude gemini opencode aider; do command -v \"$t\" || :; done; " +
            "if command -v codex >/dev/null; then codex --version; if codex login status >/dev/null 2>&1; then echo 'Codex login OK'; else echo 'Codex login required'; fi; " +
            "codex sandbox -- /bin/echo 'Sandbox OK' || echo 'Sandbox unavailable'; fi"));
        return string.Join("\n", report);
    }
}
