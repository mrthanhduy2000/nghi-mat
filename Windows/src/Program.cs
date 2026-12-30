using System.IO.Pipes;
using System.Security.Principal;
using System.Text;
class Program
{
    public static bool Quitting;
    static string Exe => Environment.ProcessPath!;
    static string sandbox = Environment.GetEnvironmentVariable("NGHIMAT_TEST_ID") ?? "";
    static bool Lab => Guid.TryParseExact(sandbox, "N", out _);
    static string Root => Lab ? Path.Combine(Path.GetTempPath(), "Nghỉ mắt thử " + sandbox) : Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    static string Data => Path.Combine(Root, "NghiMatWindows");
    static string Bin => Path.Combine(Root, "Programs", "NghiMatWindows");
    static string Installed => Path.Combine(Bin, "NghiMat.exe");
    static string Link => Path.Combine(Lab ? Path.Combine(Root, "Startup") : Environment.GetFolderPath(Environment.SpecialFolder.Startup), "NghiMatWindows.lnk");
    static string Id => "NghiMatWindows." + WindowsIdentity.GetCurrent().User!.Value + (Lab ? sandbox : "");
    static Store db = new(Data);
    static bool InstalledHere => Exe.Equals(Installed, StringComparison.OrdinalIgnoreCase);
    public static bool StartupEnabled => File.Exists(Link) && !db.Has("stopped") && File.Exists(Installed);
    static string? reply;
    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length == 3 && args[1] == "--reply" && args[2].Length is > 0 and <= 15 && args[2].All(char.IsAsciiDigit))
            reply = Path.Combine(Path.GetTempPath(), $"NghiMat-{args[2]}.txt");
        Console.OutputEncoding = new UTF8Encoding(false);
        string cmd = args.FirstOrDefault() ?? (InstalledHere ? "worker" : "ui");
        try
        {
            Directory.CreateDirectory(Data);
            if (cmd == "verify" && args.Length == 2)
                return Tests.Run(Path.GetFullPath(args[1]));
            if (cmd == "ui")
                return Ui();
            if (cmd == "worker" && InstalledHere)
                return Worker();
            if (cmd == "settings")
            {
                if (Running(".ui") && Ask("settings") == "OK")
                    return 0;
                if (InstalledHere && StartupEnabled)
                {
                    if (!Running(".worker"))
                        Launch();
                    return Ask("settings") == "OK" ? 0 : 1;
                }
                return Ui(true);
            }
            using var gate = new Mutex(true, @"Global\" + Id + ".control", out var acquired);
            if (!acquired)
                throw new Exception("Đang xử lý một lệnh khác.");
            if (InstalledHere && cmd is "install" or "uninstall")
                throw new Exception("Hãy chạy lệnh từ thư mục giải nén.");
            string? result;
            switch (cmd)
            {
                case "install":
                    Install();
                    result = "Đã cài Nghỉ Mắt Windows và xác nhận bộ đếm đã khởi động.";
                    break;
                case "stop":
                    Stop();
                    result = "Đã tắt, kể cả lần đăng nhập tiếp theo.";
                    break;
                case "start":
                    if (!File.Exists(Installed))
                        throw new Exception("Chưa cài. Chạy install trước.");
                    if (!Running(".worker"))
                    {
                        if (Running(".ui"))
                            Stop();
                        Enable();
                        Launch();
                    }
                    else
                        Enable();
                    result = "Đã bật lại Nghỉ Mắt Windows.";
                    break;
                case "uninstall":
                    Stop();
                    if (File.Exists(Installed))
                        File.Delete(Installed);
                    foreach (var file in "last-error.log status.txt test.once loop.once pause.txt pause-durations.json upgrade-session.json timer-state.json timer-recovery.json next-mode.txt ready flush.request manual-wait.json lid-state.json detection-log.json label.txt stopped".Split(' '))
                        db.Drop(file);
                    foreach (var f in Directory.EnumerateFiles(Data, "choice.*"))
                        File.Delete(f);
                    if (Directory.Exists(Bin) && !Directory.EnumerateFileSystemEntries(Bin).Any())
                        Directory.Delete(Bin);
                    result = "Đã gỡ Nghỉ Mắt Windows. Lịch sử còn ở " + Data;
                    break;
                case "diagnose":
                    result = Ask(cmd) ?? "Bộ nhắc chưa chạy.\r\n" + db.Text("status.txt") + "\r\n" + db.Text("detection-log.json");
                    break;
                case "log":
                    result = db.Text("last-error.log");
                    break;
                case "status":
                case "test":
                case "loop-test":
                    result = Ask(cmd) ?? throw new Exception("Bộ nhắc chưa chạy.");
                    break;
                default:
                    throw new Exception("install | test | loop-test | status | diagnose | log | stop | start | uninstall");
            }
            Output(result);
            return 0;
        }
        catch (Exception ex)
        {
            if (cmd is "ui" or "worker")
                db.Save("last-error.log", ex.ToString());
            Output(ex.Message);
            return 1;
        }
    }
    static void Output(string text)
    {
        if (Lab)
            File.WriteAllText(Path.Combine(Root, "result.txt"), text);
        if (reply != null)
            File.WriteAllText(reply, text + Environment.NewLine);
        else
            Console.WriteLine(text);
    }
    static int Ui(bool showSettings = false)
    {
        using var mutex = new Mutex(true, @"Global\" + Id + ".ui", out bool first);
        if (!first)
            return 0;
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        using var desktop = new Desktop(app, db);
        if (showSettings)
            app.Dispatcher.InvokeAsync(() => desktop.Command("settings"));
        _ = Task.Run(async () =>
        {
            while (!Quitting)
                try
                {
                    using var server = new NamedPipeServerStream(Id, PipeDirection.InOut, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
                    await server.WaitForConnectionAsync();
                    using var reader = new StreamReader(server, leaveOpen: true);
                    using var writer = new StreamWriter(server, leaveOpen: true);
                    string cmd = await reader.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(3)) ?? "";
                    var reply = await app.Dispatcher.InvokeAsync(() => desktop.Command(cmd));
                    await writer.WriteLineAsync(System.Text.Json.JsonSerializer.Serialize(reply));
                    await writer.FlushAsync();
                }
                catch (Exception ex) { if (!Quitting) { db.Save("last-error.log", ex.Message); await Task.Delay(100); } }
        });
        return app.Run();
    }
    static string? Ask(string cmd, int timeout = 700)
    {
        try
        {
            using var pipe = new NamedPipeClientStream(".", Id, PipeDirection.InOut, PipeOptions.CurrentUserOnly | PipeOptions.Asynchronous);
            pipe.Connect(timeout);
            var writer = new StreamWriter(pipe, leaveOpen: true);
            using var reader = new StreamReader(pipe, leaveOpen: true);
            writer.WriteLine(cmd);
            writer.Flush();
            var line = reader.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(3)).GetAwaiter().GetResult();
            return line == null ? null : System.Text.Json.JsonSerializer.Deserialize<string>(line);
        }
        catch (Exception ex) when (ex is IOException or TimeoutException) { return null; }
    }
    static Process Spawn(string cmd) => Process.Start(new ProcessStartInfo(Installed, cmd) { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true, WorkingDirectory = Bin })!;
    static int Worker()
    {
        using var mutex = new Mutex(true, @"Global\" + Id + ".worker", out bool first);
        if (!first)
            return 0;
        for (int attempt = 0; attempt <= 3 && !db.Has("stopped"); attempt++)
        {
            using var p = Spawn("ui");
            p.WaitForExit();
            if (p.ExitCode == 0 || db.Has("stopped"))
                return 0;
            if (attempt < 3)
                for (int j = 0; j < 120 && !db.Has("stopped"); j++)
                    Thread.Sleep(250);
        }
        return 1;
    }
    static bool Running(string suffix)
    {
        if (!Mutex.TryOpenExisting(@"Global\" + Id + suffix, out var m))
            return false;
        m.Dispose();
        return true;
    }
    static void Stop(bool upgrade = false)
    {
        if (!db.Save("stopped", "1"))
            throw new IOException(db.Error);
        // Keep the login link until the worker has really stopped.
        if (upgrade && Lab && Environment.GetEnvironmentVariable("NGHIMAT_STOP_FAILURE") == "1")
            throw new IOException("Giả lập lỗi dừng khi nâng cấp.");
        var watch = Stopwatch.StartNew();
        while (Running(".ui") || Running(".worker"))
        {
            if (watch.ElapsedMilliseconds > 12000)
                throw new Exception("Chưa dừng được bộ nhắc. Đã giữ tệp chương trình.");
            if (Running(".ui"))
            {
                // Pre-5.0 does not implement preparation and returns its status instead.
                if (upgrade && Ask("prepare-upgrade", 500) == "SAVE_FAILED")
                    throw new IOException("Không ghi được trạng thái. Giữ lại bản đang chạy.");
                Ask("quit", 300);
            }
            Thread.Sleep(150);
        }
        if (!upgrade) File.Delete(Link);
        Thread.Sleep(100);
    }
    static void Enable()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Link)!);
        string next = Link + "." + Guid.NewGuid().ToString("N") + ".lnk";
        try
        {
            Shortcut.Create(next, Installed, Bin);
            File.Move(next, Link, true);
        }
        finally { File.Delete(next); }
        if (!File.Exists(Link))
            throw new IOException("Không tạo được lối tắt Startup.");
        db.Drop("stopped");
    }
    static void Launch()
    {
        db.Drop("ready");
        using var p = Spawn("worker");
        var watch = Stopwatch.StartNew();
        while (!p.HasExited && watch.ElapsedMilliseconds < 12000)
        {
            if (db.Has("ready") && Ask("ready", 300) == "OK" && !p.HasExited)
                return;
            Thread.Sleep(150);
        }
        throw new Exception("Bản mới không khởi động. " + db.Text("last-error.log"));
    }
    static void Install()
    {
        Directory.CreateDirectory(Bin);
        var token = Guid.NewGuid().ToString("N");
        string stage = Installed + token + ".stage", backup = Installed + token + ".bak";
        bool had = File.Exists(Installed), running = Running(".worker"), portable = Running(".ui") && !running;
        byte[]? old = File.Exists(Link) ? File.ReadAllBytes(Link) : null;
        var stopped = db.Has("stopped") ? File.ReadAllBytes(db.PathOf("stopped")) : null;
        bool replaced = false, committed = false;
        void RestoreLogin()
        {
            if (stopped == null)
                File.Delete(db.PathOf("stopped"));
            else
                File.WriteAllBytes(db.PathOf("stopped"), stopped);
            if (old == null)
                File.Delete(Link);
            else if (!File.Exists(Link) || !File.ReadAllBytes(Link).SequenceEqual(old))
            {
                Directory.CreateDirectory(Path.GetDirectoryName(Link)!);
                string temp = Link + token + ".tmp";
                try
                {
                    File.WriteAllBytes(temp, old);
                    File.Move(temp, Link, true);
                }
                finally { File.Delete(temp); }
            }
        }
        try
        {
            File.Copy(Exe, stage);
            if (new FileInfo(stage).Length != new FileInfo(Exe).Length)
                throw new IOException("Tệp tạm chưa đủ.");
            if (had)
                File.Copy(Installed, backup);
            try
            {
                Stop(upgrade: true);
                File.Move(stage, Installed, true);
                replaced = true;
                File.Delete(db.PathOf("stopped"));
                Launch();
                if (Lab && Environment.GetEnvironmentVariable("NGHIMAT_ROLLBACK") == "1")
                    throw new Exception("Giả lập lỗi nâng cấp");
                if (!had || old != null && stopped == null)
                    Enable();
                else
                    File.Delete(Link); // Respect a prior opt-out of login startup.
                committed = true;
            }
            catch (Exception failure)
            {
                try
                {
                    if (replaced)
                    {
                        Stop();
                        if (had)
                            File.Move(backup, Installed, true);
                        else
                            File.Delete(Installed);
                    }
                    committed = true;
                }
                finally { RestoreLogin(); }
                if (running && !Running(".worker") && !Running(".ui"))
                    Launch();
                if (portable && !Running(".ui"))
                    Process.Start(Exe, "ui");
                throw new Exception(failure.Message + " Đã phục hồi trạng thái trước.");
            }
        }
        finally
        {
            File.Delete(stage);
            // Keep the only known-good executable if reversing the replacement failed.
            if (!replaced || committed)
                File.Delete(backup);
        }
    }
}
