using System.Text;
enum Melody
{
    Mist, Wood, Bell
}
enum Cue
{
    Start, Finish
}

static class Chime
{
    // Two rising notes signify the end, a single soft note is optional at the start.
    public static string Title(Melody m) => m switch
    {
        Melody.Wood => "Mộc",
        Melody.Bell => "Ngân dài",
        _ => "Sương mai"
    };
    [DllImport("winmm.dll", EntryPoint = "PlaySoundW")]
    static extern bool PlaySound(byte[]? wave, nint module, uint flags);
    static int revision;
    static int playing;
    static readonly SemaphoreSlim channel = new(1);
    public static void Stop()
    {
        Interlocked.Increment(ref revision);
        if (Volatile.Read(ref playing) != 0)
            PlaySound(null, 0, 0);
    }
    public static async Task<bool> Play(Comfort options, Cue cue, bool sample = false)
    {
        Stop();
        int ticket = Volatile.Read(ref revision);
        await channel.WaitAsync();
        try
        {
            return await Task.Run(() =>
            {
                var wav = Render(options.Tone, options.Level, cue);
                if (ticket != Volatile.Read(ref revision) || Program.Quitting)
                    return false;
                Volatile.Write(ref playing, 1);
                try
                {
                    // SND_MEMORY | SND_NODEFAULT | SND_SYNC. Windows handles output routing and mute.
                    if (ticket != Volatile.Read(ref revision))
                        return false;
                    return PlaySound(wav, 0, 0x0006);
                }
                finally { Volatile.Write(ref playing, 0); }
            });
        }
        catch { return false; }
        finally { channel.Release(); }
    }
    public static byte[] Render(Melody tone, int amount, Cue cue)
    {
        const int rate = 44100;
        bool start = cue == Cue.Start;
        double[] notes = start ? [440] : tone switch
        {
            Melody.Wood => [523.25, 659.25],
            Melody.Bell => [392, 493.88, 587.33],
            _ => [523.25, 783.99]
        };
        double spacing = tone switch
        {
            Melody.Wood => .24,
            Melody.Bell => .37,
            _ => .34
        };
        double tail = tone switch
        {
            Melody.Wood => .69,
            Melody.Bell => 1.68,
            _ => 1.24
        };
        int frames = (int)(rate * (.07 + (notes.Length - 1) * spacing + tail));
        using var buf = new MemoryStream(44 + frames * 2);
        using var writer = new BinaryWriter(buf, Encoding.ASCII, true);
        writer.Write("RIFF"u8);
        writer.Write(36 + frames * 2);
        writer.Write("WAVEfmt "u8);
        writer.Write(16);
        writer.Write((short)1);
        writer.Write((short)1);
        writer.Write(rate);
        writer.Write(rate * 2);
        writer.Write((short)2);
        writer.Write((short)16);
        writer.Write("data"u8);
        writer.Write(frames * 2);
        double gain = (start ? .22 : .34) * Math.Clamp(amount, 0, 100) / 100;
        for (int i = 0; i < frames; i++)
        {
            double t = i / (double)rate - .07, sum = 0;
            for (int k = 0; k < notes.Length; k++)
            {
                double x = t - k * spacing;
                if (x < 0 || x >= tail)
                    continue;
                double a = Math.Tau * x * notes[k];
                double over = tone switch
                {
                    Melody.Wood => .28 * Math.Sin(a * 3.02) + .1 * Math.Sin(a * 4.8),
                    Melody.Bell => .19 * Math.Sin(a * 2.01) + .16 * Math.Sin(a * 3.99),
                    _ => .18 * Math.Sin(a * 2) + .07 * Math.Sin(a * 3)
                };
                double env = (1 - Math.Exp(-x * 150)) * Math.Exp(-5.6 * x / tail) * Math.Min(1, (tail - x) / .06);
                sum += env * (Math.Sin(a) + over * Math.Exp(-x * 6) + .1 * Math.Sin(a * 1.003));
            }
            writer.Write((short)(32767 * Math.Clamp(gain * sum, -.92, .92)));
        }
        // Capacity is exactly the WAV header and PCM frames. Reuse that array
        // instead of allocating a second large object on every notification.
        return buf.GetBuffer();
    }
}
