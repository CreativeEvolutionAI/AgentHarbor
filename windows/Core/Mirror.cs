using System.Security.Cryptography;
using System.Text.Json;
using System.Text;

namespace Harbor;

public enum ActionKind { Upload, Download, Conflict }
public record Change(string Path, ActionKind Kind);
public record Plan(Dictionary<string, string> Local, Dictionary<string, string> Storage,
    Dictionary<string, string> Baseline, List<Change> Changes)
{
    public int Conflicts => Changes.Count(x => x.Kind == ActionKind.Conflict);
}
public sealed class Mirror
{
    private readonly string local, store, state;
    private static readonly StringComparer Names = StringComparer.OrdinalIgnoreCase;
    private static readonly HashSet<string> Skip = new(Names){
        ".git",".hg",".svn",".ssh",".aws",".gnupg",".codex",".DS_Store",".venv","venv","node_modules",
        ".build","__pycache__",".next","dist","build","target","#recycle",".harbor-backups",
        "id_rsa","id_ed25519",".npmrc",".netrc",".env","desktop.ini","Thumbs.db"
    };
    private static readonly HashSet<string> Extensions = new(Names) { ".pem", ".key", ".p12", ".pfx" };

    public Mirror(string localPath, string sharedPath, string history)
    {
        local = Path.TrimEndingDirectorySeparator(Path.GetFullPath(localPath));
        store = Workspace.Root(sharedPath);
        string a = local + Path.DirectorySeparatorChar, b = store + Path.DirectorySeparatorChar;
        if (a.StartsWith(b, StringComparison.OrdinalIgnoreCase) || b.StartsWith(a, StringComparison.OrdinalIgnoreCase))
            throw new IOException("路径相同或嵌套 / Overlapping roots");
        var key = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(a + "\0" + b)));
        state = Path.Combine(history, key + ".json");
    }
    public static void NoLinks(string path)
    {
        for (var item = new DirectoryInfo(path); item != null; item = item.Parent)
        {
            if ((File.GetAttributes(item.FullName) & FileAttributes.ReparsePoint) != 0)
                throw new IOException("不接受链接或重解析点 / Link or reparse point: " + item.Name);
        }
    }
    private static string Hash(string file)
    {
        using var f = File.Open(file, FileMode.Open, FileAccess.Read, FileShare.Read);
        return Convert.ToHexString(SHA256.HashData(f));
    }
    private static Dictionary<string, string> Scan(string root)
    {
        NoLinks(root);
        var files = new Dictionary<string, string>(StringComparer.Ordinal);
        var seen = new HashSet<string>(Names);
        void Walk(string dir)
        {
            foreach (var entry in new DirectoryInfo(dir).EnumerateFileSystemInfos())
            {
                string name = entry.Name;
                if (Skip.Contains(name) || name.StartsWith(".harbor-", StringComparison.OrdinalIgnoreCase) ||
                    name.StartsWith(".env.", StringComparison.OrdinalIgnoreCase) || name.StartsWith("._") ||
                    Extensions.Contains(entry.Extension)) continue;
                if (entry.Attributes.HasFlag(FileAttributes.ReparsePoint)) continue;
                var rel = Path.GetRelativePath(root, entry.FullName);
                if (!seen.Add(rel)) throw new IOException("大小写冲突 / Case collision: " + rel);
                if (entry is DirectoryInfo) Walk(entry.FullName);
                else files.Add(rel, Hash(entry.FullName));
            }
        }
        Walk(root);
        return files;
    }
    public Plan Preview()
    {
        var l = Scan(local);
        var r = Scan(store);
        var old = File.Exists(state) ? JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllBytes(state))
            ?? throw new InvalidDataException("Invalid sync state") : new();
        var changes = new List<Change>();
        var all = l.Keys.Union(r.Keys).ToArray();
        var conflicts = all.GroupBy(x => x, Names).Where(g => g.Count() > 1).SelectMany(x => x).ToHashSet();
        foreach (var name in all.Order(StringComparer.Ordinal))
        {
            string? a = l.GetValueOrDefault(name), b = r.GetValueOrDefault(name), c = old.GetValueOrDefault(name);
            if (a == b) continue;
            var kind = conflicts.Contains(name) ? ActionKind.Conflict :
                a != null && b == c ? ActionKind.Upload :
                b != null && a == c ? ActionKind.Download : ActionKind.Conflict;
            changes.Add(new(name, kind));
        }
        return new(l, r, old, changes);
    }

    private static void EnsureParent(string root, string file)
    {
        NoLinks(root);
        string current = root;
        foreach (var part in Path.GetDirectoryName(file)!.Split(Path.DirectorySeparatorChar, StringSplitOptions.RemoveEmptyEntries))
        {
            if (part is "." or "..") throw new IOException("Relative path");
            current = Path.Combine(current, part);
            if (!Directory.Exists(current)) Directory.CreateDirectory(current);
            NoLinks(current);
        }
    }
    private static void Check(string file, string? expected)
    {
        if (expected == null && !File.Exists(file) && !Directory.Exists(file) && new FileInfo(file).LinkTarget == null) return;
        NoLinks(file);
        if (expected == null || Hash(file) != expected) throw new IOException("内容已变化 / Changed: " + file);
    }
    private static bool Same(Dictionary<string, string> a, Dictionary<string, string> b) =>
        a.Count == b.Count && a.All(k => b.GetValueOrDefault(k.Key) == k.Value);

    public int Apply(Plan plan)
    {
        var fresh = Preview();
        if (!Same(fresh.Local, plan.Local) || !Same(fresh.Storage, plan.Storage) || !Same(fresh.Baseline, plan.Baseline))
            throw new IOException("文件已变动，请重新预览 / Files changed. Preview again.");
        var next = new Dictionary<string, string>(fresh.Baseline);
        foreach (var key in fresh.Baseline.Keys)
            if (!fresh.Local.ContainsKey(key) && !fresh.Storage.ContainsKey(key)) next.Remove(key);
        foreach (var (path, hash) in fresh.Local)
            if (hash == fresh.Storage.GetValueOrDefault(path)) next[path] = hash;
        int copied = 0;
        string batch = Guid.NewGuid().ToString("N");
        foreach (var item in fresh.Changes.Where(c => c.Kind != ActionKind.Conflict))
        {
            bool push = item.Kind == ActionKind.Upload;
            var key = item.Path;
            string root = push ? store : local;
            string src = Path.Combine(push ? local : store, key), dest = Path.Combine(root, key);
            string after = (push ? fresh.Local : fresh.Storage)[key];
            string? before = (push ? fresh.Storage : fresh.Local).GetValueOrDefault(key);
            EnsureParent(root, key);
            Check(src, after);
            Check(dest, before);
            string temp = Path.Combine(Path.GetDirectoryName(dest)!, ".harbor-" + Guid.NewGuid().ToString("N"));
            File.Copy(src, temp, false);
            try
            {
                Check(temp, after);
                if (before != null)
                {
                    var saved = Path.Combine(".harbor-backups", batch, key);
                    EnsureParent(root, saved);
                    var backup = Path.Combine(root, saved);
                    File.Copy(dest, backup, false);
                    Check(backup, before);
                }
                Check(dest, before);
                File.Move(temp, dest, before != null);
                Check(dest, after);
                copied++;
                next[key] = after;
            }
            finally { if (File.Exists(temp)) File.Delete(temp); }
        }
        Directory.CreateDirectory(Path.GetDirectoryName(state)!);
        string tmp = state + "." + batch;
        File.WriteAllBytes(tmp, JsonSerializer.SerializeToUtf8Bytes(next));
        File.Move(tmp, state, true);
        return copied;
    }
}
