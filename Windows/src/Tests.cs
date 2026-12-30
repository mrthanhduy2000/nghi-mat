partial class Tests
{
    public static int Run(string dir)
    {
        var root = Directory.CreateTempSubdirectory("NghiMat-").FullName;
        Directory.CreateDirectory(dir);
#if !PORTABLE
        var app = new Application();
#endif
        var report = new List<string> { "# Kiểm thử tự động", DateTime.Now.ToString("G"), "", "| Ca và thao tác | Mong đợi | Thực tế | Kết quả |", "|---|---|---|---|" };
        int failed = 0;
        void Check(string name, object expected, object actual)
        {
            bool ok = expected.Equals(actual);
            if (!ok)
                failed++;
            report.Add($"| {name} | {expected} | {actual} | {(ok ? "PASS" : "FAIL")} |");
        }
        var wall = new DateTimeOffset(new DateTime(2026, 12, 10, 10, 0, 0, DateTimeKind.Local)).ToUnixTimeMilliseconds();
        Engine Fresh(long? utc = null) => new(new(Directory.CreateDirectory(Path.Combine(root, Guid.NewGuid().ToString())).FullName), 0, utc ?? wall);
        // Exercise the earlier two-step settings and legacy files in A–G.
        Engine New(long? utc = null)
        {
            var db = Fresh(utc).Db;
            db.Save("durations.json", new
            {
                work = 20,
                far = 20,
                closed = 20
            });
            return new(db, 0, utc ?? wall);
        }
        Engine e = New();
        void Jump(long ms, bool builtin = false)
        {
            e.Stamp(e.Now + ms, e.Utc + ms);
            e.Tick(builtin);
        }
        void Go(int seconds)
        {
            for (int i = 0; i < seconds; i++)
                Jump(1000);
        }
        void Phase(string name, int phase, int sec) => Check(name, (phase, sec), (e.Phase, e.Seconds));
        void Total(string name, long ms, int count, int rows)
        {
            var d = e.J.Today(e.Now, e.Utc);
            Check(name, (ms, count, rows), (d.Ms, d.Count, e.J.Rows.Count));
        }
        void Reopen()
        {
            e = new(e.Db, e.Now, e.Utc);
            e.Tick();
        }
        try
        {
            e.Tick();
            Phase("A mở máy", -3, 3);
            Check("Thông báo mặc định ở giữa", ReminderPlacement.Center, e.Options.Placement);
            foreach (var place in Enum.GetValues<ReminderPlacement>())
            {
                var prefsEngine = Fresh();
                prefsEngine.SetOptions(prefsEngine.Options with { Placement = place });
                var copy = new Engine(prefsEngine.Db, 0, wall);
                Check($"Nhớ vị trí {place}", place, copy.Options.Placement);
                var origin = ReminderLayout.Origin(place, -1400, 50, 1400, 900, 380, 120, 8);
                var expected = place switch
                {
                    ReminderPlacement.TopLeft => (-1392, 58),
                    ReminderPlacement.TopRight => (-388, 58),
                    ReminderPlacement.BottomLeft => (-1392, 822),
                    ReminderPlacement.BottomRight => (-388, 822),
                    _ => (-890, 440)
                };
                Check($"Vị trí {place} trên màn hình phụ", expected, origin);
            }
            var oldStyle = Fresh().Db;
            oldStyle.Save("comfort.json", new { Sound = false, Quiet = false, Theme = 2 });
            var migratedStyle = new Engine(oldStyle, 0, wall).Options;
            Check("Cấu hình cũ giữ màu và âm báo", (ReminderPlacement.Center, false, false, Light.Night),
                (migratedStyle.Placement, migratedStyle.Sound, migratedStyle.Quiet, migratedStyle.Theme));
            oldStyle.Save("comfort.json", migratedStyle with { Placement = (ReminderPlacement)123 });
            Check("Vị trí lạ chỉ đặt lại vị trí", migratedStyle, new Engine(oldStyle, 0, wall).Options);
            Jump(2999);
            Phase("A chưa tính giờ làm", -3, 1);
            Jump(1);
            Phase("A t3", 3, 1200);
            Check("R không có nghỉ giữa phiên", "Đang làm việc", e.ClockHeading);
            Go(1200);
            Phase("A t1203", -1, 3);
            Go(3);
            Phase("A t1206", 0, 20);
            Go(20);
            Phase("A t1226", 1, 20);
            Go(20);
            Phase("A t1246", 3, 1200);
            Total("A vòng 1", 1200000, 1, 1);
            Go(1243);
            Total("A vòng 2", 2400000, 2, 2);
            e.Mode(false);
            e.Rest();
            Go(643);
            Phase("A chờ 600 giây", 4, 0);
            Reopen();
            Phase("A mở lại", 4, 0);
            e.Enter();
            Go(2);
            e.Enter();
            Phase("A Enter kép", 3, 1198);
            e.Save(new(1, 7, 13));
            Go(63);
            Phase("B 1/7/13", 0, 7);
            Go(7);
            Check("B chuyển bước %", 35, Convert.ToInt32(e.Progress * 100));
            Go(13);
            Phase("B chờ", 4, 0);
            e.Save(new(120, 300, 300, 240, 11, 360, 15));
            Check("B W120", "120:00", e.Time);
            e.Rest();
            Go(3);
            Check("B F300", "05:00", e.Time);
            Go(300);
            Check("B C300", "05:00", e.Time);
            foreach (string s in new[] { "", "0", "121", "-1", "1.5", "a", " ", "0001", "１" })
                Check($"B ô W [{s}]", 0, Dur.Parse(s, 0));
            Check("B F301", 0, Dur.Parse("301", 1));
            Check("B C301", 0, Dur.Parse("301", 2));
            Check("B trim", 20, Dur.Parse(" 020 ", 1));
            e = New();
            e.Restart();
            Go(10);
            e.Db.Drop("durations.json");
            Directory.CreateDirectory(e.Db.PathOf("durations.json"));
            Check("B lỗi ghi", (false, 1190, 0), (e.Save(new(1, 1, 1)), e.Seconds, e.J.Rows.Count));
            e = New();
            e.Restart();
            Go(480);
            e.Toggle();
            Go(120);
            e.Toggle();
            Go(720);
            Total("C 8+12", 1200000, 1, 2);
            e.Later();
            Phase("C hoãn", 3, 300);
            Go(300);
            Phase("C hết hoãn", -1, 3);
            Total("C giữ phiên đủ", 1500000, 1, 3);
            e = New();
            e.Restart();
            Go(480);
            e.Rest();
            Total("C nghỉ sớm", 480000, 0, 1);
            void At(int p)
            {
                e = New();
                e.Mode(false);
                if (p == -2)
                    return;
                e.Tick();
                if (p == -3)
                    return;
                Go(3);
                if (p == 3)
                {
                    Go(8);
                    return;
                }
                e.Rest();
                Go(p switch
                {
                    -1 => 2,
                    0 => 8,
                    1 => 29,
                    _ => 43
                });
            }
            foreach (int p in new[] { -2, -3, 3, -1, 0, 1, 4 })
            {
                At(p);
                var sec = e.Seconds;
                e.Toggle();
                Go(30);
                e.Toggle();
                Phase($"D pause/resume pha {p}", p == -3 ? -2 : p, sec);
                At(p);
                e.Toggle();
                Reopen();
                Check($"D restart pause {p}", (true, p, sec), (e.Paused, e.Phase, e.Seconds));
                At(p);
                e.Save(new(2, 4, 5));
                Phase($"D đổi thời lượng {p}", 3, 120);
                At(p);
                e.Toggle();
                e.Save(Dur.Standard);
                Check($"D lưu khi pause {p}", (false, 3, 1200), (e.Paused, e.Phase, e.Seconds));
            }
            At(-1);
            e.Rest();
            e.Rest();
            Phase("D hiện lại", -1, 1);
            At(-3);
            e.Wake();
            Phase("D bỏ báo", 3, 1200);
            e.Wake();
            Phase("D bật lại", 3, 1200);
            At(3);
            Go(1191);
            Jump(999);
            e.Save(Dur.Standard);
            Total("D lưu trước hạn 1ms", 1199999, 0, 1);
            foreach (bool auto in new[] { true, false })
                foreach (bool loop in new[] { true, false })
                    foreach (bool paused in new[] { true, false })
                    {
                        At(3);
                        e.Mode(auto);
                        if (paused)
                            e.Toggle();
                        e.Test(loop);
                        Go(48);
                        string id = $"D auto={auto} loop={loop} pause={paused}";
                        if (loop)
                        {
                            Phase(id + " vòng thêm", 3, 5);
                            Go(48);
                        }
                        Check(id, (paused, auto || paused ? 3 : 4, paused || auto ? 1192 : 0), (e.Paused, e.Phase, e.Seconds));
                        Total(id + " tổng", 8000, 0, 1);
                    }
            foreach (var (off, on) in new[] { ("lock", "unlock"), ("off", "on"), ("away", "back") })
            {
                At(3);
                if (off == "lock") e.ToggleResetOnLock();
                e.Event(off);
                Go(60);
                Total($"E {off}", 8000, 0, 1);
                e.Event(on);
                Go(1);
                e.Event(on);
                Go(1);
                Phase($"E {on} kép · giữ tiến độ", 3, 1190);
                At(4);
                if (off == "lock") e.ToggleResetOnLock();
                e.Event(off);
                Check("E ẩn chờ " + off, false, e.Panel);
                e.Event(on);
                e.Tick();
                Check("E hiện chờ " + on, true, e.Panel);
            }
            At(3);
            e.Toggle();
            e.Event("sleep");
            e.Event("resume");
            Go(1);
            Check("E ngủ khi pause", (true, 1200), (e.Paused, e.Seconds));
            At(4);
            e.Event("sleep");
            e.Event("lock");
            e.Event("resume");
            Go(30);
            Phase("E thức còn khóa", -2, 0);
            e.Event("unlock");
            Go(1);
            Phase("E bỏ chờ", -3, 3);
            At(3);
            e.Event("close");
            Go(30);
            Total("E HDMI nắp đóng", 8000, 0, 1);
            e.Event("open");
            Jump(199);
            Phase("E dội", -2, 0);
            Jump(1);
            Phase("E mở", -3, 3);
            At(3);
            e.Event("close");
            e.Event("open");
            e.Event("sleep");
            Jump(3000);
            e.Event("resume");
            Jump(11999, true);
            Phase("E bỏ mẫu cũ", -2, 0);
            Jump(1);
            Phase("E thiếu màn tích hợp", -2, 0);
            Jump(1, true);
            Phase("E fallback", -3, 3);
            At(3);
            Jump(26000);
            Total("E gap 26s", 8000, 0, 1);
            Phase("E gap báo lại", -3, 3);
            At(3);
            e.Event("off");
            e.Save(Dur.Standard);
            e.Event("on");
            Go(1);
            Phase("E lưu khi tắt", 3, 1200);
            e = New(wall + 835 * 60000);
            e.Restart();
            Go(1200);
            Check("F 23:55 → 00:15", "900000/0,300000/0", string.Join(",", e.J.Days(e.Now).Select(d => $"{d.Value.Ms}/{d.Value.Count}")));
            Check("F sang ngày", true, e.J.Report(e.Now, e.Utc).Contains("24:00:00   00:05:00   Sang ngày mới"));
            e.Db.Save("test.csv", e.J.Csv(e.Now));
            Check("F CSV BOM CRLF", true, File.ReadAllBytes(e.Db.PathOf("test.csv")).Take(3).SequenceEqual(new byte[] { 239, 187, 191 }) && e.Db.Text("test.csv").Contains("2026-12-11,00:15:00,0,"));
            At(3);
            for (int i = 0; i < 5; i++)
                e.J.Report(e.Now, e.Utc);
            Total("F báo cáo live", 8000, 0, 0);
            Go(9);
            Reopen();
            Total("F crash checkpoint", 15000, 0, 1);
            e.Db.Save("active-checkpoint.json", e.J.Rows[0]);
            Reopen();
            Total("F checkpoint trùng", 15000, 0, 1);
            e.Db.Save("history.json", "bad");
            Reopen();
            e.Restart();
            Go(2);
            e.Toggle();
            Check("F giữ JSON lỗi", ("bad", true, true), (e.Db.Text("history.json"), e.Db.Has("history-recovered.json"), e.J.Warning.Length > 0));
            At(3);
            e.Utc += 3600000;
            Go(2);
            e.Toggle();
            Total("F đổi giờ", 10000, 0, 1);
            for (int i = 0; i < 85; i++)
                e.Trace("probe");
            Check("F giới hạn nhận diện", (80, 20), (e.Db.Read<Signal[]>("detection-log.json")!.Length, e.Diagnostics().Split("probe").Length - 1));
            At(4);
            e.Toggle();
            e.Mode(true);
            Check("D auto trong pause", true, e.Paused);
            e.Toggle();
            Phase("D tiếp tục sau đổi auto", 3, 1200);
            At(4);
            e.Mode(true);
            Phase("D auto khi chờ", 3, 1200);
            At(3);
            e.Toggle();
            e.Rest();
            Phase("D nghỉ khi pause", -1, 3);
            e.Toggle();
            e.Restart(true);
            Phase("D không hoãn khi pause", -1, 3);
            e.Toggle();
            e.Later();
            Go(5);
            e.Toggle();
            Reopen();
            Phase("D mở lại pause hoãn", 3, 295);
            At(3);
            e.Toggle();
            e.Restart();
            Phase("D đếm lại khi pause", 3, 1200);
            At(3);
            e.Toggle();
            e.Db.Drop("timer-state.json");
            e.Db.Save("pause.txt", "-90");
            Reopen();
            Phase("D clamp âm", 3, 0);
            e.Db.Save("pause.txt", "9999999");
            Reopen();
            Phase("D clamp lớn", 3, 1200);
            e.Db.Save("pause.txt", "bad");
            Reopen();
            Phase("D pause hỏng", 3, 1200);
            At(3);
            e.Test(false);
            Go(1);
            e.Toggle();
            Reopen();
            Phase("D mở lại từ thử", 3, 1192);
            At(4);
            e.Toggle();
            e.Test(true);
            Go(96);
            Check("D giữ pause chờ sau thử", (true, 4, true), (e.Paused, e.Phase, e.Db.Has("manual-wait.json")));
            At(3);
            e.Toggle();
            e.Test(true);
            e.Save(new(1, 1, 1));
            Go(65);
            Phase("D lưu xóa thử và pause", 4, 0);
            At(3);
            e.Restart(true);
            Go(300);
            Phase("D chặn hoãn khi đang làm", 3, 892);
            Total("D hoãn từ menu tổng", 308000, 0, 0);
            At(3);
            Jump(-1);
            Phase("E gap âm", -3, 3);
            At(3);
            e.Event("close");
            e.Event("on");
            Jump(13000, true);
            Phase("E chỉ bật màn hình", -2, 0);
            At(3);
            e.Event("sleep");
            e.Event("sleep");
            e.Event("resume");
            e.Event("resume");
            Go(3);
            Phase("E resume lặp", -3, 1);
            At(3);
            e.Event("lock");
            e.Event("unlock");
            Go(1);
            e.Wake();
            Phase("E khóa ngắn về phiên đầu", 3, 1200);
            e = New(wall + 820 * 60000);
            e.Restart();
            Go(1200);
            Total("F đúng 00:00 hôm nay", 0, 0, 1);
            Check("F 24:00 ngày trước", 1, e.J.Days(e.Now).Single().Value.Count);
            e = New();
            Check("F lịch sử rỗng", true, e.J.Report(e.Now, e.Utc).Contains("Chưa có phiên nào được ghi."));
            e.Db.Save("active-checkpoint.json", new Row(wall, wall + 86400001, "Đang đếm"));
            Reopen();
            Total("F bỏ checkpoint quá dài", 0, 0, 0);
            e = New();
            e.Db.Save("active-checkpoint.json", new Row(wall, wall + 900, "Đang đếm"));
            Directory.CreateDirectory(e.Db.PathOf("history.json"));
            Reopen();
            Check("F lỗi ghi giữ checkpoint", (true, "Ứng dụng khởi động lại"), (e.Db.Has("active-checkpoint.json"), e.J.Rows.Single().reason!));
            e = New();
            e.Restart();
            Jump(900);
            e.Toggle();
            e.Toggle();
            Jump(900);
            e.Toggle();
            Check("F floor tổng", true, e.J.Csv(e.Now).Contains(",00:00:01,0"));
            At(3);
            Jump(25000);
            e.Flush();
            Total("F flush 25s", 33000, 0, 1);
            At(3);
            e.Stamp(e.Now + 26000, e.Utc + 26000);
            e.Flush();
            Total("F flush 26s", 8000, 0, 1);
            VerifyParity(root, wall, Check);
#if !PORTABLE
            if (!Sheet.HC)
            {
                var scene = new Vista(422, 249, clockFace: true);
                int[] DecodedWidths() => scene.Children.OfType<System.Windows.Controls.Image>()
                    .Select(image => (image.Source as System.Windows.Media.Imaging.BitmapSource)?.PixelWidth ?? 0).ToArray();
                scene.Apply(new(Light.Day), DateTime.Today);
                Check("R WPF ngày", "423,0", string.Join(",", DecodedWidths()));
                scene.Apply(new(Light.Auto, Adaptive: false), DateTime.Today.AddHours(18));
                Check("R WPF pha màu", "423,423", string.Join(",", DecodedWidths()));
                scene.Apply(new(Light.Night), DateTime.Today);
                Check("R WPF đêm bỏ ảnh ngày", "0,423", string.Join(",", DecodedWidths()));
                scene.Release();
                Check("R WPF bỏ ảnh khi ẩn", "0,0", string.Join(",", DecodedWidths()));
                scene.Apply(new(Light.Night), DateTime.Today);
                Check("R WPF mở lại", "0,423", string.Join(",", DecodedWidths()));
                scene.Apply(new(Light.Plain), DateTime.Today);
                Check("R WPF nền trơn", "0,0", string.Join(",", DecodedWidths()));
            }
            var rest = new RestView(() => { }, () => { });
            var wake = new Welcome();
            var edit = new Preferences(d => e.Save(d));
            edit.Apply(new());
            foreach (var p in new[] { -1, 0, 1, 4 })
            {
                At(p);
                rest = new RestView(() => { }, () => { });
                rest.Paint(e);
                rest.Shot(Path.Combine(dir, $"Phase{p}.png"));
            }
#endif
            Engine Standard()
            {
                var d = Fresh().Db;
                d.Save("durations.json", Dur.Standard);
                return new(d, 0, wall);
            }
            e = Standard();
            e.Tick();
            Check("H bình thường", new Dur(20, 30, 0, 60, 5, 120, 15, 10), e.Settings);
            Go(3);
            for (int n = 1; n <= 6; n++)
            {
                Go(1200);
                int length = n == 6 ? 900 : n == 3 ? 300 : 30;
                Phase($"H báo mốc {20 * n}", -1, 10);
                Check($"H độ dài {20 * n}", length, e.FirstSeconds);
#if !PORTABLE
                if (n == 1)
                {
                    var prompt = new RestView(() => { }, () => { });
                    prompt.Paint(e);
                    prompt.Shot(Path.Combine(dir, "Notice.png"));
                }
#endif
                if (n == 3)
                {
                    e.Later();
                    Go(300);
                    Phase("H hoãn vừa", -1, 10);
                    Check("H giữ nghỉ vừa", 300, e.FirstSeconds);
                }
                Go(10);
                Phase($"H nghỉ mốc {20 * n}", 0, length);
                Go(length / 3);
#if !PORTABLE
                if (n == 1 || n == 3 || n == 6)
                {
                    var shot = new RestView(() => { }, () => { });
                    shot.Paint(e);
                    shot.Shot(Path.Combine(dir, $"Rest-{n}.png"));
                }
#endif
                Go(length - length / 3);
                Phase($"H tiếp tục mốc {20 * n}", 3, 1200);
            }
            Total("H tính giờ hoãn, không thêm phiên", 7500000, 6, 7);
            e.Rest(true);
            Go(10);
            Phase("H trưa", 0, 1500);
            Go(1500);
            Phase("H hết nghỉ trưa", 3, 1200);
            e = Standard();
            e.Mode(false);
            e.Restart();
            Go(1240);
            Phase("H chờ", 4, 0);
            e.Enter();
            Go(1240);
            Reopen();
            e.Enter();
            Go(1210);
            Phase("H nhớ lịch vừa khi mở lại", 0, 300);
            e = Standard();
            e.Save(new(10, 22, 8, 30, 4, 60, 12, 7));
            Reopen();
            Check("H cấu hình tùy chỉnh", new Dur(10, 22, 8, 30, 4, 60, 12, 7), e.Settings);
            e.Restart();
            Go(600);
            Phase("H báo tùy chỉnh", -1, 7);
            Go(7 + 22);
            Phase("H nhắm mắt nằm trong tổng", 1, 8);
            Go(8);
            Phase("H kết thúc đúng tổng", 3, 600);
            e.Fold();
            Check("H cấm thu gọn phiên làm việc", false, e.Folded);
            e.Rest(true);
            Go(7);
            e.Fold();
            Go(3);
            Check("H thu gọn vẫn đếm", (true, 1497), (e.Folded, e.Seconds));
            e.Rest();
            Check("H mở lại giữ thời gian", (false, 1497), (e.Folded, e.Seconds));
            e = Standard();
            e.Db.Save("upgrade-session.json", new
            {
                at = wall,
                remaining = 412000
            });
            Reopen();
            Phase("H tiếp tục sau nâng cấp", 3, 412);
            Check("H chỉ phục hồi một lần", false, e.Db.Has("upgrade-session.json"));
            e = Standard();
            e.Tick();
#if !PORTABLE
            wake.Paint(e);
            wake.Shot(Path.Combine(dir, "Welcome.png"));
            var demo = Fresh();
            demo.SetOptions(new(Placement: ReminderPlacement.TopRight));
            demo.Tick();
            var strip = new ReminderStrip(demo, action => action());
            strip.Paint();
            strip.Shot(Path.Combine(dir, "CornerWelcome.png"));
            Check("Lời chào không chặn nhấp chuột", (true, false), (strip.IsGreeting, strip.IsHitTestVisible));
            demo.Restart();
            demo.Rest();
            demo.Begin();
            strip = new ReminderStrip(demo, action => action());
            strip.Paint();
            strip.Shot(Path.Combine(dir, "CornerBreak.png"));
            Check("Thanh nhỏ không tự kích hoạt", false, strip.ShowActivated);
            var breakTime = demo.Deadline;
            demo.SetOptions(demo.Options with { Placement = ReminderPlacement.BottomLeft });
            strip.Paint();
            Check("Đổi góc không đặt lại giờ nghỉ", breakTime, demo.Deadline);
            var collapse = strip.Surface.Children.OfType<System.Windows.Controls.Button>()
                .Single(b => b.Content?.ToString() == "Thu gọn");
            collapse.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Button.ClickEvent));
            Check("Thu gọn giữ thời hạn", (true, breakTime), (demo.Folded, demo.Deadline));
            edit.LoadValues(Dur.Standard);
            edit.Shot(Path.Combine(dir, "Settings.png"));
            edit.fields[0].Text = "121";
            edit.Commit();
            Check("G form sai", true, edit.error.Text.Length > 0);
            edit.fields[0].Text = "10";
            edit.Commit();
            Phase("G form lưu", 3, 600);
#endif
            e = Standard();
            e.Restart();
            e.Editing = false;
            var comfort = e.Options;
            Check("I mặc định", (Light.Auto, true, true), (comfort.Theme, comfort.Blink, comfort.Quiet));
            foreach (var (hour, value) in new[] { (0, 1d), (6, 1d), (7, .5), (8, 0d), (12, 0d), (17, 0d), (18, .5), (19, 1d), (23, 1d) })
                Check($"I pha màu lúc {hour} giờ", value, comfort.NightAt(hour));
            Check("I cố định ngày", 0d, new Comfort(Light.Day).NightAt(0));
            Check("I cố định đêm", 1d, new Comfort(Light.Night).NightAt(12));
            Go(599);
            Check("I trước nửa phiên", false, e.BlinkHint);
            Go(1);
            Check("I nhắc giữa phiên", "Chớp mắt nhẹ", e.BadgeText);
            e.Label = false;
            Check("I ẩn nhãn", false, e.BlinkHint);
            e.Label = true;
            e.Toggle();
            Check("I không nhắc khi dừng", false, e.BlinkHint);
            e.Toggle();
            Go(7);
            Check("I nhắc kết thúc", false, e.BlinkHint);
            Check("I lưu thiết lập", true, e.SetOptions(new(Light.Night, false, false)));
            Check("I không đổi bộ đếm", 593, e.Seconds);
            Check("I không chốt phiên", (607000L, 1), (e.J.Today(e.Now, e.Utc).Ms, e.J.Rows.Count));
#if !PORTABLE
            var summary = new ActivitySheet(() => { }, () => { });
            summary.Paint(e);
            summary.Shot(Path.Combine(dir, "Activity.png"));
            var glance = new Glance(() => { }, () => { }, _ => { }, () => { });
            glance.Paint(e);
            glance.Shot(Path.Combine(dir, "Quick.png"));
#endif
            e.Flush();
            Reopen();
            Check("I nhớ thiết lập", new Comfort(Light.Night, false, false), e.Options);
            e.Restart();
            Go(600);
            Check("I đã tắt nhắc", false, e.BlinkHint);
            e.Rest();
            e.Begin();
            e.Begin();
            Phase("I bắt đầu nghỉ không lặp", 0, 30);
            Go(6);
#if !PORTABLE
            var night = new RestView(() => { }, () => { });
            night.Paint(e);
            Check("I hiện thời gian", true, night.CountdownVisible);
            night.Shot(Path.Combine(dir, "NightClock.png"));
            e.SetOptions(new(Light.Night));
            var calm = new RestView(() => { }, () => { });
            calm.Paint(e);
            calm.Shot(Path.Combine(dir, "Night.png"));
            Check("I ẩn bộ đếm khi nghỉ", false, calm.CountdownVisible);
            Check("I ẩn bộ đếm trên nhãn", "Nghỉ ngắn", e.BadgeText);
            var reveal = calm.Surface.Children.OfType<System.Windows.Controls.Button>().First(b => b.Content?.ToString() == "Hiện đồng hồ");
            reveal.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Button.ClickEvent));
            Check("I hiện lại tạm thời", true, calm.CountdownVisible);
            Check("I không thay đổi cài đặt", true, e.Options.Quiet);
#endif
            Go(24);
            Phase("I kết thúc dù ẩn đồng hồ", 3, 1200);
            e.Mode(false);
            e.Rest();
            Go(40);
            e.Fold();
            Go(10);
            Check("I thu gọn chờ", (true, 4), (e.Folded, e.Phase));
            e.Enter();
            Phase("I tiếp tục từ khay", 3, 1200);
#if !PORTABLE
            foreach (int index in new[] { 1, 2 })
            {
                var panel = new Preferences(d => e.Save(d), o => e.SetOptions(o));
                panel.Apply(e.Options);
                panel.Page(index);
                panel.Shot(Path.Combine(dir, index == 1 ? "Appearance.png" : "Care.png"));
            }
            var preset = new Preferences(d => e.Save(d));
            preset.LoadValues(new());
            var action = preset.Surface.Children.OfType<System.Windows.Controls.Canvas>()
                .SelectMany(p => p.Children.OfType<System.Windows.Controls.Button>()).First(b => b.Content?.ToString() == "20–20–20");
            Go(5);
            action.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Button.ClickEvent));
            Check("I chọn lịch chưa lưu", (1195, 30), (e.Seconds, e.Settings.far));
            preset.Commit();
            Check("I lưu lịch 20–20–20", (20, 20, 0), (e.Settings.work, e.Settings.far, e.Settings.closed));
            e.Test(false);
            Go(5);
            Phase("I báo trước theo lịch", -1, 10);
            Go(10);
            Phase("I nghỉ đúng 20 giây", 0, 20);
            e.SetOptions(new(Light.Plain));
            var plain = new RestView(() => { }, () => { });
            plain.Paint(e);
            plain.Shot(Path.Combine(dir, "Plain.png"));
            double Lum(string hex)
            {
                var color = ((System.Windows.Media.SolidColorBrush)Sheet.ColorOf(hex)).Color;
                double L(double c) => c < .04045 ? c / 12.92 : Math.Pow((c + .055) / 1.055, 2.4);
                return .2126 * L(color.R / 255d) + .7152 * L(color.G / 255d) + .0722 * L(color.B / 255d);
            }
            foreach (var (fg, bg) in new[] { ("FAF7EE", "122528"), ("B9CFCC", "122528"), ("BDEBD8", "102326"), ("BDEBD8", "0A302C"), ("FAF7EE", "345557") })
            {
                double ratio = (Lum(fg) + .05) / (Lum(bg) + .05);
                Check($"I tương phản #{fg}/#{bg} = {ratio:F2} ≥ 4,5", true, ratio >= 4.5);
            }
#endif
            var cues = new List<Cue>();
            void Listen()
            {
                cues.Clear();
                e.Notify += cue => cues.Add(cue);
            }
            e = Standard();
            Listen();
            e.Mode(false);
            e.Restart();
            Go(1200);
            Go(10);
            e.Fold();
            Go(29);
            Check("J yên lặng trước khi nghỉ xong", 0, cues.Count);
            Go(1);
            Go(20);
            e.Tick();
            Check("J chuông một lần khi thu gọn và chờ", "Finish", string.Join(",", cues));
            e.Enter();
            Go(1);
            Check("J không lặp sau Enter", 1, cues.Count);
            e = Standard();
            Listen();
            e.Rest();
            e.Begin();
            Go(30);
            Check("J chuông tự động", 1, cues.Count);
            e = Standard();
            Listen();
            e.SetOptions(new(StartTone: true));
            e.Save(new(1, 7, 13, 60, 5, 120, 15, 10));
            e.Rest();
            e.Begin();
            Go(7);
            e.Toggle();
            Go(36);
            Check("J không báo lúc pause", "Start", string.Join(",", cues));
            e.Toggle();
            Go(13);
            Check("J gộp 2 giai đoạn thành 1 âm kết thúc", "Start,Finish", string.Join(",", cues));
            e = Standard();
            Listen();
            e.SetOptions(new(Sound: false, StartTone: true));
            e.Test(true);
            Go(90);
            Check("J tắt âm báo", 0, cues.Count);
            e = Standard();
            Listen();
            e.Rest();
            e.Begin();
            Go(29);
            e.Event("close");
            Go(20);
            Check("J không phát khi gập", 0, cues.Count);
            e.Event("open");
            Jump(150);
            e.Event("close");
            Jump(400);
            Check("J mở dội rồi đóng", false, e.Ready);
            e.Event("sleep");
            Go(1);
            e.Event("resume-auto");
            e.Event("open");
            Go(16);
            Check("J máy thức nền chưa có màn hình", false, e.Ready);
            e.Event("lock");
            e.Event("on");
            Go(12);
            Check("J vẫn khóa", false, e.Ready);
            e.Event("unlock");
            Jump(1);
            Phase("J xác nhận mở sau mở khóa", -3, 3);
            e.Event("resume-user");
            Go(1);
            Phase("J không nhắc lặp khi resume-user", -3, 2);
            e = Standard();
            e.Restart();
            Go(82);
            e.Event("close");
            e.Event("sleep");
            Go(20);
            e.Event("resume-auto");
            e.Event("on");
            Jump(11999, true);
            Phase("J không coi sáng là mở nắp", -2, 0);
            Jump(1, true);
            Phase("J màn tích hợp sau 12 giây", -3, 3);
            e = Standard();
            e.Restart();
            Go(9);
            e.Event("sleep");
            Go(1);
            e.Event("resume-auto");
            e.Event("close");
            e.Event("on");
            Jump(18000, true);
            Phase("J tín hiệu đóng mới chặn dự phòng", -2, 0);
            e.Event("open");
            Jump(200);
            Phase("J một sự kiện mở ổn định", -3, 3);
            e = Standard();
            e.Restart();
            Go(9);
            e.Event("resume-auto");
            Go(6);
            Phase("J thiếu sự kiện sleep", -2, 0);
            e.Event("resume-user");
            Go(1);
            Phase("J xác nhận thức thật", -3, 3);
            e = Standard();
            e.Db.Save("upgrade-session.json", new
            {
                at = wall - 2000,
                remaining = 320000,
                phase = 0,
                kind = 2
            });
            Reopen();
            Phase("J chuyển nghỉ dài qua cài đặt", 0, 318);
            Listen();
            Go(318);
            Check("J giữ chuông sau chuyển phiên", 1, cues.Count);
            e = Standard();
            e.Db.Save("comfort.json", new
            {
                Theme = 0,
                Quiet = true,
                Blink = true
            });
            Reopen();
            Check("J nâng cấp thiết lập cũ", (true, 60), (e.Options.Sound, e.Options.Level));
            Check("J mức âm lượng sai", false, e.SetOptions(new(Level: 101)));
            Check("J màu khi thiếu kết quả", 0d, new Comfort().Blend(12, null));
            Check("J dịu thêm khi độ sáng thấp", true, new Comfort().Blend(12, 10) > .50);
            Check("J màu đêm không sáng hơn", 1d, new Comfort().Blend(23, 5));
            Check("J tắt thích ứng", 0d, new Comfort(Adaptive: false).Blend(12, 5));
            foreach (var melody in Enum.GetValues<Melody>())
            {
                var wave = Chime.Render(melody, 60, Cue.Finish);
                File.WriteAllBytes(Path.Combine(dir, melody + ".wav"), wave);
                Check($"J WAV {melody}", wave.Length - 44, BitConverter.ToInt32(wave, 40));
                int Peak(byte[] samples) => Enumerable.Range(22, samples.Length / 2 - 22).Max(j => Math.Abs((int)BitConverter.ToInt16(samples, 2 * j)));
                var peak = Peak(wave);
                Check($"J âm lượng {melody}", true, peak > 100 && peak < Peak(Chime.Render(melody, 100, Cue.Finish)) && peak > Peak(Chime.Render(melody, 10, Cue.Finish)));
            }
#if !PORTABLE
            e.Event("open");
            foreach (int index in new[] { 3, 4 })
            {
                var panel = new Preferences(d => e.Save(d), o => e.SetOptions(o));
                panel.Apply(e.Options);
                panel.Page(index);
                panel.UpdateSensors(e, false, true);
                panel.Shot(Path.Combine(dir, index == 3 ? "Sound.png" : "Smart.png"));
            }
            foreach (double dpi in new[] { 1, 1.25, 1.5, 2 })
            {
                var k = Placement.Scale(1366 / dpi, 768 / dpi);
                Check($"G 1366×768 {dpi * 100}% vừa vùng", true, (920 * k + 32) * dpi <= 1366.001 && (600 * k + 32) * dpi <= 768.001);
                rest.Shot(Path.Combine(dir, $"Wait-{dpi * 100}.png"), dpi);
            }
#endif
        }
        catch (Exception ex) { failed++; report.Add("FAIL " + ex); }
        report.Add($"\n{report.Count(x => x.EndsWith("PASS |"))} PASS, {failed} FAIL.");
        File.WriteAllLines(Path.Combine(dir, "Tests.md"), report);
#if !PORTABLE
        Program.Quitting = true;
        app.Shutdown();
#endif
        Directory.Delete(root, true);
        return failed == 0 ? 0 : 1;
    }
}

