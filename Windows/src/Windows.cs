using System.Windows.Interop;
using F = System.Windows.Forms;
class Power : IDisposable
{
    [DllImport("user32")] static extern nint RegisterPowerSettingNotification(nint h, ref Guid id, int flags);
    [DllImport("user32")] static extern bool UnregisterPowerSettingNotification(nint h);
    [DllImport("wtsapi32")] static extern bool WTSRegisterSessionNotification(nint h, int flags);
    [DllImport("wtsapi32")] static extern bool WTSUnRegisterSessionNotification(nint h);
    [DllImport("wtsapi32", EntryPoint = "WTSQuerySessionInformationW")] static extern bool Query(nint server, int session, int info, out nint data, out int size);
    [DllImport("wtsapi32")] static extern void WTSFreeMemory(nint p);
    [DllImport("user32")] static extern int GetDisplayConfigBufferSizes(int flags, out uint paths, out uint modes);
    [DllImport("user32")] static extern int QueryDisplayConfig(int flags, ref uint paths, [Out] byte[] pathData, ref uint modes, [Out] byte[] modeData, nint topology);
    public static bool BuiltIn()
    {
        if (GetDisplayConfigBufferSizes(2, out var n, out var m) != 0)
            return false;
        // QDC_ONLY_ACTIVE_PATHS, DISPLAYCONFIG_PATH_INFO = 72 bytes on x64.
        byte[] paths = new byte[72 * n];
        if (QueryDisplayConfig(2, ref n, paths, ref m, new byte[64 * m], 0) != 0)
            return false;
        for (int i = 0; i < n; i++)
            if (BitConverter.ToUInt32(paths, i * 72 + 36) is 6 or 11 or 13 or 0x80000000)
                return true;
        return false;
    }
    public static (bool locked, bool away)? Session()
    {
        if (!Query(0, -1, 25, out var p, out var size))
            return null;
        try
        {
            if (size < 20 || Marshal.ReadInt32(p) != 1)
                return null;
            return (Marshal.ReadInt32(p, 16) == 0, Marshal.ReadInt32(p, 12) != 0);
        }
        finally { WTSFreeMemory(p); }
    }
    readonly HwndSource source;
    nint display, lid;
    long nextProbe = -1;
    int attempt;
    public bool Registered => lid != 0;
    public void RecheckSoon(long now)
    {
        nextProbe = now + 250;
        attempt = 0;
    }
    // Windows supplies a current value when the driver knows it. Keep the old
    // subscription until its replacement succeeds. A failed read is not "open".
    void Renew(ref nint handle, ref Guid id)
    {
        var fresh = RegisterPowerSettingNotification(source.Handle, ref id, 0);
        if (fresh == 0)
            return;
        var old = handle;
        handle = fresh;
        if (old != 0 && old != fresh)
            UnregisterPowerSettingNotification(old);
    }
    public void Poll(Engine e)
    {
        if (nextProbe < 0 || e.Sleeping || e.Now < nextProbe)
            return;
        Renew(ref lid, ref lidId);
        if (e.AwaitDisplay || e.Dark || display == 0)
            Renew(ref display, ref screenId);
        attempt++;
        nextProbe = attempt < 4 && (e.Closed != false || e.AwaitDisplay || e.Dark)
            ? e.Now + (attempt == 1 ? 1500 : attempt == 2 ? 3000 : 5500) : -1;
    }
    Guid screenId = new("6FE69556-704A-47A0-8F24-C28D936FDA47"), lidId = new("BA3E0F4D-B817-4094-A2D1-D56379E6A0F3");
    readonly Action<string> send;
    public Power(Action<string> post, Engine e)
    {
        send = post;
        source = new(new HwndSourceParameters("NghiMat.Power") { WindowStyle = 0, Width = 0, Height = 0 });
        source.AddHook(Hook);
        if (!WTSRegisterSessionNotification(source.Handle, 0))
            e.Trace("WTS", "Không đăng ký được");
        display = RegisterPowerSettingNotification(source.Handle, ref screenId, 0);
        lid = RegisterPowerSettingNotification(source.Handle, ref lidId, 0);
        if (lid == 0 || display == 0)
            e.Trace("power", $"Có đăng ký nắp: {lid != 0}, màn hình: {display != 0}");
    }
    nint Hook(nint h, int msg, nint w, nint l, ref bool handled)
    {
        string? ev = null;
        if (msg == 0x218)
        {
            ev = (int)w switch
            {
                4 => "sleep",
                7 => "resume-user",
                18 or 6 => "resume-auto",
                _ => null
            };
            if (w == 0x8013 && l != 0 && Marshal.ReadInt32(l, 16) >= 4)
            {
                Guid id = Marshal.PtrToStructure<Guid>(l);
                int v = Marshal.ReadInt32(l, 20);
                if (id == screenId)
                    ev = v == 0 ? "off" : "on";
                if (id == lidId && v is 0 or 1)
                    ev = v == 0 ? "close" : "open";
            }
        }
        if (msg == 0x2b1)
            ev = (int)w switch
            {
                1 or 3 => "back",
                2 or 4 => "away",
                7 => "lock",
                8 => "unlock",
                _ => null
            };
        if (msg is 0x7e or 0x1a)
            ev = "layout";
        if (ev != null)
            send(ev);
        return 0;
    }
    public void Dispose()
    {
        WTSUnRegisterSessionNotification(source.Handle);
        if (display != 0)
            UnregisterPowerSettingNotification(display);
        if (lid != 0)
            UnregisterPowerSettingNotification(lid);
        source.Dispose();
    }
}
static class Placement
{
    [DllImport("user32")] static extern nint MonitorFromPoint(System.Drawing.Point point, int flags);
    [DllImport("shcore")] static extern int GetDpiForMonitor(nint m, int type, out uint dx, out uint dy);
    [DllImport("user32")] static extern bool SetWindowPos(nint h, nint after, int x, int y, int w, int height, int flags);
    [DllImport("user32", EntryPoint = "GetWindowLongPtrW")] static extern nint GetStyle(nint h, int index);
    [DllImport("user32", EntryPoint = "SetWindowLongPtrW")] static extern nint Style(nint h, int index, nint val);
    public static double Scale(double w, double h, double width = 920, double height = 600) => Math.Clamp(Math.Min((w - 32) / width, (h - 32) / height), .1, 1);
    public static void Place(System.Windows.Window window, int width, int height, bool passive, bool badge = false, bool keep = false, bool flyout = false,
        ReminderPlacement place = ReminderPlacement.Center)
    {
        var hwnd = new WindowInteropHelper(window).EnsureHandle();
        if (passive)
            Style(hwnd, -20, GetStyle(hwnd, -20) | 0x080000a0);
        var screen = badge ? F.Screen.PrimaryScreen! : keep ? F.Screen.FromHandle(hwnd) : F.Screen.FromPoint(F.Cursor.Position);
        var r = screen.WorkingArea;
        var monitor = MonitorFromPoint(new(r.Left + 1, r.Top + 1), 1);
        double dpi = GetDpiForMonitor(monitor, 0, out var d, out _) == 0 ? d / 96d : 1;
        double k = Scale(r.Width / dpi, r.Height / dpi, width, height) * dpi;
        int pad = badge ? 0 : 10;
        int w = (int)Math.Round((width + pad * 2) * k), h = (int)Math.Round((height + pad * 2) * k);
        var (x, y) = ReminderLayout.Origin(place, r.Left, r.Top, r.Width, r.Height, w, h, (int)Math.Round(8 * dpi));
        if (badge)
        {
            x = r.Right - w - 6;
            y = r.Bottom - h - 6;
            if (r.Top > screen.Bounds.Top)
                y = r.Top + 6;
            if (r.Left > screen.Bounds.Left)
                x = r.Left + 6;
        }
        if (flyout)
        {
            var pt = F.Cursor.Position;
            x = Math.Clamp(pt.X - w + 44, r.Left, Math.Max(r.Left, r.Right - w));
            y = pt.Y < r.Top + r.Height / 2 ? Math.Clamp(pt.Y + 6, r.Top, Math.Max(r.Top, r.Bottom - h)) : Math.Max(r.Top, pt.Y - h - 4);
            y = Math.Min(y, r.Bottom - h);
        }
        SetWindowPos(hwnd, -1, x, y, w, h, 0x10);
    }
}
