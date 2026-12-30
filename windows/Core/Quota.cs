using System.Diagnostics;
using System.Text.Json;

namespace CodexPace;
public sealed record Quota(string Name, double Used, double? DurationSeconds, DateTimeOffset? ResetAt)
{
    public double? Elapsed(DateTimeOffset now) =>
        DurationSeconds is > 0 && ResetAt is {} reset && reset > now
        ? Math.Clamp(100 * (1 - (reset - now).TotalSeconds / DurationSeconds.Value), 0, 100) : null;
    public string Status(DateTimeOffset now) {
        var e = Elapsed(now);
        if (Used >= 95 || e.HasValue && Used - e.Value >= 20) return "red";
        if (!e.HasValue) return "unknown";
        return Used - e.Value >= 3 ? "orange" : "green";
    }
    public static Quota? Limiting(IEnumerable<Quota> input, DateTimeOffset now) => input
        .Where(q => q.ResetAt is null || q.ResetAt > now)
        .OrderByDescending(q => q.Used).ThenBy(q => q.ResetAt ?? DateTimeOffset.MaxValue).FirstOrDefault();

    public static IReadOnlyList<Quota> Parse(JsonElement result)
    {
        if (result.ValueKind != JsonValueKind.Object || !result.TryGetProperty("rateLimits", out var rates) || rates.ValueKind != JsonValueKind.Object) return [];
        List<Quota> output = [];
        foreach (var key in new[] {"primary", "secondary"}) {
            if (!rates.TryGetProperty(key, out var item) || item.ValueKind != JsonValueKind.Object) continue;
            var used = Number(item, "usedPercent"); if (!used.HasValue || used.Value < 0) continue;
            var minutes = Number(item,"windowDurationMins");
            var secs = minutes is > 0 && minutes.Value < 1E9 ? minutes * 60 : null;
            var timestamp = Number(item,"resetsAt");
            DateTimeOffset? reset = null;
            if (timestamp is >= -62135596800 and <= 253402300799) reset = DateTimeOffset.FromUnixTimeSeconds((long)timestamp.Value);
            var name = secs switch { 604800 => "每周限额", 18000 => "5 小时限额", > 0 when secs % 86400 == 0 => $"{secs / 86400:0} 天限额", > 0 when secs % 3600 == 0 => $"{secs / 3600:0} 小时限额", > 0 => $"{minutes:0} 分钟限额", _ => key == "primary" ? "主要限额" : "次要限额" };
            if (!output.Any(q => q.Used == used && q.DurationSeconds == secs && q.ResetAt == reset)) output.Add(new(name, used.Value, secs, reset));
        }
        return output;
    }
    private static double? Number(JsonElement item,string key) =>
        item.TryGetProperty(key,out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetDouble(out var d) && double.IsFinite(d) ? d : null;
    public static string Percent(double? d, int digits = 1) => d.HasValue ? d.Value.ToString(digits == 1 ? "0.#" : "0.##") : "—";
    public static string Remaining(Quota q,DateTimeOffset now) {
        if(q.ResetAt is not {} reset || reset <= now) return "—";
        var m = Math.Ceiling((reset-now).TotalMinutes); int days = (int)(m / 1440), hrs=(int)(m % 1440 / 60);
        return days > 0 ? $"{days}天{hrs}小时" : hrs > 0 ? $"{hrs}小时{m % 60:0}分钟" : $"{m:0}分钟";
    }
}

public static class CodexClient
{
    public static string? Find()
    {
        List<string> paths = [];
        var over = Environment.GetEnvironmentVariable("CODEX_PACE_CLI");
        if (!string.IsNullOrEmpty(over) && Path.IsPathFullyQualified(over)) paths.Add(over);
        var local=Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var profile=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var roaming=Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        paths.AddRange(new[] { Path.Combine(local,"OpenAI","Codex","bin","codex.exe"), Path.Combine(local,"Programs","Codex","resources","codex.exe"), Path.Combine(profile,".local","bin","codex.exe"),Path.Combine(roaming,"npm","codex.cmd") });
        foreach(var p in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
            try { var dir=p.Trim('"'); if(Path.IsPathFullyQualified(dir)) {paths.Add(Path.Combine(dir,"codex.exe")); paths.Add(Path.Combine(dir,"codex.cmd"));} } catch(ArgumentException){}
        return paths.FirstOrDefault(p => File.Exists(p) && (p.EndsWith(".exe",StringComparison.OrdinalIgnoreCase)||p.EndsWith(".cmd",StringComparison.OrdinalIgnoreCase)));
    }
    public static async Task<IReadOnlyList<Quota>> ReadAsync(string path,CancellationToken cancel = default)
    {
        using var cts=CancellationTokenSource.CreateLinkedTokenSource(cancel);cts.CancelAfter(TimeSpan.FromSeconds(25));var ct=cts.Token;
        var info = new ProcessStartInfo {FileName=path,UseShellExecute=false,CreateNoWindow=true,RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true,WorkingDirectory=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)};
        // The official npm installation exposes codex.cmd. Never place arguments from JSON or users into the command shell.
        if (path.EndsWith(".cmd",StringComparison.OrdinalIgnoreCase)) {
            if(path.IndexOfAny(['&','|','<','>','^','%','!','"','\r','\n']) >= 0) throw new InvalidOperationException("不支持此 CLI 路径，请设置 CODEX_PACE_CLI 为 codex.exe 绝对路径。");
            info.FileName=Path.Combine(Environment.SystemDirectory,"cmd.exe");
            info.Arguments=$"/d /s /c \"\"{path}\" app-server --listen stdio://\"";
        } else foreach(var arg in new[]{"app-server","--listen","stdio://"}) info.ArgumentList.Add(arg);
        using var p = Process.Start(info) ?? throw new InvalidOperationException("无法启动 Codex CLI");
        var drain = DrainAsync(p.StandardError,ct);
        try {
            await Send(p, new {id=1,method="initialize",@params=new {clientInfo=new {name="codex-pace",version="1.0"}}}, ct);
            _=await Reply(p,1,ct);
            await Send(p,new {method="initialized"},ct);
            await Send(p,new {id=2,method="account/rateLimits/read",@params=new {excludeResetCreditDetails=true}},ct);
            return Quota.Parse(await Reply(p,2,ct));
        } finally {
            try {p.StandardInput.Close();if(!p.HasExited)p.Kill(true);} catch(InvalidOperationException){} catch(System.ComponentModel.Win32Exception){}
            cts.Cancel();
            try {await drain;} catch(OperationCanceledException){} catch(IOException){}
        }
    }
    private static async Task DrainAsync(StreamReader stream,CancellationToken ct) {var buffer=new char[4096];while(await stream.ReadAsync(buffer.AsMemory(),ct)>0){}}
    private static async Task Send(Process p,object message,CancellationToken ct){await p.StandardInput.WriteLineAsync(JsonSerializer.Serialize(message).AsMemory(),ct);await p.StandardInput.FlushAsync(ct);}
    private static async Task<JsonElement> Reply(Process p,int id,CancellationToken ct) {
        while(await p.StandardOutput.ReadLineAsync(ct) is {} line) {
            if(line.Length>2*1024*1024) throw new InvalidOperationException("响应过大");
            try {
                using var j=JsonDocument.Parse(line);var r=j.RootElement;
                if(r.ValueKind!=JsonValueKind.Object || !r.TryGetProperty("id",out var rid) || rid.ValueKind!=JsonValueKind.Number || !rid.TryGetInt32(out var actual)|| actual!=id) continue;
                if(!r.TryGetProperty("result",out var result)) throw new InvalidOperationException("额度接口暂不可用，请检查登录");
                return result.Clone();
            } catch(JsonException){}
        }
        throw new InvalidOperationException("Codex 连接已关闭");
    }
}
