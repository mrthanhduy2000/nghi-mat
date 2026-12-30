// Optional, read-only WMI observation of the integrated panel. No camera,
// ambient sensor, screen capture or Windows brightness changes.
static class Backlight
{
    static int running, value = -1;
    static long checkedAt = -1;
    public static int? Percent => Volatile.Read(ref value) is >= 0 and var n ? n : null;
    public static void Check(long now, bool force = false, bool visible = false)
    {
        // React quickly to the laptop brightness keys only while a scene is visible.
        int interval = visible && Percent.HasValue ? 5000 : 90000;
        if ((!force && checkedAt >= 0 && now - checkedAt < interval) || Interlocked.CompareExchange(ref running, 1, 0) != 0)
            return;
        checkedAt = now;
        _ = Task.Run(() =>
        {
            try
            {
                Volatile.Write(ref value, Read() ?? -1);
            }
            finally { Interlocked.Exchange(ref running, 0); }
        });
    }
    static int? Read()
    {
        object? locator = null, svc = null, rows = null;
        try
        {
            var type = Type.GetTypeFromProgID("WbemScripting.SWbemLocator");
            if (type == null)
                return null;
            locator = Activator.CreateInstance(type);
            svc = ((dynamic)locator!).ConnectServer(".", @"root\WMI");
            // Wbem automation needs a rewindable result set for ItemIndex.
            rows = ((dynamic)svc).ExecQuery("SELECT Active, CurrentBrightness FROM WmiMonitorBrightness", "WQL", 16);
            int count = ((dynamic)rows).Count;
            for (int i = 0; i < count; i++)
            {
                dynamic row = ((dynamic)rows).ItemIndex(i);
                object? fields = null, active = null, brightness = null;
                try
                {
                    fields = row.Properties_;
                    active = ((dynamic)fields).Item("Active");
                    if ((bool)((dynamic)active).Value)
                    {
                        brightness = ((dynamic)fields).Item("CurrentBrightness");
                        int percent = Convert.ToInt32(((dynamic)brightness).Value);
                        if (percent is >= 0 and <= 100)
                            return percent;
                    }
                }
                finally { Release(brightness); Release(active); Release(fields); Release((object)row); }
            }
        }
        catch (Exception) { /* Optional provider unavailable, keep the time-based palette. */ }
        finally { Release(rows); Release(svc); Release(locator); }
        return null;
    }
    static void Release(object? o)
    {
        if (o != null && Marshal.IsComObject(o))
            Marshal.ReleaseComObject(o);
    }
}
