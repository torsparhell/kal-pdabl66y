using System.Collections.Concurrent;
using System.Globalization;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

internal enum Dagsdel { Morgen, Formiddag, Ettermiddag, Kveld, Natt }

/// <summary>
/// Gjør klokka og datoene slik de sies, om til slik de skrives: «fem på halv tre om ettermiddagen i to timer» blir
/// «kl 14:25 i 120 min». Tall som ikke er tid («to billetter»), blir stående.
/// </summary>
internal sealed class Muntlig
{
    private static readonly ConcurrentDictionary<string, Regex> Lager = new();
    private static Regex Hent(string m) => Lager.GetOrAdd(m, x => new Regex(x, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant));

    private static readonly Dictionary<string, int> Tall = new()
    {
        ["ett"] = 1, ["en"] = 1, ["et"] = 1, ["én"] = 1, ["to"] = 2, ["tre"] = 3, ["fire"] = 4, ["fem"] = 5, ["seks"] = 6, ["sju"] = 7, ["syv"] = 7, ["åtte"] = 8, ["ni"] = 9,
        ["ti"] = 10, ["elleve"] = 11, ["tolv"] = 12, ["tretten"] = 13, ["fjorten"] = 14, ["femten"] = 15, ["seksten"] = 16, ["sytten"] = 17, ["atten"] = 18, ["nitten"] = 19,
        ["tjue"] = 20, ["tjueen"] = 21, ["tjueett"] = 21, ["tjueto"] = 22, ["tjuetre"] = 23, ["tjuefire"] = 24, ["tjuefem"] = 25, ["tretti"] = 30, ["trettifem"] = 35, ["førti"] = 40,
        ["førtifem"] = 45, ["femti"] = 50, ["femtifem"] = 55, ["seksti"] = 60, ["nitti"] = 90, ["null null"] = 0,
    };
    private static readonly string[] Ordenstall =
    [
        "første", "andre", "tredje", "fjerde", "femte", "sjette", "sjuende", "åttende", "niende", "tiende", "ellevte", "tolvte", "trettende", "fjortende", "femtende", "sekstende",
        "syttende", "attende", "nittende", "tjuende", "tjueførste", "tjueandre", "tjuetredje", "tjuefjerde", "tjuefemte", "tjuesjette", "tjuesjuende", "tjueåttende", "tjueniende", "trettiende", "trettiførste",
    ];

    private static string En(IEnumerable<string> ord) => "(?:" + string.Join("|", ord.OrderByDescending(o => o.Length)) + @")(?!\p{L})";
    private static readonly string Tallord = En(Tall.Keys), Timeord = En(Tall.Where(p => p.Value is >= 1 and <= 24 && p.Key is not ("et" or "én")).Select(p => p.Key)),
        Minuttord = En(Tall.Where(p => p.Value % 5 == 0 && p.Value is 0 or >= 10 and < 60).Select(p => p.Key)), Dagtall = En(Ordenstall.Append("syvende").Append("tyvende"));
    private const string Ukedag = "mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag", Dagord = Ukedag + @"|i\s+dag|i\s+morgen|i\s+overmorgen";
    private const string Maaned = "januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember";
    /// <summary>Det som kan komme etter et klokkeslett uten «klokka». «to til fire personer» er ikke en tid.</summary>
    private const string Etter = @"(?=\s*$|\s+(?:i|på|hos|med|om|den|" + Ukedag + @")(?!\p{L})|\s*[/@,])";
    private static string Klokke(string n) =>
        $@"(?:(?<b{n}>kvart|fem|ti|tjue)\s+(?:minutter\s+)?(?<r{n}>på|over)\s+)?(?<h{n}>halv\s+)?(?<t{n}>{Timeord}|(?:[01]?\d|2[0-4])(?:[:.][0-5]\d)?(?!\d))(?:\s+(?<m{n}>{Minuttord}))?";

    /// <summary>Teksten slik den ville vært skrevet, med mellomrom rundt.</summary>
    public string Tekst { get; private set; }
    public Dagsdel? Del { get; private set; }
    /// <summary>Tidene i <see cref="Tekst"/> er alt justert for dagsdelen.</summary>
    public bool TidFraOrd { get; private set; }
    /// <summary>Dager til den dagen Tor nevnte: «halv ett i kveld» er etter midnatt.</summary>
    public int NesteDag { get; private set; }
    /// <summary>«i kveld» uten klokkeslett.</summary>
    public string? Usikker { get; private set; }
    private readonly bool _tale;

    private int Verdi(string s) => Tall.TryGetValue(Regex.Replace(s.Trim().ToLowerInvariant(), @"\s+", " "), out int n) ? n : int.Parse(s, CultureInfo.InvariantCulture);
    private void Merk(string grunn) => Usikker ??= grunn;
    private void Bytt(string moenster, MatchEvaluator f) => Tekst = Hent(moenster).Replace(Tekst, f);

    public Muntlig(string tekst, DateTimeOffset naa, bool tale)
    {
        _tale = tale;
        Tekst = " " + tekst.Replace('–', '-') + " ";
        if (tale)
        {
            Bytt(@"[.!?\s]+$", _ => " ");
            Bytt(@",(?=\s*(?:kl|klokk\w+|i|fra|på|om|den|mellom|til|" + Ukedag + @")(?!\p{L}))", _ => "");
        }
        Bytt(@"(?<!\p{L})klokk(?:a|en)(?!\p{L})", _ => "kl");
        LesDagsdel();
        LesVarighet(naa);
        LesDato();
        LesKlokke();
    }

    private static Dagsdel? FraOrd(string o) => o.ToLowerInvariant() switch
    {
        var s when s.StartsWith("kveld") => Dagsdel.Kveld, var s when s.StartsWith("etterm") => Dagsdel.Ettermiddag, var s when s.StartsWith("formid") => Dagsdel.Formiddag,
        var s when s.StartsWith("natt") => Dagsdel.Natt, _ => Dagsdel.Morgen,
    };

    private void LesDagsdel()
    {
        void Sett(string ord) { var d = FraOrd(ord); if (Del is { } f && f != d) Merk("Fant to tider på dagen."); Del ??= d; }
        // «i morgen» er en dag. «i morgen tidlig» og «fredag morgen» er tid på dagen
        Bytt(@"(?<=\s)(" + Dagord + @")\s+tidlig(?!\p{L})", m => { Sett("morgen"); return m.Groups[1].Value; });
        Bytt(@"(?<=\s)(" + Dagord + @")\s+(?:på\s+)?(kveld|ettermiddag|formiddag|morgen|natt)(?:en|a)?(?!\p{L})", m => { Sett(m.Groups[2].Value); return m.Groups[1].Value; });
        Bytt(@"(?<=\s)(?:om|på|utpå|ut\s+på)\s+(kvelden|ettermiddagen|formiddagen|morgenen|morran|natta|natten)(?!\p{L})", m => { Sett(m.Groups[1].Value); return ""; });
        Bytt(@"(?<=\s)i\s+(kveld|ettermiddag|formiddag|natt|morges)(?!\p{L})", m =>
        {
            Sett(m.Groups[1].Value);
            IDag = true;
            return Hent(@"(?<=\s)(?:" + Dagord + @")(?!\p{L})").IsMatch(Tekst.Remove(m.Index, m.Length)) ? "" : "i dag";
        });
    }
    /// <summary>«i natt» og «i kveld», ikke «fredag kveld».</summary>
    public bool IDag { get; private set; }

    private void LesVarighet(DateTimeOffset naa)
    {
        const string Forst = @"(?<=\s)(i|om)\s+";
        string Ut(Match m, double min) => m.Groups[1].Value.Equals("i", StringComparison.OrdinalIgnoreCase)
            ? $"i {min.ToString("0.#", CultureInfo.InvariantCulture)} min" : Relativ(naa.AddMinutes(min));
        string Relativ(DateTimeOffset t) { TidFraOrd = true; return $"{Tid.Lokal(t):d.M.yyyy} kl {Tid.Lokal(t):HH:mm}"; }
        string n = $@"({Tallord}|\d{{1,3}}(?:[.,]\d+)?)\s+";
        double V(string s) => Tall.TryGetValue(s.ToLowerInvariant(), out int v) ? v : double.Parse(s.Replace(',', '.'), CultureInfo.InvariantCulture);
        Bytt(Forst + @"halvannen\s+time(?!\p{L})", m => Ut(m, 90));
        Bytt(Forst + @"(?:en\s+)?halv\s?time(?!\p{L})", m => Ut(m, 30));
        Bytt(Forst + n + @"og\s+(?:en\s+)?halv\s+time(?:r)?(?!\p{L})", m => Ut(m, V(m.Groups[2].Value) * 60 + 30));
        Bytt(Forst + n + @"kvarter(?!\p{L})", m => Ut(m, V(m.Groups[2].Value) * 15));
        Bytt(Forst + n + @"(?:timer|time)\s+og\s+(?:et\s+)?kvarter(?!\p{L})", m => Ut(m, V(m.Groups[2].Value) * 60 + 15));
        Bytt(Forst + n + @"(?:timer|time)(?!\p{L})", m => Ut(m, V(m.Groups[2].Value) * 60));
        Bytt(Forst + n + @"(?:minutter|minutt)(?!\p{L})", m => Ut(m, V(m.Groups[2].Value)));
        Bytt(@"(?<=\s)om\s+(" + Tallord + @")\s+(dager|dag|uker|uke)(?!\p{L})", m => $"om {Verdi(m.Groups[1].Value)} {m.Groups[2].Value}");
    }

    private void LesDato()
    {
        static int Nr(string s) => s.ToLowerInvariant() switch { "syvende" => 7, "tyvende" => 20, var o => Array.IndexOf(Ordenstall, o) + 1 };
        Bytt(@"(?<=\s)(?:den\s+)?(" + Dagtall + @")\s+(" + Maaned + @")(?!\p{L})", m => $"{Nr(m.Groups[1].Value)}. {m.Groups[2].Value}");
        Bytt(@"(?<=\s)den\s+(" + Dagtall + @")\s+i\s+(" + Dagtall + @")", m => Nr(m.Groups[2].Value) <= 12 ? $"{Nr(m.Groups[1].Value)}.{Nr(m.Groups[2].Value)}" : m.Value);
        Bytt(@"(?<=\s)den\s+(\d{1,2}\.?\s*(?:" + Maaned + @")(?!\p{L})|\d{1,2}[./]\d{1,2}(?=\s))", m => m.Groups[1].Value);
    }

    // ---- Klokka ----

    private sealed record Kl(int Minutter, bool Ord, bool Eksakt);

    private Kl? Les(Match m, string n)
    {
        string t = m.Groups["t" + n].Value;
        bool ord = !char.IsDigit(t[0]), halv = m.Groups["h" + n].Success, bi = m.Groups["b" + n].Success, min = m.Groups["m" + n].Success;
        string[] d = t.Split(':', '.');
        int v = ord ? Verdi(t) * 60 : Verdi(d[0]) * 60 + (d.Length > 1 ? int.Parse(d[1], CultureInfo.InvariantCulture) : 0);
        if (halv) v -= 30;
        if (bi) v += (m.Groups["b" + n].Value.ToLowerInvariant() is "kvart" ? 15 : Verdi(m.Groups["b" + n].Value)) * (m.Groups["r" + n].Value.Equals("på", StringComparison.OrdinalIgnoreCase) ? -1 : 1);
        if (min) { if (halv || bi || d.Length > 1) return null; v += Verdi(m.Groups["m" + n].Value); }
        return v is < 0 or > 24 * 60 ? null : new(v, ord || halv || bi, !ord && (t[0] == '0' || v >= 13 * 60) || v >= 13 * 60);
    }

    private static string Tegn(int m) => $"{m / 60 % 24:00}:{m % 60:00}";

    private void LesKlokke()
    {
        bool harDag = Del != null || Hent(@"(?<=\s)(?:" + Dagord + @"|\d{1,2}\.\s*(?:" + Maaned + @")|\d{1,2}[./]\d{1,2})(?!\p{L})").IsMatch(Tekst);
        Bytt(@"(?<=\s)mellom\s+(?:kl\.?\s*)?(\d{1,2}(?:[:.]\d{2})?)\s+og\s+(?:kl\.?\s*)?(\d{1,2}(?:[:.]\d{2})?)(?=\s)", m => $"kl {m.Groups[1].Value}-{m.Groups[2].Value}");
        Bytt(@"(?<=\s)(?<f>fra\s+|mellom\s+)?(?<k>kl\.?\s*)?" + Klokke("1") + @"\s*(?<l>-|til|og)\s*(?:kl\.?\s*)?" + Klokke("2") + @"(?<e>" + Etter + @")?(?=[\s,])", m =>
        {
            if (Les(m, "1") is not { } a || Les(m, "2") is not { } b || (!a.Ord && !b.Ord)) return m.Value;
            bool mellom = m.Groups["f"].Value.StartsWith("m", StringComparison.OrdinalIgnoreCase), og = m.Groups["l"].Value.Equals("og", StringComparison.OrdinalIgnoreCase);
            if (mellom != og) return m.Value;
            bool tydelig = m.Groups["f"].Success || m.Groups["k"].Success || m.Groups["h1"].Success || m.Groups["h2"].Success || m.Groups["b1"].Success || m.Groups["b2"].Success;
            if (!tydelig && !(harDag && m.Groups["e"].Success)) return m.Value;
            TidFraOrd = true;
            var (fra, til) = Tidsrom(a.Minutter, a.Eksakt, b.Minutter, b.Eksakt);
            return $"kl {Tegn(fra)}-{Tegn(til)}";
        });
        if (TidFraOrd) return;
        Bytt(@"(?<=\s)(?<f>fra\s+)?(?<k>kl\.?\s*)?" + Klokke("1") + @"(?=[\s,])", m =>
        {
            if (TidFraOrd || Les(m, "1") is not { Ord: true } a) return m.Value;
            bool klar = m.Groups["k"].Success || m.Groups["h1"].Success || m.Groups["b1"].Success || (m.Groups["m1"].Success && a.Minutter >= 13 * 60);
            if (!klar) return m.Value;
            TidFraOrd = true;
            return "kl " + Tegn(Juster(a.Minutter, a.Eksakt, ord: true));
        });
        if (TidFraOrd) return;
        // «fredag sju» og «i morgen fjorten»
        Bytt(@"(?<=\s(?:" + Dagord + @")\s+)(" + Timeord + @")" + Etter, m =>
        {
            if (TidFraOrd) return m.Value;
            TidFraOrd = true;
            int v = Verdi(m.Value) * 60;
            return "kl " + Tegn(Juster(v, v >= 13 * 60, ord: true));
        });
    }

    private (int Fra, int Til) Tidsrom(int a, bool aEksakt, int b, bool bEksakt)
    {
        // «åtte til seksten» er tydelig nok
        int fra = bEksakt && b >= 13 * 60 && Del == null && a is >= 6 * 60 and < 13 * 60 ? a : Juster(a, aEksakt, ord: true);
        int til = b;
        if (!bEksakt) while (til <= fra) til += 12 * 60;
        return (fra, til);
    }

    /// <summary>Tidene Mac-tolken fant med sifre. Uten tidsord i skrevet tekst står de som på Mac.</summary>
    public (int Fra, int? Til) JusterSifre(int fra, int? til, bool ledendeNull)
    {
        if (TidFraOrd || (Del == null && !_tale)) return (fra, til);
        bool eksakt = ledendeNull || fra >= 13 * 60;
        if (til is not { } t) return (Juster(fra, eksakt, ord: _tale), null);
        var (f, s) = Tidsrom(fra, eksakt, t, t >= 13 * 60 || t == 0 || ledendeNull);
        return (f, s % (24 * 60));
    }

    private int Juster(int m, bool eksakt, bool ord)
    {
        const int T = 60, Tolv = 12 * T;
        if (eksakt)
        {
            if (Del is Dagsdel.Kveld && m < 16 * T || Del is Dagsdel.Ettermiddag && m < Tolv || Del is Dagsdel.Morgen or Dagsdel.Formiddag && m >= 13 * T) Merk("Klokkeslettet passer ikke med tiden på dagen.");
            return m;
        }
        switch (Del)
        {
            case Dagsdel.Kveld:
                if (m is >= 4 * T and < Tolv) return m + Tolv;
                Merk("Er det etter midnatt, eller midt på dagen?");
                NesteDag = 1;
                return m >= Tolv ? m - Tolv : m;
            case Dagsdel.Ettermiddag: return m < Tolv ? m + Tolv : m;
            case Dagsdel.Formiddag:
                if (m is >= 6 * T and < 13 * T) return m;
                Merk("Klokkeslettet passer ikke med formiddagen.");
                return m + Tolv;
            case Dagsdel.Morgen:
                if (m is < 3 * T or >= Tolv) Merk("Klokkeslettet passer ikke med morgenen.");
                return m;
            case Dagsdel.Natt:
                if (m is >= 7 * T and < 10 * T) Merk("Klokkeslettet passer ikke med natta.");
                if (!IDag && m is < 7 * T or >= Tolv) Merk("Er det natta før eller etter?");
                return m >= Tolv ? m - Tolv : m >= 9 * T ? m + Tolv : m;
        }
        if (!ord || m >= 10 * T) return m;
        if (m >= 7 * T) { Merk("Er det om morgenen eller om kvelden?"); return m; }
        if (m >= 6 * T + 30) Merk("Er det om morgenen eller om kvelden?");
        return m + Tolv;
    }

    // ---- Rester ----

    private static readonly Regex Rest = new(@"(?<!\p{L})(kl|klokk\w*|kveld(en)?|ettermiddag(en)?|formiddag(en)?|morgen(en)?|morges|natt(a|en)?|overmorgen|tidlig|halv|kvart|kvarter|i\s+dag|" + Ukedag + "|" + Maaned + @"|(neste|denne|forrige)\s+(uke|uka|måned|måneden)|mellom|\d{1,2}[:.]\d{2})(?!\p{L})",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    private static readonly Regex Tallhale = new(@"(?<!\p{L})(fra|til|om|" + Tallord + @"|" + Dagtall + @"|\d{1,2})\s*$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// <summary>Et tidsord som ble til overs i tittelen: da er noe ikke forstått.</summary>
    public static string? TilOvers(string tittel) =>
        (Rest.Match(tittel) is { Success: true } a ? a.Value : Tallhale.Match(tittel) is { Success: true } b && b.Index > 0 ? b.Value.Trim() : null) is { } o ? $"Skjønte ikke hva «{o}» betyr for tiden." : null;
}
