global using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;

class Sheet : Window
{
    public Canvas Surface = new();
    protected readonly int w, h;
    protected Canvas Target;
    protected readonly Border Frame;
    readonly bool passive, badge, flyout;
    bool retiring;
    static readonly Dictionary<string, Brush> colors = new();
    public static Brush ColorOf(string hex)
    {
        if (colors.TryGetValue(hex, out var cached))
            return cached;
        var b = (Brush)new BrushConverter().ConvertFromString("#" + hex)!;
        colors[hex] = b;
        b.Freeze();
        return b;
    }
    public static bool HC => SystemParameters.HighContrast;
    public static Brush Ink => HC ? SystemColors.WindowTextBrush : ColorOf("F7FAF7");
    public static Brush Muted => HC ? Ink : ColorOf("C3D4D6");
    public static Brush Mint => HC ? Ink : ColorOf("B6E7D4");
    public static Brush Sky => HC ? Ink : ColorOf("BEDDFA");
    public static Brush Sand => HC ? Ink : ColorOf("FFCAB5");
    public static Brush Deep => HC ? SystemColors.WindowBrush : ColorOf("102328");
    protected static Visibility ShowIf(bool condition) => condition ? Visibility.Visible : Visibility.Collapsed;
    public Sheet(int width, int height, bool quiet = false, bool corner = false, bool popup = false)
    {
        Target = Surface;
        w = width;
        h = height;
        passive = quiet;
        badge = corner;
        flyout = popup;
        Title = "Nghỉ Mắt";
        FontFamily = new("Segoe UI, Segoe UI Symbol");
        Icon = BitmapFrame.Create(new Uri("pack://application:,,,/NghiMat.ico"));
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        ShowActivated = !quiet;
        Topmost = true;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Width = Surface.Width = w;
        Height = Surface.Height = h;
        var frame = Frame = new Border { Child = Surface, Background = Deep, CornerRadius = new(corner ? 14 : 20), Margin = new(corner ? 0 : 10) };
        Surface.Clip = new RectangleGeometry(new Rect(0, 0, w, h), corner ? 14 : 20, corner ? 14 : 20);
        Surface.Background = Deep;
        if (!corner)
        {
            // A simple stroke avoids a separate full-window bitmap for a drop shadow.
            frame.Margin = new Thickness(9);
            frame.BorderThickness = new Thickness(1);
            frame.BorderBrush = HC ? Ink : ColorOf("4A646B");
        }
        Content = new Viewbox { Child = frame };
        Closing += (_, a) => { if (!Program.Quitting && !retiring) { a.Cancel = true; if (this is Preferences or Glance or ActivitySheet) Hide(); } };
        DpiChanged += (_, _) => Dispatcher.InvokeAsync(() => { if (IsVisible) Position(true); });
    }
    // Closing a WPF window releases its HWND and removes it from Application.Windows.
    // Detach synchronously, then finish closing after any Alt+F4/Hide callback returns.
    public void RetireOnHide(Action detach)
    {
        IsVisibleChanged += (_, _) =>
        {
            if (IsVisible || retiring || Program.Quitting) return;
            retiring = true;
            detach();
            Dispatcher.InvokeAsync(() => { if (!Program.Quitting) Close(); });
        };
    }
    protected ReminderPlacement anchor;
    public void Position(bool keep = false) => Placement.Place(this, w, h, passive, badge, keep, flyout, anchor);
    public void Present(bool front = false)
    {
        if (!IsVisible)
        {
            Position();
            Show();
            Position();
            if (ShowActivated)
                Activate();
        }
        else if (front)
        {
            Position();
            Activate();
        }
    }
    public T Put<T>(T el, double x, double y, double width, double height) where T : FrameworkElement
    {
        Canvas.SetLeft(el, x);
        Canvas.SetTop(el, y);
        el.Width = width;
        el.Height = height;
        Target.Children.Add(el);
        return el;
    }
    public TextBlock Line(double top, double height, double size, string value, Brush? color = null, string font = "Segoe UI", double x = 0, double width = 0)
    {
        var t = new TextBlock { Text = value, FontFamily = new(font + ", Segoe UI Symbol"), FontSize = size, Foreground = color ?? Ink, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = width == 0 ? HorizontalAlignment.Center : HorizontalAlignment.Left };
        System.Windows.Documents.Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
        Put(new Border { Child = t }, x, top, width == 0 ? Target.Width : width, height);
        return t;
    }
    public Border Box(int x, int y, int width, int height, int radius, string fill, string? edge = null)
    {
        return Put(new Border { CornerRadius = new(radius), Background = HC ? Deep : ColorOf(fill), BorderThickness = new(edge == null ? 0 : 1), BorderBrush = edge == null ? null : HC ? Ink : ColorOf(edge) }, x, y, width, height);
    }

    public TextBlock Text(string value, int x, int y, int width, int height, double size = 16, Brush? color = null, bool bold = false, string font = "Segoe UI")
    {
        var t = Line(y, height, size, value, color, font, x, width);
        if (bold)
            t.FontWeight = FontWeights.SemiBold;
        return t;
    }
    public static void AccessibleName(DependencyObject d, string label) => System.Windows.Automation.AutomationProperties.SetName(d, label);
    sealed class ActionButton : Button
    {
        public Action? Refresh;
        protected override void OnIsPressedChanged(DependencyPropertyChangedEventArgs e)
        {
            base.OnIsPressedChanged(e);
            Refresh?.Invoke();
        }
    }
    public Button ButtonAt(string title, int x, int y, int width, int height, Action action, bool primary = false, bool flat = false)
    {
        var border = new FrameworkElementFactory(typeof(Border));
        border.SetValue(Border.CornerRadiusProperty, new CornerRadius(Math.Min(15, height * .34)));
        border.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(Button.BackgroundProperty));
        border.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(Button.BorderBrushProperty));
        border.SetValue(Border.BorderThicknessProperty, new Thickness(2));
        var content = new FrameworkElementFactory(typeof(ContentPresenter));
        content.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        content.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        border.AppendChild(content);
        var b = Put(new ActionButton
        {
            Content = title,
            Template = new ControlTemplate(typeof(Button)) { VisualTree = border },
            FontWeight = FontWeights.SemiBold,
            FontSize = height >= 48 ? 17 : 15,
            Cursor = Cursors.Hand
        }, x, y, width, height);
        void Style()
        {
            bool hot = b.IsMouseOver || b.IsKeyboardFocused;
            if (!b.IsEnabled)
            {
                b.Background = Deep;
                b.Foreground = HC ? SystemColors.GrayTextBrush : ColorOf("98B0AE");
                b.BorderBrush = HC ? b.Foreground : ColorOf("426060");
                return;
            }
            if (HC)
            {
                b.Foreground = hot || primary ? SystemColors.HighlightTextBrush : Ink;
                b.Background = hot || primary ? SystemColors.HighlightBrush : Deep;
                b.BorderBrush = Ink;
                return;
            }
            b.Background = primary ? b.IsPressed ? ColorOf("8DDAC3") : hot ? ColorOf("D7F8E9") : Mint
                : b.IsPressed ? ColorOf("183A3A") : hot ? ColorOf(flat ? "92345557" : "345557")
                : flat ? Brushes.Transparent : ColorOf("E522393B");
            b.Foreground = primary ? ColorOf("0A302C") : Ink;
            b.BorderBrush = b.IsKeyboardFocused ? (primary ? ColorOf("467160") : Sand) : flat || primary ? Brushes.Transparent : ColorOf("657F80");
        }
        b.Refresh = Style;
        Style();
        b.IsEnabledChanged += (_, _) => Style();
        b.GotKeyboardFocus += (_, _) => Style();
        b.LostKeyboardFocus += (_, _) => Style();
        b.MouseEnter += (_, _) => Style();
        b.MouseLeave += (_, _) => Style();
        b.Click += (_, _) => action();
        return b;
    }
    public static System.Windows.Shapes.Path Symbol(string data, Brush color, int size = 24)
    {
        var path = new System.Windows.Shapes.Path { Width = size, Height = size, Stretch = Stretch.Uniform, Data = Geometry.Parse(data), Stroke = color, StrokeThickness = 1.7, StrokeLineJoin = PenLineJoin.Round, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
        if (HC)
            path.Loaded += (_, _) =>
            {
                for (DependencyObject? node = path; node != null; node = VisualTreeHelper.GetParent(node))
                    if (node is Button parent)
                    {
                        path.SetBinding(System.Windows.Shapes.Shape.StrokeProperty,
                            new System.Windows.Data.Binding("Foreground") { Source = parent });
                        break;
                    }
            };
        return path;
    }
    public const string Eye = "M2,12 Q12,-4 22,12 Q12,28 2,12 Z M15.4,12 A3.4,3.4 0 1 1 8.6,12 A3.4,3.4 0 1 1 15.4,12 Z";
    public const string Bell = "M3,18 Q6,14 6,9 A6,6 0 0 1 18,9 Q18,14 21,18 Z M10,21 Q12,24 14,21 M12,1 V3";
    public const string Clock = "M22,12 A10,10 0 1 1 2,12 A10,10 0 1 1 22,12 M12,6 V12 L16,14";
    public const string Sun = "M17,12 A5,5 0 1 1 7,12 A5,5 0 1 1 17,12 M12,1 V4 M12,20 V23 M1,12 H4 M20,12 H23 M4,4 L6,6 M18,6 L20,4 M4,20 L6,18 M18,18 L20,20";
    public const string Leaf = "M3,22 Q6,15 15,9 M6,18 C-2,7 14,6 21,2 Q22,23 6,18 Z";
    public const string Mountain = "M1,20 L10,5 L15,14 L18,9 L24,20 Z M7,10 L10,12 L13,10";
    public const string Tray = "M3,4 H21 V17 H3 Z M8,21 H16 M12,17 V21";
    public const string Moon = "M20,16 A10,10 0 1 1 9,2 Q4,17 20,16 Z";
    public const string Check = "M2,12 L9,19 L23,4";
    public const string Back = "M4,4 L20,20 M20,4 L4,20";
    public void Mark(int x, int y)
    {
        Put(Symbol("M1,12 Q12,17 23,12 M5,13 A7,7 0 0 1 19,13 M7,18 Q12,19.5 17,18", Mint, 32), x, y, 32, 32);
        Text("Nghỉ Mắt", x + 43, y - 2, 126, 34, 20, Ink, true);
    }
    public Button IconButton(string path, string title, int x, int y, Action action, bool flat = false)
    {
        var b = ButtonAt("", x, y, 40, 40, action, false, flat);
        b.Content = Symbol(path, Ink, 18);
        AccessibleName(b, title);
        b.ToolTip = title;
        return b;
    }
    public TextBlock Paragraph(string value, int x, int y, int width, int height, double size = 16, Brush? color = null)
    {
        var t = Text(value, x, y, width, height, size, color);
        t.VerticalAlignment = VerticalAlignment.Top;
        t.TextWrapping = TextWrapping.Wrap;
        t.LineHeight = size * 1.43;
        return t;
    }
    protected void MoveFromHeader(int maxY)
    {
        Surface.MouseLeftButtonDown += (_, a) =>
        {
            if (a.GetPosition(Surface).Y < maxY && a.LeftButton == MouseButtonState.Pressed)
                DragMove();
        };
    }
    public void Shot(string path, double scale = 1)
    {

        Surface.Measure(new(w, h));
        Surface.Arrange(new(0, 0, w, h));
        Surface.UpdateLayout();
        var bmp = new RenderTargetBitmap((int)Math.Ceiling(w * scale), (int)Math.Ceiling(h * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        var visual = new DrawingVisual();
        using (var ctx = visual.RenderOpen())
            ctx.DrawRectangle(new VisualBrush(Surface), null, new(0, 0, w, h));
        bmp.Render(visual);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bmp));
        using var stream = File.Create(path);
        encoder.Save(stream);
    }
}

class Vista : Grid
{
    readonly int decodeWidth;
    // The only owners of decoded pixels are visible panels. Identical thumbnails
    // can share their frozen bitmap while alive, without pinning either landscape.
    static readonly Dictionary<(string, int), WeakReference<BitmapImage>> pictures = new();
    BitmapImage Picture(string name)
    {
        var key = (name, decodeWidth);
        if (pictures.TryGetValue(key, out var weak) && weak.TryGetTarget(out var cached))
            return cached;
        var uri = new Uri($"pack://application:,,,/{name}.png");
        using var stream = Application.GetResourceStream(uri).Stream;
        var image = new BitmapImage();
        image.BeginInit();
        image.CacheOption = BitmapCacheOption.OnLoad;
        image.DecodePixelWidth = decodeWidth;
        image.StreamSource = stream;
        image.EndInit();
        image.Freeze();
        pictures[key] = new(image);
        return image;
    }
    readonly Image day = new() { Stretch = Stretch.UniformToFill }, night = new() { Stretch = Stretch.UniformToFill };
    readonly Border shade = new();
    public Vista(int width, int height, bool vertical = false, bool thumbnail = false, bool clockFace = false)
    {
        decodeWidth = Landscape.DecodeWidth(width, height);
        Width = width;
        Height = height;
        ClipToBounds = true;
        IsHitTestVisible = false;
        if (vertical)
        {
            day.Width = night.Width = height * 1.5;
            day.HorizontalAlignment = night.HorizontalAlignment = HorizontalAlignment.Right;
            day.Margin = night.Margin = new Thickness(0, 0, -52, 0);
        }
        var gradient = new LinearGradientBrush { StartPoint = new(0, 0), EndPoint = vertical ? new Point(0, 1) : new Point(1, 0) };
        void Stop(string hex, double at) => gradient.GradientStops.Add(new(((SolidColorBrush)Sheet.ColorOf(hex)).Color, at));
        if (vertical)
        {
            Stop("FF102328", 0);
            Stop("EB102328", .56);
            Stop("23102328", .82);
        }
        else if (clockFace)
        {
            // Keep the whole clock face readable even over the lightest day sky.
            gradient.EndPoint = new Point(0, 1);
            Stop("E60E2229", 0);
            Stop("CB11252C", .57);
            Stop("F5102328", 1);
        }
        else
        {
            Stop("F00D2028", 0);
            Stop("DA10242A", .46);
            Stop("CA10242C", .64);
            Stop("42243E49", .84);
            Stop("20142535", 1);
        }
        gradient.Freeze();
        shade.Background = gradient;
        Children.Add(day);
        Children.Add(night);
        if (!thumbnail)
            Children.Add(shade);
        IsVisibleChanged += (_, _) => { if (!IsVisible) Release(); };
    }
    public void Release()
    {
        day.Source = night.Source = null;
        last = -2;
    }
    double last = -2;
    public void Apply(Comfort options, DateTime local)
    {
        double n = Sheet.HC || options.Theme == Light.Plain ? -1 : Math.Round(options.Blend(local.TimeOfDay.TotalHours, Backlight.Percent), 3);
        if (n == last)
            return;
        last = n;
        var layers = Landscape.Layers(n);
        day.Source = layers.day ? day.Source ?? Picture("Dawn") : null;
        night.Source = layers.night ? night.Source ?? Picture("Dusk") : null;
        shade.Visibility = n < 0 ? Visibility.Collapsed : Visibility.Visible;
        Background = n < 0 ? Sheet.Deep : null;
        night.Opacity = Math.Max(0, n);
    }
}

class RestView : Sheet
{
    readonly TextBlock headline, category, hint, timer, caption, signal, position;
    readonly Border soundStrip;
    readonly SessionRail sessionRail;
    readonly Border fill, track;
    readonly Button later, start, fold, begin, reveal;
    readonly Vista scene;
    public bool CountdownVisible => timer.Text.Length > 0;
    bool temporary;
    int lastPhase = -9;
    readonly record struct Copy(int Phase, RestKind Kind, Dur Cycle, Comfort Options, string Context,
        bool GuidedBlink, bool Auto, bool Clock, bool HighContrast);
    Copy? displayed;
    Engine? model;
    public RestView(Action snooze, Action next, Action? collapse = null, Action? immediate = null) : base(920, 600)
    {
        scene = Put(new Vista(w, h), 0, 0, w, h);
        Title = "Nghỉ Mắt · Giờ nghỉ";
        Mark(52, 38);
        Box(606, 35, 212, 42, 21, "E810282C", "516769");
        position = Text("", 612, 35, 200, 42, 16, Ink, true);
        position.HorizontalAlignment = HorizontalAlignment.Center;
        sessionRail = Put(new SessionRail(), 626, 82, 172, 12);
        fold = IconButton("M3,12 H21", "Thu về khay hệ thống", 832, 36, () => collapse?.Invoke());
        category = Text("", 54, 138, 525, 34, 18, Mint, true);
        headline = Text("", 50, 174, 565, 82, 51, Ink, false, "Georgia");
        hint = Paragraph("", 54, 265, 481, 103, 21, Ink);
        soundStrip = Box(54, 379, 354, 47, 21, "D3163034", "436362");
        signal = Text("", 73, 379, 323, 47, 16, Mint, true);
        timer = Text("", 51, 364, 385, 82, 54, Ink);
        caption = Text("", 54, 531, 556, 34, 16, Muted);
        track = Box(54, 445, 437, 5, 3, "547072");
        fill = Box(54, 445, 1, 5, 3, "B6E7D4");
        begin = ButtonAt("Nghỉ ngay", 54, 475, 163, 48, () => immediate?.Invoke(), true);
        later = ButtonAt("Hoãn 5 phút", 230, 475, 166, 48, snooze);
        start = ButtonAt("Bắt đầu phiên mới", 54, 460, 232, 54, next, true);
        reveal = ButtonAt("Hiện đồng hồ", 54, 475, 176, 46, () =>
        {
            temporary = !temporary;
            if (model != null)
                Paint(model);
        });
        MoveFromHeader(99);
        KeyboardNavigation.SetTabNavigation(Surface, KeyboardNavigationMode.Cycle);
        PreviewKeyDown += (_, a) =>
        {
            if (a.Key == Key.Enter && start.IsVisible && !fold.IsKeyboardFocused)
            {
                a.Handled = true;
                if (!a.IsRepeat)
                    next();
            }
            if (a.Key == Key.Escape)
            {
                a.Handled = true;
                if (!a.IsRepeat)
                {
                    if (later.IsVisible)
                        snooze();
                    else if (fold.IsVisible)
                        collapse?.Invoke();
                }
            }
        };
    }
    public void Paint(Engine e)
    {
        model = e;
        int p = e.Phase;
        if (lastPhase != p && p != 1)
            temporary = false;
        lastPhase = p;
        scene.Apply(e.Options, DateTimeOffset.FromUnixTimeMilliseconds(e.Utc).LocalDateTime);
        bool prompt = p == -1, waiting = p == 4, active = p is 0 or 1 or 5;
        bool clock = prompt || active && (!e.Options.Quiet ^ temporary);
        timer.Text = clock ? e.Time : "";
        if (clock)
        {
            var progress = prompt ? 1 - Math.Clamp((e.Deadline - e.Now) / (1000d * e.Cycle.notice), 0, 1) : e.Progress;
            fill.Width = track.Width * progress;
        }
        fill.Visibility = ShowIf(clock && fill.Width >= 1);
        // Text, focus targets and visibility stay unchanged on ordinary second ticks.
        var copy = new Copy(p, e.Kind, e.Cycle, e.Options, e.SessionContext, e.GuidedBlink, e.Auto, clock, HC);
        if (displayed == copy) return;
        displayed = copy;
        string title = e.Kind switch
        {
            RestKind.Short => "Nhìn ra xa",
            RestKind.Medium => "Đứng dậy một lát",
            RestKind.Long => "Rời màn hình",
            _ => "Nghỉ trưa thôi"
        };
        string body = e.Kind switch
        {
            RestKind.Short => $"Chọn một vật cách bạn ít nhất 6 mét.\n{(e.LastSeconds > 0 ? $"Nhìn xa {e.FirstSeconds} giây, rồi nhắm mắt {e.LastSeconds} giây." : "Chớp mắt nhẹ, không cần nhìn đồng hồ.")}",
            RestKind.Medium => "Đi vài bước và thả lỏng vai.\nĐể mắt nhìn xa ngoài cửa sổ.",
            RestKind.Long => "Tạm cất điện thoại. Đi dạo một vòng\nhoặc ngồi ở nơi có tầm nhìn xa.",
            _ => "Tạm rời các màn hình. Tìm một chỗ\nyên tĩnh để nghỉ ngơi hoặc chợp mắt."
        };
        if (p == 5)
        {
            title = "Nhìn ra xa";
            body = "Chớp mắt nhẹ, thả lỏng vai và nhìn về một điểm ở xa.";
        }
        else if (e.GuidedBlink)
        {
            title = "Chớp mắt nhẹ";
            body = "Chớp mắt chậm trong 10 giây.\nSau đó, nhìn ra xa trong 20 giây.";
        }
        position.Text = copy.Context;
        sessionRail.Visibility = ShowIf(!e.Testing && (p is 4 or 5 || e.SessionFraction > 0));
        sessionRail.Paint(e);
        category.Text = waiting ? "✓   Đã hoàn thành" : e.BreakName + "   ·   " + e.LengthText +
            (e.RestStep.Length == 0 ? "" : "   ·   " + e.RestStep);
        headline.Text = waiting ? "Nghỉ xong rồi" : prompt ? "Sắp đến giờ nghỉ" : p == 1 ? "Nhắm mắt nhẹ" : title;
        hint.Text = waiting ? $"Bạn có thể nghỉ thêm. Phiên {e.Settings.work} phút\nsẽ bắt đầu khi bạn nhấn nút." : p == 1 ? "Thả lỏng mí mắt. Đừng nheo hay dụi mắt." : body;
        caption.Text = waiting ? "Nhấn Enter để tiếp tục" : prompt ? "Tự bắt đầu khi hết giờ    ·    Esc để hoãn" :
           p == 5 ? "Sau khi nghỉ   ·   " + e.NextReminder : e.Auto ? "Tự bắt đầu sau nghỉ   ·   Esc để thu gọn" : "Bắt đầu thủ công sau nghỉ   ·   Esc để thu gọn";
        soundStrip.Visibility = signal.Visibility = ShowIf(!clock && active);
        signal.Text = e.Options.Sound ? $"♫    Chuông hết giờ  ·  {Chime.Title(e.Options.Tone)}" : "Đang tắt âm báo khi hết giờ";
        category.Foreground = fill.Background = prompt ? Sand : p == 5 ? Sky : Mint;
        timer.Foreground = Ink;
        track.Visibility = ShowIf(clock);
        if (HC)
            track.Background = SystemColors.GrayTextBrush;
        begin.Visibility = later.Visibility = ShowIf(prompt);
        start.Visibility = ShowIf(waiting);
        fold.Visibility = ShowIf(e.CanFold);
        reveal.Visibility = ShowIf(active);
        reveal.Content = clock ? "Ẩn đồng hồ" : "Hiện đồng hồ";
    }
}
// Small, non-activating alternative: no landscape bitmap or separate timer.
sealed class ReminderStrip : Sheet
{
    readonly TextBlock label, heading, clock;
    readonly Button primary, secondary;
    readonly Border fill;
    readonly Engine engine;
    bool reveal;
    int phase = int.MinValue;
    public bool IsGreeting { get; }
    public ReminderStrip(Engine e, Action<Action> run) : base(370, 118, quiet: e.Phase == -3)
    {
        engine = e;
        IsGreeting = e.Phase == -3;
        ShowActivated = false;
        Title = "Nghỉ Mắt · Thông báo";
        label = Text("", 18, 8, 258, 26, 14, Mint, true);
        clock = Text("", 278, 8, 87, 26, 17, Ink, true);
        heading = Text("", 18, IsGreeting ? 45 : 32, 343, 34, 21, Ink, false, "Georgia");
        primary = ButtonAt("", 18, 71, 147, 32, () =>
        {
            if (e.Phase == -1) run(e.Begin);
            else if (e.Phase == 4) run(e.Enter);
            else { reveal = !reveal; Paint(); }
        }, true);
        secondary = ButtonAt("", 225, 71, 127, 32, () =>
        {
            if (e.Phase == -1) run(e.Later);
            else run(e.Fold);
        });
        Box(18, 109, 334, 3, 1, "436362");
        fill = Box(18, 109, 1, 3, 1, "B6E7D4");
        PreviewKeyDown += (_, args) =>
        {
            if (args.Key == Key.Enter && e.Phase == 4 && !secondary.IsKeyboardFocused)
            {
                args.Handled = true;
                if (!args.IsRepeat) run(e.Enter);
            }
            else if (args.Key == Key.Escape && !args.IsRepeat && (e.CanFold || e.Phase == -1))
            {
                args.Handled = true;
                if (e.Phase == -1) run(e.Later);
                else run(e.Fold);
            }
        };
    }
    public void Paint()
    {
        var e = engine;
        if (anchor != e.Options.Placement)
        {
            anchor = e.Options.Placement;
            if (IsVisible) Position(true);
        }
        int p = e.Phase;
        if (phase != p && p != 1) reveal = false;
        phase = p;
        bool greeting = p == -3, notice = p == -1, waiting = p == 4;
        bool timed = greeting || notice || (!waiting && (!e.Options.Quiet ^ reveal));
        clock.Text = timed && !greeting ? e.Time : "";
        label.Text = greeting ? $"Phiên {e.SessionLabel}  ·  Tự bắt đầu sau {e.Seconds} giây"
            : waiting ? $"Tiếp theo  ·  Phiên {e.SessionLabel}" : $"{e.BreakName}  ·  {e.LengthText}";
        heading.Text = p switch
        {
            -3 => $"Làm việc {e.Settings.work} phút",
            -1 => "Sắp đến giờ nghỉ",
            4 => "Đã nghỉ xong",
            1 => "Nhắm mắt nhẹ nhàng",
            5 => "Nhìn xa, chớp mắt nhẹ",
            _ when e.GuidedBlink => "Chớp mắt nhẹ",
            _ => e.Kind switch { RestKind.Medium => "Đứng dậy, đi vài bước",
                RestKind.Long => "Rời màn hình", RestKind.Lunch => "Nghỉ trưa", _ => "Nhìn ra xa" }
        };
        primary.Visibility = secondary.Visibility = ShowIf(!greeting);
        primary.Content = notice ? "Nghỉ ngay" : waiting ? "Bắt đầu phiên" : timed ? "Ẩn đồng hồ" : "Hiện đồng hồ";
        secondary.Content = notice ? "Hoãn 5 phút" : "Thu gọn";
        secondary.IsEnabled = !notice || !e.Testing;
        fill.Background = label.Foreground = notice ? Sand : p == 5 ? Sky : Mint;
        double progress = greeting || notice
            ? 1 - Math.Clamp((e.Deadline - e.Now) / (1000d * (greeting ? Engine.WelcomeSeconds : e.Cycle.notice)), 0, 1)
            : e.Progress;
        fill.Width = 334 * progress;
        IsHitTestVisible = !greeting;
    }
}
class Welcome : Sheet
{
    readonly TextBlock title, count, subtitle;
    readonly Vista scene;
    public Welcome() : base(666, 314, true)
    {
        scene = Put(new Vista(w, h), 0, 0, w, h);
        Mark(38, 30);
        title = Text("", 36, 90, 500, 56, 35, Ink, false, "Georgia");
        subtitle = Text("", 39, 152, 456, 38, 18, Ink);
        Put(Symbol(Clock, Mint, 20), 39, 241, 20, 20);
        count = Text("", 69, 234, 370, 34, 17, Mint, true);
    }
    public void Paint(Engine e)
    {
        scene.Apply(e.Options, DateTimeOffset.FromUnixTimeMilliseconds(e.Utc).LocalDateTime);
        title.Text = $"Phiên làm việc {e.Settings.work} phút";
        subtitle.Text = $"Phiên {e.SessionLabel}   ·   " + (e.Settings.midpoint > 0 ? "Giữa phiên nghỉ 20 giây" : e.NextReminder);
        count.Text = $"Tự bắt đầu sau {e.Seconds} giây";
    }
}
