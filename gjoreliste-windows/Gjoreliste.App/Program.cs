using Gjoremal.Prove;

namespace Gjoremal;

public static class Program
{
    private static string[] _args = Array.Empty<string>();

    /// <summary>
    /// Prøvemodus (--prove): oppdiktede data i minnet, egen datamappe og ingen nettkall. «--bilde side fil» tar bilde av en side
    /// og avslutter. Se README.md.
    /// </summary>
    internal static bool Prove { get; private set; }

    [STAThread]
    public static int Main(string[] args)
    {
        _args = args;
        Prove = args.Contains("--prove");
        // Uten --i-kurven aktiveres vinduet ved oppstart, og da kunne det fått det Tor skriver
        if (args.Contains("--bilde") && (!Prove || !args.Contains(UpdateService.IKurvenArgument))) return 2;
        return Oppstart.Kjor(new AppOppsett
        {
            Id = Prove ? "GjoremalProve" : "Gjoremal",
            Navn = "Gjøremål",
            Release = Prove ? "finnes-ikke" : "gjoreliste-windows",
            FeilApp = "gjoreliste",
            Toppfarge = ColorHelper.FromArgb(255, 0x04, 0x34, 0x2C),
            Topptekst = ColorHelper.FromArgb(255, 0x9F, 0xE1, 0xCB),
            Aksent = ColorHelper.FromArgb(255, 0x1D, 0x9E, 0x75),
            Mikrofontekst = "Snakk: kommando eller ny oppgave (Ctrl+M)",
            Ikon = @"Assets\Gjoremal.ico",
            Bredde = 1100,
            Hoyde = 800,
            SendFeil = !Prove,
            LagSupabase = Prove ? () => new FalskSupabase(Etter("--bilde") != "innlogging") : null,
            ErOpptatt = () => Skall.Felles?.ErOpptatt == true,
            ForAvslutning = () => Skall.Felles?.AvsluttAsync() ?? Task.CompletedTask,
            VedAvlogging = () => Skall.Felles?.LagreNaa(),
            VedAvinstallering = Lenkemottak.Fjern,
        }, args, () => new App());
    }

    private static string? Etter(string navn, int nr = 1)
    {
        int i = Array.IndexOf(_args, navn);
        return i >= 0 && i + nr < _args.Length ? _args[i + nr] : null;
    }

    internal static UIElement LagSkall()
    {
        if (!Prove)
        {
            var filer = Appvert.Supabase is SupabaseKlient k ? new SupabaseFillager(k.TilgangEllerNullAsync) : null;
            var motor = new Motor(Appvert.Supabase, new Motoroppsett
            {
                Mappe = AppOppsett.Felles.Mapper.Data, Filer = filer,
                Feillogg = (sted, melding, feil) =>
                {
                    if (feil != null) Logg.Feil(sted + ": " + melding, feil);
                    Feillogg.Send(sted, melding, feil == null ? null : new Dictionary<string, string> { ["feil"] = feil.ToString() });
                },
            });
            var skall = new Skall(motor);
            Lenkemottak.Registrer();
            OppgaveSide.RyddVedlegg();
            Appvert.StartetIgjen += skall.AapneLenke;
            skall.AapneLenke(string.Join(' ', _args));
            return skall;
        }

        string side = Etter("--bilde") ?? Etter("--side") ?? "hoved";
        var db = (FalskSupabase)Appvert.Supabase;
        Provedata.Fyll(db, side);
        // Som et trykk på et varsel som startet appen: kommer før vinduet finnes
        if (side == "selvtest") Appvert.PaaVinduet("Prøve", Selvtest.TrykketFoerVinduet);
        Bevegelse.Av = _args.Contains("--bilde");
        var prove = new Skall(new Motor(db, new Motoroppsett
        {
            Disk = Provedata.Disk(side, Bilder.Liste(side)), Klokke = new Proveklokke(), Filer = new FalsktFillager(), Tilfeldig = () => 0.9999,
            Feillogg = (sted, melding, feil) => Logg.Info("Prøve: " + sted + ": " + melding + " " + feil),
        }));
        prove.Loaded += async (_, _) => await Bilder.VisAsync(prove, side, Etter("--bilde", 2));
        if (_args.Contains("--bilde")) Bilder.VisUtenFokus(prove);
        return prove;
    }
}
