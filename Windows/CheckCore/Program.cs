static class Program
{
    public static bool Quitting => true; // Never play audio in command-line tests.
    static int Main(string[] args) => args is ["--memory"] ? MemoryCheck.Run() : Tests.Run(args.FirstOrDefault() ?? "Results");
}
