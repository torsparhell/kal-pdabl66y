using System.Globalization;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Endringen Jobb foreslår for en vakt etter TPO: nye tider og navn, eller at vakta slettes.</summary>
/// <param name="Nokkel">Kjenner igjen endringen når den er avvist.</param>
/// <param name="Tekst">Slik Jobb beskriver den.</param>
/// <param name="Innhold">Strekning og tog i det nye dagsverket.</param>
public sealed record TpoForslag(string? Navn, DateTimeOffset? Start, DateTimeOffset? Slutt, bool Slett, string Nokkel, string Tekst, Liste<string> Innhold)
{
    /// <summary>«Før»-linja, som strykes over.</summary>
    public static string Foer(Hendelse h) => $"{JobbNotat.KortTittel(h.Tittel, "jobb")} {Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}";
    public string Naa => Slett ? "Ikke på jobb i TPO" : Start is { } s && Slutt is { } e ? $"{Navn ?? "Vakt"} {Norsk.Klokke(s)}–{Norsk.Klokke(e)}" : Tekst;
    public string Godtaknapp => Slett ? "Slett vakta" : "Godta";
}

public enum Notatrad { Luft, Overskrift, Viktig, Egen, Varsel, Avvik }

/// <summary>Notatene på vaktene i jobbkalenderen: hva appen Jobb har skrevet, og hva Tor har skrevet selv.</summary>
public static partial class JobbNotat
{
    internal const string StartMerke = "––– Fra Jobb –––", SluttMerke = "––– slutt Jobb –––",
        ForslagPrefiks = "TPO-forslag: ", NaaPrefiks = "TPO-nå: ", AvvistPrefiks = "Avvist i Almanakk ";

    [GeneratedRegex(@"^Tur \d")] private static partial Regex Turlinje();
    [GeneratedRegex(@"^\d{3,5}[A-Za-z]?$")] private static partial Regex Tognummer();

    public static bool ErJobb(string? kalendernavn) => kalendernavn?.Contains("jobb", StringComparison.OrdinalIgnoreCase) == true;
    public static bool HarForslag(string? notat) => notat?.Contains(ForslagPrefiks) == true;

    /// <summary>Tittelen i måneden: «Kveld (fuel)» blir «Kveld» i jobbkalenderen, for plassens skyld.</summary>
    public static string KortTittel(string tittel, string? kalendernavn)
    {
        int i = tittel.LastIndexOf('(');
        if (!ErJobb(kalendernavn) || !tittel.EndsWith(')') || i <= 0) return tittel;
        string kort = tittel[..i].Trim();
        return kort == "" ? tittel : kort;
    }

    internal static (string Egne, List<string> Jobb) Del(string notat)
    {
        int s = notat.IndexOf(StartMerke, StringComparison.Ordinal);
        if (s < 0) return (notat.Trim(), []);
        int inn = s + StartMerke.Length, e = notat.IndexOf(SluttMerke, inn, StringComparison.Ordinal);
        string blokk = e < 0 ? notat[inn..] : notat[inn..e], etter = e < 0 ? "" : notat[(e + SluttMerke.Length)..];
        var linjer = blokk.Split('\n').Select(l => l.Trim()).ToList();
        while (linjer.Count > 0 && linjer[0] == "") linjer.RemoveAt(0);
        while (linjer.Count > 0 && linjer[^1] == "") linjer.RemoveAt(linjer.Count - 1);
        return ((notat[..s] + etter).Trim(), linjer);
    }

    public static List<TpoForslag> Forslag(string? notat)
    {
        var ut = new List<TpoForslag>();
        if (!HarForslag(notat)) return ut;
        var jobb = Del(notat!).Jobb;
        for (int i = 0; i < jobb.Count; i++)
        {
            if (!jobb[i].StartsWith(ForslagPrefiks)) continue;
            string[] d = jobb[i][ForslagPrefiks.Length..].Split('|', 4);
            if (d.Length != 4) continue;
            static DateTimeOffset? T(string s) => double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out double v) && v is > 0 and < 1e11
                ? DateTimeOffset.FromUnixTimeSeconds((long)v) : null;
            string rest = d[3][(d[3].IndexOf('|') + 1)..];
            string tekst = jobb.Take(i).LastOrDefault(l => l.EndsWith(rest)) ?? rest;
            bool slett = d[0] == "SLETT";
            ut.Add(new(slett ? null : d[0], T(d[1]), T(d[2]), slett, d[3], tekst,
                jobb.Skip(i + 1).TakeWhile(l => l.StartsWith(NaaPrefiks)).Select(l => l[NaaPrefiks.Length..]).TilListe()));
        }
        return ut;
    }

    private static List<string> UtenVarsel(List<string> jobb, TpoForslag f)
    {
        var ut = new List<string>();
        bool iForslaget = false;
        foreach (string l in jobb)
        {
            if (l.StartsWith(ForslagPrefiks) && l.EndsWith(f.Nokkel)) { iForslaget = true; continue; }
            if (iForslaget && l.StartsWith(NaaPrefiks)) continue;
            iForslaget = false;
            if (l != f.Tekst) ut.Add(l);
        }
        // Overskriften går ut når det ikke er flere avvik under den
        int i = ut.FindIndex(l => l.StartsWith("⚠️"));
        if (i >= 0 && (i + 1 >= ut.Count || ut[i + 1] == "")) ut.RemoveRange(i, Math.Min(2, ut.Count - i));
        return ut;
    }

    private static string Sett(string egne, List<string> jobb) =>
        string.Join("\n\n", new[] { egne, jobb.Count == 0 ? "" : string.Join("\n", [StartMerke, .. jobb, SluttMerke]) }.Where(s => s != ""));

    public static string EtterGodta(string notat, TpoForslag f)
    {
        var (egne, jobb) = Del(notat);
        return Sett(egne, UtenVarsel(jobb, f));
    }

    /// <summary>Merkelinja under Tors notater gjør at Jobb fører endringen i lista over avviste.</summary>
    public static string EtterAvvis(string notat, TpoForslag f, DateTimeOffset naa)
    {
        var (egne, jobb) = Del(notat);
        string merke = AvvistPrefiks + Norsk.Dato(naa, "dd.MM.yyyy") + ": " + f.Nokkel;
        return Sett(egne == "" ? merke : egne + "\n" + merke, UtenVarsel(jobb, f));
    }

    private static IEnumerable<string> EgneLinjer(string egne) => egne.Split('\n').SelectMany(l => l.Split(" · ")).Select(l => l.Trim())
        .Where(l => l != "" && !l.StartsWith("gjentas", StringComparison.OrdinalIgnoreCase) && !l.Contains("turnus", StringComparison.OrdinalIgnoreCase))
        .Select(l =>
        {
            int strek = l.IndexOf('|'), kolon = l.IndexOf(": ", StringComparison.Ordinal);
            return !l.StartsWith(AvvistPrefiks) || strek < 0 ? l : l[..(kolon < 0 ? strek : kolon + 2)] + l[(strek + 1)..];
        });

    private static bool ErStrekningEllerTog(string l) => l.Contains('→') || l.StartsWith("tog ", StringComparison.OrdinalIgnoreCase);

    /// <summary>Notatet på en vakt, bare det som sier hva vakta er: parentesen i tittelen, strekning, tog og egne notater.</summary>
    public static List<(Notatrad Type, string Tekst)> Rader(string notat, string? tittel = null)
    {
        var (egneTekst, jobb) = Del(notat);
        var egne = EgneLinjer(egneTekst).ToList();
        var forslag = Forslag(notat);
        var ut = new List<(Notatrad, string)>();
        if (tittel != null && tittel.EndsWith(')') && tittel.LastIndexOf('(') is > 0 and var p && tittel[(p + 1)..^1].Trim() is { Length: > 0 } inni)
            ut.Add((Notatrad.Overskrift, Norsk.StorForst(inni)));
        ut.AddRange(egne.Where(ErStrekningEllerTog).Select(l => (Notatrad.Viktig, l)));
        if (!egne.Any(l => l.StartsWith("tog ", StringComparison.OrdinalIgnoreCase)) && forslag.Count == 0)
        {
            var tog = jobb.Where(l => l.StartsWith("• ")).Select(l => l[2..]).Where(l => Tognummer().IsMatch(l)).Distinct().ToList();
            if (tog.Count > 0) ut.Add((Notatrad.Viktig, "tog " + string.Join(", ", tog)));
        }
        ut.AddRange(egne.Where(l => !ErStrekningEllerTog(l) && !Turlinje().IsMatch(l)).Select(l => (Notatrad.Egen, l)));
        // Avvik med Godta og Avvis står i kortet over notatet, ikke her også
        var iKortet = forslag.Select(f => f.Tekst).ToHashSet();
        bool Vises(string l) => !l.StartsWith("⚠️") && !l.StartsWith(ForslagPrefiks) && !l.StartsWith(NaaPrefiks) && !iKortet.Contains(l);
        bool iAvvik = false;
        for (int i = 0; i < jobb.Count; i++)
        {
            string l = jobb[i];
            if (l == "") iAvvik = false;
            else if (l.StartsWith("⚠️"))
            {
                iAvvik = true;
                if (!jobb.Skip(i + 1).TakeWhile(x => x != "").Any(Vises)) continue;
                ut.Add((Notatrad.Luft, ""));
                ut.Add((Notatrad.Varsel, l.Replace("⚠️", "").Trim()));
            }
            else if (iAvvik && Vises(l)) ut.Add((Notatrad.Avvik, l));
        }
        return ut;
    }
}
