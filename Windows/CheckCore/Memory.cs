using System.Globalization;
using System.Text.Json;

// Run only with CheckCore --memory. No application state or Windows APIs.
static class MemoryCheck
{
    static long Allocated(Action task)
    {
        long before = GC.GetAllocatedBytesForCurrentThread();
        task();
        return GC.GetAllocatedBytesForCurrentThread() - before;
    }
    static long LiveBytes()
    {
        GC.Collect();
        GC.WaitForPendingFinalizers();
        return GC.GetTotalMemory(true);
    }
    public static int Run()
    {
        var root = Directory.CreateTempSubdirectory("NghiMat-RAM-");
        try
        {
            var db = new Store(root.FullName);
            const int count = 100000;
            // 50,000 hours, so the dataset extends well beyond the 12-month view.
            long until = new DateTimeOffset(2026, 12, 1, 12, 0, 0, TimeSpan.Zero).ToUnixTimeMilliseconds();
            using (var file = File.Create(db.PathOf("history.json")))
            using (var writer = new Utf8JsonWriter(file))
            {
                writer.WriteStartArray();
                for (int i = count; i > 0; i--)
                {
                    long start = until - i * 1800000L;
                    JsonSerializer.Serialize(writer, new Row(start, start + 1200000, "Đủ phiên"));
                }
                writer.WriteEndArray();
            }
            // Warm up the same paths before measuring allocations on this thread.
            var warm = new Store(root.CreateSubdirectory("small").FullName);
            warm.Save("history.json", new[] { new Row(until - 2000, until, "Đủ phiên") });
            var first = new Journal(warm);
            _ = first.Statistics(0, until);
            _ = first.Csv(0);
            long before = LiveBytes();
            Journal history = null!;
            long loaded = Allocated(() => history = new Journal(db));
            long live = LiveBytes() - before;
            Journal.Summary[] stats = null!;
            long table = Allocated(() => stats = history.Statistics(0, until));
            string csv = "";
            long exported = Allocated(() => csv = history.Csv(0));
            long compact = Allocated(() =>
            {
                if (!db.Save("copy.json", history.Rows, verify: true))
                    throw new IOException(db.Error);
            });
            using var original = File.OpenRead(db.PathOf("history.json"));
            using var saved = File.OpenRead(db.PathOf("copy.json"));
            if (!System.Security.Cryptography.SHA256.HashData(original).AsSpan()
                .SequenceEqual(System.Security.Cryptography.SHA256.HashData(saved)))
                throw new InvalidDataException("Bản ghi mới khác dữ liệu ban đầu.");
            if (history.Rows.Count != count || stats[0].sessions < 280 || stats[2].sessions <= stats[1].sessions ||
                csv.Split("\r\n").Skip(1).Where(l => l.Length != 0).Sum(l => int.Parse(l.Split(',')[2], CultureInfo.InvariantCulture)) != count)
                throw new InvalidDataException("Sai tổng phiên khi đo bộ nhớ.");
            Console.WriteLine($"rows={history.Rows.Count} sessions={string.Join('/', stats.Select(s => s.sessions))} csv_chars={csv.Length}");
            Console.WriteLine($"load_alloc_B={loaded} retained_B={live} stats_alloc_B={table} csv_alloc_B={exported} compact_alloc_B={compact}");
            GC.KeepAlive(history);
            return 0;
        }
        finally { root.Delete(true); }
    }
}
