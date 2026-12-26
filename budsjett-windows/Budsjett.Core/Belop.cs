using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Budsjett.Core;

/// <summary>
/// Beløp er hele øre (long) i hele motoren, så summer alltid stemmer. Serveren snakker kroner med desimaler;
/// omregningen skjer bare her.
/// </summary>
public static class Penger
{
    /// <summary>Størst mulig beløp: over dette er tallet en skrivefeil eller et ødelagt svar.</summary>
    private const decimal Maks = 1_000_000_000_000m;

    /// <summary>Kroner til øre. Halve øre rundes bort fra null. Null når tallet er for stort.</summary>
    public static long? FraKroner(decimal kr) =>
        Math.Abs(kr) > Maks ? null : (long)Math.Round(kr * 100m, 0, MidpointRounding.AwayFromZero);

    public static decimal Kroner(long ore) => ore / 100m;
}

/// <summary>
/// Norsk visning av beløp og datoer, likt Fmt på iPhone og Mac. Skrevet ut for hånd i stedet for med Windows' språkdata,
/// så visningen er lik på alle maskiner og ikke endrer seg med en Windows-oppdatering.
/// </summary>
public static class Fmt
{
    /// <summary>Hardt mellomrom, så beløpet aldri deles over to linjer.</summary>
    private const char Nbsp = '\u00a0';
    private const char Minus = '\u2212';

    private static readonly string[] Maneder =
        { "januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember" };
    private static readonly string[] Korte =
        { "jan.", "feb.", "mars", "apr.", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des." };

    /// <summary>«1 235 kr». 50 øre rundes bort fra null. Med <paramref name="presis"/>: «1 234,50 kr».</summary>
    public static string Belop(long ore, bool presis = false) =>
        (presis ? MedOre(ore) : Kolonne(ore)) + Nbsp + "kr";

    /// <summary>Hele kroner uten «kr», til kolonner.</summary>
    public static string Kolonne(long ore)
    {
        var kr = (Math.Abs(ore) + 50) / 100;
        return (ore < 0 && kr > 0 ? Minus.ToString() : "") + Grupper(kr);
    }

    /// <summary>For snitt og andre utregnede tall i kroner, så de bare rundes én gang.</summary>
    public static string BelopKr(decimal kr) => KolonneKr(kr) + Nbsp + "kr";

    public static string KolonneKr(decimal kr)
    {
        var hel = Math.Round(Math.Abs(kr), 0, MidpointRounding.AwayFromZero);
        return (kr < 0 && hel > 0 ? Minus.ToString() : "") + Grupper((long)Math.Min(hel, long.MaxValue / 2));
    }

    private static string MedOre(long ore)
    {
        var a = Math.Abs(ore);
        return (ore < 0 ? Minus.ToString() : "") + Grupper(a / 100) + "," + (a % 100).ToString("00", CultureInfo.InvariantCulture);
    }

    private static string Grupper(long tall)
    {
        var s = tall.ToString(CultureInfo.InvariantCulture);
        var b = new StringBuilder(s.Length + s.Length / 3);
        for (var i = 0; i < s.Length; i++)
        {
            if (i > 0 && (s.Length - i) % 3 == 0) b.Append(Nbsp);
            b.Append(s[i]);
        }
        return b.ToString();
    }

    /// <summary>Beløpet slik det står i et skrivefelt, uten fortegn: «1234,50».</summary>
    public static string Felt(long ore) =>
        (Math.Abs(ore) / 100).ToString(CultureInfo.InvariantCulture) + "," + (Math.Abs(ore) % 100).ToString("00", CultureInfo.InvariantCulture);

    /// <summary>Som <see cref="Felt"/>, men uten «,00», og tomt for null. Til feltene i et oppdelt kjøp.</summary>
    public static string DelFelt(long ore) =>
        ore == 0 ? "" : ore % 100 == 0 ? (Math.Abs(ore) / 100).ToString(CultureInfo.InvariantCulture) : Felt(ore);

    /// <summary>Rente med inntil tre desimaler: «5,125».</summary>
    public static string Rente(decimal prosent) =>
        prosent.ToString("0.###", CultureInfo.InvariantCulture).Replace('.', ',').Replace('-', Minus);

    /// <summary>«Desember 2026»</summary>
    public static string Maned(DateOnly d) => char.ToUpperInvariant(Maneder[d.Month - 1][0]) + Maneder[d.Month - 1][1..] + " " + Ar(d);

    /// <summary>«desember 2026»</summary>
    public static string ManedLiten(DateOnly d) => Maneder[d.Month - 1] + " " + Ar(d);

    /// <summary>«desember»</summary>
    public static string BareManed(DateOnly d) => Maneder[d.Month - 1];

    /// <summary>Månedens nummer (1–12) for et månedsnavn, eller null.</summary>
    public static int? ManedNummer(string navn) =>
        Array.FindIndex(Maneder, m => m.Equals(navn.Trim(), StringComparison.OrdinalIgnoreCase)) is var i and >= 0 ? i + 1 : null;

    /// <summary>«29. jan.», og med årstall når det ikke er i år: «29. jan. 2028».</summary>
    public static string KortDato(string iso, DateTimeOffset naa) => Dato.Les(iso) is { } d ? KortDato(d, naa) : iso;

    public static string KortDato(DateOnly d, DateTimeOffset naa) =>
        d.Year == Dato.Dag(naa).Year ? $"{d.Day}. {Korte[d.Month - 1]}" : MedAr(d);

    /// <summary>«29. jan. 2028»</summary>
    public static string MedAr(DateOnly d) => $"{d.Day}. {Korte[d.Month - 1]} {Ar(d)}";

    /// <summary>«29. januar 2028»</summary>
    public static string LangDato(DateOnly d) => $"{d.Day}. {Maneder[d.Month - 1]} {Ar(d)}";

    /// <summary>«05:50» i dag, ellers datoen.</summary>
    public static string Klokkeslett(string? s, DateTimeOffset naa)
    {
        if (Dato.LesTid(s) is not { } t) return s ?? "";
        var n = Dato.Norsk(t);
        return DateOnly.FromDateTime(n) == Dato.Dag(naa) ? n.ToString("HH:mm", CultureInfo.InvariantCulture) : KortDato(DateOnly.FromDateTime(n), naa);
    }

    /// <summary>«26. des. kl. 14:05»</summary>
    public static string Tidspunkt(DateTimeOffset t, DateTimeOffset naa) =>
        KortDato(Dato.Dag(t), naa) + " kl. " + Dato.Norsk(t).ToString("HH:mm", CultureInfo.InvariantCulture);

    /// <summary>«for 5 minutter siden», «i går»</summary>
    public static string? Siden(string? s, DateTimeOffset naa)
    {
        if (Dato.LesTid(s) is not { } t) return null;
        var tid = naa - t;
        if (tid < TimeSpan.FromMinutes(1)) return "nå";
        if (tid < TimeSpan.FromHours(1)) return Antall((int)tid.TotalMinutes, "minutt", "minutter");
        if (tid < TimeSpan.FromHours(24)) return Antall((int)tid.TotalHours, "time", "timer");
        var dager = Dato.Dag(naa).DayNumber - Dato.Dag(t).DayNumber;
        return dager <= 1 ? "i går" : dager <= 30 ? Antall(dager, "dag", "dager") : KortDato(Dato.Dag(t), naa);

        static string Antall(int n, string en, string flere) => $"for {n} {(n == 1 ? en : flere)} siden";
    }

    private static string Ar(DateOnly d) => d.Year.ToString(CultureInfo.InvariantCulture);
}

/// <summary>Tolker det Tor skriver i beløps- og rentefelt. Samme regler som tolkBelop og tolkRente i Models.swift.</summary>
public static partial class Tolk
{
    [GeneratedRegex(@"^[-+]?\d{1,3}(\.\d{3})+$")]
    private static partial Regex Tusenpunktum();

    [GeneratedRegex(@"^[-+]?(\d+\.?\d*|\.\d+)$")]
    private static partial Regex Tall();

    /// <summary>
    /// Tolker «1 200,50», «1.500», «1.234,56», «-300» og «+500». Gir øre, eller null når det ikke er et beløp.
    /// Med <paramref name="relativTil"/> legger «+500» til det som står der, som i YNAB; «-200» er alltid beløpet minus 200.
    /// </summary>
    public static long? Belop(string? s, long? relativTil = null)
    {
        if (s == null) return null;
        var t = Rens(s).Replace("kr", "", StringComparison.OrdinalIgnoreCase).Replace("'", "");
        if (t.Length == 0) return null;
        long relativ = 0;
        if (relativTil is { } r && t[0] == '+')
        {
            relativ = r;
            t = t[1..];
            if (t.Length == 0 || t[0] is '+') return null;
        }
        int komma = t.LastIndexOf(','), punktum = t.LastIndexOf('.');
        if (komma >= 0 && punktum >= 0)
            // Det siste skilletegnet er desimaltegnet, det andre er tusenskille
            t = komma > punktum ? t.Replace(".", "").Replace(',', '.') : t.Replace(",", "");
        else if (komma >= 0)
            // Flere komma = tusenskille («1,500,000»); ett = desimaltegn
            t = t.Count(c => c == ',') > 1 ? t.Replace(",", "") : t.Replace(',', '.');
        else if (Tusenpunktum().IsMatch(t))
            t = t.Replace(".", "");
        if (Desimal(t) is not { } kr || Penger.FraKroner(kr) is not { } ore) return null;
        return relativ + ore;
    }

    /// <summary>Rente i prosent, 0 til 100. Punktum og komma er alltid desimaltegn: «5.125» er 5,125 %.</summary>
    public static decimal? Rente(string? s) =>
        s != null && Desimal(Rens(s).Replace("%", "").Replace(',', '.')) is { } v and >= 0 and <= 100 ? v : null;

    private static string Rens(string s)
    {
        var b = new StringBuilder(s.Length);
        foreach (var c in s)
        {
            if (char.IsWhiteSpace(c)) continue;   // også hardt og smalt mellomrom
            b.Append(c is '\u2212' or '\u2013' ? '-' : c);
        }
        return b.ToString();
    }

    private static decimal? Desimal(string t) =>
        Tall().IsMatch(t) && decimal.TryParse(t, NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var v) ? v : null;
}
