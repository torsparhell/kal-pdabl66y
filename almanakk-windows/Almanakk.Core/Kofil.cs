namespace Almanakk.Core;

/// <summary>Id-en Google ga en hendelse som hadde en annen id på skjermen. <paramref name="Serie"/> er satt når den ble en del av en serie.</summary>
public sealed record EkteId(string Id, string? Serie);

/// <summary>En avvist vakt i TPO: serveren skal lage gjøremålet om e-post til Tjenestekontoret.</summary>
public sealed record Tpopost(Guid Id, string Tekst);

/// <summary>Alt som ikke er sendt, og det som trengs for å sende det riktig. Én fil, så delene alltid stemmer med hverandre.</summary>
public sealed record Kotilstand
{
    /// <summary>Kontoen endringene hører til (hashet). De sendes aldri med en annen.</summary>
    public string? Eier { get; set; }
    public List<Koendring> Ko { get; init; } = [];
    /// <summary>Endringene Google avviste. De ligger her til Tor prøver igjen eller forkaster dem.</summary>
    public List<Koendring> Avviste { get; init; } = [];
    public Dictionary<string, EkteId> Ider { get; init; } = [];
    public List<Tpopost> Tpo { get; init; } = [];
    /// <summary>Bare i reservefila: den har alt, også det som sto i hovedfila.</summary>
    public bool Hel { get; init; }
}

/// <summary>
/// Køen på disken. Er fila låst, regnes den aldri som tom og skrives aldri over: det nye legges i en reservefil ved siden av,
/// og de to slås sammen når fila kan leses. Ingenting sendes før da, ellers kunne rekkefølgen blitt feil.
/// </summary>
internal sealed class Kolager(string fil, Action<string> logg)
{
    private string Reserve => fil + ".venter";
    private bool _meldt;

    public Kotilstand Alt { get; private set; } = new();
    /// <summary>Usant så lenge fila finnes, men ikke kan leses.</summary>
    public bool Lest { get; private set; }

    /// <summary>Leser fila hvis det ikke er gjort. <paramref name="nye"/> er endringene som kom til fra disken.</summary>
    public bool Les(out IReadOnlyList<Koendring> nye)
    {
        nye = [];
        if (Lest) return true;
        bool forste = Alt.Ko.Count == 0 && Alt.Tpo.Count == 0 && Alt.Avviste.Count == 0;
        if (forste)
        {
            var (rstatus, reserve) = Js.LesNoye<Kotilstand>(Reserve);
            if (rstatus == Filstatus.Laast) return Laast();
            if (rstatus == Filstatus.Uleselig && !TaVarePaa(Reserve)) return Laast();
            if (reserve != null) Alt = reserve with { Hel = false };
            if (reserve is { Hel: true }) { nye = Alt.Ko; Lest = true; Skriv(); return true; }
        }
        var (status, der) = Js.LesNoye<Kotilstand>(fil);
        if (status == Filstatus.Laast) return Laast();
        if (status == Filstatus.Uleselig)
        {
            if (!TaVarePaa(fil)) return Laast();
            logg("Køen kunne ikke leses. En kopi er tatt vare på.");
        }
        if (der != null)
        {
            var mine = Alt;
            Alt = der with { Hel = false, Eier = der.Eier ?? mine.Eier };
            Alt.Ko.AddRange(mine.Ko.ExceptBy(der.Ko.Select(o => o.Id), o => o.Id));
            Alt.Avviste.AddRange(mine.Avviste.ExceptBy(der.Avviste.Select(o => o.Id), o => o.Id));
            Alt.Tpo.AddRange(mine.Tpo.ExceptBy(der.Tpo.Select(o => o.Id), o => o.Id));
            foreach (var (k, v) in mine.Ider) Alt.Ider[k] = v;
        }
        nye = Alt.Ko;
        Lest = true;
        if (File.Exists(Reserve)) Skriv();
        return true;
    }

    private bool Laast()
    {
        if (!_meldt) logg("Køen er låst av et annet program. Den leses når den er ledig, og ingenting er skrevet over.");
        _meldt = true;
        return false;
    }

    private static bool TaVarePaa(string f)
    {
        try { File.Copy(f, f + ".uleselig-" + DateTime.Now.ToString("yyyyMMdd-HHmmss"), true); return true; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    public void Skriv()
    {
        if (Lest && Js.SkrivFil(fil, Alt)) { if (File.Exists(Reserve)) Js.SlettFil(Reserve); return; }
        if (!Js.SkrivFil(Reserve, Alt with { Hel = Lest })) logg("Køen kunne ikke lagres på disken.");
    }

    /// <summary>Begynner på nytt (Tor logget ut, eller en annen konto logget inn).</summary>
    public void Bytt(Kotilstand ny) { Alt = ny; Lest = true; Skriv(); }

    private string Kontofil(string eier) => Path.Combine(Path.GetDirectoryName(fil)!, "almanakk-ko-" + eier + ".json");

    /// <summary>
    /// Legger det usendte til side for kontoen det hører til, og henter fram det den nye kontoen hadde liggende. Usant når det
    /// ikke gikk; da er ingenting endret.
    /// </summary>
    public bool ByttEier(string ny)
    {
        if (!Lest) return false;
        var (status, der) = Js.LesNoye<Kotilstand>(Kontofil(ny));
        if (status == Filstatus.Laast || (status == Filstatus.Uleselig && !TaVarePaa(Kontofil(ny)))) return false;
        if (Alt.Eier is { } gammel && (Alt.Ko.Count > 0 || Alt.Avviste.Count > 0 || Alt.Tpo.Count > 0) && !Js.SkrivFil(Kontofil(gammel), Alt)) return false;
        Bytt((der ?? new()) with { Eier = ny, Hel = false });
        Js.SlettFil(Kontofil(ny));
        return true;
    }
}
