using System.Text.Json.Serialization;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>Fast sted for været.</summary>
public sealed record Vaersted(string Navn, double Bredde, double Lengde);

/// <summary>Hva som vises av en nattevakt på dagen den slutter.</summary>
public enum Vaktslutt { Skjult, Avkortet, HeleTeksten }
public enum VaktsluttStil { Skravert, Lysere, Vanlig }
public enum Utseende { System, Lyst, Moerkt }

/// <summary>Alt som huskes mellom gangene. Deler av det synkes mellom enhetene (<see cref="Oppsettsynk"/>).</summary>
public sealed class Innstillinger
{
    public HashSet<string> SkjulteKalendere { get; set; } = [];
    /// <summary>Kalenderen nye hendelser havner i.</summary>
    public string? Standardkalender { get; set; }
    public List<Kalendersett> Sett { get; set; } = [];
    /// <summary>Settet som vises nå (null = alle kalendere). Gjelder bare denne PC-en.</summary>
    public Guid? AktivtSett { get; set; }
    public Utseende Utseende { get; set; }
    public bool VisVaer { get; set; } = true;
    public Vaersted? Vaersted { get; set; }
    public bool Varsler { get; set; }
    public int VarselMinutter { get; set; } = 10;
    public bool SkjulBursdager { get; set; }
    /// <summary>Googles id, eller seriens id.</summary>
    public HashSet<string> SkjulteHendelser { get; set; } = [];

    public Vaktslutt Vaktslutt { get; set; }
    public VaktsluttStil VaktsluttStil { get; set; }
    /// <summary>Dobbeltturer slutter midt i den siste ruta i stedet for å fylle den.</summary>
    public bool KortDobbelttur { get; set; } = true;
    public Visning Visning { get; set; } = Visning.Maaned;
    public bool VisPanel { get; set; } = true;

    /// <summary>Når noe som synkes sist ble endret her, og hva serveren hadde sist.</summary>
    public DateTimeOffset Endret { get; set; }
    public DateTimeOffset ServerSist { get; set; }
    public DateTimeOffset LokaltSendt { get; set; }

    public bool HurtigknapperForhaandsvalgt { get; set; }
    public HashSet<string> DigitaltForsokt { get; set; } = [];
    public string? SistMoterom { get; set; }
    /// <summary>Varsler om reisetid: hendelsens id → starten varselet gjaldt.</summary>
    public Dictionary<string, Reisevarsel> Reisevarsler { get; set; } = [];

    [JsonIgnore] public Kalendersett? Aktivt => AktivtSett is { } id ? Sett.FirstOrDefault(s => s.Id == id) : null;
    [JsonIgnore] public string AktivtNavn => Aktivt?.Navn ?? "Alle kalendere";

    public static readonly IReadOnlyList<int> Varselvalg = [0, 5, 10, 15, 30, 60, 120];
}

/// <summary>Et varsel «Tid å dra» Tor har satt på en hendelse.</summary>
public sealed record Reisevarsel(string HendelseId, string Tittel, DateTimeOffset Start, DateTimeOffset Naar, string Tekst, string Sted);

/// <summary>Innstillingene med lagring og hendelse når noe endres.</summary>
public sealed class Innstillingslager
{
    private readonly Innstillingsfil<Innstillinger> _fil;
    private readonly Func<DateTimeOffset> _naa;

    public Innstillingslager(string fil, Func<DateTimeOffset>? klokke = null, Action<string>? logg = null)
    {
        _naa = klokke ?? (() => DateTimeOffset.Now);
        _fil = new Innstillingsfil<Innstillinger>(fil, logg);
        if (!Verdi.HurtigknapperForhaandsvalgt)
            Endre(v => { v.HurtigknapperForhaandsvalgt = true; ForhaandsvelgKnapper(v); }, synkes: false);
    }

    public Innstillinger Verdi => _fil.Verdi;

    /// <summary>Noe er endret. Sant når det skal synkes til de andre enhetene.</summary>
    public event Action<bool>? Endret;

    /// <param name="synkes">Valg som gjelder alle enhetene. False for det som bare gjelder denne PC-en, og for det som kom fra serveren.</param>
    public void Endre(Action<Innstillinger> endring, bool synkes = true)
    {
        string foer = synkes ? Synket(Verdi) : "";
        endring(Verdi);
        // Bare en ekte endring stemples. Ellers ville et valg som gjelder denne PC-en, ha overskrevet nyere oppsett fra telefonen
        synkes = synkes && Synket(Verdi) != foer;
        if (synkes) Verdi.Endret = _naa();
        _fil.Lagre();
        Endret?.Invoke(synkes);
    }

    /// <summary>«Jobb» får tog og «Privat»/«Hverdag» får person som hurtigknapp, bare når settet ikke har ikon fra før.</summary>
    /// <summary>Feltene som deles med iPhone og Mac.</summary>
    private static string Synket(Innstillinger v) => System.Text.Json.JsonSerializer.Serialize(new
    {
        v.Sett, v.Standardkalender, Skjulte = v.SkjulteKalendere.Order(StringComparer.Ordinal), v.VisVaer, v.Vaersted, v.Varsler,
        v.VarselMinutter, v.SkjulBursdager, Hendelser = v.SkjulteHendelser.Order(StringComparer.Ordinal),
    });

    internal static void ForhaandsvelgKnapper(Innstillinger v)
    {
        for (int i = 0; i < v.Sett.Count; i++)
            if (v.Sett[i].Ikon == null && v.Sett[i].Navn.Trim().ToLowerInvariant() switch { "jobb" => "tram", "privat" or "hverdag" => "person", _ => null } is { } ikon)
                v.Sett[i] = v.Sett[i] with { Ikon = ikon };
    }

    // ---- Kalendersett ----

    public Kalendersett NyttSett(IEnumerable<string> alleKalendere)
    {
        var navn = Verdi.Sett.Select(s => s.Navn).ToHashSet();
        string n = "Nytt sett";
        for (int i = 2; navn.Contains(n); i++) n = "Nytt sett " + i;
        var s = new Kalendersett { Navn = n, Kalendere = alleKalendere.TilListe() };
        Endre(v => v.Sett.Add(s));
        return s;
    }

    public void EndreSett(Kalendersett s) => Endre(v =>
    {
        int i = v.Sett.FindIndex(x => x.Id == s.Id);
        if (i >= 0) v.Sett[i] = s;
    });

    public void SlettSett(Guid id) => Endre(v =>
    {
        v.Sett.RemoveAll(s => s.Id == id);
        if (v.AktivtSett == id) v.AktivtSett = null;
    });

    public void VelgSett(Guid? id) => Endre(v => v.AktivtSett = id, synkes: false);

    /// <summary>
    /// Avkrysningen i sidemenyen: slår kalenderen av eller på i settet som vises. Vises alle kalendere, lages «Mitt
    /// kalendersett» med alle unntatt den.
    /// </summary>
    public void Veksle(string kalender, IEnumerable<string> alle)
    {
        if (Verdi.Aktivt is not { } s)
        {
            var nytt = Kalendersett.Mitt(alle.Where(k => k != kalender), Verdi.Sett);
            Endre(v => { v.Sett.Add(nytt); v.AktivtSett = nytt.Id; });
            return;
        }
        EndreSett(s with { Kalendere = s.Kalendere.Contains(kalender) ? s.Kalendere.Where(k => k != kalender).TilListe() : s.Kalendere.Append(kalender).TilListe() });
    }
}
