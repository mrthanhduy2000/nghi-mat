using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

// One drawing, with no control tree to rebuild on each timer tick.
sealed class SessionRail : FrameworkElement
{
    (int count, int current, double fraction) state;
    public void Paint(Engine e)
    {
        var next = (e.SessionCount, e.SessionNumber, e.SessionFraction);
        if (next == state) return;
        state = next;
        InvalidateVisual();
    }
    protected override void OnRender(DrawingContext dc)
    {
        var (count, current, fraction) = state;
        if (count < 1) return;
        if (count > 12)
        {
            fraction = (current - 1 + fraction) / count;
            current = count = 1;
        }
        const double gap = 6;
        double width = (ActualWidth + gap) / count - gap;
        if (width <= 0) return;
        var track = Sheet.HC ? Sheet.Deep : Sheet.ColorOf("425C63");
        var outline = new Pen(Sheet.Sky, 1.2);
        outline.Freeze();
        for (int i = 1; i <= count; i++)
        {
            double x = (width + gap) * (i - 1);
            bool active = i == current;
            var rect = new Rect(x + 1, active ? 2 : 4, width - 2, active ? 8 : 4);
            dc.DrawRoundedRectangle(i < current ? Sheet.Mint : track, Sheet.HC || active ? outline : null, rect, 3, 3);
            if (active && fraction > 0)
                dc.DrawRoundedRectangle(Sheet.Sky, null, new Rect(x + 2, 3, (width - 4) * fraction, 6), 2, 2);
        }
    }
}

sealed class Glance : Sheet
{
    readonly TextBlock timer, upcoming, total, note, mode, session;
    readonly Vista scene;
    readonly Button main, pause, bell, details;
    readonly SessionRail rail;
    const string BellOff = "M3,3 L21,21 M5,9 Q5,15 3,18 H17 M8,5 A6,6 0 0 1 18,9 L19,14 M10,21 Q12,24 14,21";
    Comfort? lastSound;
    public Glance(Action primary, Action toggle, Action<int> settings, Action history) : base(422, 502, false, false, true)
    {
        scene = Put(new Vista(w, 249, clockFace: true), 0, 0, w, 249);
        Mark(24, 18);
        bell = IconButton(Bell, "Cài đặt âm báo", 312, 14, () => { Hide(); settings(3); });
        IconButton(Back, "Đóng", 360, 14, Hide);
        session = Text("", 173, 18, 126, 32, 15, Muted, true);
        session.HorizontalAlignment = HorizontalAlignment.Center;
        mode = Line(65, 28, 16, "", Mint);
        mode.FontWeight = FontWeights.SemiBold;
        timer = Line(88, 88, 68, "", Ink);
        upcoming = Line(176, 29, 16, "", Ink);
        rail = Put(new SessionRail(), 25, 218, 372, 12);
        main = ButtonAt("Nghỉ ngay", 22, 264, 206, 50, () => { Hide(); primary(); }, true);
        pause = ButtonAt("Tạm dừng", 240, 264, 160, 50, () => { Hide(); toggle(); });
        details = ButtonAt("", 15, 329, 392, 73, () => { Hide(); history(); }, false, true);
        var row = new Grid { Width = 368 };
        var values = new StackPanel();
        total = new TextBlock { FontSize = 16, FontWeight = FontWeights.SemiBold };
        System.Windows.Documents.Typography.SetNumeralAlignment(total, FontNumeralAlignment.Tabular);
        note = new TextBlock { FontSize = 15, FontWeight = FontWeights.Normal, Margin = new(0,4,0,0),
            Width = 343, HorizontalAlignment = HorizontalAlignment.Left, TextTrimming = TextTrimming.CharacterEllipsis };
        values.Children.Add(total);
        values.Children.Add(note);
        row.Children.Add(values);
        var arrow = Symbol("M8,5 L15,12 L8,19", Mint, 15);
        arrow.HorizontalAlignment = HorizontalAlignment.Right;
        row.Children.Add(arrow);
        details.Content = row;
        Box(24, 413, 374, 1, 0, "354E55");
        Quick(15, Clock, "Lịch nghỉ", 0);
        Quick(114, Sun, "Hiển thị", 1);
        Quick(213, Eye, "Chăm mắt", 2);
        Quick(312, Tray, "Thích ứng", 4);
        void Quick(int x, string path, string label, int page)
        {
            var button = ButtonAt("", x, 423, 95, 68, () => { Hide(); settings(page); }, false, true);
            var panel = new StackPanel();
            panel.Children.Add(Symbol(path, page is 1 or 4 ? Sky : Mint, 21));
            panel.Children.Add(new TextBlock { Text = label, FontSize = 14, Margin = new(0, 6, 0, 0) });
            button.Content = panel;
            AccessibleName(button, label);
        }
        KeyDown += (_, a) => { if (a.Key == Key.Escape) Hide(); };
        Deactivated += (_, _) => { if (IsVisible) Hide(); };
        KeyboardNavigation.SetTabNavigation(Surface, KeyboardNavigationMode.Cycle);
    }
    public void Paint(Engine e)
    {
        scene.Apply(e.Options, DateTimeOffset.FromUnixTimeMilliseconds(e.Utc).LocalDateTime);
        bool wait = e.Phase == 4;
        if (lastSound != e.Options)
        {
            string sound = e.Options.Sound ? $"Âm báo · {Chime.Title(e.Options.Tone)} · {e.Options.Level}%" : "Âm báo đang tắt";
            if (lastSound?.Sound != e.Options.Sound)
                bell.Content = Symbol(e.Options.Sound ? Bell : BellOff, Ink, 18);
            lastSound = e.Options;
            bell.ToolTip = sound;
            AccessibleName(bell, "Cài đặt · " + sound);
        }
        mode.Foreground = e.Paused || e.Snooze || e.Phase == -1 ? Sand : e.Phase == 5 ? Sky : Mint;
        mode.Text = e.ClockHeading;
        session.Text = e.Testing ? "Chạy thử" : "Phiên " + e.SessionLabel;
        timer.Text = wait ? "Sẵn sàng" : e.Time;
        timer.FontSize = wait ? 46 : 68;
        var hint = e.ClockHint;
        if ((string?)timer.ToolTip != hint)
        {
            timer.ToolTip = hint;
            System.Windows.Automation.AutomationProperties.SetHelpText(timer, hint ?? "");
        }
        upcoming.Text = wait ? $"Phiên mới   ·   {e.Settings.work} phút" :
            e.Phase is 0 or 1 && !e.Paused ? (e.GuidedBlink ? "Chớp mắt nhẹ" : e.Phase == 1 ? "Nhắm mắt nhẹ" :
                e.Kind == RestKind.Short ? "Nhìn ra xa" : "Rời màn hình") + "   ·   " + e.LengthText :
            e.Paused && e.Snooze ? "Đang hoãn   ·   " + e.NextReminder : e.NextReminder;
        rail.Visibility = ShowIf(!e.Testing);
        rail.Paint(e);
        pause.IsEnabled = e.Ready && !e.Testing;
        main.IsEnabled = e.Ready && (e.Panel || !e.Testing && !wait);
        main.Content = wait ? "Bắt đầu phiên mới" : e.Phase == -1 ? "Bắt đầu nghỉ" :
            e.Panel ? "Hiện cửa sổ nghỉ" : e.Paused && e.Phase is 0 or 1 or 5 ? "Tiếp tục nghỉ" : "Nghỉ ngay";
        pause.Content = e.Paused ? "Tiếp tục" : "Tạm dừng";
        var today = e.J.Today(e.Now, e.Utc);
        total.Text = $"Hôm nay    {Journal.Hms(today.Ms)}   ·   {today.Count} phiên đủ";
        bool warning = e.Db.Error.Length > 0 || e.J.Warning.Length > 0;
        if (!HC) note.Foreground = warning ? Sand : Muted;
        note.Text = warning ? "Mở Kiểm tra nhận diện để xem lỗi" :
            e.LastReset != "" && e.SessionNumber == 1 && !e.Testing ? "Đã về phiên đầu · " + e.LastReset :
            e.Settings.Profile + (e.Auto ? "   ·   Tự bắt đầu sau nghỉ" : "   ·   Bắt đầu thủ công");
        details.ToolTip = warning ? e.Db.Error + " " + e.J.Warning : "Xem lịch sử · " + note.Text;
        AccessibleName(details, "Xem lịch sử · " + total.Text + " · " + note.Text);
    }
}
