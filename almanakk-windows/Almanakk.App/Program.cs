namespace Almanakk.Skjerm;

public static class Program
{
    /// <summary>
    /// «--prove»: falsk server, oppdiktede data og egen datamappe. Ingen nettverkskall, ingen lenker eller varsler i Windows.
    /// «--prove --i-kurven --bilde &lt;side&gt; &lt;fil&gt; [bredde] [høyde]» åpner siden, tar bilde av vinduet og avslutter.
    /// «--prove --i-kurven --selvtest &lt;fil&gt;» prøver skjermene, skriver svarene og avslutter med 1 når noe er feil.
    /// </summary>
    public static bool Prove { get; private set; }
    internal static (string Side, string Fil, int Bredde, int Hoyde)? Bilde { get; private set; }
    /// <summary>Fila selvtesten skriver til.</summary>
    internal static string? Selvtest { get; private set; }
    /// <summary>Vinduet styres av bildet eller selvtesten, og kan aldri bli det aktive.</summary>
    internal static bool UtenVindu => Bilde != null || Selvtest != null;

    [STAThread]
    public static int Main(string[] args)
    {
        Prove = args.Contains("--prove");
        int i = Array.IndexOf(args, "--bilde");
        if (Prove && i >= 0 && args.Length > i + 2)
            Bilde = (args[i + 1], args[i + 2], args.Length > i + 3 && int.TryParse(args[i + 3], out int b) ? b : 1100, args.Length > i + 4 && int.TryParse(args[i + 4], out int h) ? h : 800);
        int t = Array.IndexOf(args, "--selvtest");
        if (Prove && t >= 0 && args.Length > t + 1) Selvtest = args[t + 1];
        // Vinduet skal aldri bli det aktive når det tas bilde: da ville det fått tastetrykkene til den som bruker PC-en
        // Uten --prove ville det dessuten vært de ekte dataene
        if ((i >= 0 || t >= 0) && (!UtenVindu || !args.Contains(UpdateService.IKurvenArgument))) { Console.Error.WriteLine("Slik: --prove " + UpdateService.IKurvenArgument + " --bilde <side> <fil>, eller --selvtest <fil>"); return 2; }
        // Egen Id i prøvemodus: da deler den verken mappe, innlogging eller åpent vindu med den ekte appen
        string id = !Prove ? "Almanakk" : !UtenVindu ? "AlmanakkProve" : Bilde != null ? "AlmanakkBilde" : "AlmanakkSelvtest";
        int kode = Oppstart.Kjor(new AppOppsett
        {
            Id = id, Navn = "Almanakk", Release = "almanakk-windows", FeilApp = "almanakk", Ikon = @"Assets\Almanakk.ico",
            Toppfarge = Ui.Topp, Topptekst = Ui.Topptekst, Bredde = Bilde?.Bredde ?? 1200, Hoyde = Bilde?.Hoyde ?? 860,
            SendFeil = !Prove, LagSupabase = Prove ? () => new Skjerm.Prove.FalskSupabase(Bilde?.Side != "logginn") : null,
            ErOpptatt = () => Skall.Naa?.ErOpptatt == true,
            ForAvslutning = () => Skall.Naa?.AvsluttAsync() ?? Task.CompletedTask,
            VedAvlogging = () => Skall.Naa?.VedAvlogging(),
            VedAvinstallering = Prove ? null : Lenker.Fjern,
            VedKurvklikk = () => Skall.Naa?.Kurvpanel(),
        }, args, () => new App());
        return kode != 0 ? kode : Environment.ExitCode;
    }
}
