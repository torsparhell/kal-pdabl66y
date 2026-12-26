using System.Globalization;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Én Google-kalender på en av kontoene.</summary>
public sealed record Kalender
{
    public required Guid KontoId { get; init; }
    public required string KalenderId { get; init; }
    public string Navn { get; init; } = "";
    public string Farge { get; init; } = "#4285F4";
    /// <summary>Kan opprette og endre hendelser (accessRole owner eller writer).</summary>
    public bool KanSkrive { get; init; }
    public bool Primaer { get; init; }
    /// <summary>Tor eier kalenderen, den er ikke delt fra andre. Null i eldre lagrede filer.</summary>
    public bool? Eier { get; init; }

    [JsonIgnore] public string Id => Nokkel(KontoId, KalenderId);
    public static string Nokkel(Guid konto, string kalender) => konto.ToString("D").ToUpperInvariant() + "|" + kalender;
}

/// <summary>Ett varsel hos Google: popup eller email, minutter før.</summary>
public sealed record Paaminnelse(string Metode, int Minutter);

/// <summary>Vedlegg på en hendelse (Google: attachments).</summary>
public sealed record Vedlegg(string Tittel, string Url, string? MimeType = null, string? Ikon = null, string? FilId = null)
{
    /// <summary>Hva slags fil det er, så skjermen velger ikon.</summary>
    [JsonIgnore]
    public Vedleggstype Type
    {
        get
        {
            string m = MimeType ?? "";
            if (m.Contains("document") || m.Contains("word") || m.StartsWith("text/")) return Vedleggstype.Dokument;
            if (m.Contains("spreadsheet") || m.Contains("excel")) return Vedleggstype.Regneark;
            if (m.Contains("presentation") || m.Contains("powerpoint")) return Vedleggstype.Presentasjon;
            if (m.Contains("pdf")) return Vedleggstype.Pdf;
            if (m.StartsWith("image/")) return Vedleggstype.Bilde;
            if (m.StartsWith("video/")) return Vedleggstype.Video;
            if (m.StartsWith("audio/")) return Vedleggstype.Lyd;
            return Vedleggstype.Annet;
        }
    }
}

public enum Vedleggstype { Annet, Dokument, Regneark, Presentasjon, Pdf, Bilde, Video, Lyd }

/// <summary>En deltaker i et møte.</summary>
public sealed partial record Deltaker(string Epost, string? Navn = null, string? Status = null, bool Arrangor = false, bool Meg = false)
{
    [JsonIgnore] public string Id => Epost.ToLowerInvariant();
    [JsonIgnore] public string Visningsnavn => string.IsNullOrEmpty(Navn) ? Epost : Navn;
    [JsonIgnore]
    public string StatusTekst => Status switch
    {
        "accepted" => "Kommer",
        "declined" => "Kommer ikke",
        "tentative" => "Kanskje",
        _ => "Ikke svart",
    };

    [GeneratedRegex(@"^[^\s@<>,;]+@[^\s@<>,;.]+(\.[^\s@<>,;.]+)*\.[^\s@<>,;.]{2,}\z")]
    private static partial Regex Helt();

    /// <summary>Adressen slik den skal lagres, eller null når den ikke er hel («ola», «ola@nlf»).</summary>
    public static string? HelAdresse(string skrevet)
    {
        string a = skrevet.Trim(' ', '<', '>', ',', ';', '\n', '\t', '\r');
        return Helt().IsMatch(a) ? a : null;
    }

    public static string UgyldigTekst(string skrevet) =>
        $"«{skrevet.Trim()}» er ikke en hel e-postadresse. Rett den eller tøm feltet.";
}

/// <summary>Én hendelse i kalenderen. Heldags har slutt dagen etter den siste dagen, som hos Google.</summary>
public sealed partial record Hendelse
{
    public required string KalenderNokkel { get; init; }
    public required string HendelseId { get; init; }
    public string Tittel { get; init; } = "";
    public DateTimeOffset Start { get; init; }
    public DateTimeOffset Slutt { get; init; }
    public bool HeleDagen { get; init; }
    public string? Sted { get; init; }
    public string? Notat { get; init; }
    /// <summary>Satt når hendelsen er én forekomst av en serie.</summary>
    public string? SerieId { get; init; }
    public Liste<Deltaker> Deltakere { get; init; } = Liste<Deltaker>.Tom;
    /// <summary>Null = kalenderens standard, -1 = ingen, ellers minutter før.</summary>
    public int? Varsel { get; init; }
    /// <summary>Lenken bak «Bli med».</summary>
    public string? Videolenke { get; init; }
    public Liste<Vedlegg>? Vedlegg { get; init; }
    /// <summary>Alle varslene hos Google. Beholdes når Tor endrer noe annet enn varselet.</summary>
    public Liste<Paaminnelse>? Paaminnelser { get; init; }

    [JsonIgnore] public string Id => KalenderNokkel + "|" + HendelseId;
    [JsonIgnore] public bool Gjentas => SerieId != null;
    [JsonIgnore] public Guid KontoId => Guid.TryParse(KalenderNokkel.Split('|')[0], out var g) ? g : Guid.Empty;
    [JsonIgnore] public bool HarGjester => Deltakere.Any(d => !d.Meg);

    /// <summary>Tegnes som bånd over dagene: heldags, minst 20 timer, eller over midnatt. Slutter den nøyaktig ved midnatt, går den ikke over.</summary>
    [JsonIgnore]
    public bool ErBaand
    {
        get
        {
            if (HeleDagen || (Slutt - Start).TotalHours >= 20) return true;
            var siste = Slutt.AddSeconds(-1);
            return siste > Start && !Tid.SammeDag(Start, siste);
        }
    }

    /// <summary>Klokkeslett over midnatt («Over midnatt» i kortet).</summary>
    [JsonIgnore] public bool OverMidnatt => !HeleDagen && !Tid.SammeDag(Start, Slutt.AddSeconds(-1));

    /// <summary>
    /// Når forekomsten skulle vært etter regelen (står sist i Googles id). Er den flyttet, må «denne og senere» kutte serien
    /// her, ellers blir den gamle stående.
    /// </summary>
    [JsonIgnore]
    public DateTimeOffset OpprinneligStart
    {
        get
        {
            int i = HendelseId.LastIndexOf('_');
            if (SerieId == null || i < 0) return Start;
            string hale = HendelseId[(i + 1)..];
            if (hale.Length == 8 && DateTime.TryParseExact(hale, "yyyyMMdd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dag))
                return Tid.FraLokal(dag);
            return DateTimeOffset.TryParseExact(hale, "yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var t)
                ? t : Start;
        }
    }

    [JsonIgnore]
    public bool ErBursdag => Tittel.Contains("bursdag", StringComparison.OrdinalIgnoreCase)
        || (Notat?.Contains("bursdag", StringComparison.OrdinalIgnoreCase) ?? false);

    /// <summary>«fra 23:55 fre. 27. nov. 2026 / til 08:00 lør. 28. nov. 2026» eller «Hele dagen, …».</summary>
    [JsonIgnore]
    public string NaarTekst
    {
        get
        {
            if (!HeleDagen)
                return "fra " + Norsk.Dato(Start, "HH:mm EEE d. MMM yyyy") + "\ntil " + Norsk.Dato(Slutt, "HH:mm EEE d. MMM yyyy");
            const string F = "EEEE d. MMMM yyyy";
            var siste = Tid.LeggTilDager(Slutt, -1);
            return Tid.SammeDag(siste, Start) || siste < Start
                ? "Hele dagen, " + Norsk.Dato(Start, F)
                : "Hele dagen\nfra " + Norsk.Dato(Start, F) + "\ntil " + Norsk.Dato(siste, F);
        }
    }

    /// <summary>Tidsteksten i lister: «Hele dagen», «10:00–11:00», «22:00 – 7. des. 06:00».</summary>
    [JsonIgnore]
    public string TidTekst
    {
        get
        {
            if (HeleDagen)
            {
                var siste = Tid.LeggTilDager(Slutt, -1);
                return siste <= Start || Tid.SammeDag(siste, Start) ? "Hele dagen" : "Hele dagen, til " + Norsk.Dato(siste, "d. MMM");
            }
            return Tid.SammeDag(Start, Slutt)
                ? Norsk.Klokke(Start) + "–" + Norsk.Klokke(Slutt)
                : Norsk.Klokke(Start) + " – " + Norsk.Dato(Slutt, "d. MMM HH:mm");
        }
    }

    [GeneratedRegex(@"https://[^\s<>""']*(teams\.microsoft\.com|teams\.live\.com|zoom\.us/|meet\.google\.com|webex\.com|whereby\.com)[^\s<>""']*", RegexOptions.IgnoreCase)]
    private static partial Regex Videomoenster();
    private static readonly string[] Moteverter =
        ["teams.microsoft.com", "teams.live.com", "zoom.us", "meet.google.com", "webex.com", "whereby.com"];

    /// <summary>Lenken til et videomøte i sted eller notat. Bare ekte møteverter, ikke «evilzoom.us» eller «zoom.us/» i en sti.</summary>
    public static string? FinnVideolenke(params string?[] tekster)
    {
        foreach (string? t in tekster)
        {
            if (t == null) continue;
            foreach (Match m in Videomoenster().Matches(t))
            {
                string lenke = m.Value.Trim('.', ',', ')', ';');
                if (Uri.TryCreate(lenke, UriKind.Absolute, out var u)
                    && Moteverter.Any(v => u.Host.Equals(v, StringComparison.OrdinalIgnoreCase) || u.Host.EndsWith("." + v, StringComparison.OrdinalIgnoreCase)))
                    return lenke;
            }
        }
        return null;
    }

    /// <summary>Lenken «Bli med i møtet» åpner.</summary>
    [JsonIgnore] public string? BliMed => Videolenke ?? FinnVideolenke(Sted, Notat);

    /// <summary>Valgene for varsel i skjemaet, i rekkefølge.</summary>
    public static readonly IReadOnlyList<int?> Varselvalg = [null, -1, 0, 5, 10, 15, 30, 60, 120, 1440, 2880];

    public static string VarselTekst(int? m) => m switch
    {
        null => "Standard",
        -1 => "Ingen",
        0 => "Når den starter",
        1440 => "1 dag før",
        60 => "1 time før",
        _ when m % 1440 == 0 => m / 1440 + " dager før",
        _ when m % 60 == 0 => m / 60 + " timer før",
        _ => m + " min før",
    };
}

/// <summary>Skjemaet for ny eller endret hendelse. For heldags er <see cref="Slutt"/> den siste dagen, ikke dagen etter.</summary>
public sealed record Utkast
{
    /// <summary>Følger skjemaet fra det åpnes. Blir id-en til en ny hendelse hos Google, så et nytt forsøk aldri gir to.</summary>
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Tittel { get; set; } = "";
    public DateTimeOffset Start { get; set; }
    public DateTimeOffset Slutt { get; set; }
    public bool HeleDagen { get; set; }
    public string Sted { get; set; } = "";
    public string Notat { get; set; } = "";
    /// <summary>Hendelsen som endres (null = ny).</summary>
    public Hendelse? Eksisterende { get; set; }
    public Regel? Gjentakelse { get; set; }
    public Liste<Deltaker> Deltakere { get; set; } = Liste<Deltaker>.Tom;
    public int? Varsel { get; set; }
    /// <summary>Null = vedleggene røres ikke ved lagring.</summary>
    public Liste<Vedlegg>? Vedlegg { get; set; }
    /// <summary>Hendelsen denne er en kopi av. Videomøte, farge og synlighet hentes derfra når kopien lages.</summary>
    public string? KopiAv { get; set; }
    /// <summary>Seriens regel er hentet. Bare da betyr <see cref="Gjentakelse"/> = null «Aldri»; ellers beholdes regelen hos Google.</summary>
    public bool GjentakelseHentet { get; set; }

    [JsonIgnore] public IEnumerable<Deltaker> Gjester => Deltakere.Where(d => !d.Meg);

    /// <summary>Samme innhold, uansett hvilket skjema det kom fra.</summary>
    public bool Likt(Utkast? a) => a != null && this with { Id = default } == a with { Id = default };

    public static Utkast Rediger(Hendelse h, Regel? regel = null) => new()
    {
        Tittel = h.Tittel,
        Start = h.Start,
        Slutt = h.HeleDagen ? Tid.Maks(h.Start, Tid.LeggTilDager(h.Slutt, -1)) : h.Slutt,
        HeleDagen = h.HeleDagen,
        Sted = h.Sted ?? "",
        Notat = h.Notat ?? "",
        Eksisterende = h,
        Gjentakelse = regel,
        Deltakere = h.Deltakere,
        Varsel = h.Varsel,
        Vedlegg = h.Vedlegg,
        GjentakelseHentet = regel != null,
    };

    /// <summary>Ny hendelse på dagen, kl. 9–10 eller på timen som er valgt.</summary>
    public static Utkast Paa(DateTimeOffset dag, int time = 9)
    {
        var start = Tid.Kl(dag, time);
        return new() { Start = start, Slutt = start.AddHours(1) };
    }

    /// <summary>
    /// Tidene når «Hele dagen» slås av: 09:00 første dag. Én dag gir 09–10; flerdags beholder siste dag og slutter 17:00 der.
    /// Null når starten alt har et klokkeslett.
    /// </summary>
    public (DateTimeOffset Start, DateTimeOffset Slutt)? TiderUtenHeleDagen()
    {
        var dag = Tid.DagStart(Start);
        if (Start != dag) return null;
        var ny = Tid.Kl(dag, 9);
        var siste = Tid.DagStart(Slutt);
        return siste > dag ? (ny, Tid.Kl(siste, 17)) : (ny, ny.AddHours(1));
    }
}

/// <summary>Kalendere som vises sammen, for eksempel «Jobb».</summary>
public sealed record Kalendersett
{
    public Guid Id { get; init; } = Guid.NewGuid();
    public string Navn { get; init; } = "";
    public Liste<string> Kalendere { get; init; } = Liste<string>.Tom;
    /// <summary>Egen hurtigknapp: symbolnavnet fra Apple («tram»), så valget synkes. Null = ingen knapp.</summary>
    public string? Ikon { get; init; }

    /// <summary>Ikonene Tor kan velge mellom. Navnet er det som synkes; skjermen oversetter til et Windows-ikon.</summary>
    public static readonly IReadOnlyList<(string Navn, string Symbol)> Ikoner =
    [
        ("Tog", "tram"), ("Person", "person"), ("Koffert", "briefcase"), ("Hus", "house"),
        ("Hjerte", "heart"), ("Stjerne", "star"), ("To personer", "person.2"), ("Bygning", "building.2"),
        ("Skole", "graduationcap"), ("Flagg", "flag"), ("Sol", "sun.max"), ("Blad", "leaf"),
    ];

    /// <summary>«Mitt kalendersett», eller «Mitt kalendersett 2» når navnet er tatt.</summary>
    public static Kalendersett Mitt(IEnumerable<string> kalendere, IEnumerable<Kalendersett> finnes)
    {
        var navn = finnes.Select(s => s.Navn).ToHashSet();
        string kandidat = "Mitt kalendersett";
        for (int n = 2; navn.Contains(kandidat); n++) kandidat = "Mitt kalendersett " + n;
        return new() { Navn = kandidat, Kalendere = kalendere.TilListe() };
    }
}

/// <summary>Fargene til en kalender: grunnfargen, mørkere tekst på lys bakgrunn og lysere tekst på mørk.</summary>
public readonly record struct Farge(byte R, byte G, byte B)
{
    /// <summary>«#4285F4» → farge. faktor under 1 gjør den mørkere, bland over 0 blander inn hvitt.</summary>
    public static Farge FraHex(string hex, double faktor = 1, double bland = 0)
    {
        string s = hex.Trim('#', ' ');
        if (s.Length == 3) s = string.Concat(s.Select(c => new string(c, 2)));
        if (!uint.TryParse(s, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out uint v)) v = 0x4285F4;
        byte Del(uint x)
        {
            double b = (x & 0xff) / 255.0 * faktor;
            return (byte)Math.Round(Math.Clamp(b + (1 - b) * bland, 0, 1) * 255);
        }
        return new(Del(v >> 16), Del(v >> 8), Del(v));
    }

    public static Farge TekstPaaLys(string hex) => FraHex(hex, faktor: 0.62);
    public static Farge TekstPaaMork(string hex) => FraHex(hex, bland: 0.6);
    public string Hex => $"#{R:X2}{G:X2}{B:X2}";
}
