using System.Globalization;
using System.Text.Json.Serialization;

namespace Almanakk.Core;

public enum Hyppighet { Daglig, Ukentlig, Maanedlig, Aarlig }

/// <summary>Gjentakelse etter iCalendar (RRULE), slik Google bruker den. Deler appen ikke kjenner, beholdes uendret.</summary>
public sealed record Regel
{
    public Hyppighet Hyppighet { get; init; }
    public int Intervall { get; init; } = 1;
    public DateTimeOffset? Til { get; init; }
    public int? Antall { get; init; }
    /// <summary>MO, TU … eller «2TU» og «-1FR».</summary>
    public Liste<string> Dager { get; init; } = Liste<string>.Tom;
    /// <summary>Andre deler av regelen (BYMONTHDAY …), sortert på navn.</summary>
    public Liste<Regeldel> Annet { get; init; } = Liste<Regeldel>.Tom;
    /// <summary>WKST: avgjør hvilke uker «annenhver uke» treffer når den ikke er mandag.</summary>
    public string? Ukestart { get; init; }

    public sealed record Regeldel(string Navn, string Verdi);

    private static readonly string[] Koder = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];
    private static readonly (Hyppighet H, string Kode, string Enhet, string Tittel)[] Navn =
    [
        (Hyppighet.Daglig, "DAILY", "dag", "Dager"), (Hyppighet.Ukentlig, "WEEKLY", "uke", "Uker"),
        (Hyppighet.Maanedlig, "MONTHLY", "måned", "Måneder"), (Hyppighet.Aarlig, "YEARLY", "år", "År"),
    ];

    /// <summary>«dag», «uke», «måned», «år».</summary>
    public static string Enhet(Hyppighet h) => Navn[(int)h].Enhet;
    public static string EnhetTittel(Hyppighet h) => Navn[(int)h].Tittel;

    /// <summary>Leser «RRULE:FREQ=…». Null når hyppigheten er en appen ikke støtter (for eksempel HOURLY).</summary>
    public static Regel? Les(string rrule)
    {
        string t = rrule.Trim();
        if (t.StartsWith("RRULE:", StringComparison.OrdinalIgnoreCase)) t = t[6..];
        var d = new SortedDictionary<string, string>(StringComparer.Ordinal);
        foreach (string del in t.Split(';', StringSplitOptions.RemoveEmptyEntries))
        {
            int i = del.IndexOf('=');
            if (i > 0) d[del[..i].ToUpperInvariant()] = del[(i + 1)..];
        }
        string? Ta(string n) { d.Remove(n, out string? v); return v; }
        string? f = Ta("FREQ")?.ToUpperInvariant();
        int nr = Array.FindIndex(Navn, n => n.Kode == f);
        if (nr < 0) return null;
        return new Regel
        {
            Hyppighet = Navn[nr].H,
            Intervall = int.TryParse(Ta("INTERVAL"), out int n1) ? n1 : 1,
            Antall = int.TryParse(Ta("COUNT"), out int n2) ? n2 : null,
            Til = LesTil(Ta("UNTIL")),
            Dager = (Ta("BYDAY") ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries).TilListe(),
            Ukestart = Ta("WKST"),
            Annet = d.Select(p => new Regeldel(p.Key, p.Value)).TilListe(),
        };
    }

    public string Skriv(bool heleDagen)
    {
        var d = new List<string> { "FREQ=" + Navn[(int)Hyppighet].Kode };
        if (Intervall > 1) d.Add("INTERVAL=" + Intervall);
        if (Dager.Count > 0) d.Add("BYDAY=" + string.Join(",", Dager));
        d.AddRange(Annet.OrderBy(a => a.Navn, StringComparer.Ordinal).Select(a => a.Navn + "=" + a.Verdi));
        if (Ukestart != null) d.Add("WKST=" + Ukestart);
        if (Til is { } til)
            d.Add("UNTIL=" + (heleDagen ? Tid.Lokal(til).ToString("yyyyMMdd", CultureInfo.InvariantCulture)
                : til.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture)));
        else if (Antall is { } n) d.Add("COUNT=" + n);
        return "RRULE:" + string.Join(";", d);
    }

    private static DateTimeOffset? LesTil(string? s)
    {
        if (s == null) return null;
        var k = CultureInfo.InvariantCulture;
        if (s.Length <= 8) return DateTime.TryParseExact(s, "yyyyMMdd", k, DateTimeStyles.None, out var dag) ? Tid.FraLokal(dag) : null;
        if (s.EndsWith('Z')) return DateTimeOffset.TryParseExact(s, "yyyyMMdd'T'HHmmss'Z'", k, DateTimeStyles.AssumeUniversal, out var u) ? u : null;
        return DateTime.TryParseExact(s, "yyyyMMdd'T'HHmmss", k, DateTimeStyles.None, out var l) ? Tid.FraLokal(l) : null;
    }

    /// <summary>
    /// Regelen når serien flyttes til en annen dag. Ukedagen og datoen i regelen må flyttes med, ellers fortsetter resten av
    /// serien på den gamle dagen.
    /// </summary>
    public Regel Flyttet(DateTimeOffset fra, DateTimeOffset til)
    {
        DateTime f = Tid.Lokal(fra), t = Tid.Lokal(til);
        int skift = ((int)t.DayOfWeek - (int)f.DayOfWeek + 7) % 7;
        if (Hyppighet == Hyppighet.Ukentlig && skift != 0)
            return this with
            {
                Dager = Dager.Select(d => { int i = Array.IndexOf(Koder, d.ToUpperInvariant()); return i < 0 ? d : Koder[(i + skift) % 7]; }).TilListe(),
            };
        if (Hyppighet != Hyppighet.Maanedlig || f.Date == t.Date) return this;
        var r = this;
        // «Andre tirsdag» (2TU) eller «siste fredag» (-1FR)
        if (Dager.Count == 1 && Dager[0].Length > 2)
        {
            int iMnd = DateTime.DaysInMonth(t.Year, t.Month);
            int nr = (Dager[0].StartsWith("-1") && t.Day > iMnd - 7) || t.Day > 28 ? -1 : (t.Day - 1) / 7 + 1;
            r = r with { Dager = [nr + Koder[(int)t.DayOfWeek]] };
        }
        return r with
        {
            Annet = r.Annet.Select(a => a.Navn == "BYMONTHDAY" && a.Verdi == f.Day.ToString() ? a with { Verdi = t.Day.ToString() } : a).TilListe(),
        };
    }

    /// <summary>«Hver uke (man, ons) til 27. nov. 2026».</summary>
    [JsonIgnore]
    public string Beskrivelse
    {
        get
        {
            string t = Intervall switch
            {
                1 => Hyppighet == Hyppighet.Aarlig ? "Hvert år" : "Hver " + Enhet(Hyppighet),
                2 => Hyppighet == Hyppighet.Aarlig ? "Annethvert år" : "Annenhver " + Enhet(Hyppighet),
                _ => $"Hver{(Hyppighet == Hyppighet.Aarlig ? "t" : "")} {Intervall}. {Enhet(Hyppighet)}",
            };
            if (Hyppighet == Hyppighet.Ukentlig && Dager.Count > 0)
                t += " (" + string.Join(", ", Dager.Select(d => d.Length < 2 ? -1 : Array.IndexOf(Koder, d[^2..].ToUpperInvariant()))
                    .Where(i => i >= 0).Select(i => Norsk.UkedagerKort[(i + 6) % 7].TrimEnd('.'))) + ")";
            if (Til is { } til) t += " til " + Norsk.Dato(til, "d. MMM yyyy");
            else if (Antall is { } n) t += ", " + Norsk.Antall(n, "gang", "ganger");
            return t;
        }
    }

    [JsonIgnore] public Sluttvalg Sluttvalg => Til != null ? Sluttvalg.PaaDato : Antall != null ? Sluttvalg.EtterAntall : Sluttvalg.Aldri;

    /// <summary>Bytter hvordan serien slutter: på dato (tre måneder fram) eller etter ti ganger til Tor velger noe annet.</summary>
    public Regel MedSlutt(Sluttvalg v, DateTimeOffset naa) => v switch
    {
        Sluttvalg.PaaDato => this with { Antall = null, Til = Tid.LeggTilMaaneder(naa, 3) },
        Sluttvalg.EtterAntall => this with { Til = null, Antall = 10 },
        _ => this with { Til = null, Antall = null },
    };

    /// <summary>Slår en ukedag av eller på, i riktig rekkefølge.</summary>
    public Regel Veksle(string dag)
    {
        var d = Dager.ToHashSet();
        if (!d.Remove(dag)) d.Add(dag);
        return this with { Dager = GjentakelseValg.Ukedager.Select(u => u.Kode).Where(d.Contains).TilListe() };
    }
}

public enum Sluttvalg { Aldri, PaaDato, EtterAntall }

public enum Gjentas { Aldri, HverDag, HverUke, AnnenhverUke, HverMaaned, HvertAar, Egendefinert }

/// <summary>Valgene under «Gjentas» i skjemaet.</summary>
public static class GjentakelseValg
{
    public static readonly IReadOnlyList<(Gjentas Valg, string Tittel)> Alle =
    [
        (Gjentas.Aldri, "Aldri"), (Gjentas.HverDag, "Hver dag"), (Gjentas.HverUke, "Hver uke"), (Gjentas.AnnenhverUke, "Annenhver uke"),
        (Gjentas.HverMaaned, "Hver måned"), (Gjentas.HvertAar, "Hvert år"), (Gjentas.Egendefinert, "Egendefinert"),
    ];

    public static readonly IReadOnlyList<(string Kode, string Bokstav)> Ukedager =
        [("MO", "M"), ("TU", "T"), ("WE", "O"), ("TH", "T"), ("FR", "F"), ("SA", "L"), ("SU", "S")];

    /// <summary>Valget som passer til regelen. <paramref name="egendefinert"/>: Tor har valgt «Egendefinert» selv.</summary>
    public static Gjentas Finn(Regel? r, bool egendefinert = false)
    {
        if (r == null) return Gjentas.Aldri;
        if (egendefinert) return Gjentas.Egendefinert;
        bool rent = r.Annet.Count == 0;
        return (r.Hyppighet, r.Intervall) switch
        {
            (Hyppighet.Daglig, 1) when rent => Gjentas.HverDag,
            (Hyppighet.Ukentlig, 1) when rent && r.Dager.Count <= 1 => Gjentas.HverUke,
            (Hyppighet.Ukentlig, 2) when rent && r.Dager.Count <= 1 => Gjentas.AnnenhverUke,
            (Hyppighet.Maanedlig, 1) when rent && r.Dager.Count == 0 => Gjentas.HverMaaned,
            (Hyppighet.Aarlig, 1) when rent => Gjentas.HvertAar,
            _ => Gjentas.Egendefinert,
        };
    }

    /// <summary>Regelen når valget gjøres. Slutten (dato eller antall) beholdes.</summary>
    public static Regel? Lag(Gjentas valg, Regel? gammel)
    {
        Regel? ny = valg switch
        {
            Gjentas.HverDag => new() { Hyppighet = Hyppighet.Daglig },
            Gjentas.HverUke => new() { Hyppighet = Hyppighet.Ukentlig },
            Gjentas.AnnenhverUke => new() { Hyppighet = Hyppighet.Ukentlig, Intervall = 2 },
            Gjentas.HverMaaned => new() { Hyppighet = Hyppighet.Maanedlig },
            Gjentas.HvertAar => new() { Hyppighet = Hyppighet.Aarlig },
            Gjentas.Egendefinert => gammel ?? new() { Hyppighet = Hyppighet.Ukentlig, Intervall = 2 },
            _ => null,
        };
        return ny == null ? null : ny with { Til = gammel?.Til, Antall = gammel?.Til == null ? gammel?.Antall : null };
    }
}

/// <summary>Hvor mye av serien en endring gjelder.</summary>
public enum Omfang { DenneBare, DenneOgSenere, Alle }
