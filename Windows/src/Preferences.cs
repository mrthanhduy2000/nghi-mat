using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

partial class Preferences : Sheet
{
    internal TextBox[] fields = new TextBox[8];
    internal TextBlock error = null!;
    readonly Func<Dur, bool> save;
    readonly int[] limits = [120, 600, 720, 60, 960, 90, 60, 300];
    readonly Canvas[] pages = new Canvas[5];
    readonly Button[] tabs = new Button[5], modes = new Button[4];
    readonly Border[] selected = new Border[5], choices = new Border[4];
    readonly Vista sidebar;
    readonly Vista[] samples = new Vista[3];
    public bool ShowingSensors => page == 4;
    readonly Func<Comfort, bool>? change;
    Comfort opt = new();
    readonly Button[] placements = new Button[5];
    static readonly string[] placementNames = ["Lớn ở giữa", "Trên phải", "Trên trái", "Dưới trái", "Dưới phải"];
    internal static string PlacementName(ReminderPlacement place) => placementNames[(int)place];
    Button quiet = null!, blink = null!;
    TextBlock feedback = null!, description = null!, linkError = null!;
    int page, midpoint;
    Button middle = null!;
    readonly Canvas schedulePreview = new();
    readonly TextBlock preset, work, portions, total;
    readonly Border restShare;
    void SetMidpoint(int value)
    {
        midpoint = value;
        middle.Content = value == 20 ? "✓ Giữa phiên 20 giây" : "Giữa phiên · Tắt";
        AccessibleName(middle, middle.Content.ToString()!);
        if (error != null) { error.Text = ""; Preview(); }
    }
    public Preferences(Func<Dur, bool> commit, Func<Comfort, bool>? adjust = null) : base(880, 624)
    {
        Title = "Nghỉ Mắt";
        save = commit;
        change = adjust;
        sidebar = Put(new Vista(222, h, true), 0, 0, 222, h);
        Box(222, 0, 658, h, 0, "12272D");
        Box(222, 0, 1, h, 0, "304546");
        Mark(26, 31);
        string[] names = ["Lịch nghỉ", "Hiển thị", "Chăm sóc mắt", "Âm báo", "Thích ứng"];
        string[] paths = [Clock, Sun, Eye, Bell, Tray];
        for (int i = 0; i < pages.Length; i++)
        {
            int index = i;
            int y = 96 + i * 53;
            selected[i] = Box(15, y, 192, 49, 14, "29494A");
            selected[i].BorderThickness = new Thickness(3, 0, 0, 0);
            selected[i].BorderBrush = Mint;
            var b = tabs[i] = ButtonAt("", 15, y, 192, 49, () => Page(index), false, true);
            var row = new StackPanel { Orientation = Orientation.Horizontal, Width = 162 };
            row.Children.Add(Symbol(paths[i], Mint, 21));
            row.Children.Add(new TextBlock { Text = names[i], FontSize = 16, VerticalAlignment = VerticalAlignment.Center, Margin = new(13, 0, 0, 0) });
            b.Content = row;
            AccessibleName(b, names[i]);
            b.TabIndex = i;
            pages[i] = Put(new Canvas(), 223, 0, 657, h);
        }
        Target = Put(schedulePreview, 15, 381, 192, 219);
        Box(0, 0, 192, 219, 18, "F20C2226", "456364");
        Text("Xem trước lịch", 16, 12, 165, 25, 15, Muted);
        preset = Text("", 16, 39, 168, 31, 18, Mint, true);
        work = Text("", 16, 77, 165, 26, 15, Ink);
        portions = Text("", 16, 103, 165, 26, 15, Ink);
        Box(16, 139, 160, 6, 3, "517270");
        restShare = Box(16, 139, 1, 6, 3, "B6E7D4");
        total = Text("", 16, 156, 168, 28, 16, Mint, true);
        Text("Tổng chu kỳ đầu", 16, 184, 168, 23, 14, Muted);
        Target = pages[0];
        Schedule();
        Target = pages[1];
        Appearance();
        Target = pages[2];
        Guide();
        Target = pages[3];
        SoundPage();
        Target = pages[4];
        SmartPage();
        Target = Surface;
        IconButton(Back, "Đóng", 815, 24, Hide, true);
        Page(0);
        PreviewKeyDown += (_, a) =>
        {
            if (a.Key == Key.Escape)
            {
                Hide();
                a.Handled = true;
            }
            if (a.Key == Key.Tab && Keyboard.Modifiers.HasFlag(ModifierKeys.Control))
            {
                Page((page + (Keyboard.Modifiers.HasFlag(ModifierKeys.Shift) ? pages.Length - 1 : 1)) % pages.Length);
                tabs[page].Focus();
                a.Handled = true;
            }
            if (a.Key == Key.Enter && Keyboard.FocusedElement is TextBox)
            {
                a.Handled = true;
                if (!a.IsRepeat)
                    Commit();
            }
        };
        MoveFromHeader(85);
        KeyboardNavigation.SetTabNavigation(Surface, KeyboardNavigationMode.Cycle);
    }
    public void Page(int index)
    {
        page = index;
        schedulePreview.Visibility = ShowIf(index == 0);
        for (int i = 0; i < samples.Length; i++)
        {
            if (index == 1) samples[i].Apply(new((Light)i), DateTime.Today.AddHours(18));
            else samples[i].Release();
        }
        if (ShowingSensors) preview.Apply(opt, DateTime.Now);
        else preview.Release();
        for (int i = 0; i < pages.Length; i++)
        {
            pages[i].Visibility = ShowIf(i == index);
            selected[i].Visibility = ShowIf(i == index);
            tabs[i].FontWeight = i == index ? FontWeights.Bold : FontWeights.Normal;
            System.Windows.Automation.AutomationProperties.SetItemStatus(tabs[i], i == index ? "Đang chọn" : "");
        }
    }
    void Header(string title, string note)
    {
        Text(title, 32, 24, 550, 55, 35, Ink, false, "Georgia");
        Text(note, 34, 82, 601, 27, 16, Muted);
    }
    void Schedule()
    {
        Text("Lịch nghỉ", 32, 24, 550, 55, 35, Ink, false, "Georgia");
        ButtonAt("Đang phục hồi", 34, 81, 133, 40, () => LoadValues(new()));
        ButtonAt("Bình thường", 174, 81, 115, 40, () => LoadValues(Dur.Standard));
        ButtonAt("Khô mắt nhiều", 296, 81, 134, 40, () => LoadValues(Dur.Dry));
        middle = ButtonAt("", 437, 81, 179, 40, () => SetMidpoint(midpoint == 0 ? 20 : 0));
        middle.ToolTip = "Nghỉ 20 giây sau nửa phiên làm việc. Nhấn để bật hoặc tắt.";
        SetMidpoint(20);
        Text("Hoạt động", 35, 137, 223, 24, 15, Mint, true);
        Text("Sau mỗi", 291, 137, 144, 24, 15, Mint, true);
        Text("Thời lượng", 466, 137, 153, 24, 15, Mint, true);
        void Field(int i, int x, int y, string unit, string name)
        {
            var frame = Box(x, y, 76, 42, 12, "0B1B1E", "668887");
            var field = fields[i] = Put(new TextBox
            {
                Background = Brushes.Transparent,
                Foreground = Ink,
                CaretBrush = Mint,
                BorderThickness = new(0),
                VerticalContentAlignment = VerticalAlignment.Center,
                HorizontalContentAlignment = HorizontalAlignment.Center,
                TextAlignment = TextAlignment.Center,
                FontSize = 18,
                FontWeight = FontWeights.SemiBold,
                TabIndex = i + 5,
                ToolTip = $"{name} · {(i == 7 ? 0 : 1)}–{limits[i]} {unit}"
            }, x + 2, y + 2, 72, 38);
            AccessibleName(field, name + " (" + unit + ")");
            field.GotKeyboardFocus += (_, _) => { frame.BorderBrush = Mint; frame.BorderThickness = new(2); field.SelectAll(); };
            field.LostKeyboardFocus += (_, _) => { frame.BorderBrush = HC ? Ink : ColorOf("668887"); frame.BorderThickness = new(1); };
            field.TextChanged += (_, _) => { if (error != null) { error.Text = ""; Preview(); } };
            Text(unit, x + 88, y, 65, 42, 16, Muted);
        }
        string[] labels = ["Nghỉ ngắn", "Nghỉ vừa", "Nghỉ dài"];
        string[] sub = ["Nhìn xa ít nhất 6 mét", "Đứng dậy, đi lại", "Rời màn hình"];
        string[] symbols = [Eye, Leaf, Mountain];
        for (int i = 0; i < 3; i++)
        {
            int y = 164 + 74 * i;
            Box(34, y, 582, 1, 0, "314749");
            Box(34, y + 16, 42, 42, 14, "203D3F");
            Put(Symbol(symbols[i], i == 1 ? Sand : i == 2 ? Sky : Mint, 23), 44, y + 25, 23, 23);
            Text(labels[i], 89, y + 10, 192, 28, 17, Ink, true);
            Text(sub[i], 89, y + 37, 192, 24, 15, Muted);
            Field(i * 2, 291, y + 16, "phút", "Chu kỳ " + labels[i]);
            Field(i * 2 + 1, 466, y + 16, i == 0 ? "giây" : "phút", "Thời lượng " + labels[i]);
        }
        Box(34, 386, 582, 1, 0, "314749");
        Text("Báo trước khi nghỉ", 34, 404, 411, 42, 17);
        Field(6, 466, 404, "giây", "Báo trước khi nghỉ");
        Text("Nhắm mắt ở cuối lượt nghỉ ngắn", 34, 459, 420, 28, 17);
        Text("Đã tính trong tổng thời gian. Đặt 0 để bỏ qua.", 34, 487, 426, 24, 15, Muted);
        Field(7, 466, 464, "giây", "Nhắm mắt trong nghỉ ngắn");
        error = Text("", 34, 516, 606, 30, 15, HC ? Ink : ColorOf("FFB4A4"));
        ButtonAt("Mặc định", 34, 552, 114, 46, () => LoadValues(new()));
        ButtonAt("20–20–20", 158, 552, 115, 46, () => LoadValues(new(20, 20, 0, 60, 5, 120, 15, 10))).ToolTip = "Mỗi 20 phút, nhìn xa khoảng 6 mét trong 20 giây";
        ButtonAt("Hủy", 324, 552, 87, 46, Hide, false, true);
        ButtonAt("Lưu và bắt đầu lại", 420, 552, 196, 46, Commit, true);
    }
    void Appearance()
    {
        Header("Hiển thị", "Đổi giao diện mà không làm gián đoạn phiên hiện tại.");
        string[] labels = ["Tự động", "Ban ngày", "Ban đêm", "Nền trơn"];
        for (int i = 0; i < 4; i++)
        {
            int index = i, x = 33 + i * 149;
            choices[i] = Box(x, 138, 137, 139, 15, "1A3235", "516B6D");
            if (i != 3)
            {
                var sample = samples[i] = Put(new Vista(123, 86, thumbnail: true), x + 7, 145, 123, 86);
                sample.Clip = new RectangleGeometry(new Rect(0, 0, 123, 86), 10, 10);
            }
            else
            {
                Box(x + 7, 145, 123, 86, 10, "0A1E21");
                Put(Symbol(Leaf, Mint, 27), x + 55, 174, 27, 27);
            }
            var b = modes[i] = ButtonAt(labels[i], x, 138, 137, 139, () => Apply(opt with { Theme = (Light)index }, true), false, true);
            b.FontSize = 15;
            b.Content = new TextBlock { Text = labels[i], Margin = new(0, 94, 0, 0) };
            AccessibleName(b, labels[i]);
        }
        description = Paragraph("", 34, 293, 587, 60, 16, Muted);
        Box(34, 354, 581, 1, 0, "32494A");
        Text("Thông báo nghỉ và mở máy", 34, 362, 580, 32, 18, Ink, true);
        Text("Cửa sổ lớn ở giữa hoặc thanh nhỏ tại một trong bốn góc.", 34, 394, 580, 25, 15, Muted);
        for (int i = 0; i < placements.Length; i++)
        {
            var place = (ReminderPlacement)i;
            var b = placements[i] = ButtonAt("", 34 + 117*i, 428, 112, 40,
                () => Apply(opt with { Placement = place }, true));
            b.FontSize = 14;
            AccessibleName(b, i == 0 ? "Lớn ở giữa" : "Thanh nhỏ · " + placementNames[i]);
        }
        Text("Ẩn đếm ngược khi nghỉ", 34, 478, 450, 42, 17, Ink, true);
        quiet = ButtonAt("", 505, 478, 106, 42, () => Apply(opt with { Quiet = !opt.Quiet }, true));
        quiet.ToolTip = "Bạn có thể hiện đồng hồ trong từng lượt nghỉ.";
        Text("Nhắc chớp mắt", 34, 530, 450, 42, 17, Ink, true);
        blink = ButtonAt("", 505, 530, 106, 42, () => Apply(opt with { Blink = !opt.Blink }, true));
        blink.ToolTip = "Khi tắt nghỉ giữa phiên, nhãn nhắc một lần ở giữa phiên từ 5 phút trở lên.";
        feedback = Text("", 34, 586, 583, 26, 15, Mint);
    }
    internal void SyncTime(Comfort value) => sidebar.Apply(value, DateTime.Now);
    internal void Apply(Comfort next, bool persist = false)
    {
        if (persist && change != null && !change(next))
        {
            feedback.Text = soundFeedback.Text = smartFeedback.Text = "Chưa lưu được tùy chọn. Vui lòng thử lại.";
            return;
        }
        opt = next;
        RefreshOptions();
        SyncTime(next);
        for (int i = 0; i < 4; i++)
        {
            bool chosen = (int)next.Theme == i;
            var label = (TextBlock)modes[i].Content;
            label.Text = (chosen ? "✓   " : "") + System.Windows.Automation.AutomationProperties.GetName(modes[i]);
            choices[i].BorderBrush = chosen ? Mint : HC ? Ink : ColorOf("526D6D");
            choices[i].BorderThickness = new(chosen ? 3 : 1);
            System.Windows.Automation.AutomationProperties.SetItemStatus(modes[i], chosen ? "Đang chọn" : "");
        }
        description.Text = next.Theme switch
        {
            Light.Auto => "Màu chuyển dần từ đêm sang ngày lúc 6–8 giờ và từ ngày sang đêm lúc 17–19 giờ, theo đồng hồ máy.",
            Light.Day => "Hồ trong sương sớm, tông xanh ngọc và nắng ấm.",
            Light.Night => "Hồ dưới ánh trăng, tông xanh đêm dịu và ít vùng sáng.",
            _ => "Nền đơn sắc, không có tranh phong cảnh."
        };
        for (int i = 0; i < placements.Length; i++)
        {
            bool chosen = (int)next.Placement == i;
            placements[i].Content = (chosen ? "✓  " : "") + placementNames[i];
            System.Windows.Automation.AutomationProperties.SetItemStatus(placements[i], chosen ? "Đang chọn" : "");
        }
        quiet.Content = next.Quiet ? "✓   Bật" : "Tắt";
        blink.Content = next.Blink ? "✓   Bật" : "Tắt";
        AccessibleName(quiet, "Ẩn đếm ngược khi nghỉ · " + quiet.Content);
        AccessibleName(blink, "Nhắc chớp mắt · " + blink.Content);
        feedback.Text = soundFeedback.Text = smartFeedback.Text = persist ? "Đã lưu tùy chọn." : "";
    }

    void Guide()
    {
        Header("Chăm sóc mắt", "Những điều bạn có thể làm ngay tại bàn làm việc.");
        void Row(int y, string symbol, string name, string body)
        {
            Box(34, y, 46, 46, 15, "213D40");
            Put(Symbol(symbol, Mint, 24), 45, y + 11, 24, 24);
            Text(name, 96, y - 3, 526, 28, 18, Ink, true);
            Paragraph(body, 96, y + 29, 529, 68, 16, Muted);
        }
        Row(136, Eye, "Đổi điểm nhìn", "Sau mỗi 20 phút, nhìn một vật thật cách khoảng 6 mét trong ít nhất 20 giây. Chớp mắt nhẹ và đều.");
        Row(234, Tray, "Chỉnh vị trí màn hình", "Đặt màn hình cách mắt khoảng 50–70 cm, tâm màn hình thấp hơn tầm mắt. Tăng cỡ chữ nếu cần.");
        Row(332, Sun, "Giảm phản chiếu", "Xoay màn hình để ánh đèn và cửa sổ không hắt vào mắt. Sau hai giờ làm việc, nghỉ khoảng 15 phút.");
        Box(34, 424, 587, 108, 14, "1C3537");
        Paragraph("Nhắc nghỉ có thể giúp dịu mỏi mắt. Chưa có bằng chứng ứng dụng ngăn tái cận. Sau LASIK, hãy liên hệ ngay với bác sĩ nếu đau nhiều, nhìn kém đi hoặc có triệu chứng mới.", 51, 434, 552, 93, 16, Ink);
        void Source(string name, string address, int x, int width)
        {
            var b = ButtonAt(name, x, 549, width, 40, () =>
            {
                try
                {
                    Process.Start(new ProcessStartInfo(address) { UseShellExecute = true });
                }
                catch { linkError.Text = "Không mở được trình duyệt. Xem danh sách nguồn trong README."; }
            });
            b.FontSize = 14;
            b.ToolTip = address;
            AccessibleName(b, "Mở trong trình duyệt · " + name);
        }
        Source("AOA  ↗", "https://www.aoa.org/healthy-eyes/eye-and-vision-conditions/computer-vision-syndrome", 34, 100);
        Source("Nghiên cứu 20–20–20  ↗", "https://pubmed.ncbi.nlm.nih.gov/35963776/", 145, 210);
        Source("IMI  ↗", "https://myopiainstitute.org/imi-whitepaper/imi-onset-and-progression-of-myopia-in-young-adults/", 366, 92);
        Source("FDA · LASIK  ↗", "https://www.fda.gov/medical-devices/lasik/what-should-i-expect-during-and-after-surgery", 469, 151);
        linkError = Text("", 34, 592, 591, 24, 14, Sand);
    }
    public void LoadValues(Dur d)
    {
        int[] v = [d.work, d.far + d.closed, d.medium, d.mediumMin, d.longer, d.longMin, d.notice, d.closed];
        for (int i = 0; i < v.Length; i++)
            fields[i].Text = v[i].ToString();
        SetMidpoint(d.midpoint);
        error.Text = "";
    }
    public void Open(Dur d, Comfort? options = null, int index = 0)
    {
        if (!IsVisible)
            LoadValues(d);
        Apply(options ?? opt);
        Page(index);
        Present(true);
        if (index == 0)
            fields[0].Focus();
        else
            tabs[index].Focus();
    }
    // Preview and Save share validation. Editing a draft never touches the running clock.
    Dur? Draft(out int index, out string message)
    {
        int[] v = new int[8];
        for (int i = 0; i < 8; i++)
        {
            var raw = fields[i].Text.Trim();
            int min = i == 7 ? 0 : 1;
            if (raw.Length is < 1 or > 3 || !raw.All(char.IsAsciiDigit) || !int.TryParse(raw, out v[i]) || v[i] < min || v[i] > limits[i])
            {
                index = i;
                message = $"Nhập số nguyên từ {min} đến {limits[i]} cho ô này.";
                return null;
            }
        }
        var schedule = new Dur(v[0], v[1] - v[7], v[7], v[2], v[3], v[4], v[5], v[6], midpoint);
        if (schedule.Issue() is { } issue)
        {
            (index, message) = issue;
            return null;
        }
        index = -1;
        message = "";
        return schedule;
    }
    void Preview()
    {
        if (Draft(out _, out _) is not Dur d)
        {
            preset.Text = "Chưa đủ dữ liệu";
            work.Text = "Kiểm tra lại các ô";
            portions.Text = "";
            total.Text = "—";
            restShare.Visibility = Visibility.Collapsed;
            return;
        }
        int rest = d.FirstCycleRestSeconds;
        preset.Text = d.Profile;
        work.Text = $"{d.longer / d.work} phiên × {d.work} phút";
        portions.Text = $"Nghỉ {rest / 60} phút" + (rest % 60 == 0 ? "" : $" {rest % 60} giây");
        restShare.Width = Math.Max(2, 160d * rest / (rest + 60 * d.longer));
        Canvas.SetLeft(restShare, 176 - restShare.Width);
        restShare.Visibility = ShowIf(!HC);
        total.Text = Journal.Hms((rest + 60 * d.longer) * 1000L);
    }
    public void Commit()
    {
        if (Draft(out int index, out string message) is not Dur schedule)
        {
            error.Text = message;
            fields[index].Focus();
            fields[index].SelectAll();
            return;
        }
        if (!save(schedule))
        {
            error.Text = "Chưa lưu được. Vui lòng thử lại.";
            return;
        }
        Hide();
    }
}

