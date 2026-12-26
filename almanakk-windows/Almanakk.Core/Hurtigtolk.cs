using System.Collections.Concurrent;
using System.Globalization;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>
/// Tolker en hendelse skrevet eller sagt på norsk: «Styremøte fredag kl 18–20 på Folkets hus /jobb», «Ferie 3.7–17.7»,
/// «Kino i kveld». Det som ikke er dato, tid, varighet, sted eller kalender, blir tittelen.
/// </summary>
public static class Hurtigtolk
{
    /// <param name="Slutt">For heldags: den siste dagen, som i skjemaet.</param>
    /// <param name="Kalenderhint">Teksten etter «/».</param>
    /// <param name="FantTid">Om en dato eller et klokkeslett ble funnet.</param>
    public sealed record Resultat(string Tittel, DateTimeOffset Start, DateTimeOffset Slutt, bool HeleDagen, string Sted, string? Kalenderhint, bool FantTid)
    {
        /// <summary>Hvorfor tiden ikke er sikker nok til å lagre uten at Tor har sett den. Bare for tale, ellers null.</summary>
        public string? Usikker { get; init; }

        public Utkast TilUtkast() => new() { Tittel = Tittel, Start = Start, Slutt = Slutt, HeleDagen = HeleDagen, Sted = Sted };

        /// <summary>«Fredag 8. januar kl. 18:00–20:00» eller «Hele dagen, …» til forhåndsvisningen.</summary>
        public string Naar
        {
            get
            {
                bool samme = Tid.SammeDag(Start, Slutt);
                if (HeleDagen)
                    return "Hele dagen, " + Norsk.StorForst(Norsk.Dato(Start, "EEEE d. MMMM")) + (samme ? "" : " – " + Norsk.Dato(Slutt, "EEEE d. MMMM"));
                return Norsk.StorForst(Norsk.Dato(Start, "EEEE d. MMMM 'kl.' HH:mm")) + "–" + Norsk.Klokke(Slutt) + (samme ? "" : " (neste dag)");
            }
        }
    }

    private const string Ord = @"(januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember|jan|feb|mar|apr|jun|jul|aug|sept|sep|okt|nov|des)\.?";

    private static readonly ConcurrentDictionary<string, Regex> Lager = new();
    private static Regex Hent(string m) => Lager.GetOrAdd(m, x => new Regex(x, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant));
    private static readonly Regex Stedord = new(@"\s(?:på|hos)\s+(\p{Lu}[^/]*?)\s*$", RegexOptions.CultureInvariant);

    private static int? Tall(string? s) => int.TryParse(s, NumberStyles.None, CultureInfo.InvariantCulture, out int n) ? n : null;

    /// <param name="standardDag">Dagen som er valgt i kalenderen. Står det ingen dag i teksten, legges hendelsen der.</param>
    /// <param name="tale">Teksten er sagt: «kl 2» er midt på dagen, og <see cref="Resultat.Usikker"/> fylles ut.</param>
    public static Resultat Tolk(string tekst, DateTimeOffset naa, DateTimeOffset? standardDag = null, bool tale = false)
    {
        var muntlig = new Muntlig(tekst, naa, tale);
        string rest = muntlig.Tekst;
        string? usikker = muntlig.Usikker;
        bool ledendeNull = false;
        DateTime naaL = Tid.Lokal(naa), idag = naaL.Date;
        DateTime? dag = null, sluttDag = null;
        (int T, int M)? startTid = null, sluttTid = null;
        TimeSpan? varighet = null;
        string sted = "";
        string? kalender = null;

        // Finner første treff, tar det ut av teksten og gir gruppene tilbake
        string?[]? Ta(string moenster)
        {
            var m = Hent(moenster).Match(rest);
            if (!m.Success) return null;
            rest = rest[..m.Index] + " " + rest[(m.Index + m.Length)..];
            return m.Groups.Cast<Group>().Select(g => g.Success ? g.Value : null).ToArray();
        }
        DateTime? Dato(int d, int m, int? aar)
        {
            int a = aar is { } x ? x < 100 ? 2000 + x : x : naaL.Year;
            if (Datosjekk.Lag(a, m, d) is not { } dato) return null;
            // Uten årstall og allerede passert: neste år
            if (aar != null || dato >= idag) return dato;
            if (dato >= idag.AddDays(-90)) usikker ??= "Datoen har vært i år.";
            return dato.AddYears(1);
        }
        DateTime? Ukedag(string navn, bool neste)
        {
            int wd = Array.FindIndex(Norsk.Ukedager, u => u == navn.ToLowerInvariant() || u[..3] == navn.ToLowerInvariant());
            if (wd < 0) return null;
            if (neste) usikker ??= $"Er «neste {navn.ToLowerInvariant()}» den første eller den i uka etter?";
            int diff = (wd - Tid.Ukedagsindeks(idag) + 7) % 7;
            return idag.AddDays(neste && diff == 0 ? 7 : diff);
        }

        if (Ta(@"\s/(\S+)") is { } gk) kalender = gk[1];

        // Varighet: «i 2 timer», «i 30 min», «i en time», «i en halvtime»
        if (Ta(@"\si\s+(\d+(?:[.,]\d+)?)\s*(timer|time|t|minutter|min|m)\b") is { } gv)
        {
            double n = double.TryParse(gv[1]!.Replace(',', '.'), NumberStyles.Float, CultureInfo.InvariantCulture, out double v) ? v : 1;
            varighet = gv[2]!.StartsWith("t", StringComparison.OrdinalIgnoreCase) ? TimeSpan.FromHours(n) : TimeSpan.FromMinutes(n);
        }

        // Datoområde: «3.7-17.7», «3. juli - 17. juli»
        if (Ta(@"\s(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?\s*-\s*(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)") is { } g1
            && Tall(g1[2]) <= 12 && Tall(g1[5]) <= 12)
        {
            dag = Dato(Tall(g1[1])!.Value, Tall(g1[2])!.Value, Tall(g1[3]));
            sluttDag = Dato(Tall(g1[4])!.Value, Tall(g1[5])!.Value, Tall(g1[6]) ?? Tall(g1[3]));
        }
        else if (Ta(@"\s(\d{1,2})\.?\s*" + Ord + @"(?:\s+(\d{4}))?\s*-\s*(\d{1,2})\.?\s*" + Ord + @"(?:\s+(\d{4}))?(?=\s)") is { } g2)
        {
            dag = Dato(Tall(g2[1])!.Value, Datosjekk.Maanednr(g2[2]!) ?? 0, Tall(g2[3]));
            sluttDag = Dato(Tall(g2[4])!.Value, Datosjekk.Maanednr(g2[5]!) ?? 0, Tall(g2[6]) ?? Tall(g2[3]));
        }
        // «28.12.2026–3.1» går over nyttår
        if (dag is { } fra && sluttDag is { } til && til < fra && til.AddYears(1) >= fra) sluttDag = til.AddYears(1);

        // Ukedag med klokkeslett rett etter: «fre 19», «fredag kl 18-20». Korte ukedager teller bare med et klokkeslett,
        // så navnet Tor og ordet «man» ikke blir datoer.
        if (dag == null
            && Ta(@"\s(?:(neste)\s+|på\s+)?(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag|man|tir|ons|tor|fre|lør|søn)\.?\s+(?:kl\.?\s*)?(\d{1,2})(?!\.?\s*(?:jan|feb|mar|apr|mai|jun|jul|aug|sep|okt|nov|des))(?:[:.](\d{2}))?(?:\s*(?:-|til)\s*(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?)?(?=\s)") is { } gu
            && Tall(gu[3]) is < 24 and { } hu)
        {
            dag = Ukedag(gu[2]!, gu[1] != null);
            startTid = (hu, Tall(gu[4]) ?? 0);
            ledendeNull = gu[3]![0] == '0';
            if (Tall(gu[5]) is <= 24 and { } h2) sluttTid = (h2 % 24, Tall(gu[6]) ?? 0);
        }

        // Tidsrom: «kl 18-20», «18:00-20:30», «fra 13 til 15»
        if (startTid == null)
        {
            if (Ta(@"\s(?:fra\s+)?(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*(?:-|til)\s*(?:kl\.?\s*)?(\d{1,2})(?:[:.](\d{2}))?(?=\s)") is { } gt
                && Tall(gt[1]) is < 24 and { } h1 && Tall(gt[3]) is <= 24 and { } h2)
            {
                startTid = (h1, Tall(gt[2]) ?? 0);
                ledendeNull = gt[1]![0] == '0';
                sluttTid = (h2 % 24, Tall(gt[4]) ?? 0);
            }
            else if (Ta(@"\skl\.?\s*(\d{1,2})(?:[:.](\d{2}))?(?=\s)") is { } gl && Tall(gl[1]) is < 24 and { } h3) { startTid = (h3, Tall(gl[2]) ?? 0); ledendeNull = gl[1]![0] == '0'; }
            else if (Ta(@"\s(\d{1,2}):(\d{2})(?=\s)") is { } gd && Tall(gd[1]) is < 24 and { } h4) { startTid = (h4, Tall(gd[2]) ?? 0); ledendeNull = gd[1]![0] == '0'; }
        }
        if (startTid is { } s0)
        {
            var (a, b) = muntlig.JusterSifre(s0.T * 60 + s0.M, sluttTid is { } s1 ? s1.T * 60 + s1.M : null, ledendeNull);
            startTid = (a / 60 % 24, a % 60);
            if (b is { } b1) sluttTid = (b1 / 60 % 24, b1 % 60);
            usikker ??= muntlig.Usikker;
        }
        else if (muntlig.Del == Dagsdel.Kveld) startTid = (19, 0);
        else if (muntlig.Del is { } del) usikker ??= "Når " + del switch { Dagsdel.Morgen => "om morgenen", Dagsdel.Formiddag => "på formiddagen", Dagsdel.Ettermiddag => "på ettermiddagen", _ => "på natta" } + "?";

        if (dag == null)
        {
            if (Ta(@"\si\s+overmorgen\b") != null) dag = idag.AddDays(2);
            else if (Ta(@"\si\s+morgen\b") != null) dag = idag.AddDays(1);
            else if (Ta(@"\si\s+dag\b") != null) dag = idag;
            else if (Ta(@"\som\s+(\d{1,4})\s+(dager|dag|uker|uke)\b") is { } go)
                dag = idag.AddDays(Tall(go[1])!.Value * (go[2]!.StartsWith("u", StringComparison.OrdinalIgnoreCase) ? 7 : 1));
            else if (Ta(@"\s(\d{1,2})\.?\s*" + Ord + @"(?:\s+(\d{4}))?(?=\s)") is { } gm)
                dag = Dato(Tall(gm[1])!.Value, Datosjekk.Maanednr(gm[2]!) ?? 0, Tall(gm[3]));
            else if (Ta(@"\s(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?=\s)") is { } gn && Tall(gn[2]) is <= 12 and { } mnd)
                dag = Dato(Tall(gn[1])!.Value, mnd, Tall(gn[3]));
            else if (Ta(@"\s(?:(neste)\s+|på\s+)?(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag)\b") is { } gw)
                dag = Ukedag(gw[2]!, gw[1] != null);
        }

        // Sted: «på Folkets hus», «hos Per», «@ Kafé» (stor forbokstav etter på/hos)
        if (Ta(@"\s@\s*([^/]+?)\s*$") is { } gs) sted = gs[1]!.Trim();
        else if (Stedord.Match(rest) is { Success: true } ms)
        {
            sted = ms.Groups[1].Value.Trim();
            rest = rest[..ms.Index] + " " + rest[(ms.Index + ms.Length)..];
        }

        string tittel = string.Join(' ', rest.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
        foreach (string hale in new[] { " kl", " kl.", " fra", " på", " i", " den", ",", " -" })
            if (tittel.EndsWith(hale, StringComparison.OrdinalIgnoreCase)) tittel = tittel[..^hale.Length];
        tittel = tittel.Trim(' ', ',', '-');

        if (tale)
        {
            tittel = Norsk.StorForst(tittel);
            usikker ??= Muntlig.TilOvers(tittel) ?? Datosjekk.Finn(tekst, naa, naa).FirstOrDefault()?.Advarsel;
        }

        bool fant = dag != null || startTid != null;
        if (dag == null && standardDag is { } sd && Tid.Lokal(sd).Date != idag) dag = Tid.Lokal(sd).Date;

        static DateTimeOffset Kl(DateTime d, (int T, int M) k) => Tid.FraLokal(d.AddHours(k.T).AddMinutes(Math.Min(k.M, 59)));
        if (startTid is { } st)
        {
            var startDag = (dag ?? idag).AddDays(muntlig.NesteDag);
            // «i natt klokka to» er den natta som kommer
            if (muntlig is { Del: Dagsdel.Natt, IDag: true } && st.T < 12 && Kl(startDag, st) < naa) startDag = startDag.AddDays(1);
            var start = Kl(startDag, st);
            // Bare klokkeslett, og det har vært i dag: i morgen
            if (dag == null && start < naa) { startDag = startDag.AddDays(1); start = Kl(startDag, st); usikker ??= "Klokkeslettet har vært i dag. Er det i morgen?"; }
            else if (start < naa) usikker ??= "Tiden har alt vært.";
            DateTimeOffset slutt;
            if (sluttTid is { } sl)
            {
                slutt = Kl(sluttDag ?? startDag, sl);
                if (slutt <= start) slutt = Tid.LeggTilDager(slutt, 1);   // over midnatt
            }
            else slutt = start + (varighet ?? TimeSpan.FromHours(1));
            return new(tittel, start, slutt, false, sted, kalender, fant) { Usikker = tale ? usikker : null };
        }
        var foerste = dag ?? idag;
        var siste = sluttDag is { } s && s > foerste ? s : foerste;
        return new(tittel, Tid.FraLokal(foerste), Tid.FraLokal(siste), true, sted, kalender, fant) { Usikker = tale ? usikker : null };
    }

    /// <summary>Kalenderen som passer best til «/jobb»: navnet starter med teksten, ellers inneholder den.</summary>
    public static Kalender? FinnKalender(string? hint, IEnumerable<Kalender> kalendere)
    {
        if (string.IsNullOrEmpty(hint)) return null;
        var alle = kalendere as IReadOnlyCollection<Kalender> ?? kalendere.ToList();
        return alle.FirstOrDefault(k => k.Navn.StartsWith(hint, StringComparison.OrdinalIgnoreCase))
            ?? alle.FirstOrDefault(k => k.Navn.Contains(hint, StringComparison.OrdinalIgnoreCase));
    }
}

/// <summary>
/// Tolker tittelen mens Tor skriver i skjemaet for ny hendelse, og fyller ut tid, sted og kalender. Det han har endret for
/// hånd, overskrives ikke før tolkningen faktisk endrer seg.
/// </summary>
public sealed class TittelTolkning(Utkast utkast)
{
    private readonly DateTimeOffset _start = utkast.Start, _slutt = utkast.Slutt;
    private readonly bool _heldag = utkast.HeleDagen;
    public Hurtigtolk.Resultat? Sist { get; private set; }

    /// <summary>Oppdaterer utkastet. Gir nøkkelen til kalenderen når «/navn» ble tolket, ellers null.</summary>
    public string? Oppdater(Utkast u, IEnumerable<Kalender> kalendere, DateTimeOffset naa)
    {
        var r = Hurtigtolk.Tolk(u.Tittel, naa);
        var forrige = Sist;
        if (r.FantTid)
        {
            if (forrige is not { FantTid: true } || forrige.Start != r.Start || forrige.Slutt != r.Slutt || forrige.HeleDagen != r.HeleDagen)
            {
                if (r.HeleDagen && r.Start == r.Slutt && !_heldag)
                {
                    // Bare en dag («i morgen»): behold klokkeslettet, flytt dagen
                    var kl = Tid.Lokal(_start);
                    var ny = Tid.Kl(r.Start, kl.Hour, kl.Minute);
                    (u.HeleDagen, u.Start, u.Slutt) = (false, ny, ny + (_slutt - _start));
                }
                else (u.HeleDagen, u.Start, u.Slutt) = (r.HeleDagen, r.Start, r.Slutt);
            }
        }
        else if (forrige is { FantTid: true }) (u.HeleDagen, u.Start, u.Slutt) = (_heldag, _start, _slutt);
        string forrigeSted = forrige?.Sted ?? "";
        if (r.Sted != forrigeSted && (u.Sted == "" || u.Sted == forrigeSted)) u.Sted = r.Sted;
        Sist = r;
        return r.Kalenderhint != forrige?.Kalenderhint ? Hurtigtolk.FinnKalender(r.Kalenderhint, kalendere)?.Id : null;
    }

    /// <summary>Ordene som ble til tid, sted og kalender tas ut av tittelen når hendelsen lagres.</summary>
    public string FerdigTittel(string tittel) =>
        Sist is { Tittel: not "" } r && (r.FantTid || r.Sted != "" || r.Kalenderhint != null) ? r.Tittel : tittel;
}
