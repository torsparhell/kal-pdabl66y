using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Et valg i «Ikke nå». Fra Claude = står først, med strek under.</summary>
/// <param name="Nokkel">claude, dager, uke eller sesong.</param>
public sealed record IkkeNaaValg(string Nokkel, string Navn, string Til, bool FraClaude);

/// <summary>Grunnene i «Stryk fordi». Grunn null = var allerede gjort.</summary>
public sealed record Strykvalg(string Navn, string? Grunn)
{
    public static readonly IReadOnlyList<Strykvalg> Alle = new[]
    {
        new Strykvalg("Var allerede gjort", null), new Strykvalg("Ikke viktig", "uviktig"), new Strykvalg("Stemmer ikke", "feil"),
        new Strykvalg("Ikke lag flere sånne", "ikke_flere"),
    };
}

public enum Sortering { Behold, IkkeNaa, Stryk }

/// <summary>Det Tor nettopp sorterte, så runden kan gå ett kort tilbake.</summary>
public sealed class Sorteringssteg
{
    internal Sorteringssteg(Oppgave t, JsonObject for_) => (Oppgave, For) = (t, for_);
    /// <summary>Oppgaven slik den var.</summary>
    public Oppgave Oppgave { get; }
    internal JsonObject For { get; }
}

// Det Tor kan gjøre med en oppgave. Alt virker straks og ligger i køen når metoden er ferdig.
public sealed partial class Motor
{
    /// <summary>Feltene appen kan endre på en oppgave. «Gjentas» (e) er med her, i motsetning til i Apple-appene.</summary>
    private static readonly string[] Endringsfelt =
    {
        "done", "done_at", "dropped", "snooze", "snooze_grunn", "star", "log", "next", "kl", "e", "imp", "score_juster", "p", "t", "w", "sorteres",
        "vedlegg", "deleg", "deleg_at", "deleg_purr", "stryk_grunn", "lang_bort", "lang_til", "ring", "hjelp", "forslag", "avtale",
    };
    private static readonly string[] JaNei = { "done", "dropped", "sorteres", "ring" };
    private static readonly string[] Ros = { "Én mindre.", "Unnagjort.", "Bra jobba.", "Det var den.", "Godt. Neste?", "Ferdig med den.", "Sånn ja." };

    private readonly Dictionary<string, DateTimeOffset> _lukker = new();

    private static JsonNode? Verdi(Oppgave t, string felt)
    {
        JsonNode? v = t.Felt(felt);
        if (v != null) return v.DeepClone();
        return JaNei.Contains(felt) ? JsonValue.Create(false) : felt == "log" ? new JsonArray() : null;
    }

    /// <summary>
    /// Bytter ut raden og sender bare feltene som er endret, så det Claude har endret i andre felt imens, står.
    /// Gir feltene slik de var, til angre.
    /// </summary>
    private JsonObject Bruk(Oppgave ny, string? angre, double sekunder = 3)
    {
        var for_ = new JsonObject();
        var endret = new JsonObject();
        if (Finn(ny.Id) is not Oppgave gammel) return for_;
        foreach (string f in Endringsfelt)
        {
            JsonNode? a = Verdi(gammel, f), b = Verdi(ny, f);
            if (Json.Lik(a, b)) continue;
            for_[f] = a;
            endret[f] = b;
        }
        Bytt(ny);
        if (endret.Count > 0) IKo(VentendeOp.Oppdater("tasks", ny.Id, endret));
        if (angre != null) VisAngre(new Angreboble(angre) { OppgaveId = ny.Id, Felter = for_ }, sekunder);
        EtterEndring();
        return for_;
    }

    private void GiAngrePoeng(string? id)
    {
        if (id != null) Angre?.Poengrader.Add(id);
    }

    // ---- Gjort ----

    /// <summary>
    /// Krysser av. En gjentakende oppgave får ny dato i stedet. Et nytt trykk innen halvannet sekund teller ikke.
    /// </summary>
    public void Fullfor(string id)
    {
        DateTimeOffset naa = _tid.Naa;
        if (_lukker.TryGetValue(id, out DateTimeOffset sist) && naa - sist < TimeSpan.FromSeconds(1.5)) return;
        if (_lukker.Count > 50) _lukker.Clear();
        _lukker[id] = naa;
        SisteHandling = naa;
        if (Kjeder.StegFraOppgave(id) is string steg) { LoggSteg(steg, "done", id); return; }
        if (Finn(id) is not Oppgave cur || !cur.Apen) return;
        int poeng = Poeng(cur);
        bool sisteIDag = Botte(cur) == 0 && !Apne().Any(t => t.Id != id && Botte(t) == 0);
        var (gull, poengId) = SpillVedLukk(cur, true);
        string ros = sisteIDag ? "Alt som hastet i dag er gjort." : Ros[(int)(_oppsett.Tilfeldig() * Ros.Length) % Ros.Length];
        Bruk(GjortNaa(cur), (gull == null ? ros : gull + "!") + " +" + poeng + " poeng");
        GiAngrePoeng(poengId);
    }

    /// <summary>Gjort nå, eller neste gang for en gjentakende oppgave.</summary>
    private Oppgave GjortNaa(Oppgave t) => t.Med(n =>
    {
        if (n.Gjentas is int e)
        {
            string neste = _tid.Legg(IDag, e);
            n.Neste = neste;
            n.BortTil = neste;
            n.Logg = n.Logg.Append(IDag).ToList();
        }
        else
        {
            n.Gjort = true;
            n.GjortTid = _tid.NaaIso();
        }
    });

    /// <summary>En gjort eller strøket oppgave blir åpen igjen.</summary>
    public void SettTilbake(string id)
    {
        if (Finn(id) is not Oppgave cur || cur.Gjentas != null || cur.Apen) return;
        Bruk(cur.Med(n => { n.Gjort = false; n.Stroket = false; n.GjortTid = null; }), "Tilbake i lista.");
    }

    // ---- Stryk ----

    /// <summary>Stryker, med grunnen fra «Stryk fordi» når den er valgt.</summary>
    public void Stryk(string id, string? grunn = null)
    {
        if (Kjeder.StegFraOppgave(id) is string steg) { LoggSteg(steg, "na", id); return; }
        // Er den gjort, skal poengene og tidspunktet stå
        if (Finn(id) is not { Apen: true } cur) return;
        SisteHandling = _tid.Naa;
        var (gull, poengId) = SpillVedLukk(cur, false);
        Bruk(cur.Med(n =>
        {
            n.Stroket = true;
            n.GjortTid = _tid.NaaIso();
            n.Sorteres = false;
            n.StrykGrunn = grunn;
        }), (gull == null ? "Strøket." : "Strøket. " + gull + "!") + (grunn == "ikke_flere" ? " Lager ikke flere sånne." : ""));
        GiAngrePoeng(poengId);
    }

    public void Stryk(string id, Strykvalg valg)
    {
        if (valg.Grunn == null) Fullfor(id);
        else Stryk(id, valg.Grunn);
    }

    // ---- Ikke nå ----

    /// <summary>Den dagen blant de neste 2–6 som har færrest oppgaver som kommer tilbake.</summary>
    internal string IkkeNaaDato()
    {
        string best = _tid.Legg(IDag, 2);
        int faerrest = int.MaxValue;
        for (int k = 2; k <= 6; k++)
        {
            string d = _tid.Legg(IDag, k);
            int n = _oppgaver.Count(t => t.Apen && t.BortTil == d);
            if (n < faerrest) (faerrest, best) = (n, d);
        }
        return best;
    }

    /// <summary>Valgene i «Ikke nå». I tillegg har menyen «Noen uker», «På ubestemt tid» og «Velg dato».</summary>
    public IReadOnlyList<IkkeNaaValg> IkkeNaaValgene(Oppgave t)
    {
        var v = new List<IkkeNaaValg>();
        if (t.IkkeNaaForslag is { Navn: { Length: > 0 } navn, Til: string til } && Etter(til, IDag)) v.Add(new("claude", navn, til, true));
        v.Add(new("dager", "Noen dager", IkkeNaaDato(), false));
        string uke = _tid.Legg(IDag, 7);
        v.Add(new("uke", "En ukes tid", uke, false));
        if (Sesongvalg() is var (s, dag) && Etter(dag, uke)) v.Add(new("sesong", s, dag, false));
        return v;
    }

    /// <summary>«Etter jul», «Etter nyttår», «Etter påske» eller «Etter ferien» når det passer med årstida.</summary>
    internal (string Navn, string Til)? Sesongvalg()
    {
        DateOnly d = _tid.Dag(IDag);
        string Iso(int aar, int mnd, int dag) => Tid.Skriv(new DateOnly(aar, mnd, dag));
        if (d.Month == 12) return d.Day <= 23 ? ("Etter jul", Iso(d.Year, 12, 27)) : ("Etter nyttår", Iso(d.Year + 1, 1, 4));
        if (d.Month == 1 && d.Day <= 2) return ("Etter nyttår", Iso(d.Year, 1, 4));
        DateOnly paske = Paaskedag(d.Year);
        if (d < paske && d >= paske.AddDays(-21)) return ("Etter påske", Tid.Skriv(paske.AddDays(2)));
        if (d.Month == 6 || (d.Month == 7 && d.Day <= 10)) return ("Etter ferien", Iso(d.Year, 8, 11));
        return null;
    }

    internal static DateOnly Paaskedag(int aar)
    {
        int a = aar % 19, b = aar / 100, c = aar % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3;
        int h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451;
        return new DateOnly(aar, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1);
    }

    /// <summary>«Ikke nå» uten meny (tast, dra, varselknapp): noen dager.</summary>
    public void IkkeNaa(string id) => LeggBort(id, IkkeNaaDato(), "Lagt bort: noen dager.");

    public void LeggBort(string id, IkkeNaaValg valg) => LeggBort(id, valg.Til, "Lagt bort: " + Tekst.LitenForst(valg.Navn) + ".");

    /// <summary>«Velg dato».</summary>
    public void LeggBortTil(string id, string dag) => LeggBort(id, dag, "Lagt bort.");

    /// <summary>«Noen uker» (fire) eller «På ubestemt tid». Teller som unna i ajour-datoen til den kommer tilbake.</summary>
    public void LeggBortLenge(string id, bool ubestemt) =>
        LeggBort(id, ubestemt ? Tid.Ubestemt : _tid.Legg(IDag, 28), ubestemt ? "Lagt bort på ubestemt tid." : "Lagt bort i fire uker.", lenge: true);

    private void LeggBort(string id, string til, string boble, bool lenge = false, string? grunn = null)
    {
        if (Finn(id) is not Oppgave cur || !cur.Apen || !Etter(til, IDag)) return;
        SisteHandling = _tid.Naa;
        string? poeng = UtsattPoeng(cur, til);
        Bruk(cur.Med(n =>
        {
            n.BortTil = til;
            n.Sorteres = false;
            if (lenge) { n.LangBort = IDag; n.LangTil = til; }
            if (grunn != null) n.BortGrunn = grunn;
        }), boble);
        GiAngrePoeng(poeng);
    }

    /// <summary>Lagt bort i uker eller på ubestemt tid, og ikke tilbake ennå.</summary>
    public bool ErLangtBort(Oppgave t) => t.LangBort != null && t.LangTil is string til && t.Apen && t.BortTil == til && Etter(til, IDag);

    public void HentTilbake(string id)
    {
        if (Finn(id) is not Oppgave cur || cur.BortTil == null) return;
        bool lenge = ErLangtBort(cur);
        Bruk(cur.Med(n => { n.BortTil = null; if (lenge) n.LangTil = IDag; }), "Tilbake i lista.");
    }

    // ---- Endre ----

    /// <summary>
    /// Tittel og notat. Send oppgavens egen tekst for feltet som ikke er rørt. <paramref name="angre"/> = false når teksten
    /// lagres fordi en annen handling lukket feltet, så dens boble står.
    /// </summary>
    public void EndreTekst(string id, string tittel, string notat, bool angre = true)
    {
        string ny = tittel.Trim(), w = notat.Trim();
        if (Finn(id) is not Oppgave cur || ny.Length == 0 || (ny == cur.Tittel && w == (cur.Notat ?? ""))) return;
        Bruk(cur.Med(n => { n.Tittel = ny; n.Notat = w.Length == 0 ? null : w; }), angre ? "Teksten er endret." : null);
    }

    public void SettProsjekt(string id, string prosjekt)
    {
        if (Finn(id) is not Oppgave cur || cur.Prosjekt == prosjekt) return;
        Bruk(cur.Med(n => n.Prosjekt = prosjekt), "Flyttet til " + _prosjekter.GetValueOrDefault(prosjekt, prosjekt) + ".");
    }

    /// <summary>Klokkeslettet oppgaven tidligst skal vises, «HH:mm» eller null.</summary>
    public void SettKl(string id, string? kl)
    {
        if (Finn(id) is not Oppgave cur || cur.Kl == kl) return;
        Bruk(cur.Med(n => n.Kl = kl), kl == null ? "Klokkeslettet er fjernet." : "Vises fra kl. " + kl + ".");
    }

    /// <summary>Dager mellom hver gang, eller null for aldri. Se <see cref="Gjentakelse.Valg"/>.</summary>
    public void SettGjentas(string id, int? dager)
    {
        if (Finn(id) is not Oppgave cur || cur.Gjentas == dager) return;
        Bruk(cur.Med(n => n.Gjentas = dager), dager is int d ? "Gjentas " + Gjentakelse.Navn(d).ToLowerInvariant() + "." : "Gjentas ikke lenger.");
    }

    /// <summary>«Ring meg når jeg drar hjemmefra». Samtalen kommer på iPhonen.</summary>
    public void SettRing(string id, bool paa)
    {
        if (Finn(id) is Oppgave cur && cur.Ring != paa) Bruk(cur.Med(n => n.Ring = paa), null);
    }

    public void SettPrioritet(string id, Prioritet p)
    {
        if (Finn(id) is not Oppgave cur || (PrioritetTil(cur) == p && cur.Stjerne == null)) return;
        Frys();
        Bruk(cur.Med(n => { n.Viktighet = (int)p; n.Stjerne = null; }), "Prioritet: " + p.ToString().ToLowerInvariant() + ".");
    }

    public void Hev(string id) => Flytt(id, 1);
    public void Demp(string id) => Flytt(id, -1);

    private void Flytt(string id, int vei)
    {
        if (Finn(id) is not Oppgave t) return;
        int ny = (int)PrioritetTil(t) + 2 * vei;
        if (ny is >= 1 and <= 5) SettPrioritet(id, (Prioritet)ny);
    }

    /// <summary>Full (1), halv (0,5) eller av (0) for en del av poengsummen på denne oppgaven.</summary>
    public void SettJustering(string id, string del, double v)
    {
        if (Finn(id) is not Oppgave cur) return;
        Frys();
        var j = new Dictionary<string, double>(cur.Juster);
        if (v == 1) j.Remove(del);
        else j[del] = v;
        string navn = Innstillinger.Deler.FirstOrDefault(d => d.Nokkel == del).Navn ?? del;
        Bruk(cur.Med(n => n.Juster = j), navn + ": " + (v == 1 ? "full." : v == 0 ? "av." : "halv."));
    }

    // ---- Dra til en liste ----

    /// <summary>Kan oppgaver slippes på denne lista? Se <see cref="Valg.Liste"/> for navnene.</summary>
    public static bool KanFlyttesTil(string liste) => liste is "idag" or "gjoremal" or "lagtbort" or "gjort" || liste.StartsWith("p:", StringComparison.Ordinal);

    public void FlyttTil(string id, string liste)
    {
        switch (liste)
        {
            case "idag" or "gjoremal": HentTilbake(id); break;
            case "lagtbort": IkkeNaa(id); break;
            case "gjort": Fullfor(id); break;
            default: if (liste.StartsWith("p:", StringComparison.Ordinal)) SettProsjekt(id, liste[2..]); break;
        }
    }

    // ---- Ny oppgave ----

    /// <summary>Legger til en oppgave i innboksen. Gir id-en, eller null når teksten er tom.</summary>
    public string? NyOppgave(string tekst) => Ny(tekst.Trim(), null, null, angre: true);

    private string? Ny(string tekst, string? lenke, string? notat, bool angre)
    {
        if (tekst.Length == 0) return null;
        string id = NyId();
        JsonObject f = Json.Objekt(("id", id), ("t", tekst), ("p", "inn"), ("i", 1), ("m", 0), ("needs_triage", true), ("origin", "ios"));
        if (!string.IsNullOrWhiteSpace(notat)) f["w"] = notat.Trim();
        if (Lenker.Nett(lenke) is Uri u)
        {
            string vert = u.Host.StartsWith("www.", StringComparison.Ordinal) ? u.Host[4..] : u.Host;
            f["src"] = new JsonArray(Json.Objekt(("k", "delt"), ("url", u.AbsoluteUri), ("at", _tid.NaaIso()), ("t", vert)));
        }
        SettInnOppgave(id, f);
        if (angre) VisAngre(new Angreboble("Lagt til.") { NyOppgaveId = id, Handling = () => FjernOppgave(id) });
        return id;
    }

    private void SettInnOppgave(string id, JsonObject f)
    {
        var lokal = (JsonObject)f.DeepClone();
        if (lokal["created_at"] == null) lokal["created_at"] = _tid.NaaIso(); // settes av databasen
        LeggInn(Oppgave.Les(lokal)!);
        IKo(VentendeOp.SettInn("tasks", id, f));
    }

    private void FjernOppgave(string id)
    {
        TaUt(t => t.Id == id);
        IKo(VentendeOp.Slett("tasks", id));
    }

    /// <summary>
    /// Legger varene på handlelista. Boblen sier hvilke, og angrer dem. Falsk når alle sto der fra før.
    /// </summary>
    public bool HandleInn(IReadOnlyList<string> varer)
    {
        HashSet<string> foer = Handle.Varer.Select(v => v.Id).ToHashSet();
        foreach (string v in varer) Handle.LeggTil(v);
        List<Vare> nye = Handle.Varer.Where(v => !foer.Contains(v.Id)).ToList();
        if (nye.Count == 0) return false;
        VisAngre(new Angreboble("Lagt på handlelista: " + Handleliste.Varetekst(nye.Select(v => v.Navn).ToList()) + ".")
            { Tydelig = true, Handling = () => Handle.Fjern(nye.Select(v => v.Id)) }, 6);
        return true;
    }

    /// <summary>
    /// «Allerede gjort»: legger til og krysser av. Står oppgaven alt i lista med samme tekst, er det den som er gjort.
    /// </summary>
    public void NyGjort(string tekst)
    {
        string t = tekst.Trim();
        if (_oppgaver.FirstOrDefault(o => o.Apen && string.Equals(o.Tittel.Trim(), t, StringComparison.CurrentCultureIgnoreCase)) is Oppgave finnes)
        {
            Fullfor(finnes.Id);
            return;
        }
        if (Ny(t, null, null, angre: false) is not string id) return;
        Fullfor(id);
        if (Angre is not Angreboble a) return;
        var ny = new Angreboble(a.Tekst) { NyOppgaveId = id, Handling = () => FjernOppgave(id) };
        ny.Poengrader.AddRange(a.Poengrader);
        VisAngre(ny);
    }

    /// <summary>Tekst eller en lenke sluppet på vinduet. Lenken blir kilden, som «Del til Gjøreliste».</summary>
    public string? NyDelt(string tekst, string? lenke, string? notat)
    {
        string t = tekst.Trim();
        if (t.Length == 0 && Lenker.Nett(lenke) is Uri u) t = Lenker.Kort(u);
        return Ny(t, lenke, notat, angre: true);
    }

    // ---- Sorteringsrunden ----

    /// <summary>Så mange kort i én runde.</summary>
    public const int Rundestorrelse = 20;

    /// <summary>Nye oppgaver fra Claude, eldste først. Tom når runden er slått av.</summary>
    public IReadOnlyList<Oppgave> SorteringsListe() => !Aktiv(Eksperiment.Sortering) ? Array.Empty<Oppgave>()
        : _oppgaver.Where(t => t.Sorteres && t.Apen && !ErHusarbeid(t) && !(t.Opphav is "ios" or "web" or "mac" or "paaminnelser" or "kjede"))
            .OrderBy(t => t.Laget ?? "", StringComparer.Ordinal).ToList();

    /// <summary>Ett kort. Ta vare på svaret, så runden kan gå tilbake.</summary>
    public Sorteringssteg? Sorter(string id, Sortering valg)
    {
        // Gjort på telefonen mens kortet sto framme
        if (Finn(id) is not { Apen: true } cur) return null;
        JsonObject for_ = Bruk(cur.Med(n =>
        {
            n.Sorteres = false;
            if (valg == Sortering.IkkeNaa) n.BortTil = IkkeNaaDato();
            if (valg == Sortering.Stryk) { n.Stroket = true; n.GjortTid = _tid.NaaIso(); }
        }), null);
        return new Sorteringssteg(cur, for_);
    }

    public void AngreSortering(Sorteringssteg s)
    {
        if (Finn(s.Oppgave.Id) is Oppgave cur) Bruk(cur.MedFelter(s.For), null);
    }

    /// <summary>Runden er slutt eller lukket.</summary>
    public void SorteringFerdig(int sortert, int stroket)
    {
        if (sortert <= 0) return;
        LoggSpill(Eksperiment.Sortering, "runde", sortert, null, Json.Objekt(("stroket", stroket)));
        SporSenere(Eksperiment.Sortering, "Var sorteringsrunden verdt det?", 1);
    }

    // ---- Vedlegg ----

    /// <summary>Laster opp og legger ved. Bilder skal være JPEG. Kaster ved feil, så skjermen kan si fra ved knappen.</summary>
    public Task LeggVedAsync(string id, byte[] innhold, string navn, bool pdf, CancellationToken avbryt = default) =>
        Direkte(async () => { await LastOppAsync(id, innhold, navn, pdf, avbryt); return true; });

    private async Task LastOppAsync(string id, byte[] innhold, string navn, bool pdf, CancellationToken avbryt)
    {
        IFillager filer = _oppsett.Filer ?? throw new InvalidOperationException("Fillageret er ikke koblet til.");
        string sti = id + "/" + Uuid() + (pdf ? ".pdf" : ".jpg");
        await filer.LastOppAsync(sti, innhold, pdf ? "application/pdf" : "image/jpeg", avbryt);
        if (Finn(id) is Oppgave cur) Bruk(cur.Med(n => n.Vedlegg = cur.Vedlegg.Append(Vedlegg.Ny(navn, sti, pdf)).ToList()), "Lagt ved.");
    }

    public Task<byte[]> HentVedleggAsync(Vedlegg v, CancellationToken avbryt = default) =>
        (_oppsett.Filer ?? throw new InvalidOperationException("Fillageret er ikke koblet til.")).HentAsync(v.Sti, avbryt);

    /// <summary>Tar vedlegget bort fra oppgaven. Fila ligger igjen, så angre får det tilbake.</summary>
    public void FjernVedlegg(string id, string sti)
    {
        if (Finn(id) is Oppgave cur) Bruk(cur.Med(n => n.Vedlegg = cur.Vedlegg.Where(v => v.Sti != sti).ToList()), "Vedlegget er fjernet.");
    }

    // ---- Claude kan hjelpe ----

    private void BrukHjelp(string id, Func<Hjelp, Hjelp> endre, string? angre = null)
    {
        if (Finn(id) is Oppgave cur && cur.Hjelp is Hjelp h) Bruk(cur.Med(n => n.Hjelp = endre(h)), angre, 4);
    }

    private static Hjelp MedSteg(Hjelp h, string steg, Action<HjelpSteg> endre) =>
        h.Med(n => n.Steg = h.Steg.Select(s => s.Id == steg ? s.Med(endre) : s).ToList());

    /// <summary>Slår et trinn av eller på.</summary>
    public void HjelpTrinn(string id, string steg, bool paa) => BrukHjelp(id, h => MedSteg(h, steg, s => { if (!s.Fast) s.Paa = paa; }));

    /// <summary>Velger i et trinn. Ett om gangen, med mindre trinnet tar flere.</summary>
    public void HjelpVelg(string id, string steg, string valg) => BrukHjelp(id, h => MedSteg(h, steg, s =>
        s.Valg = s.Valg.Select(v => v.Med(n => n.Valgt = s.Flere ? (v.Id == valg ? !v.Valgt : v.Valgt) : v.Id == valg)).ToList()));

    /// <summary>«Lag utkastet».</summary>
    public void HjelpBestill(string id) =>
        BrukHjelp(id, h => h.Med(n => { n.Status = "bestilt"; n.Bestilt = _tid.NaaIso(); }), "Bestilt. Claude lager det i løpet av timen.");
    /// <summary>«Jeg gjør det selv».</summary>
    public void HjelpSelv(string id) => BrukHjelp(id, h => h.Med(n => n.Status = "selv"), "Greit, du tar den selv.");
    /// <summary>«Endre valgene» etter at det er bestilt.</summary>
    public void HjelpEndre(string id) => BrukHjelp(id, h => h.Med(n => n.Status = "ny"));

    /// <summary>Kan «Gi til» vises? Trenger navn fra databasen, og oppgaven må ikke alt være gitt bort.</summary>
    public bool KanGisBort(Oppgave t) => Personer.Count > 0 && string.IsNullOrEmpty(t.GittTil) && t.Hjelp?.GiTil == null && t.Apen;

    /// <summary>
    /// Claude skriver en e-post til personen og legger den som utkast i Brev. Når den er sendt, krysser databasen oppgaven av
    /// og legger saken under Venter.
    /// </summary>
    public void GiTil(string id, string person)
    {
        if (Finn(id) is not Oppgave cur || !KanGisBort(cur)) return;
        string oppgave = string.IsNullOrEmpty(cur.Notat) ? cur.Tittel : cur.Tittel + "\n" + cur.Notat;
        Hjelp h = Hjelp.Ny("bestilt", "Lag utkastet", new[]
        {
            HjelpSteg.Ny("gi_til", "Gi oppgaven til " + person,
                "Skriv en kort e-post til " + person + " som ber hen ta denne oppgaven. Si hva det gjelder, hvorfor og eventuell frist. Korte avsnitt eller punkter – ingen tekstvegg. Finn adressen i tidligere e-poster.",
                HjelpValg.Ny("person", person, true)),
            HjelpSteg.Ny("oppgaven", "Oppgaven", oppgave),
        }, _tid.NaaIso(), person, cur.Tittel);
        Bruk(cur.Med(n => { n.Tittel = "Send utkastet til " + person + ": " + cur.Tittel; n.Hjelp = h; }),
            "Claude skriver e-posten til " + person + " og legger den i Brev.");
    }

    /// <summary>Handler oppgaven om et utkast som kan ligge i Brev?</summary>
    public static bool UtkastGjelder(Oppgave t) => t.Hjelp is { } h && (h.Status == "klar" || h.GiTil != null)
        || (t.Tittel + " " + t.Notat).Contains("utkast", StringComparison.OrdinalIgnoreCase)
        || (t.Tittel + " " + t.Notat).Contains("kladd", StringComparison.OrdinalIgnoreCase);

    /// <summary>E-postutkastet som hører til oppgaven, eller null. Leser bare.</summary>
    public async Task<Utkast?> HentUtkastAsync(string id)
    {
        try
        {
            JsonNode? svar = await _api.FunksjonAsync("gjoreliste-utkast", Json.Objekt(("task_id", id)), TimeSpan.FromSeconds(40));
            return Rad.LesObjekt<Utkast>((svar as JsonObject)?["utkast"]);
        }
        catch (SupabaseFeil feil) when (feil.UtenNett && feil.Status == null) { return null; }
        catch (SupabaseFeil feil)
        {
            VisFeil("Fikk ikke hentet utkastet.", feil);
            return null;
        }
    }
}

/// <summary>Et e-postutkast fra Brev.</summary>
public sealed class Utkast : Rad
{
    public string? Konto => S("konto");
    public string? Til => S("til");
    public string? Kopi => S("kopi");
    public string? Blindkopi => S("blindkopi");
    public string? Emne => S("emne");
    public string? Innhold => S("tekst");
    /// <summary>Vis bare begynnelsen, med «Vis hele» under.</summary>
    public bool ErLangt => (Innhold ?? "") is var t && (t.Length > 700 || t.Split('\n', StringSplitOptions.RemoveEmptyEntries).Length > 9);
}
