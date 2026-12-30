global using System;
global using System.IO;
global using System.Linq;
global using System.Collections.Generic;
global using System.Diagnostics;
global using System.Threading;
global using System.Threading.Tasks;
global using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Security.Cryptography;
using System.Text;

[method: System.Text.Json.Serialization.JsonConstructor]
record Dur(int work, int far, int closed, int medium = 60, int mediumMin = 5, int longer = 120, int longMin = 15, int notice = 3, int midpoint = 0)
{
    public Dur() : this(20, 30, 0, 60, 5, 120, 15, 10, 20) { }
    static readonly Dur Recovering = new();
    public static Dur Standard { get; } = new(20, 30, 0, 60, 5, 120, 15, 10);
    public static Dur Dry { get; } = new(15, 45, 0, 45, 5, 90, 15, 10, 20);
    [System.Text.Json.Serialization.JsonIgnore]
    public string Profile => this == Recovering ? "Đang phục hồi" : this == Standard ? "Bình thường" : this == Dry ? "Khô mắt nhiều" : "Tùy chỉnh";
    // Preview only, for a validated draft. A long break replaces any coincident medium one.
    internal int FirstCycleRestSeconds
    {
        get
        {
            int count = longer / work, mediumCount = (longer - 1) / medium;
            return count * midpoint + (count - mediumCount - 1) * (far + closed)
                + (mediumCount * mediumMin + longMin) * 60;
        }
    }
    public (int index, string message)? Issue()
    {
        if (work is < 1 or > 120) return (0, "Phiên phải từ 1 đến 120 phút.");
        if (far is < 1 or > 600 || closed is < 0 or > 300 || far + closed > 600)
            return (7, "Thời gian nhắm mắt phải ngắn hơn tổng thời gian nghỉ ngắn.");
        if (medium <= work || medium > 720 || medium % work != 0)
            return (2, $"Chu kỳ nghỉ vừa phải lớn hơn và chia hết cho {work} phút.");
        if (longer <= medium || longer > 960 || longer % work != 0)
            return (4, $"Chu kỳ nghỉ dài phải lớn hơn {medium} phút và chia hết cho {work}.");
        if (mediumMin * 60 <= far + closed || mediumMin is < 1 or > 60 || longMin <= mediumMin || longMin > 90)
            return (3, "Thời lượng nghỉ phải tăng dần từ ngắn đến vừa và dài.");
        if (notice is < 1 or > 60 || midpoint is not (0 or 20))
            return (6, "Báo trước từ 1 đến 60 giây. Nghỉ giữa phiên 0 hoặc 20 giây.");
        return null;
    }
    [System.Text.Json.Serialization.JsonIgnore]
    public string Summary => $"Ngắn {far + closed} giây · Vừa {mediumMin} phút · Dài {longMin} phút";
    [System.Text.Json.Serialization.JsonIgnore]
    public string Describe => $"{Profile} · Giữa phiên {midpoint} giây · Mỗi {work} phút nghỉ {far + closed} giây · Mỗi {medium} phút nghỉ {mediumMin} phút · Mỗi {longer} phút nghỉ {longMin} phút · Báo trước {notice} giây";
    public static int Parse(string? s, int i)
    {
        s = s?.Trim();
        return s?.Length is >= 1 and <= 3 && s.All(char.IsAsciiDigit) && int.TryParse(s, out int n) && n <= (i == 0 ? 120 : 300) ? n : 0;
    }
    public static Dur Read(Store db, string path, Dur fallback)
    {
        var data = db.Read<Dictionary<string, JsonElement>>(path);
        if (data == null)
        {
            if (db.Has(path)) db.Error = "Lịch cũ không đọc được. Dùng lịch dự phòng, giữ nguyên tệp cũ.";
            return fallback;
        }
        bool adjusted = false;
        int Field(string key, int min, int max, int def)
        {
            if (!data.TryGetValue(key, out var raw)) return def;
            var s = raw.ToString().Trim();
            if (s.Length is >= 1 and <= 3 && s.All(char.IsAsciiDigit) && int.TryParse(s, out var n) && n >= min && n <= max)
                return n;
            adjusted = true;
            return def;
        }
        var value = new Dur(Field("work", 1, 120, fallback.work), Field("far", 1, 600, fallback.far),
            Field("closed", 0, 300, 0), Field("medium", 1, 720, 60), Field("mediumMin", 1, 60, 5),
            Field("longer", 1, 960, 120), Field("longMin", 1, 90, 15), Field("notice", 1, 60, data.ContainsKey("notice") ? 10 : 3),
            Field("midpoint", 0, 20, 0));
        if (value.Issue() is { } issue)
        {
            db.Error = issue.message + " Đã đề xuất lại lịch, giữ tệp cũ.";
            int w = value.work, m = value.medium, l = value.longer;
            if (m <= w || m % w != 0) m = Math.Max(2, 60 / w) * w;
            if (l <= m || l % w != 0) l = Math.Max(m + w, 120 / w * w);
            int c = Math.Min(value.closed, 600 - value.far);
            int mediumMin = Math.Max(value.mediumMin, (value.far + c) / 60 + 1);
            value = value with { medium = m, longer = l, closed = c, mediumMin = mediumMin,
                longMin = Math.Max(mediumMin + 1, value.longMin), midpoint = value.midpoint == 20 ? 20 : 0 };
        }
        else if (adjusted)
            db.Error = "Một số giá trị lịch ngoài giới hạn. Kiểm tra lại lịch trước khi lưu.";
        return value.Issue() == null ? value : fallback;
    }
}
class Store(string dir)
{
    public string PathOf(string name) => Path.Combine(dir, name);
    public string Text(string name)
    {
        try
        {
            return File.ReadAllText(PathOf(name));
        }
        catch { return ""; }
    }
    public bool Has(string name) => File.Exists(PathOf(name));
    public void Drop(string name)
    {
        try
        {
            File.Delete(PathOf(name));
        }
        catch (Exception e) { Error = e.Message; }
    }
    public T? Read<T>(string name)
    {
        try
        {
            return JsonSerializer.Deserialize<T>(Text(name));
        }
        catch { return default; }
    }
    public string Error = "";
    public bool Save(string name, object data, bool verify = false)
    {
        var file = PathOf(name);
        var tmp = file + "." + Guid.NewGuid() + ".tmp";
        try
        {
            if (data is List<Row> rows && rows.Count >= 128 && verify)
            {
                // Compact the journal in bounded buffers. Check the bytes read
                // back from disk before replacing the last good copy.
                using var hash = SHA256.Create();
                using (var output = File.Create(tmp))
                using (var stream = new CryptoStream(output, hash, CryptoStreamMode.Write))
                    JsonSerializer.Serialize(stream, rows);
                using var check = File.OpenRead(tmp);
                if (!SHA256.HashData(check).AsSpan().SequenceEqual(hash.Hash))
                    throw new IOException("Không xác minh được tệp tạm.");
            }
            else
            {
                string json = data as string ?? JsonSerializer.Serialize(data);
                File.WriteAllText(tmp, json, new UTF8Encoding(false));
                if (verify && File.ReadAllText(tmp) != json)
                    throw new IOException("Không xác minh được tệp tạm.");
            }
            File.Move(tmp, file, true);
            return true;
        }
        catch (Exception e) { Error = e.Message; try { File.Delete(tmp); } catch { } return false; }
    }
}
[method: JsonConstructor]
readonly record struct Row([property: JsonRequired] long start, [property: JsonRequired] long end, string? reason)
{
    // Share only known labels. Never intern arbitrary text from imported files.
    public string? reason { get; init; } = reason switch
    {
        "Đủ phiên" => "Đủ phiên",
        "Đủ phiên 20 phút" => "Đủ phiên 20 phút",
        "Nghỉ giữa phiên" => "Nghỉ giữa phiên",
        "Tạm dừng" => "Tạm dừng",
        "Màn hình tắt" => "Màn hình tắt",
        "Đóng hoặc cập nhật ứng dụng" => "Đóng hoặc cập nhật ứng dụng",
        _ => reason
    };
    [System.Text.Json.Serialization.JsonIgnore] public bool Valid => start >= -62135424000000 && end < 253402128000000 && end > start && end - start <= 86400000;
    [System.Text.Json.Serialization.JsonIgnore] public bool Complete => reason is "Đủ phiên" or "Đủ phiên 20 phút";
}
class Day
{
    public long Ms; public int Count;
    List<string>? lines;
    public List<string> Lines => lines ??= new();
}
partial class Journal
{
    const string CP = "active-checkpoint.json";
    readonly Store db;
    const string Pending = "history-pending.json";
    const string Increment = "history-incremental.json";
    const int BatchSize = 128;
    // The base array remains a valid legacy file. Only the bounded tail is
    // replaced between compactions. A crash after committing the base but
    // before removing the tail is safe, since replay is keyed by start time.
    readonly List<Row> tail = new();
    bool compact, preserveIncrement;
    readonly string file;
    readonly List<Row> unsaved = new();
    bool writable = true;
    public readonly List<Row> Rows = new();
    public string Warning = "";
    long begin, wall, cap, lastSave;
    bool live, dirty;
    // Accept only explicitly timestamped objects. A missing property must not
    // silently become Unix epoch zero in a deserialized positional record.
    static Row? Decode(JsonElement item)
    {
        if (item.ValueKind != JsonValueKind.Object || !item.TryGetProperty("start", out _)
            || !item.TryGetProperty("end", out _)) return null;
        try { return item.Deserialize<Row>() is { Valid: true } r ? r : null; }
        catch (JsonException) { return null; }
    }
    bool Archive(string name)
    {
        try
        {
            string original = db.PathOf(name);
            string copy = db.PathOf("history-original-" + Guid.NewGuid().ToString("N") + ".json");
            File.Copy(original, copy);
            using var src = File.OpenRead(original);
            using var dst = File.OpenRead(copy);
            return src.Length == dst.Length && SHA256.HashData(src).AsSpan().SequenceEqual(SHA256.HashData(dst));
        }
        catch (Exception ex) { db.Error = ex.Message; return false; }
    }
    // Read the regular UTF-8 array directly from disk. Do not commit a
    // partially read file. The old decoder can recover individual broken rows
    // or a legacy UTF-16 file without changing the backup policy.
    List<Row>? ReadRows(string name)
    {
        try
        {
            using var stream = File.OpenRead(db.PathOf(name));
            return JsonSerializer.Deserialize<List<Row>>(stream);
        }
        catch (JsonException) { return db.Read<JsonElement[]>(name)?.Select(item => Decode(item) ?? default).ToList(); }
        catch (IOException) { return null; }
        catch (UnauthorizedAccessException) { return null; }
    }
    int FirstEndingAfter(long time)
    {
        int lo = 0, hi = Rows.Count;
        while (lo < hi)
        {
            int mid = lo + (hi - lo) / 2;
            if (Rows[mid].end <= time) lo = mid + 1;
            else hi = mid;
        }
        return lo;
    }
    bool HasStart(long start)
    {
        // Every valid row ends in (start, start + 24h]. Rows are sorted
        // after recovery and after each insert, including clock rollbacks.
        for (int i = FirstEndingAfter(start); i < Rows.Count && Rows[i].end <= start + 86400000L; i++)
            if (Rows[i].start == start) return true;
        return false;
    }
    void AddPending(Row r, HashSet<long>? loading = null)
    {
        if (!r.Valid || (loading == null ? HasStart(r.start) : !loading.Add(r.start))) return;
        Rows.Add(r);
        unsaved.Add(r);
        dirty = true;
    }
    public Journal(Store storage)
    {
        db = storage;
        // The input may be unsorted. Only recovery needs a full start-time index.
        var starts = new HashSet<long>();
        string[] candidates = ["history.json", "history-recovered.json", "history-safe.json"];
        // Find the first intact replacement, leaving unreadable originals untouched.
        file = candidates[0];
        foreach (var name in candidates)
        {
            if (!db.Has(name)) continue;
            file = name;
            var data = ReadRows(name);
            if (data == null)
            {
                Warning = "Lịch sử cũ không đọc được. Đã giữ nguyên tệp gốc.";
                if (name == candidates[^1])
                {
                    writable = Archive(name);
                    compact = true;
                }
                else
                    file = candidates[Array.IndexOf(candidates, name) + 1];
                continue;
            }
            // Keep the serializer's storage and compact in place, preserving
            // the first valid occurrence of each start time.
            Rows = data;
            starts.EnsureCapacity(Rows.Count);
            int keep = 0;
            for (int i = 0; i < Rows.Count; i++)
            {
                var row = Rows[i];
                if (!row.Valid || !starts.Add(row.start)) continue;
                if (keep != i) Rows[keep] = row;
                keep++;
            }
            int invalid = Rows.Count - keep;
            if (invalid > 0)
            {
                Rows.RemoveRange(keep, invalid);
                writable = Archive(name);
                Warning = $"Có {invalid} dòng lỗi hoặc trùng. " +
                    (writable ? "Đã lưu bản gốc riêng." : "Chưa sao lưu được. Tạm dừng ghi đè.");
                compact = dirty = writable;
            }
            break;
        }
        if (db.Has(Increment))
        {
            var increment = ReadRows(Increment);
            if (increment == null || increment.Any(item => !item.Valid))
            {
                preserveIncrement = !Archive(Increment);
                Warning = "Tệp ghi bổ sung có lỗi. Đã giữ bản gốc.";
                compact = dirty = true;
            }
            foreach (var row in increment ?? [])
            {
                if (!row.Valid || !starts.Add(row.start)) continue;
                Rows.Add(row);
                tail.Add(row);
            }
            if (!db.Has(file) || tail.Count >= BatchSize) compact = dirty = true;
        }
        if (db.Has(Pending))
        {
            var pendingRows = ReadRows(Pending);
            if (pendingRows == null || pendingRows.Any(item => !item.Valid))
            {
                if (!Archive(Pending))
                    pendingWritable = false;
                Warning = "Một số đoạn chờ lưu bị lỗi. Đã giữ bản gốc.";
            }
            foreach (var row in pendingRows ?? [])
                AddPending(row, starts);
            dirty = true;
        }
        if (db.Read<Row?>(CP) is { Valid: true } checkpoint)
        {
            AddPending(checkpoint.reason is null or "Đang đếm"
                ? checkpoint with { reason = "Ứng dụng khởi động lại" } : checkpoint, starts);
            if (!dirty) db.Drop(CP);
        }
        Rows.Sort((a, b) => a.end.CompareTo(b.end));
        Flush();
        RetryCounters();
        RetryImport();
    }
    void RetireTail()
    {
        if (!preserveIncrement) db.Drop(Increment);
        tail.Clear();
        compact = false;
    }
    bool Commit()
    {
        if (!writable) return false;
        if (compact || preserveIncrement || !db.Has(file) || tail.Count + unsaved.Count >= BatchSize)
        {
            if (!db.Save(file, Rows, verify: true)) return false;
            RetireTail();
            return true;
        }
        if (unsaved.Count == 0) return true;
        if (!db.Save(Increment, tail.Concat(unsaved).ToArray(), verify: true)) return false;
        tail.AddRange(unsaved);
        return true;
    }
    bool pendingWritable = true;
    public bool Flush()
    {
        if (!dirty) return true;
        if (!Commit())
        {
            if (!pendingWritable || !db.Save(Pending, unsaved, verify: true))
                Warning = "Không thể lưu lịch sử. Kiểm tra thư mục và dung lượng trống.";
            else
                Warning = "Lịch sử chưa ghi xong. Các đoạn mới đã được lưu tạm.";
            return false;
        }
        dirty = false;
        unsaved.Clear();
        if (pendingWritable) db.Drop(Pending);
        db.Drop(CP);
        return true;
    }
    public void Start(long now, long utc, long deadline)
    {
        begin = lastSave = now;
        wall = utc;
        cap = deadline;
        live = cap > begin;
    }
    Row? Active(long now, string why = "Đang đếm")
    {
        long ms = Math.Min(now, cap) - begin;
        return live && ms > 0 ? new(wall, wall + ms, why) : null;
    }
    public void Check(long now)
    {
        if (now - lastSave >= 15000 && Flush() && Active(now) is Row row && db.Save(CP, row))
            lastSave = now;
    }
    public void Stop(long now, string why)
    {
        if (Active(now, why) is Row r)
        {
            AddPending(r);
            if (Rows.Count > 1 && Rows[^2].end > r.end)
                Rows.Sort((a, b) => a.end.CompareTo(b.end));
            if (!Flush() && !db.Has(CP))
                db.Save(CP, r);
            else if (dirty && db.Read<Row?>(CP)?.start == r.start)
                db.Save(CP, r);
        }
        live = false;
    }
    static DateTime Local(long ms) => DateTimeOffset.FromUnixTimeMilliseconds(ms).LocalDateTime;
    static long Unix(DateTime d) => new DateTimeOffset(d).ToUnixTimeMilliseconds();
    public static string Hms(long ms)
    {
        var s = ms / 1000;
        return $"{s / 3600:00}:{s / 60 % 60:00}:{s % 60:00}";
    }
    public Day Today(long now, long utc)
    {
        var date = Local(utc).Date;
        long a = Unix(date), b = Unix(date.AddDays(1));
        Day d = new();
        void Add(Row r)
        {
            d.Ms += Math.Max(0, Math.Min(r.end, b) - Math.Max(a, r.start));
            if (r.Complete && r.end <= b)
                d.Count++;
        }
        for (int i = Rows.Count - 1; i >= 0 && Rows[i].end > a; i--)
            Add(Rows[i]);
        if (Active(now) is Row row)
            Add(row);
        return d;
    }
    Dictionary<DateOnly, Day> GroupDays(long now, bool details, DateOnly? since = null)
    {
        Dictionary<DateOnly, Day> data = new();
        void Add(Row r)
        {
            for (long cur = r.start; cur < r.end;)
            {
                var dt = Local(cur);
                long next = Unix(dt.Date.AddDays(1)), end = Math.Min(next, r.end);
                if (end <= cur)
                    break;
                var k = DateOnly.FromDateTime(dt);
                if (!data.TryGetValue(k, out var day))
                    data[k] = day = new();
                day.Ms += end - cur;
                if (end == r.end && r.Complete)
                    day.Count++;
                if (details) day.Lines.Add($"  {dt:HH':'mm':'ss} → {(end == next ? "24:00:00" : Local(end).ToString("HH':'mm':'ss"))}   {Hms(end - cur)}   {(end == r.end ? r.reason : "Sang ngày mới")}");
                cur = end;
            }
        }
        int first = since.HasValue ? FirstEndingAfter(Unix(since.Value.ToDateTime(TimeOnly.MinValue))) : 0;
        for (int i = first; i < Rows.Count; i++) Add(Rows[i]);
        if (Active(now) is Row liveRow) Add(liveRow);
        return data;
    }
    static string DayKey(DateOnly date) => date.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
    public IEnumerable<KeyValuePair<string, Day>> Days(long now) =>
        GroupDays(now, true).OrderByDescending(x => x.Key).Select(x => KeyValuePair.Create(DayKey(x.Key), x.Value));
    public string Csv(long now)
    {
        var output = new StringBuilder("\uFEFFNgày,Thời gian làm việc,Số phiên đủ,Lượt nghỉ hoàn tất,Ngắn,Vừa,Dài,Trưa,Giữa phiên,Hoãn,Bỏ qua,Gián đoạn\r\n");
        var days = GroupDays(now, false).ToDictionary(kv => DayKey(kv.Key), kv => kv.Value);
        var c = Counters();
        foreach (var key in days.Keys.Union(c.breaks.days.Keys).Union(c.actions.days.Keys).OrderDescending(StringComparer.Ordinal))
        {
            var day = days.GetValueOrDefault(key);
            output.Append($"{key},{Hms(day?.Ms ?? 0)},{day?.Count ?? 0},");
            if (c.breaks.days.TryGetValue(key, out var rests))
                output.Append($"{rests.Values.Sum()}," + string.Join(",", RestKeys.Select(k => rests.GetValueOrDefault(k))));
            else output.Append(string.CompareOrdinal(key,c.breaks.since) < 0 ? ",,,,," : "0,0,0,0,0,0");
            output.Append(',');
            if (c.actions.days.TryGetValue(key, out var actions))
                output.Append($"{actions["snoozed"]},{actions["skipped"]},{actions.GetValueOrDefault("interrupted")}");
            else output.Append(string.CompareOrdinal(key,c.actions.since) < 0 ? ",," : "0,0,0");
            output.Append("\r\n");
        }
        return output.ToString();
    }
    public string Report(long now, long utc)
    {
        var d = Today(now, utc);
        List<string> lines = ["LỊCH SỬ PHIÊN LÀM VIỆC",$"Hôm nay: {Hms(d.Ms)} · {d.Count} phiên hoàn tất",
    "Chỉ tính lúc bộ đếm làm việc chạy. Hoãn tính vào thời gian làm, không cộng phiên đủ. Bỏ qua nghỉ, tạm dừng, màn hình tắt và lượt thử.",Warning,Trends(now, utc)];
        foreach (var (key, day) in Days(now))
        {
            lines.Add($"{key}  ·  TỔNG {Hms(day.Ms)}  ·  {day.Count} phiên hoàn tất");
            lines.AddRange(day.Lines);
            lines.Add("");
        }
        if (lines.Count == 5)
            lines.Add("Chưa có phiên nào được ghi.");
        return string.Join("\r\n", lines);
    }
}
