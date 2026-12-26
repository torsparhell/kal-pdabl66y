using System.Globalization;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Finner ukedager som ikke stemmer med datoen ved siden av: «onsdag 9. desember 2027» (det er en torsdag).</summary>
public static partial class Datosjekk
{
    /// <param name="Skrevet">Slik det står i teksten.</param>
    /// <param name="FaktiskUkedag">Ukedagen datoen har.</param>
    /// <param name="Forslag">Dager det kan være, det mest sannsynlige først.</param>
    public sealed record Avvik(string Skrevet, string FaktiskUkedag, DateTimeOffset Dato, Liste<DateTimeOffset> Forslag)
    {
        public string Advarsel => $"«{Skrevet}» er en {FaktiskUkedag} – sjekk at dagen er riktig.";
        public string Forklaring => $"Det står «{Skrevet}», men den dagen er en {FaktiskUkedag}. Hvilken dag er riktig?";
    }

    private const string Mnd = "januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember|jan|feb|mar|apr|jun|jul|aug|sept|sep|okt|nov|des";

    // Bare hele ukedagsnavn: «tor» og «man» er for ofte navn og vanlige ord
    [GeneratedRegex(@"(?<!\p{L})(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag),?\s+(?:den\s+)?(\d{1,2})\.\s*(?:(\d{1,2})(?:\.(\d{4}|\d{2}))?(?!\d)|(" + Mnd + @")\.?(?:\s+(\d{4}))?)",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Moenster();

    internal static int? Maanednr(string navn)
    {
        string n = navn.ToLowerInvariant().Trim('.');
        if (n.Length < 3) return null;
        int i = Array.FindIndex(Norsk.Maaneder, m => m == n || m[..3] == n || (n == "sept" && m == "september"));
        return i < 0 ? null : i + 1;
    }

    internal static DateTime? Lag(int aar, int maaned, int dag) =>
        aar is >= 1 and <= 9999 && maaned is >= 1 and <= 12 && dag >= 1 && dag <= DateTime.DaysInMonth(aar, maaned)
            ? new DateTime(aar, maaned, dag) : null;

    /// <param name="sendt">Brukes til å finne året når det ikke står.</param>
    public static List<Avvik> Finn(string tekst, DateTimeOffset sendt, DateTimeOffset naa)
    {
        var ut = new List<Avvik>();
        DateTime idag = Tid.Lokal(naa).Date, sendtDag = Tid.Lokal(sendt).Date;
        foreach (Match m in Moenster().Matches(tekst))
        {
            string? G(int i) => m.Groups[i].Success ? m.Groups[i].Value : null;
            int ukedag = Array.IndexOf(Norsk.Ukedager, G(1)!.ToLowerInvariant());
            int dag = int.Parse(G(2)!, CultureInfo.InvariantCulture);
            int? mnd = G(3) is { } t ? int.Parse(t, CultureInfo.InvariantCulture) : G(5) is { } navn ? Maanednr(navn) : null;
            if (ukedag < 0 || mnd is not (>= 1 and <= 12)) continue;
            string? aarTekst = G(4) ?? G(6);
            int aar;
            if (aarTekst != null)
            {
                aar = int.Parse(aarTekst, CultureInfo.InvariantCulture);
                if (aar < 100) aar += 2000;
            }
            else
            {
                aar = sendtDag.Year;
                if (Lag(aar, mnd.Value, dag) is { } d0 && d0 < sendtDag.AddDays(-30)) aar++;
            }
            if (Lag(aar, mnd.Value, dag) is not { } dato) continue;
            int faktisk = Tid.Ukedagsindeks(dato);
            if (faktisk == ukedag) continue;
            // «onsdag 30. desember» i en e-post fra 4. januar er forrige uke, ikke neste desember
            if (aarTekst == null && Lag(aar - 1, mnd.Value, dag) is { } ifjor && Tid.Ukedagsindeks(ifjor) == ukedag
                && ifjor <= sendtDag && ifjor >= sendtDag.AddDays(-60)) continue;

            var forslag = new List<DateTime>();
            if (aarTekst != null)
                foreach (int delta in new[] { -1, 1 })
                    if (Lag(aar + delta, mnd.Value, dag) is { } d && Tid.Ukedagsindeks(d) == ukedag
                        && d >= sendtDag.AddDays(-30) && d <= sendtDag.AddDays(400)) forslag.Add(d);
            forslag.Add(dato);
            int diff = (ukedag - faktisk + 7) % 7;
            forslag.Add(dato.AddDays(diff <= 3 ? diff : diff - 7));
            var brukbare = forslag.Where(d => d >= idag).Distinct().Select(d => Tid.FraLokal(d)).TilListe();
            if (brukbare.Count > 0) ut.Add(new(m.Value.Trim(), Norsk.Ukedager[faktisk], Tid.FraLokal(dato), brukbare));
        }
        return ut;
    }

    /// <summary>«Ons 9. des 2026».</summary>
    public static string Knapp(DateTimeOffset d) =>
        Norsk.StorForst(Norsk.Dato(d, "EEE").TrimEnd('.')) + Norsk.Dato(d, " d. LLL yyyy");
}
