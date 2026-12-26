using System.Text.RegularExpressions;

namespace Gjoreliste.Core;

/// <summary>Regler for tekst som er like på alle plattformene.</summary>
public static class Tekst
{
    private const RegexOptions Valg = RegexOptions.CultureInvariant | RegexOptions.IgnoreCase;

    private static readonly Regex HarGjort =
        new(@"^(?:at\s+)?(?:jeg\s+)?(?:har|hadde)\s+(?:nettopp\s+|allerede\s+|endelig\s+|nå\s+)?(\p{L}+)(.*)$", Valg | RegexOptions.Singleline);
    private static readonly HashSet<string> IkkePartisipp = new() { "lyst", "rett", "tid", "møte", "time", "vakt", "fri", "plass", "behov", "ansvar", "glemt" };
    private static readonly HashSet<string> VanligePartisipp = new()
    {
        "kjøpt", "sendt", "betalt", "ringt", "gjort", "levert", "tømt", "hengt", "lagt", "fått", "ordnet", "vasket",
        "ryddet", "brettet", "fikset", "handlet", "svart", "skrevet", "booket", "bestilt", "avlyst", "signert",
        "godkjent", "bokført", "fakturert", "kastet", "hentet", "tatt", "spist", "trent", "løpt", "gått", "sjekket",
        "lest", "meldt", "møtt", "overført", "sagt", "støvsugd", "støvsuget", "byttet", "fulgt", "avtalt", "purret",
    };
    private static readonly string[] GjortForst = { "gjort:", "gjort -", "ferdig:", "ferdig med " };

    /// <summary>
    /// Sier teksten at noe alt er gjort? «Jeg har kjøpt tannbørste» gir «Kjøpt tannbørste». «Kjøpe tannbørste» gir null.
    /// </summary>
    public static string? AlleredeGjort(string tittel)
    {
        string t = tittel.Trim();
        string lav = t.ToLowerInvariant();
        foreach (string p in GjortForst)
        {
            if (!lav.StartsWith(p, StringComparison.Ordinal)) continue;
            string rest = t[p.Length..].Trim();
            return rest.Length == 0 ? null : StorForst(rest);
        }
        Match m = HarGjort.Match(t);
        if (!m.Success)
        {
            string forste = lav.Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? "";
            return VanligePartisipp.Contains(forste) && lav.Contains(' ') ? StorForst(t) : null;
        }
        string ord = m.Groups[1].Value.ToLowerInvariant();
        if (IkkePartisipp.Contains(ord) || !(ord.EndsWith('t') || ord.EndsWith("dd", StringComparison.Ordinal))) return null;
        return StorForst(m.Groups[1].Value + m.Groups[2].Value);
    }

    public static string StorForst(string s) => s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..];
    public static string LitenForst(string s) => s.Length == 0 ? s : char.ToLowerInvariant(s[0]) + s[1..];

    /// <summary>«Vask vasken (Tody)» gir («Vask vasken», true).</summary>
    public static (string Tittel, bool Tody) UtenTody(string tittel)
    {
        string s = tittel.Trim();
        return s.EndsWith("(Tody)", StringComparison.Ordinal) ? (s[..^6].Trim(), true) : (tittel, false);
    }

    public static string MedPunktum(string s)
    {
        string t = s.Trim();
        return t.Length == 0 || ".!?:".Contains(t[^1]) ? t : t + ".";
    }

    // ---- Aldri en tekstvegg ----

    private static readonly Regex Nytt = new(@"\s*NYTT\s+", RegexOptions.CultureInvariant);
    private static readonly Regex DobbeltPunktum = new(@"\.\s*\.\s", RegexOptions.CultureInvariant);
    private static readonly Regex Skille =
        new(@"(?<!\bkl)(?<!\bca)(?<!\bnr)(?<!\beks)(?<!\binkl)(?<!\bevt)(?<!\bdvs)[.!?]\s+(?=[A-ZÆØÅ0-9«])", RegexOptions.CultureInvariant);
    private static readonly Regex DatoStart = new(@"^\d{1,2}\.\d{1,2}(\.\d{2,4})?( kl\. \d{1,2}[:.]\d{2})?:?", RegexOptions.CultureInvariant);

    /// <summary>Første setning som kort linje, resten som punkter.</summary>
    public static (string Kort, IReadOnlyList<string> Punkter) Deler(string s)
    {
        string t = DobbeltPunktum.Replace(Nytt.Replace(s, ". "), ". ");
        var deler = new List<string>();
        int fra = 0;
        foreach (Match m in Skille.Matches(t))
        {
            deler.Add(t[fra..(m.Index + 1)]);
            fra = m.Index + m.Length;
        }
        if (fra < t.Length) deler.Add(t[fra..]);
        deler = deler.Select(d => d.Trim()).Where(d => d.Length > 0 && d != ".").ToList();
        if (deler.Count == 0) return (s, Array.Empty<string>());
        string kort = deler[0];
        List<string> punkter = deler.Skip(1).ToList();
        int strek = kort.Length > 90 ? kort.IndexOf(" – ", StringComparison.Ordinal) : -1;
        if (strek >= 0)
        {
            punkter.Insert(0, kort[(strek + 3)..]);
            kort = kort[..strek];
        }
        return (kort.EndsWith('.') ? kort[..^1] : kort, punkter);
    }

    /// <summary>Datoen et punkt begynner med («26.11:»), som skal stå i fet, og resten.</summary>
    public static (string Dato, string Resten) DatoForst(string punkt)
    {
        Match m = DatoStart.Match(punkt);
        return m.Success ? (m.Value, punkt[m.Length..]) : ("", punkt);
    }

    // ---- Datoer i tekst fra Claude ----

    private static readonly string[] Maaneder =
        { "januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember" };
    private static readonly Regex DatoITekst = new(
        @"(?:(?:i dag|i morgen)\s*\()?(?:(?:man|tirs|ons|tors|fre|lør|søn)dag\s+)?(\d{1,2})\.\s*(\d{1,2}|" + string.Join('|', Maaneder) + @")\.?(?:\s*\d{4})?\)?", Valg);

    /// <summary>
    /// Teksten kan leses dager etter at den ble skrevet. «mandag 21.12» blir «i dag» eller «i går» når det stemmer.
    /// Datoer uten ukedag foran står som de er.
    /// </summary>
    public static string RelativeDager(string s, string iDag)
    {
        if (Tid.Prov(iDag) is not DateOnly dag) return s;
        DateOnly gaar = dag.AddDays(-1);
        return DatoITekst.Replace(s, m =>
        {
            if (!m.Value.Contains("dag", StringComparison.OrdinalIgnoreCase) && !m.Value.Contains("i morgen", StringComparison.OrdinalIgnoreCase)) return m.Value;
            int d = int.Parse(m.Groups[1].Value);
            string mt = m.Groups[2].Value.ToLowerInvariant();
            int mnd = int.TryParse(mt, out int tall) ? tall : Array.IndexOf(Maaneder, mt) + 1;
            if (dag.Day == d && dag.Month == mnd) return "i dag";
            if (gaar.Day == d && gaar.Month == mnd) return "i går";
            return m.Value;
        });
    }

    /// <summary>«4. januar».</summary>
    public static string DagOgMaaned(string iso) => Tid.Prov(iso) is DateOnly d ? d.Day + ". " + Maaneder[d.Month - 1] : iso;

    /// <summary>«21. des».</summary>
    public static string KortDato(DateOnly d) => d.Day + ". " + Maaneder[d.Month - 1][..3];

    /// <summary>«a, b og c».</summary>
    public static string Oppramsing(IReadOnlyList<string> k) =>
        k.Count == 0 ? "" : k.Count == 1 ? k[0] : string.Join(", ", k.Take(k.Count - 1)) + " og " + k[^1];

    public static string Antall(int n, string en, string flere) => n + " " + (n == 1 ? en : flere);
}
