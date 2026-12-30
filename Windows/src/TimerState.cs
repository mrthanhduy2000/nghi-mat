partial class Engine
{
    const string SessionFile = "timer-state.json", RecoveryFile = "timer-recovery.json";
    record Saved(int phase, long ms, bool count, bool snooze, Dur cycle, RestKind kind,
                 bool paused, bool second, bool earned, long? until = null);
    record Session(int version, long at, string date, int minutes, Saved timer,
                   long revision = 0, bool frozen = false, bool resetWhileAway = false);
    long revision;
    Saved? suspended;
    long awaySince, lastCheckpoint;
    bool second, earned;
    public long? PauseUntil { get; private set; }
    public string PauseLabel => PauseUntil is long t && Paused ?
        $"Dừng tới {DateTimeOffset.FromUnixTimeMilliseconds(t).LocalDateTime:HH:mm}" : "Đã tạm dừng";
    public void PauseFor(int minutes)
    {
        if (minutes is not (15 or 30 or 60) || Testing || !Ready) return;
        PauseUntil = Utc + minutes * 60000L;
        if (!Paused) Toggle();
        else SavePause();
    }
    public bool Testing => testPause != null;
    public bool IsMidpoint => Phase == 5;
    public bool UpcomingMidpoint => Phase == 3 && Countable && Cycle.midpoint > 0 && !second;
    public int SegmentSeconds => Cycle.work * (Cycle.midpoint > 0 ? 30 : 60);
    public int SlotSeconds => Phase == 5 ? SegmentSeconds : Seconds + (UpcomingMidpoint ? SegmentSeconds : 0);
    internal int SessionCount => Cycle.longer / Cycle.work;
    internal int SessionNumber => Math.Max(0, worked / Cycle.work - (earned && Phase != 4 ? 1 : 0)) % SessionCount + 1;
    (int number, int count) shownSession;
    string sessionLabel = "";
    public string SessionLabel
    {
        get
        {
            if (Testing) return "Thử";
            var current = (SessionNumber, SessionCount);
            if (shownSession != current)
            {
                shownSession = current;
                sessionLabel = $"{current.SessionNumber}/{current.SessionCount}";
            }
            return sessionLabel;
        }
    }
    internal string ClockHeading => Paused ? PauseLabel : Phase switch
    {
        3 when Snooze => "Đang hoãn",
        3 when !Countable => "Đang thử",
        3 when Cycle.midpoint > 0 => second ? "Nửa sau phiên" : "Nửa đầu phiên",
        3 => "Đang làm việc",
        -1 => "Sắp nghỉ",
        -3 => "Chuẩn bị làm việc",
        4 => "Đã nghỉ xong",
        0 or 1 or 5 => BreakName,
        _ => "Chờ màn hình"
    };
    // A work deadline can be a notice, not yet the start of the break.
    internal string? ClockHint
    {
        get
        {
            if (Paused || !Ready || Phase is -2 or 4) return null;
            string action = Phase switch
            {
                3 when UpcomingMidpoint => "Nghỉ giữa phiên",
                3 => "Báo trước",
                -1 => "Bắt đầu nghỉ",
                -3 => "Bắt đầu làm việc",
                5 => "Bắt đầu nửa sau",
                0 when LastSeconds > 0 => "Nhắm mắt",
                _ => "Hết giờ nghỉ"
            };
            var local = DateTimeOffset.FromUnixTimeMilliseconds(Utc + Math.Max(0, Deadline - Now)).LocalDateTime;
            return $"{action} lúc {local:HH':'mm':'ss}";
        }
    }
    // A midpoint is half a work session, even when paused. A break requested early
    // can never light a completed segment. Waiting shows the next empty slot.
    internal double SessionFraction => Testing ? 0 : Phase switch
    {
        3 when Countable => Math.Clamp(1 - SlotSeconds / (60d * Cycle.work), 0, 1),
        5 => .5,
        4 => 0,
        _ => earned ? 1 : 0
    };
    internal string SessionContext => Testing ? "Chạy thử" :
        (Phase == 4 ? "Sắp tới phiên " : Phase == 5 ? "Giữa phiên " : earned ? "Sau phiên " : "Phiên ") + SessionLabel;
    internal bool GuidedBlink => Phase == 0 && Kind == RestKind.Short && FirstSeconds == 30 && LastSeconds == 0 && Seconds > 20;
    internal string RestStep => Phase is 0 or 1 && Kind == RestKind.Short && (LastSeconds > 0 || FirstSeconds == 30)
        ? Phase == 0 && (LastSeconds > 0 || GuidedBlink) ? "Bước 1/2" : "Bước 2/2"
        : "";
    public string NextReminder => UpcomingMidpoint ? "Nghỉ giữa phiên · 20 giây"
        : IsMidpoint ? $"Còn {SegmentSeconds / 60:00}:{SegmentSeconds % 60:00} làm việc" : $"{BreakName} · {LengthText}";
    public bool CanRestart => !Testing && Ready && (Phase == 3 && Countable || Phase is -2 or -3);
    public string LastReset { get; private set; } = "";
    public bool ResetOnLock { get; private set; }
    public void ToggleResetOnLock()
    {
        if (Db.Save("dark-lock.txt", ResetOnLock ? "off" : "on"))
            ResetOnLock = !ResetOnLock;
    }
    Saved Capture() => new(Phase, Paused ? Remaining : Math.Max(0, Deadline - Now),
        Countable, Snooze, Cycle, Kind, Paused, second, earned, PauseUntil);
    public bool Checkpoint(bool force = false)
    {
        if (!force && Now - lastCheckpoint < 15000) return true;
        var state = testPause ?? suspended ?? Capture();
        // Order writes independently of wall-clock changes and multiple events
        // in the same millisecond. An older, readable primary can be stale.
        var snapshot = new Session(1, Utc, rhythmDate, worked, state, ++revision,
                                   suspended != null || Testing || !Ready, resetDuringAbsence);
        if (Db.Save(SessionFile, snapshot, verify: true))
        {
            if (Db.Has(RecoveryFile)) Db.Drop(RecoveryFile);
        }
        else if (!Db.Save(RecoveryFile, snapshot, verify: true)) return false;
        lastCheckpoint = Now;
        return true;
    }
    bool ReadSession()
    {
        var versions = new[] { Db.Read<Session>(SessionFile), Db.Read<Session>(RecoveryFile) }
            .OfType<Session>().Where(v => v.revision is >= 0 and < 9000000000000000000)
            .OrderByDescending(v => v.revision).ThenByDescending(v => v.at).ToArray();
        revision = versions.FirstOrDefault()?.revision ?? 0;
        return versions.Any(RestoreSession);
    }
    bool RestoreSession(Session saved)
    {
        if (saved is not { version: 1, timer: { cycle: not null } s } || s.cycle != Settings ||
            saved.minutes is < 0 or > 1440 || saved.minutes % Settings.work != 0 ||
            saved.at < 0 || saved.at > Utc || !Enum.IsDefined(s.kind) ||
            !DateOnly.TryParseExact(saved.date, "yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture,
                System.Globalization.DateTimeStyles.None, out _)) return false;
        int max = s.phase switch
        {
            -2 or 4 => 0,
            -3 => 5000,
            -1 => Settings.notice * 1000,
            0 => s.kind switch
            {
                RestKind.Medium => Settings.mediumMin * 60000,
                RestKind.Long => Settings.longMin * 60000,
                RestKind.Lunch => 1500000,
                _ => Settings.far * 1000
            },
            1 when s.kind == RestKind.Short && Settings.closed > 0 => Settings.closed * 1000,
            3 when s.count != s.snooze => s.snooze ? 300000 : SegmentSeconds * 1000,
            5 when Settings.midpoint > 0 => Settings.midpoint * 1000,
            _ => -1
        };
        if (s.ms < 0 || s.ms > max) return false;
        if (s.until.HasValue && (!s.paused || s.until > saved.at + 3600000 || s.until < 0))
            s = s with { until = null };
        if (saved.date != Today && s.phase != 4) rhythmDate = saved.date;
        worked = saved.date == rhythmDate ? saved.minutes : 0;
        // Only suppress a repeated lock on restart when a reset is already on disk.
        resetDuringAbsence = !Ready && saved.resetWhileAway && worked == 0 &&
            (s.phase == -2 || s is { paused: true, phase: 3, count: true, second: false }
             && s.ms == SegmentSeconds * 1000);
        Restore(s, saved.frozen || !Ready ? 0 : Utc - saved.at);
        Checkpoint(true);
        return true;
    }
    // Work and snooze are frozen while the app is absent. Only real, unpaused
    // breaks consume wall time. Completing them still honors manual mode.
    void Restore(Saved s, long elapsed)
    {
        Paused = s.paused;
        PauseUntil = s.until;
        Countable = s.count;
        Snooze = s.snooze;
        Cycle = s.cycle;
        Kind = s.kind;
        second = s.second;
        earned = s.earned;
        if (s.phase == 3 && s.count && rhythmDate != Today)
        {
            Phase = 3;
            Hard("Ngày mới");
            if (Ready && !Paused) Work();
            return;
        }
        // Older builds saved up to five seconds for a welcome.
        long ms = s.phase == -3 ? Math.Min(s.ms, WelcomeSeconds * 1000) : s.ms;
        int phase = s.phase;
        if (!Paused && phase is 0 or 1 or 5)
        {
            ms -= elapsed;
            if (phase == 0 && ms <= 0 && LastSeconds > 0)
            {
                phase = 1;
                ms += LastSeconds * 1000;
            }
            if (ms <= 0)
            {
                CompleteRest(phase == 5, false);
                return;
            }
        }
        if (!Paused && phase == 4 && Auto) { Work(); return; }
        Set(phase, ms);
        Remaining = ms;
        if (Paused)
        {
            Message = "Đã tạm dừng.";
            SavePause();
        }
        else if (phase == 3 && (Countable || Snooze))
            J.Start(Now, Utc, Deadline);
    }
    void StartSecondHalf()
    {
        Countable = second = true;
        Snooze = earned = false;
        Set(3, SegmentSeconds * 1000);
        J.Start(Now, Utc, Deadline);
    }
    void CompleteRest(bool midway, bool play)
    {
        if (!Testing)
        {
            J.Record(Today, midway ? "midway" : Kind.ToString().ToLowerInvariant(), "completed");
        }
        if (midway)
        {
            if (rhythmDate == Today) StartSecondHalf();
            else Work();
            return;
        }
        if (play)
        {
            CompletedAt = Now;
            if (Options.Sound) Notify?.Invoke(Cue.Finish);
        }
        if (Auto || loop || testPause?.paused == true)
            Next();
        else
        {
            Set(4, 0);
            if (!Testing) Db.Save(Held, new { held = true });
        }
    }
    void InterruptTest()
    {
        pending = loop = false;
        if (testPause is not { } previous) return;
        testPause = null;
        Restore(previous, 0);
    }
    void Freeze()
    {
        if (suspended != null || Phase is -2 or 4 || Paused) return;
        suspended = Capture();
        awaySince = Now;
        J.Stop(Now - last > 25000 ? last : Now, "Màn hình tắt");
        Set(-2, 0);
    }
    void Thaw()
    {
        resetDuringAbsence = false;
        if (suspended is not { } s) return;
        long elapsed = Math.Max(0, Now - awaySince);
        suspended = null;
        if (elapsed >= 180000 && s.phase == 3 && s.count) Work();
        else Restore(s, 0);
    }
}
