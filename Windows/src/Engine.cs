enum Light
{
    Auto, Day, Night, Plain
}
// Both packaged landscapes are 3:2. Decode just enough for UniformToFill
// at the logical panel size. Text and controls stay native at each monitor DPI.
static class Landscape
{
    internal static int DecodeWidth(int width, int height) =>
        3 * Math.Max((width + 2) / 3, (height + 1) / 2);
    internal static (bool day, bool night) Layers(double night) => (night >= 0 && night < 1, night > 0);
}
enum ReminderPlacement { Center, TopRight, TopLeft, BottomLeft, BottomRight }

static class ReminderLayout
{
    public static (int x, int y) Origin(ReminderPlacement place, int left, int top,
        int width, int height, int w, int h, int margin)
    {
        int dx = Math.Max(0, width - w), dy = Math.Max(0, height - h);
        if (place == ReminderPlacement.Center) return (left + dx / 2, top + dy / 2);
        int x = Math.Min(dx / 2, margin), y = Math.Min(dy / 2, margin);
        return (left + (place is ReminderPlacement.TopLeft or ReminderPlacement.BottomLeft ? x : dx - x),
                top + (place is ReminderPlacement.BottomLeft or ReminderPlacement.BottomRight ? dy - y : y));
    }
}

record Comfort(Light Theme = Light.Auto, bool Quiet = true, bool Blink = true,
    bool Sound = true, bool StartTone = false, Melody Tone = Melody.Mist, int Level = 60, bool Adaptive = true,
    ReminderPlacement Placement = ReminderPlacement.Center)
{
    public bool Valid() => Enum.IsDefined(Placement) && Enum.IsDefined(Theme) && Enum.IsDefined(Tone) && Level is >= 10 and <= 100;
    public double Blend(double hours, int? screen)
    {
        double time = NightAt(hours);
        if (Theme != Light.Auto || !Adaptive || screen == null)
            return time;
        // Screen backlight is not ambient light. Never force a brighter palette at night.
        return time + (1 - time) * Math.Clamp((55 - screen.Value) / 55d, 0, 1) * .72;
    }
    public double NightAt(double hours) => Theme switch
    {
        Light.Day or Light.Plain => 0,
        Light.Night => 1,
        _ => hours < 12 ? Math.Clamp((8 - hours) / 2, 0, 1) : Math.Clamp((hours - 17) / 2, 0, 1)
    };
}
record Signal(DateTimeOffset at, string name, string detail);
enum RestKind
{
    Short, Medium, Long, Lunch
}
record Rhythm(string date, int minutes);
partial class Engine
{
    public const int WelcomeSeconds = 3;
    public readonly Store Db;
    public readonly Journal J;
    public Comfort Options { get; private set; } = new();
    public bool SetOptions(Comfort value)
    {
        if (!value.Valid() || !Db.Save("comfort.json", value))
            return false;
        Options = value;
        return true;
    }
    public bool BlinkHint => Options.Blink && Label && Ready && !Paused && Countable && Phase == 3 &&
        Cycle.midpoint == 0 && Cycle.work >= 5 && Seconds <= Cycle.work * 30 && Seconds > Cycle.work * 30 - 7;
    public string BadgeText => BlinkHint ? "Chớp mắt nhẹ" : Options.Quiet && CanFold ? BreakName : Badge;
    public event Action<Cue>? Notify;
    public long CompletedAt { get; private set; } = -1;
    public void Begin()
    {
        if (Panel && Phase == -1)
        {
            Set(0, FirstSeconds * 1000);
            if (Options.Sound && Options.StartTone)
                Notify?.Invoke(Cue.Start);
        }
    }
    public Dur Settings, Cycle;
    public int Phase = -2;
    public bool Folded
    {
        get; private set;
    }
    public bool CanFold => Panel && Phase is 0 or 1 or 4 or 5;
    public void Fold()
    {
        if (CanFold)
            Folded = true;
    }
    long carry;
    record Transfer(long at, long remaining, int phase = 3, RestKind kind = RestKind.Short);
    public void ReadTransfer()
    {
        var saved = Db.Read<Transfer>("upgrade-session.json");
        Db.Drop("upgrade-session.json");
        if (Phase != -2 || Paused || saved == null || Utc - saved.at is < 0 or >= 60000 || saved.remaining <= 0)
            return;
        if (saved.phase is 0 or 1 && Enum.IsDefined(saved.kind))
        {
            Kind = saved.kind;
            if (saved.remaining <= (saved.phase == 0 ? FirstSeconds : LastSeconds) * 1000)
                Set(saved.phase, Math.Max(1, saved.remaining - (Ready ? Utc - saved.at : 0)));
            return;
        }
        if (saved.phase == 3 && saved.remaining <= Settings.work * 60000)
        {
            carry = saved.remaining;
            Skip = true;
        }
    }
    public string Message = "Chờ màn hình sáng.";
    public bool Paused, Countable, Snooze, Auto, Hint, Label, Editing, Skip, HideWake;
    public long Now, Utc, Deadline, Remaining;
    long last, openAt = -1, woken = -1, lidAt = -1;
    public bool Sleeping, Locked, Disconnected, Dark;
    bool resetDuringAbsence;
    public bool? Closed;
    public bool AwaitDisplay
    {
        get; private set;
    }
    public bool VerifyingLid => openAt >= 0;
    public long LastLidAt => lidAt;
    public string LastLidSignal { get; private set; } = "Chưa có tín hiệu nắp từ Windows.";
    public bool Ready => !Sleeping && !Locked && !Disconnected && !Dark && !AwaitDisplay && Closed != true;
    public bool Panel => Ready && !Paused && Phase is -1 or 0 or 1 or 4 or 5;
    public bool NeedsFallback => Closed == true && woken >= 0 && Now - woken >= 12000 && lidAt < woken && !Dark && !Sleeping && !Locked && !Disconnected && !AwaitDisplay;
    public int Seconds => (int)Math.Ceiling(Math.Max(0, Paused ? Remaining : Deadline - Now) / 1000d);
    // The badge, tray and open windows all use the same displayed second.
    int shownSeconds = -1;
    string shownTime = "";
    public string Time
    {
        get
        {
            int seconds = Seconds;
            if (shownSeconds != seconds)
            {
                shownSeconds = seconds;
                shownTime = $"{seconds / 60:00}:{seconds % 60:00}";
            }
            return shownTime;
        }
    }
    internal string TrayHint => Phase == 3 && !Paused
        ? UpcomingMidpoint ? $"{SessionLabel}  ·  {Time}  ·  {NextReminder}"
            : $"{SessionLabel}  ·  {Time}   ·   {BreakName} {LengthText}"
        : $"{SessionLabel}  ·  {Badge} · {Status}";
    public RestKind Kind
    {
        get; private set;
    }
    const string RhythmFile = "rhythm.json";
    int worked;
    string rhythmDate = "";
    DateOnly? shownDay;
    string dateLabel = "";
    string Today
    {
        get
        {
            // Resolve local time on every tick to handle time zone changes.
            var date = DateOnly.FromDateTime(DateTimeOffset.FromUnixTimeMilliseconds(Utc).LocalDateTime);
            if (shownDay != date)
            {
                shownDay = date;
                dateLabel = date.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
            }
            return dateLabel;
        }
    }
    RestKind Scheduled(int minutes) => minutes % Cycle.longer == 0 ? RestKind.Long :
        minutes % Cycle.medium == 0 ? RestKind.Medium : RestKind.Short;
    public string BreakName => Phase == 5 ? "Nghỉ giữa phiên" : Kind switch { RestKind.Medium => "Nghỉ vừa", RestKind.Long => "Nghỉ dài", RestKind.Lunch => "Nghỉ trưa", _ => "Nghỉ ngắn" };
    public int FirstSeconds => Kind switch { RestKind.Medium => Cycle.mediumMin * 60, RestKind.Long => Cycle.longMin * 60, RestKind.Lunch => 1500, _ => Cycle.far };
    public int LastSeconds => Kind == RestKind.Short ? Cycle.closed : 0;
    public string LengthText => Phase == 5 ? "20 giây" : (FirstSeconds + LastSeconds) % 60 == 0 ? $"{(FirstSeconds + LastSeconds) / 60} phút" : $"{FirstSeconds + LastSeconds} giây";
    public string Advice => Kind switch
    {
        RestKind.Medium => "Đứng dậy, đi lại và nhìn ra ngoài trời.",
        RestKind.Long => "Rời hẳn màn hình và thư giãn đôi mắt.",
        RestKind.Lunch => "Rời màn hình, nghỉ ngơi hoặc chợp mắt một lát.",
        _ => LastSeconds > 0 ? $"Nhìn xa {FirstSeconds} giây, rồi nhắm mắt nhẹ {LastSeconds} giây." : "Hãy nhìn một vật cách bạn ít nhất 6 mét."
    };
    void SaveRhythm(int minutes)
    {
        worked = minutes;
        rhythmDate = Today;
        Db.Save(RhythmFile, new Rhythm(rhythmDate, worked));
    }
    public double Progress => Phase == 4 ? 1 : Phase == 5 ? Math.Clamp(1 - Seconds / 20d, 0, 1) : Phase is 0 or 1 ? Math.Clamp(1 - ((Phase == 0 ? LastSeconds : 0) + Math.Max(0, Deadline - Now) / 1000d) / (FirstSeconds + LastSeconds), 0, 1) : 0;
    const string Held = "manual-wait.json", PauseFile = "pause.txt", Snapshot = "pause-durations.json", Log = "detection-log.json";
    Saved? testPause;
    bool pending, loop;
    readonly List<Signal> events;
    public string Lid => Closed switch { true when openAt >= 0 => "Nắp: đang xác minh mở", true => "Nắp: đóng", false => "Nắp: mở", _ => "Nắp: Windows không báo trạng thái" };
    public string Status => Paused ? PauseLabel : Phase switch
    {
        5 => "Thư giãn giữa phiên",
        -3 => "Bắt đầu phiên mới sau " + Time,
        3 => Snooze ? "Nhắc lại sau " + Time : "Còn " + Time + " đến lúc nghỉ mắt",
        -1 => "Sắp tự bắt đầu nghỉ",
        0 => Kind == RestKind.Short ? "Đang nhìn xa" : BreakName + " · " + Time,
        1 => "Đang nhắm mắt",
        4 => "Đã nghỉ xong, chờ bắt đầu phiên mới",
        _ => "Đang chờ màn hình sáng"
    };
    public string Badge => Paused ? "Ⅱ " + (Snooze ? "Hoãn " : "") + (Phase is 3 or 0 or 1 or 5 or -1 ? Time : "Tạm dừng") : Phase switch
    {
        5 => "Nghỉ " + Time,
        -3 => "Mở " + Time,
        3 => (Snooze ? "Hoãn " : "◷ ") + Time,
        -1 => "◷ Nghỉ",
        0 => (Kind == RestKind.Short ? "Xa " : "Nghỉ ") + Time,
        1 => "Nhắm " + Time,
        4 => "◷ Chờ",
        _ => "◷ —"
    };
    public Engine(Store db, long now, long utc, (bool locked, bool away)? session = null)
    {
        Db = db;
        Now = last = now;
        Utc = utc;
        J = new(db);
        Settings = Cycle = Dur.Read(db, "durations.json", new());
        events = db.Read<List<Signal>>(Log) ?? new();
        // Know about a locked desktop before applying elapsed time to a saved break.
        if (session is { } initial) (Locked, Disconnected) = initial;
        LoadTimer(db);
        if (Locked) Event("lock");
        else if (Disconnected) Event("away");
    }
    void LoadTimer(Store db)
    {
        if (db.Read<Comfort>("comfort.json") is { } opt)
        {
            if (!Enum.IsDefined(opt.Placement)) opt = opt with { Placement = ReminderPlacement.Center };
            if (opt.Valid()) Options = opt;
        }
        ResetOnLock = db.Text("dark-lock.txt") != "off";
        var progress = db.Read<Rhythm>(RhythmFile);
        rhythmDate = Today;
        worked = progress?.date == rhythmDate && progress.minutes is >= 0 and <= 1440 && progress.minutes % Cycle.work == 0 ? progress.minutes : 0;
        Kind = Scheduled(worked + Cycle.work);
        Auto = db.Text("next-mode.txt") != "manual";
        Hint = db.Text("wake-hint.txt") != "off";
        Label = db.Text("label.txt") != "off";
        if (ReadSession())
        {
            db.Drop("upgrade-session.json");
            Trace("startup", "Đã khôi phục trạng thái");
            return;
        }
        if (!Auto && db.Has(Held))
            Phase = 4;
        if (db.Has(PauseFile))
        {
            Paused = true;
            Cycle = Dur.Read(db, Snapshot, Settings);
            long limit = SegmentSeconds * 1000;
            Remaining = long.TryParse(db.Text(PauseFile), out long n) ? Math.Clamp(n, 0, limit) : limit;
            if (Phase != 4)
            {
                Phase = 3;
                Countable = true;
            }
        }
        if (Paused)
            Message = "Đã tạm dừng.";
        else if (Phase == 4)
            Message = "Đã nghỉ xong, chờ bấm Tiếp tục.";
        ReadTransfer();
        Trace("startup", "Bộ nhắc đã nạp");
    }
    string State => $"{Lid} · Ngủ hệ thống: {(Sleeping ? "có" : "không")} · Màn hình: {(Dark ? "tắt" : "bật")} · Phiên: {(Disconnected ? "rời" : Locked ? "khóa" : "hoạt động")}";
    public void Trace(string name, string detail = "")
    {
        events.Add(new(DateTimeOffset.FromUnixTimeMilliseconds(Utc), name, detail + " " + State));
        if (events.Count > 80)
            events.RemoveRange(0, events.Count - 80);
        Db.Save(Log, events);
    }
    public string Diagnostics() => $"KIỂM TRA NHẬN DIỆN\r\nGhi lúc {DateTime.Now}\r\n\r\n{Status}\r\n{State}\r\nĐang chờ đọc nắp: {(openAt >= 0 ? "có" : "không")}\r\n{Settings.Describe}\r\nWindows phụ thuộc trình điều khiển để báo nắp. Không có tín hiệu không chứng minh nắp mở.\r\n{J.Warning}\r\n{Db.Error}\r\nTÍN HIỆU GẦN ĐÂY\r\n" +
    string.Join("\r\n", events.TakeLast(20).Where(x => x != null).Select(x => $"{x.at.LocalDateTime:G}  {x.name}  {x.detail}"));
    public void Stamp(long now, long utc)
    {
        Now = now;
        Utc = utc;
    }
    void Set(int p, long ms)
    {
        if (p != 1)
            Folded = false;
        Phase = p;
        Message = p switch
        {
            5 => "Nghỉ giữa phiên.",
            -3 => $"Phiên {Settings.work} phút sẽ tự bắt đầu sau {WelcomeSeconds} giây.",
            -2 => "Chờ màn hình sáng.",
            -1 => "Đến giờ nghỉ mắt.",
            0 => BreakName + " · " + LengthText,
            1 => "Nhắm mắt nhẹ.",
            3 => Countable ? $"Đang đếm lượt làm việc {Cycle.work} phút." : Snooze ? "Đang hoãn 5 phút." : "Đang thử 5 giây.",
            4 => "Đã nghỉ xong, chờ bấm Tiếp tục.",
            _ => Message
        };
        Deadline = Now + ms;
        HideWake = false;
    }
    void ClearPause()
    {
        Paused = false;
        PauseUntil = null;
        Db.Drop(PauseFile);
        Db.Drop(Snapshot);
    }
    void SavePause()
    {
        Db.Save(PauseFile, (Phase == 3 && Countable ? Remaining : Cycle.work * 60000).ToString());
        Db.Save(Snapshot, Cycle);
        Checkpoint(true);
    }
    void Work(string kind = "normal")
    {
        Snooze = kind == "snooze";
        Countable = kind == "normal";
        if (!Snooze)
        {
            if (Countable && rhythmDate != Today) SaveRhythm(0);
            Cycle = Settings;
            earned = second = false;
            Kind = Countable ? Scheduled((rhythmDate == Today ? worked : 0) + Cycle.work) : RestKind.Short;
        }
        if (testPause == null)
            Db.Drop(Held);
        J.Stop(Now, Snooze ? "Hoãn" : "Bắt đầu lại");
        if (!Ready)
        {
            Set(-2, 0);
            return;
        }
        if (Countable && carry > 0 && Cycle.midpoint > 0)
        {
            if (carry > SegmentSeconds * 1000) carry -= SegmentSeconds * 1000;
            else second = true;
        }
        Set(3, Snooze ? 300000 : Countable ? (carry > 0 ? carry : SegmentSeconds * 1000) : 5000);
        carry = 0;
        if (Countable || Snooze && !Testing)
        {
            J.Start(Now, Utc, Deadline);
            Trace("start-work", Snooze ? "Hoãn" : Cycle.work + " phút");
        }
    }
    void Prompt(string why = "Nghỉ sớm")
    {
        if (testPause == null)
            Db.Drop(Held);
        J.Stop(Now, why);
        Snooze = Countable = false;
        Set(-1, Cycle.notice * 1000);
    }
    void Next()
    {
        if (loop)
        {
            loop = false;
            Work("test");
            return;
        }
        if (Testing)
        {
            InterruptTest();
            return;
        }
        Work();
    }
    void Reset(long at)
    {
        J.Stop(Math.Min(Now, at), "Màn hình tắt");
        Set(-2, 0);
    }
    void ResetForAbsence(string why)
    {
        // Lock, dark, lid and suspend can all describe one departure.
        if (resetDuringAbsence) return;
        resetDuringAbsence = true;
        Hard(why);
    }
    void Hard(string why)
    {
        CompletedAt = -1;
        Folded = false;
        J.Stop(Now - last > 25000 ? last : Now, why);
        carry = 0;
        LastReset = why;
        if (Phase is -1 or 0 or 1 or 5 || Snooze || suspended?.phase is -1 or 0 or 1 or 5)
            J.Record(Today, "interrupted");
        suspended = null;
        pending = loop = false;
        SaveRhythm(0);
        second = earned = Snooze = false;
        Kind = Scheduled(Settings.work);
        Db.Drop(Held);
        if (Paused || testPause?.paused == true)
        {
            Paused = true;
            testPause = null;
            loop = false;
            Phase = 3;
            Countable = true;
            Snooze = false;
            Cycle = Settings;
            Message = "Đã tạm dừng. Phiên cũ đã kết thúc.";
            Remaining = SegmentSeconds * 1000;
            SavePause();
        }
        else
        {
            testPause = null;
            Reset(Now);
        }
        Checkpoint(true);
        Trace("reset", why);
    }
    public void Event(string e)
    {
        if (e is "open" or "close" && !(Sleeping && e == "open"))
            LastLidSignal = $"Tín hiệu gần nhất   ·   {(e == "open" ? "Mở" : "Đóng")} lúc {DateTimeOffset.FromUnixTimeMilliseconds(Utc).LocalDateTime:HH:mm:ss}";
        if (e is "sleep" or "close" or "lock" or "off" or "away" or "resume-auto")
            InterruptTest();
        switch (e)
        {
            case "sleep":
                if (Sleeping)
                    return;
                Sleeping = true;
                woken = openAt = -1;
                ResetForAbsence("Máy chuyển sang chế độ ngủ");
                break;
            case "resume-auto":
                if (!Sleeping && woken >= 0 && Now - woken < 2000)
                    return;
                AwaitDisplay = true;
                if (!Sleeping && (Phase != -2 || suspended != null))
                    ResetForAbsence("Windows thức sau khi mất tín hiệu ngủ");
                Sleeping = false;
                woken = Now;
                openAt = -1;
                break;
            case "resume-user":
                if (Sleeping)
                {
                    woken = Now;
                    Sleeping = false;
                }
                AwaitDisplay = false;
                break;
            case "resume":
                if (!Sleeping && woken >= 0)
                    return;
                Sleeping = false;
                woken = Now;
                break;
            case "off":
                Dark = true;
                break;
            case "on":
                Dark = false;
                if (!Sleeping)
                    AwaitDisplay = false;
                break;
            case "lock":
                Locked = true;
                break;
            case "unlock":
                Locked = false;
                break;
            case "away":
                Disconnected = true;
                break;
            case "back":
                Disconnected = false;
                break;
            case "close":
                lidAt = Now;
                openAt = -1;
                if (Closed != true)
                {
                    Closed = true;
                    ResetForAbsence("Đóng nắp máy");
                }
                break;
            case "open":
                if (Sleeping)
                    return;
                lidAt = Now;
                if (Closed == true)
                {
                    if (openAt < 0)
                        openAt = Now;
                }
                else
                    Closed = false;
                break;
        }
        if (e == "off" && Paused)
            ResetForAbsence("Màn hình tắt khi tạm dừng");
        else if (e == "lock" && ResetOnLock)
            ResetForAbsence("Khóa màn hình");
        else if (!Ready)
            Freeze();
        else
            Thaw();
        Checkpoint(true);
        Trace(e, e switch
        {
            "lock" => "Phiên vẫn khóa",
            "unlock" => "Phiên đã mở khóa",
            "resume" => "Windows báo thức máy",
            _ => ""
        });
    }
    public void Toggle()
    {
        if (!Ready || Testing) return;
        Folded = false;
        if (!Paused)
        {
            J.Stop(Now, "Tạm dừng");
            Message = "Đã tạm dừng.";
            Remaining = Math.Max(0, Deadline - Now);
            Paused = true;
            SavePause();
            return;
        }
        ClearPause();
        last = Now;
        Deadline = Now + Remaining;
        if (Phase == 3 && (Countable || Snooze && !Testing))
            J.Start(Now, Utc, Deadline);

        if (Phase == -3)
            Phase = -2;
        if (Phase == 4 && Auto)
            Next();
        Message = "Đã tiếp tục.";
        Checkpoint(true);
    }
    public void Mode(bool auto)
    {
        Auto = auto;
        Db.Save("next-mode.txt", auto ? "auto" : "manual");
        if (auto && Phase == 4 && !Paused)
            Next();
    }
    public void Wake()
    {
        Hint = !Hint;
        Db.Save("wake-hint.txt", Hint ? "on" : "off");
        if (!Hint && Phase == -3 && !Paused)
            Work();
    }
    public void Enter()
    {
        if (Panel && Phase == 4)
            Next();
    }
    public void Later()
    {
        if (!Testing && Panel && Phase == -1)
        {
            J.Record(Today, "snoozed");
            Work("snooze");
        }
    }
    public void Rest(bool lunch = false)
    {
        Folded = false;
        if (Panel || !Ready || Testing) return;
        if (Paused && Phase is 0 or 1 or 4 or 5 or -1)
        {
            Toggle();
            if (Phase == -1) Begin();
            return;
        }
        if (Snooze)
        {
            if (lunch) return;
            ClearPause();
            Prompt("Nghỉ ngay");
            Begin();
            return;
        }
        earned = false;
        if (Phase is -3 or -2 or 4)
            Cycle = Settings;
        if (lunch)
            Kind = RestKind.Lunch;
        else
            Kind = RestKind.Short;
        ClearPause();
        Prompt();
    }
    public void Restart(bool snooze = false)
    {
        if (snooze) { Later(); return; }
        if (!CanRestart) return;
        ClearPause();
        loop = false;
        last = Now;
        Work();
        Checkpoint(true);
    }
    public bool Save(Dur d)
    {
        if (d.Issue() != null) return false;
        var previous = Db.Text("durations.json");
        if (!Db.Save("durations.json", d, verify: true)) return false;
        if (!Db.Save(RhythmFile, new Rhythm(Today, 0), verify: true))
        {
            if (previous.Length == 0) Db.Drop("durations.json");
            else Db.Save("durations.json", previous, verify: true);
            return false;
        }
        carry = 0;
        suspended = null;
        Settings = d;
        rhythmDate = Today;
        worked = 0;
        J.Stop(Now, "Đổi thời lượng");
        ClearPause();
        pending = loop = false;
        testPause = null;
        Db.Drop(Held);
        last = Now;
        Skip = !Ready;
        Work();
        Checkpoint(true);
        return true;
    }
    public void Test(bool twice)
    {
        if (Testing || !Ready) return;
        testPause = Capture();
        if (!Paused)
            J.Stop(Now - last > 25000 ? last : Now, "Chạy thử");
        pending = true;
        loop = twice;
        Checkpoint(true);
        Tick();
    }
    public void Flush()
    {
        Checkpoint(true);
        J.Stop(Now - last > 25000 ? last : Now, "Đóng hoặc cập nhật ứng dụng");
        J.Flush();
        J.RetryCounters();
    }
    public void Tick(bool internalDisplay = false)
    {
        long before = last, gap = Now - last;
        last = Now;
        if (openAt >= 0 && Now - openAt >= 200 && !Sleeping && !AwaitDisplay && !Dark && !Locked && !Disconnected)
        {
            openAt = -1;
            Closed = false;
            Trace("lid", "Đã xác nhận mở");
        }
        if (NeedsFallback && internalDisplay)
        {
            Closed = null;
            Trace("lid", "Nắp: dùng tín hiệu màn hình tích hợp sau khi thức");
        }
        // Lid verification can make the session ready without another event.
        if (Ready) resetDuringAbsence = false;
        if (rhythmDate != Today && !Testing && Phase == 3 && Countable && (Paused || Now < Deadline))
        {
            J.Stop(gap > 25000 ? before : Now, "Sang ngày mới");
            Hard("Ngày mới");
            if (!Paused && Ready) Work();
        }
        if (Paused && !Testing && Ready && PauseUntil is long due && Utc >= due)
        {
            Toggle();
            return;
        }
        if (Paused && (!pending || !Ready))
            return;
        if (Phase != 4 && (gap > 25000 || gap < 0))
        {
            InterruptTest();
            if (Paused) return;
            if (Phase == 3 && Countable) Reset(before);
        }
        if (!Ready)
        {
            Freeze();
            return;
        }
        Thaw();
        if (pending)
        {
            Paused = pending = false;
            Work("test");
            return;
        }
        switch (Phase)
        {
            case -2:
                if (Hint && !Skip && !Editing)
                {
                    Set(-3, WelcomeSeconds * 1000);
                    Trace("wake-notice", $"Báo một lần, {WelcomeSeconds} giây");
                }
                else
                    Work();
                Skip = false;
                break;
            case -3:
                if (Now >= Deadline)
                    Work();
                break;
            case 3:
                J.Check(Now);
                if (Now >= Deadline)
                {
                    if (UpcomingMidpoint)
                    {
                        J.Stop(Now, "Nghỉ giữa phiên");
                        Countable = false;
                        Set(5, Cycle.midpoint * 1000);
                        break;
                    }
                    if (Countable)
                    {
                        earned = true;
                        SaveRhythm((rhythmDate == Today ? worked : 0) + Cycle.work);
                        Kind = Scheduled(worked);
                    }
                    Prompt(Countable ? Cycle.work == 20 ? "Đủ phiên 20 phút" : "Đủ phiên" : "Hết giờ hoãn/thử");
                }
                break;
            case 5:
                if (Now >= Deadline) CompleteRest(true, false);
                break;
            case -1:
                if (Now >= Deadline)
                    Begin();
                break;
            case 0:
                if (Now < Deadline)
                    break;
                if (LastSeconds > 0)
                {
                    Set(1, LastSeconds * 1000);
                    break;
                }
                goto case 1;
            case 1:
                if (Now >= Deadline) CompleteRest(false, true);
                break;
        }
        Checkpoint();
    }
}
