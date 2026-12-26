using Harbor;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;

namespace AgentHarbor;

internal sealed class Preferences
{
    public static readonly string Home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AgentHarbor");
    private static readonly string FileName = Path.Combine(Home, "connections.json");
    public bool Chinese { get; set; } = System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh";
    public List<Profile> Profiles { get; init; } = [];
    public static Preferences Read()
    {
        if (!File.Exists(FileName)) return new();
        var prefs = JsonSerializer.Deserialize<Preferences>(File.ReadAllBytes(FileName)) ?? throw new InvalidDataException(FileName);
        foreach (var p in prefs.Profiles) p.Validate();
        return prefs;
    }
    public void Save()
    {
        Directory.CreateDirectory(Home);
        var temp = FileName + "." + Guid.NewGuid().ToString("N");
        File.WriteAllBytes(temp, JsonSerializer.SerializeToUtf8Bytes(this));
        File.Move(temp, FileName, true);
    }
}

internal static class Desktop
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct Resource
    {
        public int scope, type, display, usage;
        public string? local, remote, comment, provider;
    }
    [DllImport("mpr.dll", CharSet = CharSet.Unicode)]
    private static extern int WNetAddConnection3W(IntPtr hwnd, ref Resource resource, string? password, string? user, int flags);
    [DllImport("mpr.dll", CharSet = CharSet.Unicode)]
    private static extern int WNetCancelConnection2W(string name, int flags, bool force);
    [DllImport("mpr.dll", CharSet = CharSet.Unicode)]
    private static extern int WNetGetConnectionW(string local, StringBuilder remote, ref int length);

    public static string? Mapping(string drive)
    {
        var buffer = new StringBuilder(2048);
        int length = buffer.Capacity;
        var result = WNetGetConnectionW(drive, buffer, ref length);
        if (result == 2250) return null;
        if (result != 0) throw new Win32Exception(result);
        return buffer.ToString();
    }

    public static void Map(IntPtr hwnd, Profile p, string share)
    {
        p.Validate();
        Profile.Share(share);
        if (Environment.GetLogicalDrives().Any(d => d.StartsWith(p.Drive, StringComparison.OrdinalIgnoreCase)) || Mapping(p.Drive) != null)
            throw new IOException("盘符已占用 / Drive in use: " + p.Drive);
        var resource = new Resource { type = 1, local = p.Drive, remote = share };
        // CONNECT_INTERACTIVE. Windows owns the credential prompt. No persistent drive change.
        int result = WNetAddConnection3W(hwnd, ref resource, null, null, 8);
        if (result != 0) throw new Win32Exception(result);
    }
    public static void Unmap(Profile p)
    {
        var actual = Mapping(p.Drive);
        if (string.IsNullOrEmpty(actual) || !new[] { p.Lan, p.Mesh }.Contains(actual, StringComparer.OrdinalIgnoreCase))
            throw new IOException("当前映射与配置不符 / Mapping differs from this profile");
        int result = WNetCancelConnection2W(p.Drive, 0, false);
        if (result != 0) throw new Win32Exception(result);
    }
    public static void Open(string url) => Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    public static void Folder(string path) => Process.Start(Workspace.StartInfo(
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"), [Workspace.Root(path)], true));
    public static void Ssh(IEnumerable<string> args)
    {
        if (!File.Exists(Workspace.SshPath)) throw new IOException("请启用 Windows OpenSSH 客户端 / Enable Windows OpenSSH Client");
        Process.Start(Workspace.StartInfo(Workspace.SshPath, args, true));
    }
    public static void Launch(Profile p, string name, bool remote, bool shell)
    {
        p.Validate();
        if (remote) { Ssh(Workspace.Launch(p, name, shell)); return; }
        string dir = Workspace.Root(p.PathFor(name, false));
        var power = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        // Pass user data as environment variables, never as PowerShell source.
        string script = "Set-Location -LiteralPath $env:AH_DIRECTORY -ErrorAction Stop; ";
        if (!shell)
        {
            script += "$argvList=ConvertFrom-Json -InputObject $env:AH_ARGS; if ($null -eq $argvList) { $argvList=@() }; " +
                "$cmd=Get-Command -Name ([System.Management.Automation.WildcardPattern]::Escape($env:AH_TOOL)) -CommandType Application,ExternalScript -ErrorAction Stop | Select-Object -First 1; " +
                "if ($cmd.Source -match '\\.(bat|cmd)$' -and $argvList.Count -gt 0) {throw 'Use an exe or PowerShell shim for arguments'}; " +
                "& $cmd.Source @argvList";
        }
        var start = Workspace.StartInfo(power, ["-NoLogo", "-NoProfile", "-NoExit", "-Command", script]);
        start.CreateNoWindow = false;
        start.Environment["AH_DIRECTORY"] = dir;
        start.Environment["AH_TOOL"] = p.Agent;
        start.Environment["AH_ARGS"] = JsonSerializer.Serialize(p.Args);
        Process.Start(start);
    }
}
