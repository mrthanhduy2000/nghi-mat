using System.Text.Json;
using System.Globalization;
using System.Text;

partial class Journal
{
    const string CountsFile = "daily-counts.json", CountsRecovery = "pending-daily-counts.json";
    const string ImportQueue = "pending-history-import.json";
    const int MaxArchiveBytes = 64 * 1024 * 1024, MaxArchiveRows = 500000;
    Activity? pendingCounts;
    record Counts(string since, Dictionary<string, Dictionary<string, int>> days);
    record Activity(Counts breaks, Counts actions);
    static readonly string[] RestKeys = ["short", "medium", "long", "lunch", "midway"];
    static readonly string[] ActionKeys = ["snoozed", "skipped", "completed", "interrupted"];
    static bool DateValid(string? day) =>
        DateOnly.TryParseExact(day, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && date <= DateOnly.FromDateTime(DateTime.Today.AddDays(1));
    static bool Valid(Counts? c, string[] allowed) => c != null && DateValid(c.since) && c.days != null &&
        c.days.All(pair => DateValid(pair.Key) && ValidDay(pair.Value, allowed));
    static bool ValidDay(Dictionary<string,int>? day, string[] allowed) =>
        day != null && allowed.Take(allowed == RestKeys ? 4 : 2).All(day.ContainsKey) &&
        day.All(entry => allowed.Contains(entry.Key) && entry.Value is >= 0 and <= 86400);
    static Counts NewCounts() => new(DateTime.Today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), new());

    // Quarantine invalid local input and recover independent valid days.
    // Imports, unlike damaged local files, must pass validation in full.
    Activity LoadCounts(string fileName)
    {
        if (!db.Has(fileName)) return new(NewCounts(),NewCounts());
        var saved = db.Read<Activity>(fileName);
        if (saved != null && Valid(saved.breaks, RestKeys) && Valid(saved.actions, ActionKeys)) return saved;
        if (!Archive(fileName)) throw new InvalidDataException("Chưa thể lưu riêng tệp thống kê lỗi.");
        Warning = "Đã giữ bản gốc của tệp thống kê lỗi và đọc lại những ngày hợp lệ.";
        var root = db.Read<JsonElement>(fileName);
        Counts Recover(string name, string[] keys)
        {
            var counts = NewCounts();
            if (root.ValueKind != JsonValueKind.Object || !root.TryGetProperty(name, out var field) ||
                field.ValueKind != JsonValueKind.Object || !field.TryGetProperty("days", out var days) ||
                days.ValueKind != JsonValueKind.Object) return counts;
            if (field.TryGetProperty("since", out var since) && since.ValueKind == JsonValueKind.String &&
                DateValid(since.GetString())) counts = counts with { since = since.GetString()! };
            foreach (var day in days.EnumerateObject())
            {
                if (!DateValid(day.Name)) continue;
                try
                {
                    var values = day.Value.Deserialize<Dictionary<string,int>>();
                    if (ValidDay(values,keys)) counts.days[day.Name] = values!;
                }
                catch (JsonException) { }
            }
            return counts;
        }
        var recovered = new Activity(Recover("breaks",RestKeys),Recover("actions",ActionKeys));
        if (!db.Save(fileName,recovered,true)) throw new InvalidDataException("Không thể ghi lại thống kê đã phục hồi.");
        return recovered;
    }
    Activity Counters()
    {
        var saved = LoadCounts(CountsFile);
        var pending = pendingCounts ?? (db.Has(CountsRecovery) ? LoadCounts(CountsRecovery) : null);
        return pending == null ? saved : new(Merge(saved.breaks,pending.breaks,RestKeys),
            Merge(saved.actions,pending.actions,ActionKeys));
    }
    bool SaveCounters(Activity activity)
    {
        if (db.Save(CountsFile, activity, true))
        {
            pendingCounts = null;
            if (db.Has(CountsRecovery)) db.Drop(CountsRecovery);
            return true;
        }
        pendingCounts = activity;
        Warning = db.Save(CountsRecovery,activity,true)
            ? "Đã giữ thống kê nghỉ trong tệp chờ ghi."
            : "Chưa lưu được thống kê nghỉ. Hãy kiểm tra quyền ghi và dung lượng trống.";
        return false;
    }
    internal void RetryCounters()
    {
        if (!db.Has(CountsRecovery) && pendingCounts == null) return;
        try { SaveCounters(Counters()); }
        catch (InvalidDataException ex) { Warning = ex.Message; }
    }
    static Dictionary<string, int> Empty(string[] keys) => keys.ToDictionary(key => key, _ => 0);
    static Counts Merge(Counts a, Counts b, string[] keys)
    {
        foreach (var (day, incoming) in b.days)
        {
            if (!a.days.TryGetValue(day, out var current))
                a.days[day] = current = new();
            foreach (var key in keys)
                if (incoming.TryGetValue(key,out var value)) current[key] = Math.Max(current.GetValueOrDefault(key),value);
        }
        return string.CompareOrdinal(a.since, b.since) <= 0 ? a : a with { since = b.since };
    }
    public void Record(string day, params string[] actions)
    {
        try
        {
            var activity = Counters();
            foreach (string action in actions)
            {
                bool rest = RestKeys.Contains(action);
                var counters = rest ? activity.breaks : activity.actions;
                if (!counters.days.TryGetValue(day, out var counts))
                    counters.days[day] = counts = Empty(rest ? RestKeys : ActionKeys);
                counts[action] = Math.Min(86400, counts.GetValueOrDefault(action) + 1);
            }
            SaveCounters(activity);
        }
        catch (InvalidDataException ex) { Warning = ex.Message; }
    }
    static void ValidateRows(List<Row> rows)
    {
        if (rows.Count > MaxArchiveRows) throw new InvalidDataException("Chỉ hỗ trợ tối đa 500.000 đoạn.");
        long limit = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + 60000;
        if (rows.Any(r => !r.Valid || r.start <= 0 || r.end > limit || r.reason is not { Length: > 0 } reason ||
            Encoding.UTF8.GetByteCount(reason) > 512 || reason.EnumerateRunes().Any(x =>
                Rune.GetUnicodeCategory(x) is UnicodeCategory.Control or UnicodeCategory.Format)))
            throw new InvalidDataException("Thời điểm hoặc mô tả phiên không hợp lệ.");
    }
    static string Encode(List<Row> rows, Activity c)
    {
        var json = JsonSerializer.Serialize(new { version = 1, rows, c.breaks, c.actions });
        if (Encoding.UTF8.GetByteCount(json) > MaxArchiveBytes) throw new InvalidDataException("Tệp lớn hơn 64 MB.");
        return json;
    }
    public string ExportJson(long? now = null)
    {
        var rows = Rows.Select(r => string.IsNullOrEmpty(r.reason) ? r with { reason = "Lịch sử cũ" } : r).ToList();
        if (now is long t && Active(t,"Chuyển lịch sử") is Row row) rows.Add(row);
        ValidateRows(rows);
        return Encode(rows,Counters());
    }
    void RetryImport()
    {
        if (!db.Has(ImportQueue)) return;
        try
        {
            var path = db.PathOf(ImportQueue);
            if (new FileInfo(path).Length > MaxArchiveBytes) throw new InvalidDataException();
            ApplyImport(File.ReadAllText(path),true);
        }
        catch (Exception ex) when (ex is InvalidDataException or JsonException or InvalidOperationException or FormatException)
        {
            if (Archive(ImportQueue)) db.Drop(ImportQueue);
            Warning = "Tệp nhập đang chờ bị lỗi. Đã giữ bản gốc để kiểm tra.";
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Warning = ex.Message; }
    }
    public (int added, int skipped) ImportJson(string json)
    {
        RetryImport();
        if (db.Has(ImportQueue)) throw new IOException("Còn lần nhập trước chưa hoàn tất.");
        return ApplyImport(json,false);
    }
    (int added, int skipped) ApplyImport(string json, bool replay)
    {
        if (Encoding.UTF8.GetByteCount(json) > MaxArchiveBytes)
            throw new InvalidDataException("Tệp lớn hơn 64 MB.");
        using var doc = JsonDocument.Parse(json);
        var raw = doc.RootElement;
        Activity activity;
        // A local write failure must keep a valid staged archive retryable.
        try { activity = Counters(); }
        catch (InvalidDataException ex) { throw new IOException(ex.Message,ex); }
        if (raw.ValueKind == JsonValueKind.Object)
        {
            if (!raw.TryGetProperty("version", out var v) || v.ValueKind != JsonValueKind.Number ||
                !v.TryGetInt32(out int version) || version != 1 ||
                !raw.TryGetProperty("rows", out var work))
                throw new InvalidDataException("Phiên bản dữ liệu chưa được hỗ trợ.");
            Counts Read(string name, Counts previous, string[] allowed)
            {
                if (!raw.TryGetProperty(name, out var obj)) return previous;
                var other = obj.Deserialize<Counts>();
                if (!Valid(other, allowed)) throw new InvalidDataException("Thống kê theo ngày không hợp lệ.");
                return Merge(previous, other!, allowed);
            }
            activity = new(Read("breaks", activity.breaks, RestKeys), Read("actions", activity.actions, ActionKeys));
            raw = work;
        }
        if (raw.ValueKind != JsonValueKind.Array)
            throw new InvalidDataException("Thiếu danh sách phiên.");
        if (raw.GetArrayLength() > MaxArchiveRows)
            throw new InvalidDataException("Chỉ hỗ trợ tối đa 500.000 đoạn.");
        var rows = raw.EnumerateArray().Select(item => Decode(item)
            ?? throw new InvalidDataException("Dòng lịch sử không hợp lệ. Chưa nhập dữ liệu."))
            .OrderBy(r => r.start).ThenByDescending(r => r.end).ToList();
        ValidateRows(rows);
        if (!Flush()) throw new IOException("Chưa lưu hết lịch sử cũ.");
        var existing = Rows.OrderBy(r => r.start).ToList();
        List<Row> accepted = new();
        long occupied = long.MinValue;
        int i = 0;
        foreach (var r in rows)
        {
            while (i < existing.Count && existing[i].start <= r.start)
                occupied = Math.Max(occupied, existing[i++].end);
            if (r.start < occupied || i < existing.Count && existing[i].start < r.end ||
                live && r.end > wall) continue;
            accepted.Add(r);
            occupied = r.end;
        }
        // Stage only accepted rows so a replay cannot add a row previously
        // rejected because the app was tracking overlapping work.
        if (!replay && !db.Save(ImportQueue,Encode(accepted,activity),true))
            throw new IOException("Không ghi được tệp chờ. Chưa nhập dữ liệu.");
        const string pending = "Chưa ghi xong lịch sử. Đã giữ tệp chờ để thử lại khi mở ứng dụng.";
        if (accepted.Count > 0)
        {
            var combined = Rows.Concat(accepted).OrderBy(r => r.end).ToList();
            if (!writable || !db.Save(file, combined, true)) throw new IOException(pending);
            RetireTail();
            Rows.Clear();
            Rows.AddRange(combined);
        }
        if (!SaveCounters(activity)) throw new IOException(pending);
        db.Drop(ImportQueue);
        return (accepted.Count, rows.Count - accepted.Count);
    }
    internal record Summary(string period, long ms, int sessions, int rests, int snoozed,
        int skipped, int interrupted, string rate);
    internal record Daily(DateOnly Date, long Ms, int Count);
    internal Summary[] Statistics(long now, long utc) => Statistics(now, utc, out _);
    internal Summary[] Statistics(long now, long utc, out Daily[] week)
    {
        var last = DateOnly.FromDateTime(Local(utc));
        var c = Counters();
        var yearStart = new DateOnly(last.Year, last.Month, 1).AddMonths(-11);
        var days = GroupDays(now, false, yearStart);
        // Reuse the exact snapshot behind the table, including active work and days off.
        week = Enumerable.Range(-6, 7).Select(offset =>
        {
            var date = last.AddDays(offset);
            days.TryGetValue(date, out var day);
            return new Daily(date, day?.Ms ?? 0, day?.Count ?? 0);
        }).ToArray();
        Summary Period(int n, string label)
        {
            long ms = 0;
            int sessions = 0, breaks = 0, snoozed = 0, skipped = 0, completed = 0, interrupted = 0;
            bool tracked = false;
            for (int i = 0; i < n; i++)
            {
                var date = last.AddDays(-i);
                if (days.TryGetValue(date, out var day)) { ms += day.Ms; sessions += day.Count; }
                string key = DayKey(date);
                if (c.breaks.days.TryGetValue(key, out var rest)) breaks += rest.Values.Sum();
                if (c.actions.days.TryGetValue(key, out var actions))
                {
                    snoozed += actions.GetValueOrDefault("snoozed");
                    skipped += actions.GetValueOrDefault("skipped");
                    interrupted += actions.GetValueOrDefault("interrupted");
                    completed += actions.GetValueOrDefault("completed");
                    tracked |= actions.ContainsKey("completed");
                }
            }
            int attempts = completed + interrupted + skipped;
            string rate = !tracked || attempts == 0 ? "—" : $"{Math.Round(100d * completed / attempts, MidpointRounding.AwayFromZero)}%";
            return new(label,ms,sessions,breaks,snoozed,skipped,interrupted,rate);
        }
        return [Period(7, "7 ngày"), Period(30, "30 ngày"), Period(last.DayNumber - yearStart.DayNumber + 1, "12 tháng")];
    }
    string Trends(long now, long utc)
    {
        try
        {
            return string.Join(Environment.NewLine, Statistics(now,utc).Select(s =>
                $"{s.period} · {Hms(s.ms)} · {s.sessions} phiên · {s.rests} lượt nghỉ · {s.snoozed} hoãn · {s.skipped} bỏ qua · {s.interrupted} gián đoạn · hoàn tất {s.rate}"));
        }
        catch (InvalidDataException ex) { return ex.Message; }
    }
}
