using System.Windows.Input;
using System.Windows.Controls;

// The overview is a snapshot, refreshed on request rather than on every clock tick.
sealed class ActivitySheet : Sheet
{
    readonly TextBlock[,] cells = new TextBlock[3,8];
    readonly TextBlock[] dates = new TextBlock[7], durations = new TextBlock[7];
    readonly Border[] stems = new Border[7];
    readonly TextBlock subtitle;
    public ActivitySheet(Action report, Action refresh) : base(854, 618)
    {
        Title = "Nghỉ Mắt · Lịch sử";
        Mark(32, 21);
        IconButton(Back, "Đóng", 787, 19, Hide, true);
        Text("Lịch sử", 32, 65, 450, 60, 36, Ink, false, "Georgia");
        ButtonAt("Làm mới", 554, 75, 102, 41, refresh);
        ButtonAt("Xem từng đoạn", 665, 75, 155, 41, report, true);
        Box(32, 137, 790, 166, 16, "162F36", "30494C");
        subtitle = Text("", 52, 146, 750, 31, 16, Ink, true);
        Box(52, 258, 749, 1, 0, "4B6667");
        for (int i = 0; i < 7; i++)
        {
            int x = 52 + i * 107;
            bool today = i == 6;
            stems[i] = Box(x + 34, 258, 39, 0, 4, today ? "B6E7D4" : "8FB9D4");
            if (HC) stems[i].Background = Ink;
            dates[i] = Text("", x, 263, 107, 30, 15, today ? Mint : Muted, today);
            durations[i] = Text("", x, 179, 107, 25, 15, today ? Mint : Ink, today);
            dates[i].HorizontalAlignment = durations[i].HorizontalAlignment = HorizontalAlignment.Center;
        }
        string[] labels = ["Khoảng", "Giờ làm", "Phiên đủ", "Lượt nghỉ", "Hoãn", "Bỏ qua", "Gián đoạn", "Hoàn tất"];
        int[] xPos = [46,146,263,360,460,535,617,732,817];
        for (int j = 0; j < labels.Length; j++)
            Text(labels[j], xPos[j], 320, xPos[j+1]-xPos[j], 28, 15, Muted, true);
        for (int i = 0; i < 3; i++)
        {
            int y = 355 + i * 50;
            if (i == 0) Box(32, y, 790, 47, 10, "204545");
            if (i > 1) Box(46, y, 758, 1, 0, "30494C");
            for (int j = 0; j < labels.Length; j++)
                cells[i,j] = Text("", xPos[j], y, xPos[j+1]-xPos[j], 47, 16, j == 7 ? Mint : Ink, j is 0 or 7);
        }
        Paragraph("Tỷ lệ hoàn tất tính trên các lượt đã nghỉ xong, bỏ qua hoặc bị gián đoạn. Hoãn không tính là bỏ qua. Dấu gạch ngang nghĩa là chưa có đủ dữ liệu.", 44, 518, 770, 49, 15, Muted);
        Text("12 tháng gồm tháng này và 11 tháng trước. Số liệu tính theo giờ địa phương.", 44, 565, 770, 30, 15, Muted);
        KeyDown += (_, a) => { if (a.Key == Key.Escape) Hide(); };
        KeyboardNavigation.SetTabNavigation(Surface, KeyboardNavigationMode.Cycle);
        MoveFromHeader(65);
    }
    public void Paint(Engine e)
    {
        var periods = e.J.Statistics(e.Now, e.Utc, out var week);
        long peak = week.Max(d => d.Ms);
        subtitle.Text = peak == 0 ? "7 ngày qua   ·   Chưa ghi nhận thời gian làm việc" :
            $"7 ngày qua   ·   {Journal.Hms(periods[0].ms)} làm việc   ·   {periods[0].sessions} phiên đủ";
        for (int i = 0; i < week.Length; i++)
        {
            var day = week[i];
            double height = day.Ms > 0 ? Math.Max(2, 50d * day.Ms / peak) : 0;
            stems[i].Height = height;
            Canvas.SetTop(stems[i], 258 - height);
            Canvas.SetTop((Border)durations[i].Parent, 230 - height);
            dates[i].Text = i == 6 ? "Hôm nay" : $"{day.Date:dd'/'MM}";
            durations[i].Text = Journal.Hms(day.Ms);
            string text = $"{day.Date:dd'/'MM'/'yyyy} · {durations[i].Text} làm việc · {day.Count} phiên đủ";
            AccessibleName(durations[i], text);
            dates[i].ToolTip = stems[i].ToolTip = durations[i].ToolTip = text;
        }
        for (int i = 0; i < periods.Length; i++)
        {
            var s = periods[i];
            string[] values = [s.period, Journal.Hms(s.ms), s.sessions.ToString(), s.rests.ToString(),
                s.snoozed.ToString(), s.skipped.ToString(), s.interrupted.ToString(), s.rate];
            for (int j = 0; j < values.Length; j++)
                cells[i,j].Text = values[j];
        }
    }
}
