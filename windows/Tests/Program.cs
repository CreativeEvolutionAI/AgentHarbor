using Harbor;

int count = 0;
void Check(bool ok, string what)
{
    if (!ok) throw new Exception(what);
    Console.WriteLine("OK " + what); count++;
}
void Reject(Action f, string name)
{
    try { f(); } catch (Exception e) when (e is ArgumentException or IOException) { Check(true, name); return; }
    throw new Exception(name);
}
var p = new Profile { Name = "Studio", Host = "studio-nas" };
foreach (var n in new[] { "..", "AUX", "x:stream", "test.", "-x", "a/b", "foo\\bar", "test\n", "LPT1.txt" })
    Reject(() => Profile.Project(n), "invalid project " + n.Trim());
Check(Profile.Project("开发 One") == "开发 One", "Unicode projects");
Reject(() => (p with { Host = "-oProxyCommand=hello" }).Validate(), "host options");
Reject(() => Profile.Share(@"\\.\C$"), "device path");
Profile.Share(@"\\studio-nas\Development");
var cmd = Workspace.Launch(p with { Arguments = "it's a test\n$(test)" }, "Demo", false);
Check(cmd.Last().Contains("'it'\\''s a test'") && cmd.Last().Contains("'$(test)'"), "remote quoting");
Check(!cmd.Contains("-R") && !Workspace.Launch(p with { Proxy = "7890" }, "Demo", true).Contains("-R"), "no proxy by default or on shells");
Check(Workspace.Launch(p with { Proxy = "7890" }, "Demo", false).Contains("127.0.0.1:18789:127.0.0.1:7890"), "proxy loopback");
var root = Directory.CreateTempSubdirectory("HarborTest-").FullName;
if (OperatingSystem.IsMacOS() && root.StartsWith("/var/")) root = "/private" + root;
try
{
    string left = Directory.CreateDirectory(Path.Combine(root, "mac")).FullName;
    string right = Directory.CreateDirectory(Path.Combine(root, "nas")).FullName;
    string state = Path.Combine(root, "state");
    string x = Path.Combine(left, "example.py"), y = Path.Combine(right, "example.py");
    var m = new Mirror(left, right, state);
    File.WriteAllText(x, "123");
    File.WriteAllText(Path.Combine(left, ".env"), "ignore");
    Check(m.Apply(m.Preview()) == 1 && File.ReadAllText(y) == "123", "upload and exclusions");
    File.WriteAllText(y, "456");
    Check(m.Apply(m.Preview()) == 1 && File.ReadAllText(x) == "456", "download");
    Check(File.ReadAllText(Directory.GetFiles(Path.Combine(left, ".harbor-backups"), "*", SearchOption.AllDirectories).Single()) == "123", "backup");
    var stale = m.Preview();
    File.WriteAllText(x, "789");
    Reject(() => m.Apply(stale), "stale preview");
    File.WriteAllText(y, "999");
    Check(m.Preview().Conflicts == 1 && m.Apply(m.Preview()) == 0, "conflict skipped");
    File.Delete(y);
    Check(m.Preview().Conflicts == 1 && File.Exists(x), "delete not propagated");
    Reject(() => new Mirror(right, right, state), "nested roots");
    Directory.Delete(right, true);
    Reject(() => m.Preview(), "disconnected storage");
    var local = p with { Folder = left, Host = "" };
    await Workspace.Create(local, "项目 1", false, false);
    Check((await Workspace.Projects(local, false)).Contains("项目 1"), "local create and list");

    if (Environment.GetEnvironmentVariable("HARBOR_TEST_HOST") is string host)
    {
        var real = new Profile
        {
            Name = "Temporary",
            Host = host,
            Folder = Environment.GetEnvironmentVariable("HARBOR_TEST_STORAGE") ?? "",
            Remote = Environment.GetEnvironmentVariable("HARBOR_TEST_ROOT") ?? ""
        };
        await Workspace.Verify(real);
        var name = "WinHarbor-" + Guid.NewGuid().ToString("N");
        await Workspace.Create(real, name, true, false);
        try
        {
            Check((await Workspace.Projects(real, true)).Contains(name), "SSH project list");
            var localTest = Directory.CreateDirectory(Path.Combine(root, "integration")).FullName;
            string nas = real.PathFor(name, false);
            for (int i = 0; i < 40 && !Directory.Exists(nas); i++) await Task.Delay(1000);
            var pair = new Mirror(localTest, nas, state);
            File.WriteAllText(Path.Combine(localTest, "demo.py"), "print(6*7)");
            Check(pair.Apply(pair.Preview()) == 1, "SMB upload");
            var output = await Workspace.Ssh(real, "cd " + Workspace.Q(real.PathFor(name, true)) +
                " && codex -c 'sandbox_mode=\"workspace-write\"' sandbox -- sh -c 'python3 demo.py > result.txt && cat result.txt'");
            Check(output == "42", "remote Codex sandbox");
            for (int i = 0; i < 40 && !File.Exists(Path.Combine(nas, "result.txt")); i++) await Task.Delay(1000);
            Check(pair.Apply(pair.Preview()) == 1 && File.ReadAllText(Path.Combine(localTest, "result.txt")).Trim() == "42", "SMB readback");
        }
        finally
        {
            await Workspace.Ssh(real, "cd " + Workspace.Q(real.PathFor(name, true)) + " && rm -f demo.py result.txt && cd .. && rmdir " + Workspace.Q(name));
        }
    }
}
finally { Directory.Delete(root, true); }
Console.WriteLine($"{count} checks passed");
