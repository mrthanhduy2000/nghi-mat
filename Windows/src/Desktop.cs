using F = System.Windows.Forms;
using D = System.Drawing;
using System.Windows.Threading;
using System.Windows.Controls;
class Desktop : IDisposable
{
    readonly Application app;
    readonly Engine e;
    readonly F.NotifyIcon tray = new();
    readonly F.ContextMenuStrip menu = new();
    RestView? rest;
    ReminderStrip? strip;
    Glance? glance;
    Welcome? wake;
    sealed class CounterBadge : Sheet
    {
        internal readonly TextBlock Time;
        internal CounterBadge() : base(194, 31, true, true) => Time = Line(0, 31, 15, "", Mint);
    }
    CounterBadge? badge;
    Preferences? prefs;
    ActivitySheet? activity;
    readonly Action<int> openSettings;
    readonly Power power;
    readonly DispatcherTimer pulse = new(), boundary = new();
    readonly F.ToolStripMenuItem detail, today, pause, timed, lunch, show, later, resetOnLock, restart, durations, auto, manual, hint, label, sound;
    long sessionEvent;
    bool started;
    (int session, int count, bool testing, int phase, bool paused, bool countable, bool snooze, long deadline, long remaining)? state;
    long? scheduledDeadline;
    public static long Utc => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
    public static long Now => Environment.TickCount64;
    static D.Icon Eye()
    {
        using var stream = Application.GetResourceStream(new Uri("pack://application:,,,/NghiMat.ico")).Stream;
        using var icon = new D.Icon(stream, F.SystemInformation.SmallIconSize);
        return (D.Icon)icon.Clone();
    }
    public Desktop(Application a, Store db)
    {
        app = a;
        e = new(db, Now, Utc, Power.Session());
        e.Notify += PlayCue;
        void Configure(int page)
        {
            if (prefs == null)
            {
                prefs = new(d => { Stamp(); bool ok = e.Save(d); Refresh(); return ok; }, options => { bool ok = e.SetOptions(options); if (ok && !options.Sound) Chime.Stop(); Refresh(); return ok; });
                prefs.Probe = Recheck;
                prefs.CanPlay = () => e.Ready;
                prefs.IsVisibleChanged += (_, change) => e.Editing = (bool)change.NewValue;
                prefs.RetireOnHide(() => prefs = null);
            }
            if (e.Phase == -2)
                e.Skip = true;
            if (e.Phase == -3)
            {
                e.HideWake = true;
                wake?.Hide();
                strip?.Hide();
            }
            prefs.Open(e.Settings, e.Options, page);
        }
        openSettings = Configure;
        void ViewHistory()
        {
            try
            {
                if (activity == null)
                {
                    activity = new ActivitySheet(() => Run(() => Open("Lich-su-lam-viec.txt", e.J.Report(e.Now,e.Utc))),
                        () => Run(ViewHistory));
                    activity.RetireOnHide(() => activity = null);
                }
                activity.Paint(e);
                activity.Present(true);
            }
            catch (InvalidDataException ex) { MessageBox.Show(ex.Message,"Nghỉ Mắt"); }
        }
        Glance CreateGlance() => new(() => Run(() =>
        {
            if (e.Panel && e.Phase == 4)
                e.Enter();
            else if (e.Panel && e.Phase == -1)
                e.Begin();
            else
            {
                e.Rest();
                if (e.Panel && rest?.IsVisible == true)
                    rest.Present(true);
            }
        }), () => Run(e.Toggle), Configure, () => Run(ViewHistory));
        F.ToolStripMenuItem Item(string text, Action? action = null)
        {
            F.ToolStripMenuItem item = new(text)
            {
                Enabled = action != null
            };
            if (action != null)
                item.Click += (_, _) => app.Dispatcher.InvokeAsync(() => Run(action));
            item.Padding = new F.Padding(5, 5, 8, 5);
            menu.Items.Add(item);
            return item;
        }
        void Sep() => menu.Items.Add(new F.ToolStripSeparator());
        if (!Sheet.HC)
            menu.Renderer = new NghiMenu();
        menu.BackColor = Sheet.HC ? D.SystemColors.Menu : D.Color.FromArgb(16, 35, 40);
        menu.ForeColor = Sheet.HC ? D.SystemColors.MenuText : D.Color.FromArgb(247, 250, 247);
        menu.Font = new D.Font("Segoe UI", 10);
        menu.ShowImageMargin = false;
        menu.ShowCheckMargin = true;
        detail = Item("Khởi động…");
        today = Item("Hôm nay: 00:00:00");
        Item("Thống kê 7 ngày, 30 ngày và 12 tháng…", ViewHistory);
        Item("Mở lịch sử làm việc…", () => Open("Lich-su-lam-viec.txt", e.J.Report(e.Now, e.Utc)));
        Item("Xuất tổng kết theo ngày (CSV)…", () =>
        {
            try { Open("Tong-ket-nghi-mat-theo-ngay.csv", e.J.Csv(e.Now)); }
            catch (InvalidDataException ex) { MessageBox.Show(ex.Message, "Không thể xuất CSV"); }
        });
        Item("Xuất lịch sử sang Mac hoặc Windows…", () => Exchange(false));
        Item("Nhập lịch sử từ JSON…", () => Exchange(true));
        Sep();
        pause = Item("Tạm dừng", e.Toggle);
        timed = Item("Hẹn giờ tạm dừng");
        timed.Enabled = true;
        foreach (int minutes in new[] {15,30,60})
        {
            var choice = new F.ToolStripMenuItem($"{minutes} phút");
            choice.Click += (_, _) => app.Dispatcher.InvokeAsync(() => Run(() => e.PauseFor(minutes)));
            timed.DropDownItems.Add(choice);
        }
        show = Item("Nghỉ ngay", () => { e.Rest(); if (e.Panel && rest?.IsVisible == true) rest.Present(true); });
        lunch = Item("Nghỉ trưa 25 phút", () => e.Rest(true));
        later = Item("Hoãn 5 phút", e.Later);
        restart = Item("", () => e.Restart());
        durations = Item("Lịch nghỉ…", () => Configure(0));
        Item("Hiển thị…", () => Configure(1));
        Item("Âm báo…", () => Configure(3));
        sound = Item("Chuông khi hết giờ nghỉ", () =>
        {
            if (e.SetOptions(e.Options with
            {
                Sound = !e.Options.Sound
            }))
            {
                if (!e.Options.Sound)
                    Chime.Stop();
                prefs?.Apply(e.Options);
            }
        });
        Item("Thích ứng và nắp máy…", () => Configure(4));
        Item("Chăm sóc mắt…", () => Configure(2));
        Sep();
        Item("Phiên mới sau khi nghỉ");
        auto = Item("Tự bắt đầu phiên mới", () => e.Mode(true));
        manual = Item("Bắt đầu phiên mới thủ công", () => e.Mode(false));
        Sep();
        label = Item("Hiện nhãn đếm giờ", () => { e.Label = !e.Label; e.Db.Save("label.txt", e.Label ? "on" : "off"); });
        hint = Item("Báo thời lượng phiên trong 3 giây khi mở máy", e.Wake);
        resetOnLock = Item("Về phiên đầu khi khóa màn hình", e.ToggleResetOnLock);
        Item("Kiểm tra nhận diện…", () => Open("Kiem-tra-nhan-dien.txt", Diagnostics()));
        Sep();
        Item("Thoát Nghỉ Mắt", () => { Shutdown(); app.Shutdown(); });
        tray.Icon = Eye();
        tray.ContextMenuStrip = menu;
        menu.Opening += (_, _) => RefreshMenu();
        tray.MouseClick += (_, b) =>
        {
            if (b.Button != F.MouseButtons.Left) return;
            app.Dispatcher.InvokeAsync(() =>
            {
                if (!e.Ready || Program.Quitting) return;
                if (glance == null)
                {
                    glance = CreateGlance();
                    glance.RetireOnHide(() => glance = null);
                }
                glance.Paint(e);
                glance.Present(true);
            });
        };
        tray.Visible = true;
        power = new(ev => app.Dispatcher.InvokeAsync(() => OnSignal(ev), DispatcherPriority.Send), e);
        pulse.Interval = TimeSpan.FromSeconds(1);
        pulse.Tick += (_, _) => Tick();
        pulse.Start();
        boundary.Tick += (_, _) => { boundary.Stop(); scheduledDeadline = null; Tick(); };
        app.SessionEnding += (_, _) => Shutdown();
        app.Exit += (_, _) => Shutdown();
        Refresh();
    }
    void Exchange(bool import)
    {
        try
        {
            const string filter = "Nghỉ Mắt · JSON|*.json";
            if (import)
            {
                var dialog = new Microsoft.Win32.OpenFileDialog { Filter = filter, Multiselect = false };
                if (dialog.ShowDialog() != true) return;
                if (new FileInfo(dialog.FileName).Length > 64L * 1024 * 1024)
                    throw new InvalidDataException("Tệp lớn hơn 64 MB.");
                if (MessageBox.Show("Gộp vào lịch sử hiện tại? Những khoảng bị trùng sẽ được bỏ qua.",
                    "Nhập lịch sử", MessageBoxButton.YesNo) != MessageBoxResult.Yes) return;
                var result = e.J.ImportJson(File.ReadAllText(dialog.FileName));
                MessageBox.Show($"Đã thêm {result.added} đoạn, bỏ qua {result.skipped} đoạn trùng.", "Nghỉ Mắt");
            }
            else
            {
                var dialog = new Microsoft.Win32.SaveFileDialog { Filter = filter, AddExtension = true,
                    FileName = FormattableString.Invariant($"NghiMat-{DateTime.Now:yyyy-MM-dd}.json") };
                if (dialog.ShowDialog() != true) return;
                if (Path.GetFullPath(dialog.FileName).StartsWith(Path.TrimEndingDirectorySeparator(Path.GetFullPath(e.Db.PathOf(""))) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                    throw new IOException("Vui lòng lưu ngoài thư mục dữ liệu đang dùng.");
                var destination = new Store(Path.GetDirectoryName(dialog.FileName)!);
                if (!destination.Save(Path.GetFileName(dialog.FileName), e.J.ExportJson(Now), true))
                    throw new IOException(destination.Error);
                MessageBox.Show("Đã xuất thời gian làm việc đến hiện tại và thống kê theo ngày.", "Nghỉ Mắt");
            }
        }
        catch (Exception ex) { MessageBox.Show(ex.Message, "Chưa hoàn tất chuyển lịch sử"); }
    }
    void Open(string name, string content)
    {
        var path = e.Db.PathOf(name);
        if (!e.Db.Save(name, content))
        {
            MessageBox.Show("Vui lòng kiểm tra dung lượng trống rồi thử lại.", "Không lưu được báo cáo");
            return;
        }
        try
        {
            Process.Start(new ProcessStartInfo(path) { UseShellExecute = true });
        }
        catch { MessageBox.Show(path, "Đã lưu báo cáo nhưng không mở được"); }
    }
    async void PlayCue(Cue cue)
    {
        if (!e.Ready || Program.Quitting)
            return;
        bool result = await Chime.Play(e.Options, cue);
        if (!Program.Quitting)
            e.Trace(result ? "audio-ok" : "audio-interrupted", cue == Cue.Finish ? "Kết thúc nghỉ" : "Bắt đầu nghỉ");
    }
    void Recheck()
    {
        power.RecheckSoon(Now);
        Backlight.Check(Now, true);
    }
    void OnSignal(string signal)
    {
        if (Program.Quitting)
            return;
        if (signal == "layout")
        {
            foreach (var win in new Sheet?[] { badge, rest, wake, strip, prefs, glance, activity })
                if (win?.IsVisible == true)
                    win.Position(true);
            return;
        }
        Stamp();
        if (signal is "lock" or "unlock" or "away" or "back")
            sessionEvent = e.Now;
        bool redisplay = signal == "on" && (e.Dark || e.AwaitDisplay);
        bool lidChange = (signal == "close" && e.Closed != true) || (signal == "open" && e.Closed == true && !e.VerifyingLid);
        e.Event(signal);
        if (redisplay || lidChange || signal is "resume-auto" or "resume-user" or "unlock" or "back")
            power.RecheckSoon(Now);
        if (!e.Ready)
        {
            activity?.Hide();
            Chime.Stop();
        }
        Refresh();
    }
    void Stamp() => e.Stamp(Now, Utc);
    void Run(Action action)
    {
        Stamp();
        action();
        Refresh();
    }
    void Tick()
    {
        if (Program.Quitting)
            return;
        Stamp();
        if (e.Now - sessionEvent > 2000 && Power.Session() is var (locked, away))
        {
            if (locked != e.Locked)
                OnSignal(locked ? "lock" : "unlock");
            if (away != e.Disconnected)
                OnSignal(away ? "away" : "back");
        }
        power.Poll(e);
        bool sceneVisible = prefs != null || glance != null || wake != null || rest != null;
        if (e.Ready && (prefs?.ShowingSensors == true ||
            sceneVisible && e.Options.Adaptive && e.Options.Theme == Light.Auto && !Sheet.HC))
            Backlight.Check(Now, visible: true);
        e.Tick(e.NeedsFallback && Power.BuiltIn());
        Refresh();
        if (!started)
        {
            started = e.Db.Save("ready", new
            {
                ready = true,
                pid = Environment.ProcessId
            });
        }
    }
    void Refresh()
    {
        if (Program.Quitting)
            return;
        if (prefs?.IsVisible == true)
        {
            prefs.SyncTime(e.Options);
            if (prefs.ShowingSensors)
                prefs.UpdateSensors(e, Program.StartupEnabled, power.Registered);
        }
        bool greeting = e.Ready && !e.Paused && e.Phase == -3 && !e.Editing && !e.HideWake;
        bool small = e.Options.Placement != ReminderPlacement.Center;
        if (small && (greeting || e.Panel && !e.Folded))
        {
            if (strip != null && strip.IsGreeting != greeting) strip.Hide();
            if (strip == null)
            {
                strip = new(e, Run);
                strip.RetireOnHide(() => strip = null);
            }
            strip.Paint();
            strip.Present();
        }
        else strip?.Hide();
        if (!small && e.Panel && !e.Folded)
        {
            if (rest == null)
            {
                rest = new(() => Run(e.Later), () => Run(e.Enter), () => Run(e.Fold), () => Run(e.Begin));
                rest.RetireOnHide(() => rest = null);
            }
            rest.Paint(e);
            rest.Present();
        }
        else
            rest?.Hide();
        if (!small && greeting)
        {
            if (wake == null)
            {
                wake = new Welcome();
                wake.RetireOnHide(() => wake = null);
            }
            wake.Paint(e);
            wake.Present();
        }
        else
            wake?.Hide();
        // A dispatcher tick can arrive just before zero. Recheck the actual deadline.
        long? due = !e.Paused && e.Ready && e.Phase is not (-2 or 4) ? e.Deadline : null;
        if (scheduledDeadline != due)
        {
            boundary.Stop();
            scheduledDeadline = due;
            if (due.HasValue)
            {
                boundary.Interval = TimeSpan.FromMilliseconds(Math.Max(1, due.Value - Now));
                boundary.Start();
            }
        }
        if (glance?.IsVisible == true)
        {
            if (e.Ready)
                glance.Paint(e);
            else
                glance.Hide();
        }
        if (e.Label && e.Ready && strip == null)
        {
            if (badge == null)
            {
                badge = new CounterBadge();
                badge.RetireOnHide(() => badge = null);
            }
            var time = badge.Time;
            bool justEnded = e.CompletedAt >= 0 && Now - e.CompletedAt < 6000 && !e.Paused && e.Phase is 3 or 4;
            time.Text = $"{e.SessionLabel}   " + (justEnded ? "✓  Đã nghỉ xong" : e.BadgeText);
            time.Foreground = e.BlinkHint || e.Paused || e.Snooze ? Sheet.Sand : e.Phase == 5 ? Sheet.Sky : Sheet.Mint;
            badge.Present();
        }
        else
            badge?.Hide();
        if (menu.Visible) RefreshMenu();
        var tip = e.TrayHint;
        tray.Text = tip.Length > 63 ? tip[..63] : tip;
        var key = (e.SessionNumber, e.SessionCount, e.Testing, e.Phase, e.Paused, e.Countable, e.Snooze, e.Deadline, e.Remaining);
        if (state != key)
        {
            state = key;
            e.Checkpoint(true);
            e.Db.Save("status.txt", $"{DateTime.Now:G} — {e.SessionLabel} · {e.Badge} · {e.Message}");
        }
    }
    void RefreshMenu()
    {
        var t = e.J.Today(e.Now, e.Utc);
        var s = e.Settings;
        detail.Text = $"Phiên {e.SessionLabel}  ·  " + (e.Phase == 3 && !e.Paused ? $"{e.Time}  ·  {e.NextReminder}" : e.Status);
        today.Text = $"Hôm nay: {Journal.Hms(t.Ms)}  ·  {t.Count} phiên đủ";
        pause.Text = e.Paused ? (e.PauseUntil == null ? "Tiếp tục" : $"Tiếp tục ngay · {e.PauseLabel}") : "Tạm dừng";
        timed.Enabled = pause.Enabled = e.Ready && !e.Testing;
        show.Enabled = e.Ready && (e.Panel || !e.Testing && e.Phase != 4);
        show.Text = e.Panel ? "Hiện cửa sổ nghỉ" : e.Paused && e.Phase is 0 or 1 or 5 ? "Tiếp tục nghỉ" : "Nghỉ ngay";
        restart.Text = $"Đếm lại {s.work} phút";
        durations.Text = $"Lịch nghỉ…    {s.work}  /  {s.medium}  /  {s.longer} phút";
        lunch.Enabled = e.Ready && !e.Panel && !e.Testing && !e.Snooze && e.Phase is 3 or -3 or -2;
        later.Enabled = !e.Testing && e.Panel && e.Phase == -1;
        restart.Enabled = e.CanRestart;
        resetOnLock.Checked = e.ResetOnLock;
        durations.ToolTipText = s.Describe;
        auto.Checked = e.Auto;
        manual.Checked = !e.Auto;
        hint.Checked = e.Hint;
        sound.Checked = e.Options.Sound;
        label.Checked = e.Label;
    }
    string Diagnostics()
    {
        using var process = Process.GetCurrentProcess();
        const double mib = 1024 * 1024;
        Sheet? reminder = (Sheet?)strip ?? rest;
        return e.Diagnostics()
            + $"\r\nNghỉ Mắt 6.3.0 · {e.Options.Theme} · Ẩn số khi nghỉ: {e.Options.Quiet} · Nhắc chớp mắt: {e.Options.Blink}"
            + $"\r\nChuông: {e.Options.Sound} · {Chime.Title(e.Options.Tone)} {e.Options.Level}% · Độ sáng: {Backlight.Percent?.ToString() ?? "?"}% · Tự chạy: {Program.StartupEnabled}\r\n{e.LastLidSignal} · Đăng ký cảm biến: {power.Registered} · Chờ màn hình: {e.AwaitDisplay}"
            + $"\r\nVị trí thông báo · {Preferences.PlacementName(e.Options.Placement)}"
            + $"\r\nCửa sổ nghỉ: {reminder?.IsVisible == true} · {reminder?.ActualWidth ?? 0:0} × {reminder?.ActualHeight ?? 0:0} DIP"
            + $"\r\nBộ nhớ tiến trình · Working set {process.WorkingSet64 / mib:F1} MiB · Private bytes {process.PrivateMemorySize64 / mib:F1} MiB";
    }
    public string Command(string cmd)
    {
        if (cmd == "prepare-upgrade")
        {
            Stamp();
            return e.Checkpoint(true) && e.J.Flush() ? "READY_TO_UPDATE" : "SAVE_FAILED";
        }
        if (cmd == "quit")
        {
            Shutdown();
            app.Dispatcher.InvokeAsync(() => app.Shutdown(), DispatcherPriority.Background);
            return "OK";
        }
        if (cmd == "ready")
            return started ? "OK" : "...";
        if (cmd == "settings")
        {
            openSettings(0);
            return "OK";
        }
        if (cmd == "diagnose")
            return Diagnostics();
        if (cmd is "test" or "loop-test")
        {
            Run(() => e.Test(cmd == "loop-test"));
            return $"Đợi khoảng 5 giây để hiện lời nhắc. Sau {e.Cycle.notice} giây, lượt nghỉ tự bắt đầu.";
        }
        return $"{e.Db.Text("status.txt")}\r\n{e.SessionLabel} · {e.Badge} · {e.Status}\r\n{e.Lid}";
    }
    void Shutdown()
    {
        if (Program.Quitting)
            return;
        Program.Quitting = true;
        Chime.Stop();
        Stamp();
        e.Flush();
        boundary.Stop();
        pulse.Stop();
        tray.Visible = false;
        e.Db.Drop("ready");
    }
    public void Dispose()
    {
        Shutdown();
        power.Dispose();
        tray.Icon?.Dispose();
        tray.Dispose();
        menu.Dispose();
    }
}





class NghiMenu : F.ToolStripProfessionalRenderer
{
    public NghiMenu()
    {
        RoundedEdges = false;
    }
    protected override void OnRenderMenuItemBackground(F.ToolStripItemRenderEventArgs e)
    {
        if (!e.Item.Selected || !e.Item.Enabled)
            return;
        using var b = new D.SolidBrush(D.Color.FromArgb(45, 78, 80));
        e.Graphics.FillRectangle(b, 2, 0, e.Item.Width - 4, e.Item.Height);
    }
    protected override void OnRenderImageMargin(F.ToolStripRenderEventArgs e)
    {
    }
    protected override void OnRenderItemText(F.ToolStripItemTextRenderEventArgs e)
    {
        var c = e.Item.Enabled ? e.Item.ForeColor : D.Color.FromArgb(190, 221, 250);
        F.TextRenderer.DrawText(e.Graphics, e.Text, e.TextFont, e.TextRectangle, c, e.TextFormat);
    }
    protected override void OnRenderItemCheck(F.ToolStripItemImageRenderEventArgs e)
    {
        using var brush = new D.SolidBrush(D.Color.FromArgb(182, 231, 212));
        var r = e.ImageRectangle;
        e.Graphics.SmoothingMode = D.Drawing2D.SmoothingMode.AntiAlias;
        e.Graphics.FillEllipse(brush, r.Left + r.Width / 4, r.Top + r.Height / 4, r.Width / 2, r.Height / 2);
    }
    protected override void OnRenderSeparator(F.ToolStripSeparatorRenderEventArgs e)
    {
        using var pen = new D.Pen(D.Color.FromArgb(68, 100, 102));
        e.Graphics.DrawLine(pen, 9, e.Item.Height / 2, e.Item.Width - 9, e.Item.Height / 2);
    }
    protected override void OnRenderToolStripBorder(F.ToolStripRenderEventArgs e)
    {
        using var pen = new D.Pen(D.Color.FromArgb(68, 100, 102));
        e.Graphics.DrawRectangle(pen, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1);
    }
}
