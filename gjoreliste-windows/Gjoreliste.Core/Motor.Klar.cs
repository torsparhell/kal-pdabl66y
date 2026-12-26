using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>En rad i «I dag»: en oppgave eller et kort «Klar til å trykke».</summary>
public sealed record Listerad(Oppgave Oppgave, bool ErKort, bool Stor);

/// <summary>Gjøremålene i «I dag», ferdig satt sammen.</summary>
/// <param name="Igjen">Hvor mange flere «Vis 5 til» kan vise nå (0–5). Aldri hele tallet.</param>
/// <param name="KanVisFaerre">Vis «Vis færre» i stedet.</param>
public sealed record Dagsliste(IReadOnlyList<Listerad> Rader, int Igjen, bool KanVisFaerre, bool ErTom);

/// <summary>Det et forslag gjorde: lenken skjermen skal åpne, eller null.</summary>
public sealed record Forslagsvar(Uri? Apne);

/// <summary>En hendelse i uka.</summary>
public sealed record Ukerad(string? Klokke, string Tittel, string? Kalender);

/// <param name="Ukedag">«ma».</param>
/// <param name="Foreslatt">Dagen Claude foreslår.</param>
public sealed record UkedagIKalender(string Dag, string Ukedag, int Dato, bool Foreslatt, IReadOnlyList<Ukerad> Hendelser);

/// <summary>Uka rundt dagen en avtale gjelder.</summary>
/// <param name="Hentet">Falsk: kalenderen er ikke hentet. Vis uka grå, ikke som ledig.</param>
public sealed record Kalenderuke(string Dag, string Overskrift, string Forklaring, bool Hentet, IReadOnlyList<UkedagIKalender> Dager);

// Kortene «Klar til å trykke», forslag fra Claude, oppdeling og uka fra kalenderen.
public sealed partial class Motor
{
    private static readonly string[] Ukedager = { "ma", "ti", "on", "to", "fr", "lø", "sø" };

    private readonly HashSet<string> _klarApen = new();
    private readonly Dictionary<string, (DateTimeOffset Hentet, List<UkeHendelse> Hendelser)> _uker = new();
    private List<string> _sisteKlar = new();

    /// <summary>Tor er i et møte eller på kontoret nå. Hjemmetingene legges sammen bak «Vis N hjemmeting».</summary>
    public bool BorteNa { get; private set; }

    // ---- I dag ----

    /// <summary>
    /// Gjøremålene i I dag. <paramref name="ekstra"/> er hvor mange flere «Vis 5 til» har åpnet: 0, 5, 10 …
    /// Det første kortet står øverst, som i skissen for Windows, og de andre etter hver tredje rad.
    /// Med «Første oppgave stor» er det den store oppgaven som står øverst.
    /// </summary>
    public Dagsliste DagensListe(int ekstra = 0)
    {
        IReadOnlyList<Oppgave> alle = Gjoremal();
        IReadOnlyList<Oppgave> klar = KlarOppgaver(alle);
        HashSet<string> kort = klar.Select(t => t.Id).ToHashSet();
        List<Oppgave> liste = alle.Where(t => !kort.Contains(t.Id)).ToList();
        int n = Math.Min(liste.Count, Innstillinger.Antall + 5), vist = Math.Clamp(ekstra, 0, liste.Count - n);
        var rader = new List<Listerad>();
        int k = 0;
        if (klar.Count > 0 && !Innstillinger.ForsteStor) rader.Add(new Listerad(klar[k++], true, false));
        for (int i = 0; i < n + vist; i++)
        {
            rader.Add(new Listerad(liste[i], false, i == 0 && Innstillinger.ForsteStor));
            if ((i + 1) % 3 == 0 && k < klar.Count) rader.Add(new Listerad(klar[k++], true, false));
        }
        for (; k < klar.Count; k++) rader.Add(new Listerad(klar[k], true, false));
        int igjen = Math.Min(5, liste.Count - n - vist);
        return new Dagsliste(rader, igjen, igjen == 0 && vist > 0, rader.Count == 0);
    }

    // ---- Kortene ----

    public int LiggeDager(Oppgave t) => Math.Max(0, _tid.Diff(IDag, Tid.For10(t.Laget ?? IDag)));

    /// <summary>Opptil to nye handlinger fra Claude, som likestilte knapper.</summary>
    public IReadOnlyList<Forslag> Handlinger(Oppgave t) =>
        t.Forslag.Where(f => (f.Status ?? "ny") == "ny" && f.Type != "del_opp" && f.Tittel.Length > 0).Take(2).ToList();

    private static Forslag? DelOppPlan(Oppgave t) => t.Forslag.FirstOrDefault(f => f.Type == "del_opp" && (f.Status ?? "ny") == "ny" && f.Steg.Count > 0);

    /// <summary>Vis «Del opp» i menyen på kortet.</summary>
    public bool KanDelesOpp(Oppgave t) => t.KjedeId == null && (DelOppPlan(t) != null || Handlinger(t).Count > 0);

    /// <summary>Steg i en kjede, eller ligget i 14 dager med noe klart. De som ikke fikk kort, får en gnist i lista.</summary>
    public bool KanKlar(Oppgave t) =>
        !ErHusarbeid(t) && (t.KjedeId != null || ((Handlinger(t).Count > 0 || DelOppPlan(t) != null) && LiggeDager(t) >= 14));

    /// <summary>Høyst fire kort: aktive steg først, så de eldste.</summary>
    internal IReadOnlyList<Oppgave> KlarOppgaver(IReadOnlyList<Oppgave> liste, int maks = 4)
    {
        List<Oppgave> alle = liste.Where(t => t.KjedeId != null && !ErHusarbeid(t))
            .Concat(liste.Where(t => t.KjedeId == null && (KanKlar(t) || _siHoldKort.Contains(t.Id))).OrderByDescending(LiggeDager)).ToList();
        List<Oppgave> r = alle.Take(maks).ToList();
        if (_siHoldKort.Count > 0)
        {
            // Et kort med et valg som venter til Ferdig, blir stående på plassen sin
            r.RemoveAll(t => _siHoldKort.Contains(t.Id));
            for (int i = 0; i < _sisteKlar.Count; i++)
                if (_siHoldKort.Contains(_sisteKlar[i]) && alle.FirstOrDefault(t => t.Id == _sisteKlar[i]) is Oppgave t) r.Insert(Math.Min(i, r.Count), t);
            r = r.Take(maks).ToList();
        }
        _sisteKlar = r.Select(t => t.Id).ToList();
        return r;
    }

    /// <summary>Teksten øverst i kortet: saken steget hører til, eller hvor lenge oppgaven har ligget.</summary>
    public string KlarKontekst(Oppgave t) => Finn(t.KjedeId)?.Tittel ?? "ligget " + Tekst.Antall(LiggeDager(t), "dag", "dager");

    /// <summary>Alle stegene i samme oppdeling.</summary>
    public IReadOnlyList<Oppgave> KjedeSteg(Oppgave t) =>
        t.KjedeId == null ? Array.Empty<Oppgave>() : _oppgaver.Where(o => o.KjedeId == t.KjedeId).OrderBy(o => o.Steg ?? 0).ToList();

    /// <summary>Kortet eller raden er åpnet, med steg, notat, knapper og «Si noe».</summary>
    public bool ErApnet(string id) => _klarApen.Contains(id);

    public void VeksleApen(string id)
    {
        if (!_klarApen.Remove(id)) _klarApen.Add(id);
        Meld();
    }

    // ---- Forslag ----

    /// <summary>Ring og nettsider ved feltet når en oppgave åpnes i lista. Høyst to.</summary>
    public static IReadOnlyList<Forslag> RaskeHandlinger(Oppgave t) =>
        t.Forslag.Where(f => (f.Status ?? "ny") == "ny" && ((f.Type == "ring" && f.Telefon != null) || (f.Type == "lenke" && f.Lenke != null))).Take(2).ToList();

    /// <summary>Teksten på knappen.</summary>
    public static string Forslagsknapp(Forslag f) => f.Type switch
    {
        "ring" => ("Ring " + f.Navn).Trim(),
        "lenke" => f.Knapp ?? "Åpne",
        _ => f.Knapp ?? f.Tittel,
    };

    private void SettForslag(string id, string forslag, string status, string boble)
    {
        if (Finn(id) is not Oppgave cur) return;
        Bruk(cur.Med(n => n.Forslag = cur.Forslag.Select(f => f.Id == forslag ? f.Med(x => { x.Status = status; x.SvarTid = _tid.NaaIso(); }) : f).ToList()), boble);
    }

    /// <summary>Trykk på et forslag. Gir lenken skjermen skal åpne.</summary>
    public Forslagsvar UtforForslag(string id, Forslag f)
    {
        if (f.Type == "epost")
        {
            SettForslag(id, f.Id, "apnet", "Åpnet som e-post. Send den selv når du er fornøyd.");
            return new(Lenker.Epost(f.Til, f.Emne, f.Utkast));
        }
        if (f.Type == "ring" && Lenker.Ring(f.Telefon) is Uri tlf)
        {
            SettForslag(id, f.Id, "apnet", "Ringer.");
            return new(tlf);
        }
        // Lenken åpnes, og knappen blir stående til oppgaven er gjort
        if (Lenker.Nett(f.Lenke) is Uri u) return new(Lenker.Trygg(u));
        SettForslag(id, f.Id, "godkjent", "Godkjent. Claude gjør det i neste kjøring.");
        return new((Uri?)null);
    }

    /// <summary>
    /// «Gjør noe annet»: det Tor skriver, blir oppgaven. De gamle forslagene avvises med hans ord, og Claude gjør det klart.
    /// </summary>
    public void GjorAnnet(string id, string tekst)
    {
        string ny = tekst.Trim();
        if (ny.Length == 0 || Finn(id) is not Oppgave cur) return;
        Bruk(cur.Med(n =>
        {
            n.Tittel = ny;
            n.Forslag = cur.Forslag.Select(f => (f.Status ?? "ny") != "ny" ? f
                : f.Med(x => { x.Status = "avvist"; x.Notat = "Tor vil heller: " + ny; x.SvarTid = _tid.NaaIso(); })).ToList();
        }), "Endret. Claude gjør det klart.");
    }

    /// <summary>
    /// «Del opp»: stegene Claude har laget, blir oppgaver, og den opprinnelige strykes. Har han ikke laget noen, gjør han
    /// det i neste kjøring.
    /// </summary>
    public void DelOpp(string id)
    {
        if (Finn(id) is not Oppgave t || DelOppNaa(t)) return;
        if (Handlinger(t).FirstOrDefault() is Forslag f) SettForslag(id, f.Id, "del_opp", "Claude deler den opp i neste kjøring.");
    }

    private bool DelOppNaa(Oppgave mor)
    {
        if (DelOppPlan(mor) is not Forslag plan) return false;
        var ider = new List<string>();
        for (int n = 1; n <= plan.Steg.Count; n++)
        {
            StegPlan s = plan.Steg[n - 1];
            string sid = mor.Id + "-s" + n;
            ider.Add(sid);
            var f = new JsonObject
            {
                ["id"] = sid, ["t"] = s.Tittel, ["w"] = s.Notat, ["c"] = s.Kontekst ?? mor.Kontekst, ["m"] = s.Minutter ?? mor.Minutter,
                ["origin"] = "oppdelt", ["needs_triage"] = false, ["sorteres"] = false, ["kjede_id"] = mor.Id, ["steg"] = n, ["steg_av"] = plan.Steg.Count,
                ["forslag"] = s.ForslagJson?.DeepClone() ?? new JsonArray(), ["done"] = false, ["dropped"] = false, ["log"] = new JsonArray(),
            };
            // Stegene arver alder, prioritet, hast, frist og prosjekt
            foreach (string k in new[] { "p", "i", "d", "imp", "hast", "frist", "created_at" }) f[k] = mor.Felt(k)?.DeepClone();
            if (Finn(sid) == null) SettInnOppgave(sid, f);
        }
        JsonObject for_ = Bruk(mor.Med(n =>
        {
            n.Stroket = true;
            n.GjortTid = _tid.NaaIso();
            n.StrykGrunn = "delt_opp";
            n.Forslag = mor.Forslag.Select(f => f.Id == plan.Id ? f.Med(x => { x.Status = "utfort"; x.SvarTid = _tid.NaaIso(); }) : f).ToList();
        }), null);
        VisAngre("Delt opp i " + plan.Steg.Count + " steg.", () =>
        {
            foreach (string sid in ider) FjernOppgave(sid);
            if (Finn(mor.Id) is Oppgave cur) Bruk(cur.MedFelter(for_), null);
        });
        return true;
    }

    // ---- Uka fra kalenderen ----

    private string Mandag(string dag) => _tid.Legg(dag, -(((int)_tid.Dag(dag).DayOfWeek + 6) % 7));

    /// <summary>Henter uka rundt dagen. Et svar under fem minutter gammelt brukes om igjen. Falsk når den ikke kom fram.</summary>
    public async Task<bool> HentUkeAsync(string dag, bool paaNytt = false)
    {
        string start = Mandag(dag);
        if (!paaNytt && _uker.TryGetValue(start, out var m) && _tid.Naa - m.Hentet < TimeSpan.FromMinutes(5)) return true;
        List<UkeHendelse> nye;
        try { nye = Rad.LesListe<UkeHendelse>(await _api.RpcAsync("gjoreliste_uke", Json.Objekt(("fra", start)))); }
        catch (SupabaseFeil) { return false; }
        if (_uker.Count > 12) _uker.Clear();
        _uker[start] = (_tid.Naa, nye);
        List<string> kjente = Valg.KjenteKalendere.Union(nye.Select(h => h.Kalender ?? "").Where(k => k.Length > 0)).OrderBy(k => k, StringComparer.CurrentCulture).ToList();
        if (kjente.Count != Valg.KjenteKalendere.Count) Valg.KjenteKalendere = kjente;
        Meld();
        return true;
    }

    /// <summary>Uka til en avtale-oppgave, uten kalenderne som er slått av. Hent den med HentUkeAsync(uke.Dag). Null uten avtale.</summary>
    public Kalenderuke? Uke(Oppgave t)
    {
        if (t.Avtale is not Avtale a) return null;
        string dag = a.ForslagDato ?? a.Dato, start = Mandag(dag);
        bool hentet = _uker.TryGetValue(start, out var m);
        IReadOnlyList<string> skjult = Valg.SkjulteKalendere;
        var dager = new List<UkedagIKalender>();
        for (int i = 0; i < 7; i++)
        {
            string d = _tid.Legg(start, i);
            dager.Add(new(d, Ukedager[i], _tid.Dag(d).Day, d == dag, hentet
                ? m.Hendelser.Where(h => h.Dag == d && !skjult.Contains(h.Kalender ?? "")).Select(h => new Ukerad(h.Klokke, h.Tittel ?? "", h.Kalender)).ToList()
                : new List<Ukerad>()));
        }
        return new Kalenderuke(dag, Tekst.StorForst(_tid.Lang(dag)), a.ForslagTekst ?? "Claudes forslag", hentet, dager);
    }

    /// <summary>Linja under en avtale-oppgave i lista: «Forslag: torsdag 21. januar».</summary>
    public string? AvtaleLinje(Oppgave t) =>
        t.Avtale is Avtale a ? (a.ForslagDato != null ? "Forslag: " : "") + _tid.Lang(a.ForslagDato ?? a.Dato) : null;

    /// <summary>Beholder én av hendelsene som kolliderer. Null = angre valget.</summary>
    public void VelgAvtale(string id, string? valgt)
    {
        if (Finn(id) is not Oppgave cur || cur.Avtale is not Avtale a) return;
        Bruk(cur.Med(n => n.Avtale = a.Med(x => x.Valgt = valgt)), null);
        if (a.Valg.FirstOrDefault(v => v.Id == valgt)?.Tittel is string navn) LoggHendelse("Beholdt «" + navn + "» i «" + cur.Tittel + "»", "calendar.badge.checkmark", id);
    }

    /// <summary>«Godta» datoen Claude foreslo. Falsk = angre.</summary>
    public void GodtaDato(string id, bool godta)
    {
        if (Finn(id) is not Oppgave cur || cur.Avtale is not Avtale a) return;
        string dato = a.ForslagDato ?? a.Dato;
        Bruk(cur.Med(n => n.Avtale = a.Med(x => x.Godtatt = godta ? dato : null)), null);
        if (godta) LoggHendelse("Godtok " + _tid.Lang(dato) + " i «" + cur.Tittel + "»", "calendar.badge.checkmark", id);
    }

    /// <summary>
    /// Regner ut om Tor er i et møte nå. Uten henting brukes kalenderen som alt er hentet. Feiler hentingen, står forrige svar.
    /// </summary>
    internal async Task OppdaterBorteAsync(bool hent)
    {
        string start = Mandag(IDag);
        if (hent && await HentUkeAsync(IDag, paaNytt: true)) _borteHentet = _tid.Naa;
        if (!_uker.TryGetValue(start, out var m)) return;
        DateTimeOffset naa = _tid.Naa;
        bool borte = m.Hendelser.Any(h => h.Dag == IDag && h.Klokke != null && _tid.Les(h.Start) is DateTimeOffset s && _tid.Les(h.Slutt) is DateTimeOffset e && s <= naa && naa < e);
        if (borte == BorteNa) return;
        BorteNa = borte;
        _visHjemmeLikevel = false;
        Meld();
    }
}
