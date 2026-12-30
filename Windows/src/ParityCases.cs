using System.Text.Json;

partial class Tests
{
    record Fixture(string profile, int work, int midpoint, int[] breaks, int total);
    static void VerifyParity(string root, long utc, Action<string,object,object> check)
    {
        Store Db() => new(Directory.CreateDirectory(Path.Combine(root, Guid.NewGuid().ToString())).FullName);
        Engine Fresh() => new(Db(), 0, utc);
        var e = Fresh();
        void Advance(int seconds)
        {
            while (seconds > 0)
            {
                int step = Math.Min(Math.Min(10, seconds), Math.Max(1, e.Seconds));
                e.Stamp(e.Now + step * 1000, e.Utc + step * 1000);
                e.Tick();
                seconds -= step;
            }
        }
        void Restart(int after = 0)
        {
            e.Flush();
            e = new(e.Db, e.Now + after * 1000, e.Utc + after * 1000);
            e.Tick();
        }
        // Replay a 30-second break just after completing slot four. A single
        // lock is sufficient, even if the display stays on throughout.
        const int beforeFourthRest = 4 * 1220 + 40 + 40 + 310;
        foreach (string path in new[] { "sáng", "tắt trước", "tắt sau", "gập và ngủ", "khởi động lại" })
        {
            e = Fresh(); e.Restart(); Advance(beforeFourthRest + 17);
            string label = $"P khóa khi nghỉ · {path}";
            check(label + " · trước", ("4/6",0,23,4), (e.SessionLabel,e.Phase,e.Seconds,e.J.Today(e.Now,e.Utc).Count));
            int cues = 0;
            e.Notify += _ => cues++;
            if (path == "tắt trước") e.Event("off");
            e.Event("lock"); e.Event("lock");
            if (path == "tắt sau") e.Event("off");
            if (path == "gập và ngủ")
            {
                e.Event("close"); e.Event("sleep"); e.Event("resume-auto");
                e.Event("resume-user"); e.Event("open");
            }
            Advance(35);
            var stats = e.J.Statistics(e.Now,e.Utc)[0];
            check(label + " · ẩn cửa sổ", ("1/6",false,false,0), (e.SessionLabel,e.Panel,e.Ready,cues));
            check(label + " · giữ lịch sử", (4,4800000L,7,1), (stats.sessions,stats.ms,stats.rests,stats.interrupted));
            int resets = e.Db.Read<List<Signal>>("detection-log.json")!.Count(s => s.name == "reset");
            check(label + " · chỉ đặt lại một lần", 1, resets);
            if (path == "khởi động lại") Restart(90);
            else { e.Event("on"); e.Event("unlock"); e.Tick(); }
            Advance(3);
            check(label + " · sau", ("1/6",3,600,false), (e.SessionLabel,e.Phase,e.Seconds,e.Panel));
            Advance(3); e.Event("lock");
            check(label + " · khóa mới sau khi mở", 2,
                e.Db.Read<List<Signal>>("detection-log.json")!.Count(s => s.name == "reset"));
        }
        foreach (var step in new[] { "giữa phiên", "báo trước", "hoãn", "chờ thủ công", "nghỉ dài", "tạm dừng" })
        {
            e = Fresh(); e.Restart(); e.Wake(); e.Mode(false);
            Advance(step == "giữa phiên" ? 603 : 1220);
            switch (step)
            {
                case "hoãn": e.Later(); Advance(17); break;
                case "chờ thủ công": Advance(40); break;
                case "nghỉ dài": e.Mode(true); Advance(5*1220 + 4*40 + 310 + 120); break;
                case "tạm dừng": e.Later(); Advance(121); e.PauseFor(15); break;
            }
            bool paused = e.Paused;
            long deadline = e.PauseUntil ?? -1;
            var prev = e.J.Statistics(e.Now,e.Utc)[0];
            e.Event("lock"); Advance(7); e.Event("unlock"); e.Tick();
            check($"P khóa khi {step}", ("1/6",3,600,false,paused,deadline),
                  (e.SessionLabel,e.Phase,e.Seconds,e.Snooze,e.Paused,e.PauseUntil ?? -1));
            var after = e.J.Statistics(e.Now,e.Utc)[0];
            check($"P giữ số lượt khi {step}", (prev.sessions,prev.rests,prev.ms),
                  (after.sessions,after.rests,after.ms));
        }
        e = Fresh(); e.Restart(); Advance(beforeFourthRest + 17);
        e.Event("away"); Advance(40); e.Event("back");
        check("P rời phiên chưa phải khóa", ("4/6",0,23), (e.SessionLabel,e.Phase,e.Seconds));
        e.ToggleResetOnLock(); Restart();
        e.Event("lock"); Advance(40); e.Event("unlock");
        check("P giữ lựa chọn tắt đặt lại khi khóa", ("4/6",0,23), (e.SessionLabel,e.Phase,e.Seconds));
        e = Fresh();
        e.Restart(); Advance(beforeFourthRest + 17); e.Flush();
        e = new(e.Db, e.Now + 90000, e.Utc + 90000, (true,false));
        var startupStats = e.J.Statistics(e.Now,e.Utc)[0];
        check("P bật ứng dụng khi đã khóa không tính đủ lượt nghỉ",
              ("1/6",false,4,7,1), (e.SessionLabel,e.Panel,startupStats.sessions,startupStats.rests,startupStats.interrupted));
        e.Flush(); e = new(e.Db, e.Now + 1000, e.Utc + 1000, (true,false));
        check("P khởi động lại khi vẫn khóa chỉ đặt lại một lần", 1,
              e.Db.Read<List<Signal>>("detection-log.json")!.Count(s => s.name == "reset"));
        e.Event("unlock"); e.Tick(); Advance(3);
        check("P bỏ hẳn cửa sổ cũ sau lần mở khóa", ("1/6",false,600), (e.SessionLabel,e.Panel,e.Seconds));
        e = Fresh(); e.Restart(); Advance(1267); e.PauseFor(15);
        e.Event("lock"); Advance(905);
        check("P không tự chạy khi vẫn khóa dù hết hẹn", ("1/6",true,600), (e.SessionLabel,e.Paused,e.Seconds));
        e.Event("unlock"); e.Tick();
        check("P hết hẹn sau mở khóa", ("1/6",false,600), (e.SessionLabel,e.Paused,e.Seconds));
        e = Fresh(); e.Restart();
        var empty = e.J.Statistics(e.Now, e.Utc, out var week);
        check("Q tuần trống", (7, 0L, 0), (week.Length, week.Sum(d => d.Ms), empty[0].sessions));
        check("Q đúng 7 ngày địa phương", (6, DateOnly.FromDateTime(DateTimeOffset.FromUnixTimeMilliseconds(e.Utc).LocalDateTime)),
            (week[^1].Date.DayNumber - week[0].Date.DayNumber, week[^1].Date));
        check("R giờ dự kiến · phiên mới", "Nghỉ giữa phiên lúc 10:10:00", e.ClockHint ?? "");
        check("R đồng hồ · phiên mới", "Nửa đầu phiên", e.ClockHeading);
        check("Q phiên mới", ("Phiên 1/6", 0d), (e.SessionContext, e.SessionFraction));
        Advance(300);
        check("Q một phần tư", .25, e.SessionFraction);
        var live = e.J.Statistics(e.Now, e.Utc, out week);
        check("Q thời gian đang chạy", (300000L,live[0].ms,0L), (week[^1].Ms,week.Sum(d => d.Ms),week[^2].Ms));
        e.Toggle(); Advance(10);
        check("R giờ dự kiến · giữ tiến độ khi dừng", "", e.ClockHint ?? "");
        check("R đồng hồ · giữ tiến độ khi dừng", "Đã tạm dừng", e.ClockHeading);
        check("Q giữ tiến độ khi dừng", .25, e.SessionFraction);
        e.Toggle(); Advance(300);
        check("R giờ dự kiến · giữa phiên", "Bắt đầu nửa sau lúc 10:10:30", e.ClockHint ?? "");
        check("R đồng hồ · giữa phiên", "Nghỉ giữa phiên", e.ClockHeading);
        check("Q giữa phiên", ("Giữa phiên 1/6", .5), (e.SessionContext, e.SessionFraction));
        Advance(320);
        check("R giờ dự kiến · ba phần tư", "Báo trước lúc 10:20:30", e.ClockHint ?? "");
        check("R đồng hồ · ba phần tư", "Nửa sau phiên", e.ClockHeading);
        check("Q ba phần tư", .75, e.SessionFraction);
        e.Mode(false); Advance(310);
        check("Q đầu nghỉ 30 giây", ("Sau phiên 1/6", 1d, "Bước 1/2", true),
            (e.SessionContext, e.SessionFraction, e.RestStep, e.GuidedBlink));
        Advance(10);
        check("Q sau 10 giây", ("Bước 2/2", false), (e.RestStep, e.GuidedBlink));
        Advance(20);
        check("R giờ dự kiến · chờ bắt đầu", "", e.ClockHint ?? "");
        check("R đồng hồ · chờ bắt đầu", "Đã nghỉ xong", e.ClockHeading);
        check("Q chờ bắt đầu", ("Sắp tới phiên 2/6", 0d), (e.SessionContext, e.SessionFraction));
        e.Enter(); e.Rest(); Advance(10);
        check("Q nghỉ sớm không ghi đủ phiên", ("Phiên 2/6", 0d), (e.SessionContext, e.SessionFraction));
        e.Event("lock");
        check("Q khóa khi nghỉ xóa tiến độ", ("Phiên 1/6", 0d), (e.SessionContext, e.SessionFraction));
        var frozen = e.J.Statistics(e.Now, e.Utc, out week);
        check("Q khóa giữ tổng 7 ngày", (frozen[0].sessions, 1200000L), (week.Sum(d => d.Count), week.Sum(d => d.Ms)));
        check("Q lịch 5 phiên, 2 nghỉ vừa, 1 dài", 2 * 30 + 2 * 5 * 60 + 15 * 60,
            new Dur(20, 20, 10, 40, 5, 100, 15).FirstCycleRestSeconds);
        e = Fresh();
        check("R ảnh ban ngày", (true, false), Landscape.Layers(0));
        check("R ảnh chạng vạng", (true, true), Landscape.Layers(.5));
        check("R ảnh ban đêm", (false, true), Landscape.Layers(1));
        check("R nền trơn và tương phản cao", (false, false), Landscape.Layers(-1));
        check("R kích thước ảnh đồng hồ", 423, Landscape.DecodeWidth(422, 249));
        check("R kích thước ảnh giờ nghỉ", 921, Landscape.DecodeWidth(920, 600));
        check("R kích thước ảnh mẫu", 129, Landscape.DecodeWidth(123, 86));
        check("R kích thước ảnh cột dọc", 936, Landscape.DecodeWidth(222, 624));
        check("K lịch mặc định", "Đang phục hồi", e.Settings.Profile);
        using var resource = typeof(Tests).Assembly.GetManifestResourceStream("rhythms.json")!;
        var samples = JsonSerializer.Deserialize<Fixture[]>(resource)!;
        check("K số lịch đối chiếu", 3, samples.Length);
        foreach (var f in samples)
        {
            e = Fresh();
            var profile = new[] { new Dur(), Dur.Standard, Dur.Dry }.Single(d => d.Profile == f.profile);
            e.Save(profile);
            check("K " + f.profile, (f.work, f.midpoint), (e.Settings.work, e.Settings.midpoint));
            check("Q tổng nghỉ trong lịch " + f.profile, f.total, profile.FirstCycleRestSeconds);
            int rest = 0;
            for (int i = 1; i <= f.breaks.Length; i++)
            {
                string label = $"{i}/{f.breaks.Length}", name = $"K {f.profile} {label}";
                check(name + " bắt đầu", (3,label), (e.Phase,e.SessionLabel));
                if (f.midpoint > 0)
                {
                    Advance(f.work * 30);
                    check(name + " giữa", (5,label,f.midpoint), (e.Phase,e.SessionLabel,e.Seconds));
                    Advance(f.midpoint);
                    check(name + " nửa sau", (3,label,f.work * 30), (e.Phase,e.SessionLabel,e.Seconds));
                    Advance(f.work * 30);
                    rest += f.midpoint;
                }
                else Advance(f.work * 60);
                check(name + " báo", (-1,label), (e.Phase,e.SessionLabel));
                Advance(10);
                check(name + " nghỉ", (0,label,f.breaks[i-1]), (e.Phase,e.SessionLabel,e.Seconds));
                rest += e.Seconds;
                Advance(e.Seconds);
            }
            var today = e.J.Today(e.Now,e.Utc);
            check("K tổng " + f.profile,(f.total,6,6L*f.work*60000,"1/6"),(rest,today.Count,today.Ms,e.SessionLabel));
        }
        e = Fresh();
        e.Restart();
        Advance(3 * 1220 + 40 + 40 + 310 + 1220);
        e.Later();
        Advance(121);
        e.Toggle();
        check("K hoãn dừng", ("4/6", 179, true, true), (e.SessionLabel,e.Seconds,e.Snooze,e.Paused));
        Restart(80);
        check("K mở lại hoãn", ("4/6", 179, true, true), (e.SessionLabel,e.Seconds,e.Snooze,e.Paused));
        e.Event("close"); e.Event("open"); Advance(1);
        check("K gập nắp", ("1/6",600,true,4), (e.SessionLabel,e.Seconds,e.Paused,e.J.Today(e.Now,e.Utc).Count));
        e.Toggle();
        Advance(23);
        e.Toggle();
        e.Test(true);
        Advance(2);
        e.Event("lock"); e.Event("unlock"); Advance(2);
        check("K khóa khi thử kết thúc thử và đặt lại", (true,false,600), (e.Paused,e.Testing,e.Seconds));
        e.Event("off"); e.Event("on");
        check("K tắt màn hình khi dừng", (true,600), (e.Paused,e.Seconds));
        e.Toggle(); Advance(8);
        e.Event("lock"); e.Event("off"); e.Event("on"); e.Event("unlock"); Advance(1 + Engine.WelcomeSeconds);
        check("K khóa và tắt màn hình", ("1/6",600), (e.SessionLabel,e.Seconds));
        e.ToggleResetOnLock();
        Advance(17);
        e.Event("off"); e.Event("lock"); Advance(4); e.Event("unlock"); e.Event("on");
        check("K tắt quy tắc khóa", 583, e.Seconds);
        e = Fresh();
        e.Restart();
        Advance(5 * 1220 + 4 * 40 + 310 + 1220 + 10 + 120);
        e.Mode(false);
        check("K nghỉ dài", ("6/6",0,780), (e.SessionLabel,e.Phase,e.Seconds));
        Restart(61);
        check("K nâng cấp 61 giây", ("6/6",0,719), (e.SessionLabel,e.Phase,e.Seconds));
        e.Toggle(); Restart(600);
        check("K mở lại khi dừng nghỉ", ("6/6",0,719,true), (e.SessionLabel,e.Phase,e.Seconds,e.Paused));
        e.Toggle(); e.ToggleResetOnLock(); e.Event("lock"); Advance(181); e.Event("unlock");
        check("K tắt đặt lại khi khóa 181 giây", (0,719), (e.Phase,e.Seconds));
        Restart(800);
        check("K hết nghỉ, chờ thủ công", (4,"1/6"), (e.Phase,e.SessionLabel));
        e.Enter(); Advance(605); Restart(5);
        check("K giữ giữa phiên", (5,10), (e.Phase,e.Seconds));
        Advance(10); Advance(15); Restart(45);
        check("K giữ nửa sau", (3,585,false), (e.Phase,e.Seconds,e.UpcomingMidpoint));
        var broken = Db();
        broken.Save("durations.json", new {work = 17, medium = 60, longer = 120});
        var schedule = Dur.Read(broken, "durations.json", new());
        check("K lịch cũ", (true,0,0,true), (schedule.Issue() == null, schedule.medium%17, schedule.longer%17, broken.Error.Length>0));
        check("K không lưu lịch sai", false, e.Save(new(17,30,0)));
        using var stream = typeof(Tests).Assembly.GetManifestResourceStream("history-v1.json")!;
        string archive = new StreamReader(stream).ReadToEnd();
        var imported = new Journal(Db());
        check("K nhập tệp Mac", (2,0), imported.ImportJson(archive));
        check("K nhập lại Mac", (0,2), imported.ImportJson(archive));
        check("K xuất lại giữ số lượt", true, System.Text.Json.Nodes.JsonNode.DeepEquals(
            System.Text.Json.Nodes.JsonNode.Parse(archive), System.Text.Json.Nodes.JsonNode.Parse(imported.ExportJson())));
        var db = Db();
        const string mixed = "[{\"start\":100,\"end\":200},{\"end\":300},{\"start\":100,\"end\":200}]";
        db.Save("history.json", mixed);
        var j = new Journal(db);
        check("K lưu riêng bản lỗi", (1,true,true), (j.Rows.Count, j.Warning.Length > 0,
            Directory.EnumerateFiles(db.PathOf(""),"history-original-*.json").Any(p => File.ReadAllText(p)==mixed)));
        db.Save("history.json","BAD1");
        db.Save("history-recovered.json","BAD2");
        j = new Journal(db);
        j.Start(0,utc,1000); j.Stop(1000,"Dừng");
        check("K giữ cả hai tệp hỏng", ("BAD1","BAD2",1), (db.Text("history.json"),db.Text("history-recovered.json"),new Journal(db).Rows.Count));
        db = Db();
        Directory.CreateDirectory(db.PathOf("history.json"));
        j = new Journal(db);
        j.Start(0,utc,60000); j.Stop(60000,"Dừng");
        j.Start(60000,utc+60000,140000); j.Stop(140000,"Dừng");
        Directory.Delete(db.PathOf("history.json"));
        j = new Journal(db);
        check("K phục hồi cả hai đoạn", (2,140000L), (j.Rows.Count, j.Rows.Sum(r => r.end-r.start)));
        var batchDb = Db();
        var batch = new Journal(batchDb);
        void Append(int i)
        {
            batch.Start(0,utc + i*2000,1000);
            batch.Stop(1000,"Dừng");
        }
        const string delta = "history-incremental.json";
        Append(0);
        string original = batchDb.Text("history.json");
        Append(1);
        check("L tệp gốc không đổi", (true,1), (batchDb.Text("history.json")==original,batchDb.Read<Row[]>(delta)!.Length));
        batch = new Journal(batchDb);
        check("L đọc lại phần bổ sung",2,batch.Rows.Count);
        for (int n=2; n<128; n++) Append(n);
        string beforeCommit = batchDb.Text(delta);
        Append(128);
        check("L gộp đủ 128 đoạn bổ sung", (129,false), (batchDb.Read<Row[]>("history.json")!.Length,batchDb.Has(delta)));
        batchDb.Save(delta, beforeCommit);
        batch = new Journal(batchDb);
        check("L mở sau sự cố lúc gộp",129,batch.Rows.Count);
        Append(129);
        batch = new Journal(batchDb);
        check("L xuất JSON gồm cả phần bổ sung", (130,0), new Journal(Db()).ImportJson(batch.ExportJson()));
        string preservedDelta = batchDb.Text(delta);
        batchDb.Drop(delta);
        Directory.CreateDirectory(batchDb.PathOf(delta));
        Append(130); Append(131);
        check("L giữ hàng đợi khi lỗi ghi bổ sung",2,batchDb.Read<Row[]>("history-pending.json")!.Length);
        Directory.Delete(batchDb.PathOf(delta));
        batchDb.Save(delta, preservedDelta);
        batch = new Journal(batchDb);
        check("L phục hồi hàng đợi và không lặp", (132,false), (batch.Rows.Count,batchDb.Has("history-pending.json")));
        var other = new Journal(Db());
        j.Record("2026-12-10","midway"); j.Record("2026-12-10","snoozed");
        string json = j.ExportJson();
        check("K nhập JSON", (2,0), other.ImportJson(json));
        check("K không nhân đôi", (0,2), other.ImportJson(json));
        check("K vòng xuất nhập",json,other.ExportJson());
        bool failed = false;
        try { other.ImportJson("[{\"start\":1,\"end\":2},{\"start\":3}]"); }
        catch (InvalidDataException) { failed = true; }
        check("K từ chối tệp lỗi", (true,2), (failed,other.Rows.Count));
        foreach (string bad in new[] { archive.Replace("2024-01-01","2024-02-31"),
             archive.Replace("2024-01-01","9999-01-01"), archive.Replace("1704068420000","1704067010000") })
        {
            failed = false;
            try { imported.ImportJson(bad); }
            catch (InvalidDataException) { failed = true; }
            check("K dữ liệu Mac sai ngày hoặc đoạn", (true,2), (failed,imported.Rows.Count));
        }
        var sample = imported.Statistics(0, DateTimeOffset.Parse("2024-01-01T18:00:00+00:00").ToUnixTimeMilliseconds());
        check("M giai đoạn thống kê", "7 ngày,30 ngày,12 tháng", string.Join(",",sample.Select(s => s.period)));
        check("M tỷ lệ hoàn tất và hoãn", (2,1,0,1,"67%"), (sample[0].rests,sample[0].snoozed,sample[0].skipped,sample[0].interrupted,sample[0].rate));
        foreach (int minutes in new[] { 15, 30, 60 })
        {
            e = Fresh(); e.Restart(); Advance(15); e.PauseFor(minutes);
            long until = e.Utc + minutes * 60000;
            Restart(30);
            check($"M hẹn {minutes} phút qua mở lại", (true,585,until), (e.Paused,e.Seconds,e.PauseUntil ?? -1));
            e.Event("sleep");
            Advance(minutes * 60);
            check($"M không chạy khi ngủ {minutes}", (true,600,until), (e.Paused,e.Seconds,e.PauseUntil ?? -1));
            e.Event("resume-user"); e.Tick();
            check($"M mở khi hẹn hết {minutes}", (false,600,"1/6",true), (e.Paused,e.Seconds,e.SessionLabel,e.PauseUntil == null));
        }
        e = Fresh(); e.Restart(); Advance(15); e.PauseFor(15);
        Advance(900);
        check("M tiếp tục đúng hạn", (false,585,15000L), (e.Paused,e.Seconds,e.J.Today(e.Now,e.Utc).Ms));
        e.PauseFor(30); e.Toggle();
        check("M tiếp tục sớm xóa hẹn", true, e.PauseUntil == null);

        e = Fresh(); e.Restart(); Advance(3 * 1220 + 40 + 40 + 310 + 1220);
        e.Later(); Advance(121);
        var state = e.Db.PathOf("timer-state.json");
        var staleState = File.ReadAllText(state);
        File.Delete(state); Directory.CreateDirectory(state);
        e.PauseFor(15); var due = e.Utc + 900000;
        e.Flush(); Directory.Delete(state);
        File.WriteAllText(state, staleState);
        e = new(e.Db, e.Now + 1000, e.Utc + 1000); e.Tick();
        check("N ưu tiên bản tạm khi tệp chính cũ hơn", ("4/6",179,true,true,due),
            (e.SessionLabel,e.Seconds,e.Snooze,e.Paused,e.PauseUntil ?? -1));
        check("N dọn bản tạm sau khi sửa tệp chính", false, e.Db.Has("timer-recovery.json"));
        e = Fresh(); e.Restart(); Advance(1265);
        e.Event("lock"); e.Event("resume-auto"); e.Event("resume-user"); e.Event("unlock"); Advance(1 + Engine.WelcomeSeconds);
        check("N máy thức sau khi mất tín hiệu ngủ lúc khóa", ("1/6",600), (e.SessionLabel,e.Seconds));
        e = Fresh(); e.Restart(); Advance(1235);
        e.ToggleResetOnLock(); e.Event("lock"); Advance(6); Restart(60);
        check("N tắt đặt lại, đứng giờ nghỉ khi thoát lúc máy khóa", (0,25), (e.Phase,e.Seconds));
        e = Fresh(); e.Restart(); Advance(1235); Restart(5);
        check("N trừ giờ nghỉ khi thoát bình thường", (0,20), (e.Phase,e.Seconds));

        long midnight = new DateTimeOffset(new DateTime(2026,12,11,0,0,0,DateTimeKind.Local)).ToUnixTimeMilliseconds();
        foreach (var relaunch in new[]{ false, true })
        {
            e = new(Db(),0,midnight - 610000); e.Restart(); Advance(605);
            if (relaunch) Restart(10); else Advance(10);
            check("N không cắt giữa phiên qua ngày " + relaunch,(5,5), (e.Phase,e.Seconds));
            Advance(5);
            check("N lịch đủ hai nửa khi sang ngày " + relaunch, ("1/6",600,true),
                (e.SessionLabel,e.Seconds,e.UpcomingMidpoint));
        }
        e = new(Db(),0,midnight - 10000); e.Restart(); Advance(8); e.Test(false); Advance(3);
        e.Event("lock"); e.Event("unlock"); e.Tick(); Advance(3);
        check("N kết thúc thử khi đã sang ngày", ("1/6",600,true), (e.SessionLabel,e.Seconds,e.UpcomingMidpoint));

        foreach (string blocked in new[]{"history.json","daily-counts.json"})
        {
            var disk = Db(); j = new Journal(disk);
            Directory.CreateDirectory(disk.PathOf(blocked));
            failed = false;
            try { j.ImportJson(archive); } catch (IOException) { failed = true; }
            check("N báo lỗi khi nhập " + blocked, true, failed);
            Directory.Delete(disk.PathOf(blocked));
            j = new Journal(disk);
            check("N thử lại toàn bộ khi mở ứng dụng " + blocked, true,
                System.Text.Json.Nodes.JsonNode.DeepEquals(System.Text.Json.Nodes.JsonNode.Parse(j.ExportJson()),System.Text.Json.Nodes.JsonNode.Parse(archive)));
            check("N nhập lại không lặp " + blocked, (0,2), j.ImportJson(archive));
        }
        e = Fresh(); e.Restart();
        Directory.CreateDirectory(e.Db.PathOf("daily-counts.json")); Advance(620);
        Directory.Delete(e.Db.PathOf("daily-counts.json"));
        e = new(e.Db, e.Now + 1000, e.Utc + 1000); e.Tick();
        var stat = e.J.Statistics(e.Now,e.Utc)[0];
        check("N giữ đủ lượt nghỉ khi không ghi được", (1,"100%"), (stat.rests,stat.rate));
        var initialCulture = System.Globalization.CultureInfo.CurrentCulture;
        try
        {
            System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.GetCultureInfo("th-TH");
            check("N giữ định dạng ngày quốc tế", "2026-12-10", e.J.Days(e.Now).First().Key);
        }
        finally { System.Globalization.CultureInfo.CurrentCulture = initialCulture; }
        e = Fresh(); e.Restart(); Advance(10);
        var receiving = new Journal(Db());
        check("N xuất cả đoạn đang chạy", (1,0), receiving.ImportJson(e.J.ExportJson(e.Now)));
        check("N xuất không làm chốt phiên", (0,10000L), (e.J.Rows.Count,e.J.Today(e.Now,e.Utc).Ms));
        var legacy = Db();
        legacy.Save("history.json",new[]{new { start=100, end=200 }});
        try { check("N lý do thiếu từ tệp cũ", (1,0), new Journal(Db()).ImportJson(new Journal(legacy).ExportJson())); }
        catch (InvalidDataException) { check("N lý do thiếu từ tệp cũ", true, false); }
        e = Fresh(); e.Restart(); Advance(65); e.Toggle();
        Directory.CreateDirectory(e.Db.PathOf("rhythm.json"));
        check("N không nhận đổi lịch khi lỗi lưu chu kỳ", (false,true,535), (e.Save(Dur.Standard),e.Paused,e.Seconds));
        Directory.Delete(e.Db.PathOf("rhythm.json")); Restart(1);
        check("N mở lại vẫn còn lịch cũ", (new Dur(),true,535), (e.Settings,e.Paused,e.Seconds));

        var csv = imported.Csv(0).TrimEnd().Split("\r\n");
        check("N xuất CSV có cùng 12 cột với Mac", (12,true),
            (csv[0].Split(',').Length,csv[0].EndsWith("Hoãn,Bỏ qua,Gián đoạn")));
        check("N CSV có nghỉ và hoãn đúng ngày",true,
            csv.Skip(1).Any(l => l.StartsWith("2024-01-01,") && l.EndsWith(",2,1,0,0,0,1,1,0,1")));
        check("N CSV đủ cột khi thiếu số lượt",true,csv.All(l => l.Split(',').Length == 12));
        foreach (var malformed in new[]{archive.Replace("\"short\": 1, ", ""),
            archive.Replace("\"skipped\": 0", "\"skipped\": 86401"),
            archive.Replace("Đủ phiên","Đủ\u200Bphiên")})
        {
            failed = false;
            try { imported.ImportJson(malformed); }
            catch (InvalidDataException) { failed = true; }
            check("N từ chối tệp Mac không hợp lệ", (true,2), (failed,imported.Rows.Count));
        }
        db = Db();
        const string queue = "pending-history-import.json";
        db.Save(queue,"{]");
        j = new Journal(db);
        check("N tách tệp chờ bị lỗi", (false,true,(2,0)), (db.Has(queue),j.Warning.Length>0,j.ImportJson(archive)));
        db.Save("daily-counts.json",db.Text("daily-counts.json").Replace("\"days\":{","\"days\":{\"2024-01-02\":{},"));
        j = new Journal(db);
        check("N giữ ngày hợp lệ khi một ngày lỗi",true,System.Text.Json.Nodes.JsonNode.DeepEquals(
            System.Text.Json.Nodes.JsonNode.Parse(archive),System.Text.Json.Nodes.JsonNode.Parse(j.ExportJson())));
        check("N lưu bản gốc khi thống kê bị lỗi",true,Directory.EnumerateFiles(db.PathOf(""),"history-original-*.json").Count() >= 2);
        db = Db(); j = new Journal(db);
        Directory.CreateDirectory(db.PathOf(queue));
        failed = false;
        try { j.ImportJson(archive); } catch (IOException) { failed = true; }
        check("N chưa ghi được tệp chờ thì không đổi lịch sử", (true,0,false), (failed,j.Rows.Count,db.Has("history.json")));
        e = Fresh(); e.Restart(); Advance(1220); e.Later(); Advance(81); e.Toggle();
        e.Rest();
        check("N nghỉ ngay lúc tạm dừng hoãn", (false,false,0,30), (e.Paused,e.Snooze,e.Phase,e.Seconds));
        e.ToggleResetOnLock(); e.Event("lock"); e.Toggle(); e.Event("unlock");
        check("N tắt đặt lại, bỏ qua thao tác tạm dừng trong lúc khóa", (false,0,30), (e.Paused,e.Phase,e.Seconds));
        e = Fresh(); e.Restart(); Advance(605); e.Toggle(); Restart(90000);
        check("N không mất nghỉ tạm dừng qua ngày", (true,5,15), (e.Paused,e.Phase,e.Seconds));
        e.Toggle(); Advance(15);
        check("N đủ hai nửa sau khi tiếp tục qua ngày", (true,3,600), (e.UpcomingMidpoint,e.Phase,e.Seconds));
        e = Fresh(); e.Restart(); Advance(605); e.Test(false); Restart(30);
        check("N thử không làm hết nghỉ giữa phiên khi thoát", (5,15), (e.Phase,e.Seconds));
        j = new Journal(Db());
        j.ImportJson(archive.Replace(", \"completed\": 2", ""));
        check("N không suy diễn tỷ lệ từ tệp chưa ghi hoàn tất", "—",
            j.Statistics(0,DateTimeOffset.Parse("2024-01-01T18:00:00+00:00").ToUnixTimeMilliseconds())[0].rate);
        check("N không thêm trường completed cho ngày chưa theo dõi",false,j.ExportJson().Contains("\"completed\""));

        // S · The fast path must preserve transactional recovery and reports.
        db = Db();
        const string prior = "history.json";
        db.Save(prior, """[{"start":5,"end":9},{"start":1,"end":3},{"start":5,"end":20},{"start":7,"end":7}]""");
        j = new Journal(db);
        check("S giữ dòng hợp lệ đầu tiên, xếp theo giờ kết thúc", "1-3,5-9",
            string.Join(",",j.Rows.Select(r => $"{r.start}-{r.end}")));
        check("S chỉ sửa sau khi sao lưu", (true,2), (Directory.EnumerateFiles(db.PathOf(""),"history-original-*.json").Any(),new Journal(db).Rows.Count));
        db = Db();
        db.Save(prior, """[{"start":1,"end":3},null,{"start":"sai","end":4},{"end":6},{"start":7,"end":8}]""");
        j = new Journal(db);
        check("S giữ các dòng sau dòng thiếu mốc hoặc sai kiểu", "1,7", string.Join(",",j.Rows.Select(r => r.start)));
        db = Db();
        db.Save(prior, """[{"start":1,"end":3},""");
        db.Save("history-recovered.json", new Row[] { new(6, 12, "Đủ phiên") });
        j = new Journal(db);
        check("S không nhập nửa đầu tệp bị cắt", (1,6L), (j.Rows.Count,j.Rows[0].start));
        db = Db();
        File.WriteAllText(db.PathOf(prior), """[{"start":1,"end":86400001,"reason":"Đủ phiên"}]""", System.Text.Encoding.Unicode);
        j = new Journal(db);
        check("S đọc dữ liệu cũ UTF-16 và đoạn đủ 24 giờ", (1, true), (j.Rows.Count, j.Rows[0].Complete));
        void Insert(long time)
        {
            j.Start(0, time, 1000);
            j.Stop(1000, "Đủ phiên");
        }
        Insert(1); Insert(90000000); Insert(5000); Insert(5000);
        check("S không lặp khi đồng hồ bị chỉnh lùi", "5000,1,90000000",
            string.Join(",", new Journal(db).Rows.Select(r => r.start)));
        db = Db();
        long cutoff = new DateTimeOffset(new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Local)).ToUnixTimeMilliseconds();
        db.Save(prior, new Row[] { new(cutoff-3000,cutoff,"Đủ phiên"), new(cutoff-2000,cutoff+4000,"Đủ phiên"), new(utc-5000,utc,"Đủ phiên") });
        j = new Journal(db);
        var range = j.Statistics(0, utc);
        check("S tách đúng đoạn vắt qua ranh giới 12 tháng", (9000L,2,5000L), (range[2].ms, range[2].sessions, range[0].ms));
        check("S báo cáo chi tiết vẫn có dòng sang ngày và ngày cũ", (true,true),
            (j.Report(0, utc).Contains("Sang ngày mới"),j.Csv(0).Contains("2025-12-31,")));
        check("S chia sẻ chuỗi lý do thông dụng", true, ReferenceEquals(j.Rows[0].reason, j.Rows[^1].reason));
        e = Fresh(); e.Restart();
        check("S khay lúc bắt đầu", "1/6  ·  10:00  ·  Nghỉ giữa phiên · 20 giây", e.TrayHint);
        check("S dùng lại giây và nhãn trong cùng lượt vẽ", (true,true), (ReferenceEquals(e.Time,e.Time),ReferenceEquals(e.SessionLabel,e.SessionLabel)));
        Advance(620);
        check("S khay lúc tiếp tục", "1/6  ·  10:00   ·   Nghỉ ngắn 30 giây", e.TrayHint);
        Advance(640);
        check("S thay nhãn khi sang phiên", ("2/6","10:00"), (e.SessionLabel,e.Time));
        e.Toggle();
        check("S khay khi tạm dừng", $"{e.SessionLabel}  ·  {e.Badge} · {e.Status}", e.TrayHint);
    }
}
