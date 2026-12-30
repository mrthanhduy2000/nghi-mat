using System.Text;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

partial class Preferences
{
    readonly Border[] sounds = new Border[3], bars = new Border[10];
    readonly Button[] tracks = new Button[3];
    Button enableSound = null!, startSound = null!, autoTint = null!;
    TextBlock soundFeedback = null!, volumeText = null!, smartFeedback = null!, lidStatus = null!, brightness = null!, sessionState = null!, startup = null!, recent = null!;
    Vista preview = null!;
    public Action? Probe;
    public Func<bool>? CanPlay;
    long probeAt = -1;

    void SoundPage()
    {
        Header("Âm báo", "Bạn có thể nhìn ra xa và nghe chuông khi hết giờ nghỉ.");
        Text("Chuông kết thúc", 34, 129, 450, 30, 19, Ink, true);
        Text("Phát một lần, kể cả khi thu gọn cửa sổ.", 34, 161, 451, 26, 16, Muted);
        enableSound = ButtonAt("", 505, 135, 106, 43, () => Apply(opt with { Sound = !opt.Sound }, true));
        for (int i = 0; i < 3; i++)
        {
            int index = i, x = 34 + i * 199;
            var tone = (Melody)i;
            sounds[i] = Box(x, 211, 186, 111, 16, "1A3437", "4E7375");
            var path = new StringBuilder();
            double scale = tone == Melody.Wood ? .65 : tone == Melody.Bell ? 1.35 : 1;
            for (int j = 0; j < 35; j++)
            {
                double at = j / 35d * (tone == Melody.Bell ? 3 : 2);
                double t = (at % 1);
                int peak = (int)(2 + 19 * Math.Sin(Math.Min(1, t * 5) * Math.PI / 2) * Math.Exp(-t * 2.3 / scale) * (.82 + .18 * Math.Cos(j * 2.1)));
                path.Append($"M{j * 4},{21 - peak} V{21 + peak} ");
            }
            Put(new System.Windows.Shapes.Path
            {
                Data = Geometry.Parse(path.ToString()),
                Stroke = i == 1 ? Sand : Mint,
                StrokeThickness = 2.4,
                StrokeStartLineCap = PenLineCap.Round,
                StrokeEndLineCap = PenLineCap.Round
            }, x + 25, 226, 145, 46);
            var item = tracks[i] = ButtonAt("", x, 211, 186, 111, () => Apply(opt with { Tone = (Melody)index }, true), false, true);
            AccessibleName(item, Chime.Title(tone));
            item.Content = new TextBlock { Text = Chime.Title(tone), Margin = new(0, 51, 0, 0), FontSize = 16 };
        }
        Text("Âm lượng", 34, 342, 160, 30, 17, Ink, true);
        volumeText = Text("", 164, 342, 94, 30, 17, Mint, true);
        var less = ButtonAt("−", 34, 384, 45, 42, () => Volume(-10));
        var more = ButtonAt("+", 367, 384, 45, 42, () => Volume(10));
        AccessibleName(less, "Giảm âm lượng");
        AccessibleName(more, "Tăng âm lượng");
        for (int j = 0; j < 10; j++)
        {
            int value = (j + 1) * 10;
            bars[j] = Box(93 + j * 26, 399, 21, 12, 6, "456868");
            var step = ButtonAt("", 91 + j * 26, 384, 26, 42, () => Apply(opt with { Level = value }, true), false, true);
            step.IsTabStop = false;
            step.ToolTip = value + "%";
            AccessibleName(step, value + " phần trăm");
        }
        ButtonAt("▷   Nghe thử", 442, 382, 169, 46, PreviewChime, true);
        Text("Báo cả khi bắt đầu nghỉ", 34, 455, 448, 32, 17, Ink, true);
        Paragraph("Một nốt trầm lúc bắt đầu. Khi kết thúc, bạn sẽ nghe giai điệu đã chọn.", 34, 491, 435, 64, 16, Muted);
        startSound = ButtonAt("", 505, 470, 106, 44, () => Apply(opt with { StartTone = !opt.StartTone }, true));
        soundFeedback = Text("", 34, 559, 585, 40, 15, Mint);
    }
    void Volume(int delta) => Apply(opt with { Level = Math.Clamp(opt.Level + delta, 10, 100) }, true);
    async void PreviewChime()
    {
        if (CanPlay?.Invoke() == false)
            return;
        soundFeedback.Text = "Đang phát mẫu…";
        bool ok = await Chime.Play(opt, Cue.Finish);
        if (!IsVisible)
            return;
        soundFeedback.Text = ok ? "Nếu không nghe thấy, hãy kiểm tra loa và âm lượng Windows." : "Chưa phát được hoặc bản nghe thử đã dừng.";
    }
    void SmartPage()
    {
        Header("Thích ứng", "Quan sát tín hiệu Windows ngay trên máy của bạn.");
        preview = Put(new Vista(585, 134), 34, 133, 585, 134);
        preview.Clip = new RectangleGeometry(new Rect(0, 0, 585, 134), 17, 17);
        Text("Màu theo màn hình", 53, 149, 372, 31, 19, Ink, true);
        brightness = Text("", 53, 185, 364, 28, 16, Ink);
        Text("Chỉ điều chỉnh màu trong ứng dụng.", 53, 215, 359, 28, 15, Muted);
        autoTint = ButtonAt("", 489, 178, 110, 44, () => Apply(opt with { Adaptive = !opt.Adaptive }, true));
        Paragraph("Ở chế độ Tự động, khi bạn hạ độ sáng màn hình laptop, cảnh hồ sẽ dịu thêm. Nếu không đọc được độ sáng, ứng dụng dùng giờ địa phương.", 34, 285, 582, 81, 16, Muted);
        string[] labels = ["Nắp máy", "Màn hình và phiên", "Khởi động cùng Windows"];
        for (int i = 0; i < 3; i++)
        {
            Box(34, 370 + i * 48, 584, 1, 0, "385254");
            Text(labels[i], 35, 375 + i * 48, 288, 38, 16, Muted);
        }
        lidStatus = Text("Đang kiểm tra", 324, 375, 300, 38, 16, Mint, true);
        sessionState = Text("Đang kiểm tra", 324, 423, 300, 38, 16, Mint, true);
        startup = Text("Đang kiểm tra", 324, 471, 300, 38, 16, Mint, true);
        recent = Text("", 35, 511, 586, 30, 14, Muted);
        ButtonAt("Kiểm tra lại", 34, 555, 158, 44, () =>
        {
            probeAt = Desktop.Now;
            Probe?.Invoke();
            smartFeedback.Text = "Đang kiểm tra tín hiệu từ Windows…";
        });
        smartFeedback = Text("", 208, 550, 414, 52, 15, Mint);
    }
    public void UpdateSensors(Engine engine, bool autorun, bool registered)
    {
        if (page != 4)
            return;
        preview.Apply(opt, DateTime.Now);
        brightness.Text = HC ? "Đang dùng tương phản cao" : opt.Theme != Light.Auto ? "Đang dùng nền cố định" :
            !opt.Adaptive ? "Đang dùng màu theo giờ" : Backlight.Percent is int v ? $"Độ sáng màn hình  ·  {v}%" : "Đang dùng màu theo giờ";
        lidStatus.Text = engine.VerifyingLid ? "Đang xác nhận mở" : engine.Closed == false ? "Đang mở" : engine.Closed == true ? "Đang đóng" : registered ? "Chờ tín hiệu từ máy" : "Chưa có cảm biến";
        sessionState.Text = engine.Locked ? "Đang khóa" : engine.Disconnected ? "Đã rời phiên" : engine.AwaitDisplay || engine.Dark ? "Chờ màn hình" : "Đang hoạt động";
        startup.Text = autorun ? "Đã tạo lối tắt đăng nhập" : "Chưa bật";
        recent.Text = engine.LastLidSignal;
        if (probeAt >= 0 && (engine.LastLidAt >= probeAt || engine.Now - probeAt >= 12000))
        {
            smartFeedback.Text = engine.LastLidAt >= probeAt ? "Đã nhận tín hiệu nắp máy." : "Windows chưa gửi tín hiệu nắp máy mới.";
            probeAt = -1;
        }
    }
    void RefreshOptions()
    {
        static string Toggle(bool on) => on ? "✓   Bật" : "Tắt";
        enableSound.Content = Toggle(opt.Sound);
        startSound.Content = Toggle(opt.StartTone);
        startSound.IsEnabled = opt.Sound;
        startSound.Opacity = opt.Sound ? 1 : .5;
        autoTint.Content = Toggle(opt.Adaptive);
        AccessibleName(enableSound, "Chuông kết thúc · " + enableSound.Content);
        AccessibleName(startSound, "Âm bắt đầu · " + startSound.Content);
        AccessibleName(autoTint, "Màu theo màn hình · " + autoTint.Content);
        volumeText.Text = opt.Level + "%";
        for (int j = 0; j < 10; j++)
            bars[j].Background = j * 10 < opt.Level ? Mint : HC ? SystemColors.GrayTextBrush : ColorOf("405F62");
        for (int j = 0; j < 3; j++)
        {
            bool pick = j == (int)opt.Tone;
            sounds[j].BorderBrush = pick ? Mint : HC ? Ink : ColorOf("517374");
            sounds[j].BorderThickness = new(pick ? 3 : 1);
            System.Windows.Automation.AutomationProperties.SetItemStatus(tracks[j], pick ? "Đang chọn" : "");
        }
        if (ShowingSensors) preview.Apply(opt, DateTime.Now);
    }
}
