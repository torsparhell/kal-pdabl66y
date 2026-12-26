namespace Gjoreliste.Core;

/// <summary>Én del av den indre poengsummen (N av 100), med forklaring.</summary>
/// <param name="Nokkel">viktighet, frist, hast eller venting.</param>
/// <param name="Raa">Poeng før vekt og justering.</param>
/// <param name="Vekt">Fra innstillingene.</param>
/// <param name="Juster">Tors justering på denne oppgaven: 1, 0.5 eller 0.</param>
public sealed record Scoredel(string Nokkel, string Tittel, string Detalj, double Raa, double Vekt, double Juster)
{
    public int Poeng => Tid.Rund(Raa * Vekt * Juster);
    public bool KanJusteres => Nokkel != "viktighet";
}

/// <summary>Én del av poengene oppgaven gir når den gjøres.</summary>
public sealed record Poengdel(string Nokkel, string Tittel, int Poeng);

/// <summary>Tallene i sidepanelet.</summary>
public sealed record Sidetall(int IDag, int Gjoremal, int Husarbeid, int Senere, int LagtBort, int Gjort, IReadOnlyDictionary<string, int> Prosjekt);

/// <summary>Et prosjekt i sidepanelet.</summary>
public sealed record Sideprosjekt(string Nokkel, string Navn, int Antall);

// Reglene for hva som er åpent, rekkefølgen og poengene. Samme tall som i Apple-appene.
public sealed partial class Motor
{
    /// <summary>Fra denne dagen gjelder de nye poengene. Eldre dager regnes som før, så historikken står.</summary>
    private const string NyePoengFra = "2026-12-18";

    private List<string>? _frosset;
    private CancellationTokenSource? _tin;

    // ---- Hva som er åpent ----

    public static bool ErHusarbeid(Oppgave t) =>
        t.Id.StartsWith("tody-", StringComparison.Ordinal) || t.Id.StartsWith("kjede-", StringComparison.Ordinal);

    /// <summary>Gammel historikk uten dag og sammenheng.</summary>
    internal static bool ErHistorie(Oppgave t) => !t.Apen && t.Dag == null && t.Kontekst == null && !t.NyUsortert;

    private Mote? Motet(string id) => _moter.FirstOrDefault(m => m.Id == id);

    private bool ErOver(Mote m)
    {
        int[] hm = Klokkeslett(m.Slutt ?? m.Start ?? "23:59");
        return _tid.Naa > _tid.Lokalt(m.Dag, hm.Length > 0 ? hm[0] : 23, hm.Length > 1 ? hm[1] : 59);
    }

    private static int[] Klokkeslett(string s) => s.Split(':').Select(d => int.TryParse(d, out int n) ? n : -1).Where(n => n >= 0).ToArray();

    /// <summary>Når oppgaven tidligst vises i dag, hvis klokkeslettet ikke er nådd.</summary>
    public DateTimeOffset? IkkeFor(Oppgave t)
    {
        if (t.Kl == null || Forfall(t) != IDag) return null;
        int[] hm = Klokkeslett(t.Kl);
        if (hm.Length != 2 || hm[0] > 23 || hm[1] > 59) return null;
        DateTimeOffset d = _tid.Lokalt(IDag, hm[0], hm[1]);
        return d > _tid.Naa ? d : null;
    }

    public bool ErApen(Oppgave t) => ErApenUansettTid(t) && IkkeFor(t) == null;

    internal bool ErApenUansettTid(Oppgave t)
    {
        if (!t.Apen || !string.IsNullOrEmpty(t.GittTil)) return false;
        if (t.Mote != null && Motet(t.Mote) is Mote m && (m.Orientering || !ErOver(m))) return false;
        if (t.Etter != null && Motet(t.Etter) is Mote e && !ErOver(e)) return false;
        // Steg i en oppdelt oppgave vises først når stegene før er gjort
        if (t.KjedeId is string k && t.Steg is int n && n > 1 && _oppgaver.Any(o => o.KjedeId == k && (o.Steg ?? 0) < n && o.Apen)) return false;
        string iDag = IDag;
        return !(t.Start != null && Etter(t.Start, iDag)) && !(t.BortTil != null && Etter(t.BortTil, iDag));
    }

    private static bool Etter(string a, string b) => string.CompareOrdinal(a, b) > 0;

    /// <summary>Dagen oppgaven skal gjøres.</summary>
    public string Forfall(Oppgave t)
    {
        string? d = t.Gjentas != null && t.Neste != null ? t.Neste : t.Dag;
        if (t.BortTil is string z && (d == null || Etter(z, d))) d = z;
        return d ?? Tid.For10(t.Start ?? t.Laget ?? IDag);
    }

    private int Botte(Oppgave t)
    {
        if (t.Stjerne == -1) return 6;
        string d = Forfall(t), iDag = IDag;
        if (!Etter(d, iDag)) return 0;
        if (t.Stjerne == 1) return 1;
        if (_tid.Diff(d, iDag) <= 2) return 2;
        return t.Hastegrad == 2 ? 3 : 4;
    }

    internal List<Oppgave> Apne(bool uansettTid = false) => _oppgaver.Where(uansettTid ? ErApenUansettTid : ErApen)
        .Select(t => (T: t, B: Botte(t), D: Forfall(t)))
        .OrderBy(x => x.B).ThenBy(x => x.D, StringComparer.Ordinal).ThenByDescending(x => x.T.Hastegrad ?? 0).ThenBy(x => x.T.Minutter ?? 0)
        .Select(x => x.T).ToList();

    /// <summary>Klare i dag, men venter på klokkeslettet sitt.</summary>
    public IReadOnlyList<Oppgave> SenereIDag() =>
        _oppgaver.Where(ErApenUansettTid).Select(t => (T: t, Tid: IkkeFor(t))).Where(x => x.Tid != null).OrderBy(x => x.Tid).Select(x => x.T).ToList();

    // ---- Kilde og prioritet ----

    /// <summary>Hvor oppgaven kommer fra: egen, epost, signal, whatsapp, claude, dokument, tody eller annet.</summary>
    public static string KildeTil(Oppgave t)
    {
        if (ErHusarbeid(t)) return "tody";
        if (t.Opphav is "ios" or "web" or "paaminnelser") return "egen";
        string k = (t.Kilder.Count > 0 ? t.Kilder[0].Slag ?? "" : "").ToLowerInvariant();
        if (k.Contains("e-post") || k.Contains("epost")) return "epost";
        if (k.Contains("signal")) return "signal";
        if (k.Contains("whatsapp")) return "whatsapp";
        if (k.Contains("chat") || k.Contains("claude")) return "claude";
        if (k.Contains("dokument")) return "dokument";
        return k.Contains("egen") ? "egen" : "annet";
    }

    private static string KildeNavn(string k)
    {
        foreach (var (nokkel, navn) in Core.Innstillinger.Kilder) if (nokkel == k) return navn;
        return k;
    }

    /// <summary>Kort kildetekst til radene, eller null.</summary>
    public static string? KildeKort(Oppgave t) => KildeTil(t) switch
    {
        "epost" => "E-post", "signal" => "Signal", "whatsapp" => "WhatsApp", "claude" => "Claude", "dokument" => "Dokument",
        "tody" => "Tody", "egen" => "Deg", _ => null,
    };

    /// <summary>Den grå linja under tittelen: «Fra Kari · 12.12».</summary>
    public static string FraLinje(Oppgave t)
    {
        Kilde? k = t.Kilder.Count > 0 ? t.Kilder[0] : null;
        return "Fra " + (k?.Hvem ?? KildeKort(t) ?? "Claude") + (k?.Naar == null ? "" : " · " + k.Naar);
    }

    internal int ViktighetTil(Oppgave t) => t.Viktighet ?? Innstillinger.Standard(KildeTil(t));

    public Prioritet PrioritetTil(Oppgave t) => PrioritetAv(ViktighetTil(t));

    private static Prioritet PrioritetAv(int v) => v >= 4 ? Prioritet.Hevet : v <= 2 ? Prioritet.Dempet : Prioritet.Normal;

    // ---- Poengsummen lista sorteres etter ----

    public IReadOnlyList<Scoredel> Scoredeler(Oppgave t) => Scoredeler(t, IDag);

    private List<Scoredel> Scoredeler(Oppgave t, string dag)
    {
        IReadOnlyDictionary<string, double> j = t.Juster;
        double Juster(string k) => j.TryGetValue(k, out double v) ? v : 1;
        int i = ViktighetTil(t);
        bool hus = ErHusarbeid(t);
        var deler = new List<Scoredel>
        {
            new("viktighet", "Prioritet: " + PrioritetAv(i), t.Viktighet != null ? "Satt av deg." : "Standard for " + KildeNavn(KildeTil(t)).ToLowerInvariant() + ".", i * 10, 1, 1),
        };
        if ((hus ? Forfall(t) : t.Frist) is string f)
        {
            int k = _tid.Diff(f, dag);
            string tekst = k < 0 ? "Fristen har gått ut." : k == 0 ? "Frist i dag." : "Frist " + _tid.Navn(f) + ".";
            deler.Add(new("frist", "Frist", tekst, k <= 0 ? 20 : k <= 2 ? 14 : k <= 7 ? 7 : 0, Innstillinger.Vekt("frist"), Juster("frist")));
        }
        if (hus) return deler;
        int h = Math.Clamp(t.Hast ?? (t.Hastegrad == 2 ? 15 : t.Hastegrad == 1 ? 8 : 0), 0, 20);
        string mening = h >= 14 ? "Jeg mener den haster." : h >= 7 ? "Jeg mener den haster litt." : "Jeg mener den ikke haster.";
        deler.Add(new("hast", "Claudes vurdering av hast", h + " av 20. " + mening, h, Innstillinger.Vekt("hast"), Juster("hast")));
        int dager = Math.Max(0, _tid.Diff(dag, Tid.For10(t.Laget ?? dag)));
        deler.Add(new("venting", "Har ventet", dager == 1 ? "1 dag." : dager + " dager.", Math.Min(10, dager / 2.0), Innstillinger.Vekt("venting"), Juster("venting")));
        return deler;
    }

    /// <summary>«N av 100».</summary>
    public int Score(Oppgave t) => Scoredeler(t).Sum(d => d.Poeng);

    /// <summary>Sorterer etter poengsummen. Rett etter endret prioritet holdes rekkefølgen, så lista ikke hopper under pekeren.</summary>
    internal List<Oppgave> Rangert(IEnumerable<Oppgave> liste)
    {
        List<Oppgave> s = liste.Select(t => (T: t, S: Score(t))).OrderByDescending(x => x.S)
            .ThenBy(x => x.T.Laget ?? "", StringComparer.Ordinal).Select(x => x.T).ToList();
        if (_frosset == null) return s;
        var plass = new Dictionary<string, int>();
        for (int i = 0; i < _frosset.Count; i++) plass.TryAdd(_frosset[i], i);
        return s.Select((t, i) => (T: t, P: plass.TryGetValue(t.Id, out int p) ? p : 10_000 + i)).OrderBy(x => x.P).Select(x => x.T).ToList();
    }

    private void Frys()
    {
        _frosset ??= Gjoremal().Concat(Husarbeidsliste()).Select(t => t.Id).ToList();
        Utsett(ref _tin, TimeSpan.FromSeconds(1.2), () =>
        {
            _frosset = null;
            Ny();
            return Task.CompletedTask;
        });
    }

    // ---- Listene ----

    /// <summary>Gjøremålene i «I dag» (med husarbeid når de er slått sammen).</summary>
    public IReadOnlyList<Oppgave> Gjoremal()
    {
        List<Oppgave> apne = Apne();
        // Står i lista mens «Claude foreslår» er åpen, selv om et valg la den bort
        if (_siHold.Count > 0)
        {
            HashSet<string> med = apne.Select(t => t.Id).ToHashSet();
            apne.AddRange(_oppgaver.Where(t => _siHold.Contains(t.Id) && !med.Contains(t.Id)));
        }
        return Rangert(Innstillinger.Samlet ? apne : apne.Where(t => !ErHusarbeid(t)));
    }

    /// <summary>Husarbeidet, tomt når det er slått sammen med gjøremålene.</summary>
    public IReadOnlyList<Oppgave> Husarbeidsliste() => Innstillinger.Samlet ? new List<Oppgave>() : Rangert(Apne().Where(ErHusarbeid));

    public IReadOnlyList<Oppgave> Prosjektliste(string prosjekt) => Rangert(Apne().Where(t => (t.Prosjekt ?? "inn") == prosjekt && !ErHusarbeid(t)));

    /// <summary>Alt som er lagt bort fram i tid, nærmeste først.</summary>
    public IReadOnlyList<Oppgave> LagtBort() => _oppgaver.Where(t => t.Apen).Select(t => (T: t, Til: LagtBortTil(t))).Where(x => x.Til != null)
        .OrderBy(x => x.Til, StringComparer.Ordinal).Select(x => x.T).ToList();

    /// <summary>Dagen en bortlagt oppgave kommer tilbake, eller null.</summary>
    public string? LagtBortTil(Oppgave t)
    {
        string iDag = IDag;
        if (t.BortTil is string z) return Etter(z, iDag) ? z : null;
        return t.Start is string s && Etter(s, iDag) && string.IsNullOrEmpty(t.GittTil) ? Tid.For10(s) : null;
    }

    /// <summary>Grå tekst i «Lagt bort»: grunnen og hvor lenge, aldri «i morgen» eller en ukedag.</summary>
    public string? LagtBortTekst(Oppgave t)
    {
        if (LagtBortTil(t) is not string z) return null;
        string? grunn = t.BortTil == z && !string.IsNullOrWhiteSpace(t.BortGrunn) ? t.BortGrunn.Trim() : null;
        if (z == Tid.Ubestemt) return grunn ?? "På ubestemt tid";
        string naar = "ommer tilbake om " + Tekst.Antall(Math.Max(1, _tid.Diff(z, IDag)), "dag", "dager");
        return grunn == null ? "K" + naar : Tekst.MedPunktum(grunn) + " Den k" + naar + ".";
    }

    public IReadOnlyList<Oppgave> GjortIDag()
    {
        string iDag = IDag;
        return _oppgaver.Where(t => t.Gjort && _tid.Les(t.GjortTid) is DateTimeOffset d && _tid.Iso(d) == iDag)
            .OrderByDescending(t => t.GjortTid, StringComparer.Ordinal).ToList();
    }

    public Sidetall Sidetall()
    {
        int iDag = 0, gjoremal = 0, husarbeid = 0, senere = 0, bort = 0;
        var prosjekt = new Dictionary<string, int>();
        foreach (Oppgave t in _oppgaver)
        {
            if (!t.Apen) continue;
            if (LagtBortTil(t) != null) bort++;
            if (!ErApenUansettTid(t)) continue;
            if (IkkeFor(t) != null) { senere++; continue; }
            iDag++;
            if (ErHusarbeid(t)) { husarbeid++; continue; }
            gjoremal++;
            string p = t.Prosjekt ?? "inn";
            prosjekt[p] = prosjekt.GetValueOrDefault(p) + 1;
        }
        return new Sidetall(iDag, gjoremal, husarbeid, senere, bort, GjortIDag().Count, prosjekt);
    }

    /// <summary>
    /// Prosjektene i sidepanelet: de to største, og det som er valgt. Alle når «Vis alle prosjekter» er på.
    /// Skjult sier om knappen «Vis alle prosjekter» trengs.
    /// </summary>
    public (IReadOnlyList<Sideprosjekt> Vis, bool Skjult) SideProsjekter(string? valgt = null)
    {
        List<Sideprosjekt> alle = Sidetall().Prosjekt.Where(p => p.Value > 0)
            .Select(p => new Sideprosjekt(p.Key, _prosjekter.GetValueOrDefault(p.Key, p.Key), p.Value))
            .OrderByDescending(p => p.Antall).ThenBy(p => p.Navn, StringComparer.CurrentCultureIgnoreCase).ToList();
        if (valgt != null && alle.All(p => p.Nokkel != valgt) && _prosjekter.TryGetValue(valgt, out string? navn)) alle.Add(new Sideprosjekt(valgt, navn, 0));
        if (Valg.VisAlleProsjekter || alle.Count <= 2) return (alle, false);
        return (alle.Where((p, i) => i < 2 || p.Nokkel == valgt).ToList(), true);
    }

    /// <summary>Søk i alle oppgavene: åpne først, så gjort og strøket. Høyst 60.</summary>
    public IReadOnlyList<Oppgave> Sok(string q)
    {
        q = q.Trim();
        if (q.Length == 0) return Array.Empty<Oppgave>();
        return _oppgaver.Where(t => (t.Tittel + " " + t.Notat).Contains(q, StringComparison.CurrentCultureIgnoreCase))
            .OrderBy(t => t.Apen ? 0 : 1).ThenByDescending(t => t.Laget ?? "", StringComparer.Ordinal).Take(60).ToList();
    }

    // ---- Poengene en oppgave gir ----

    /// <summary>Poengene oppgaven gir, eller ga den dagen den ble gjort.</summary>
    public int Poeng(Oppgave t)
    {
        if (ErHistorie(t)) return 10;
        string dag = t.Gjort ? _tid.LokalDag(t.GjortTid) ?? IDag : IDag;
        if (string.CompareOrdinal(dag, NyePoengFra) < 0)
        {
            int grunn = t.Hastegrad switch { 1 => 20, 2 => 30, _ => 10 };
            return grunn + Math.Min(30, Tid.Rund((t.Minutter ?? 0) / 3.0));
        }
        return Poengdeler(t, dag).Sum(d => d.Poeng);
    }

    public IReadOnlyList<Poengdel> Poengdeler(Oppgave t) => Poengdeler(t, IDag);

    /// <summary>
    /// Halve poengsummen (prioritet, frist, hast) og ett poeng annenhver dag den har ligget. Hast regnes som den høyeste
    /// den har hatt, så poengene synker aldri mens den ligger. Husarbeid gir 15 pluss litt for tiden det tar.
    /// </summary>
    private List<Poengdel> Poengdeler(Oppgave t, string dag)
    {
        if (ErHusarbeid(t)) return new() { new("hjemme", "Husarbeid", 15 + Math.Min(10, Tid.Rund((t.Minutter ?? 0) / 3.0))) };
        var deler = new List<Poengdel>();
        foreach (Scoredel p in Scoredeler(t, dag))
        {
            if (p.Nokkel == "venting") continue;
            double v = p.Poeng;
            if (p.Nokkel == "hast" && t.HastMaks is int maks && maks > (t.Hast ?? 0)) v = Tid.Rund(Math.Min(20, maks) * p.Vekt * p.Juster);
            deler.Add(new(p.Nokkel, p.Nokkel == "hast" ? "Claudes vurdering" : p.Tittel, Tid.Rund(v / 2)));
        }
        int dager = Math.Max(0, _tid.Diff(dag, Tid.For10(t.Laget ?? dag)));
        if (dager >= 2) deler.Add(new("ligget", "Ligget " + dager + " dager", dager / 2));
        return deler;
    }
}
