using System.Text.Json.Nodes;

namespace Gjoreliste.Core;

/// <summary>En rad i Venter: noe du venter på, eller en oppgave du har gitt bort.</summary>
/// <param name="Gitt">Gitt bort: knappene er Ferdig og Tilbake til meg. Ellers Har svart og Purr senere.</param>
public sealed record Venterrad(string Id, string Hvem, string Hva, string PurrDag, bool Gitt)
{
    /// <summary>Første setning kort, resten som punkter.</summary>
    public (string Kort, IReadOnlyList<string> Punkter) Deler => Tekst.Deler(Hva);
}

/// <summary>En rad i Gjort.</summary>
/// <param name="AngreId">Det «Angre» setter tilbake, eller null.</param>
/// <param name="Ekstra">«ekstra · kilde» for poeng fra andre apper.</param>
/// <param name="OppgaveId">Oppgaven raden åpner.</param>
public sealed record Gjortrad(string Id, string? AngreId, string Tekst, string Dag, bool Stroket, int Poeng, string? Ekstra, string? Tid, string? OppgaveId);

public sealed record Gjortdag(string Dag, string Overskrift, int Poeng, IReadOnlyList<Gjortrad> Rader);

/// <summary>Siden Gjort. I dag ligger først, også når den er tom.</summary>
/// <param name="NesteVist">Send dette til Gjort(...) når «Vis eldre» trykkes. Null når alt vises.</param>
public sealed record Gjortside(IReadOnlyList<Gjortdag> Dager, string Fotnote, int? NesteVist);

/// <summary>En linje i Historikk.</summary>
public sealed record Historikkrad(string Id, DateTimeOffset Naar, string NaarTekst, string Tekst, string Symbol, bool KanAngres, bool Angret);

// Venter, Gjort og Historikk.
public sealed partial class Motor
{
    /// <summary>Så mange dager Gjort viser først.</summary>
    public const int Gjortsteg = 60;
    private const int AltVises = 100_000;

    private List<Hendelse> _hendelser = new();

    // ---- Venter ----

    private string PurrDag(Ventende v)
    {
        string p = Tid.For10(v.Purr ?? IDag);
        return v.PurrSenere is string z && Etter(Tid.For10(z), p) ? Tid.For10(z) : p;
    }

    /// <summary>Den som skal purres først, øverst.</summary>
    public IReadOnlyList<Venterrad> VenterListe() =>
        _ventende.Where(v => !v.Svart && !v.Stroket).Select(v => new Venterrad(v.Id, v.Hvem ?? "", v.Hva ?? "", PurrDag(v), false))
            .Concat(_oppgaver.Where(t => t.Apen && !string.IsNullOrEmpty(t.GittTil)).Select(t => new Venterrad(t.Id, t.GittTil!, t.Tittel,
                t.PurrDag is string p ? Tid.For10(p) : _tid.Legg(t.GittDag ?? IDag, 3), true)))
            .OrderBy(r => r.PurrDag, StringComparer.Ordinal).ToList();

    /// <summary>Tallene i sidepanelet: alle, og de som skal purres i dag.</summary>
    public (int Alle, int PurrIDag) VenterTall()
    {
        IReadOnlyList<Venterrad> l = VenterListe();
        return (l.Count, l.Count(r => !Etter(r.PurrDag, IDag)));
    }

    /// <summary>«purr nå» eller «purr man 16.12».</summary>
    public string PurrTekst(Venterrad r) => Etter(r.PurrDag, IDag) ? "purr " + _tid.Kort(r.PurrDag) : "purr nå";

    private void EndreVentende(string id, string? angre, Action<Ventende> endre)
    {
        int i = _ventende.FindIndex(v => v.Id == id);
        if (i < 0) return;
        Ventende gammel = _ventende[i], ny = gammel.Med(endre);
        JsonObject a = gammel.Felter(), b = ny.Felter(), endret = new(), for_ = new();
        foreach (var (k, v) in b)
        {
            if (Json.Lik(v, a[k])) continue;
            endret[k] = v?.DeepClone();
            for_[k] = a[k]?.DeepClone();
        }
        if (endret.Count == 0) return;
        SettVentende(id, endret);
        if (angre != null) VisAngre(angre, () => SettVentende(id, for_));
    }

    private void SettVentende(string id, JsonObject felter)
    {
        int i = _ventende.FindIndex(v => v.Id == id);
        if (i < 0) return;
        _ventende[i] = _ventende[i].MedFelter(felter);
        Ny();
        IKo(VentendeOp.Oppdater("waiting", id, felter));
    }

    public void HarSvart(Venterrad r) => EndreVentende(r.Id, "Fint. Fjernet fra Venter.", v => { v.Svart = true; v.SvartDag = IDag; });

    /// <summary>Tre dager etter purredagen, eller etter i dag når den er passert.</summary>
    public void PurrSenere(Venterrad r)
    {
        string ny = _tid.Legg(Etter(r.PurrDag, IDag) ? r.PurrDag : IDag, 3);
        EndreVentende(r.Id, "Purres " + _tid.Kort(ny) + ".", v => v.PurrSenere = ny);
    }

    /// <summary>Ut av Venter uten svar. En oppgave du har gitt bort, strykes.</summary>
    public void IkkePurr(Venterrad r)
    {
        const string tekst = "Purres ikke. Fjernet fra Venter.";
        if (!r.Gitt) EndreVentende(r.Id, tekst, v => v.Stroket = true);
        else if (Finn(r.Id) is Oppgave t) Bruk(t.Med(n => { n.Stroket = true; n.GjortTid = _tid.NaaIso(); }), tekst);
    }

    public void GittBortFerdig(Venterrad r)
    {
        if (Finn(r.Id) is not Oppgave t || !t.Apen) return;
        SisteHandling = _tid.Naa;
        Bruk(t.Med(n => { n.Gjort = true; n.GjortTid = _tid.NaaIso(); }), "Ferdig. +" + Poeng(t) + " poeng");
    }

    public void TilbakeTilMeg(Venterrad r)
    {
        if (Finn(r.Id) is Oppgave t) Bruk(t.Med(n => { n.GittTil = null; n.GittDag = null; n.PurrDag = null; }), "Tilbake i lista.");
    }

    // ---- Gjort ----

    /// <summary>Alt som er gjort og strøket, dag for dag. <paramref name="dagerVist"/> begynner på <see cref="Gjortsteg"/>.</summary>
    public Gjortside Gjort(int dagerVist = Gjortsteg)
    {
        string iDag = IDag;
        List<Gjortrad> rader = Gjortrader();
        Dictionary<string, int> perDag = rader.Where(r => r.Dag.Length > 0).GroupBy(r => r.Dag).ToDictionary(g => g.Key, g => g.Sum(r => r.Poeng));
        List<Gjortdag> dager = rader.GroupBy(r => r.Dag).OrderByDescending(g => g.Key, StringComparer.Ordinal)
            .Select(g => Dag(g.Key, g.OrderByDescending(r => r.Tid ?? "", StringComparer.Ordinal).ToList())).ToList();
        Gjortdag Dag(string dag, List<Gjortrad> r)
        {
            int p = perDag.GetValueOrDefault(dag);
            string navn = dag.Length == 0 ? "Uten dato" : dag == iDag ? "I dag" : _tid.Kort(dag);
            return new Gjortdag(dag, p > 0 ? navn + " · " + p + " poeng" : navn, p, r);
        }

        string fra = _tid.Legg(iDag, 1 - Math.Max(Gjortsteg, dagerVist));
        bool Synes(Gjortdag d) => dagerVist >= AltVises || (d.Dag.Length > 0 && string.CompareOrdinal(d.Dag, fra) >= 0);
        List<Gjortdag> tidligere = dager.Where(d => d.Dag != iDag).ToList();
        Gjortdag? neste = tidligere.FirstOrDefault(d => !Synes(d));
        var vis = new List<Gjortdag> { dager.FirstOrDefault(d => d.Dag == iDag) ?? Dag(iDag, new()) };
        vis.AddRange(tidligere.Where(Synes));

        var (n, pIDag) = Statistikk(iDag);
        int uke = Enumerable.Range(0, 7).Sum(i => perDag.GetValueOrDefault(_tid.Legg(iDag, -i)));
        int best = Enumerable.Range(1, 59).Max(i => perDag.GetValueOrDefault(_tid.Legg(iDag, -i)));
        string fotnote = n + " ting gjort i dag" + (pIDag > 0 && pIDag > best ? " – ny rekord!" : "") + " · " + uke + " poeng siste 7 dager · beste dag før i dag: " + best;
        return new Gjortside(vis, fotnote, neste == null ? null : neste.Dag.Length == 0 ? AltVises : (_tid.Diff(iDag, neste.Dag) / Gjortsteg + 1) * Gjortsteg);
    }

    private List<Gjortrad> Gjortrader()
    {
        var r = new List<Gjortrad>();
        // Tidspunktet for gjentatt husarbeid står i husarbeidsloggen, ikke i oppgavens logg
        Dictionary<string, Queue<string>> tider = _husarbeid.Where(h => h.OppgaveId != null).Reverse().GroupBy(h => h.OppgaveId + "|" + h.LoggDag)
            .ToDictionary(g => g.Key, g => new Queue<string>(g.Select(h => h.Naar)));
        foreach (Oppgave t in _oppgaver)
        {
            string? gjort = t.Apen ? null : _tid.LokalDag(t.GjortTid) ?? "";
            IReadOnlyList<string> logg = t.Logg;
            if (gjort != null)
                r.Add(new("t:" + t.Id, t.Gjentas == null ? t.Id : null, t.Tittel, gjort, t.Stroket, t.Stroket ? 0 : Poeng(t), null, t.GjortTid, t.Id));
            // Står dagen den ble gjort i loggen også, vises den én gang, som i poengene
            int sammeGang = t.Gjort && gjort != null ? logg.ToList().LastIndexOf(gjort) : -1;
            for (int i = 0; i < logg.Count; i++)
                if (i != sammeGang) r.Add(new("l:" + t.Id + ":" + i, null, t.Tittel, logg[i], false, Poeng(t), null,
                    tider.TryGetValue(t.Id + "|" + logg[i], out var q) && q.Count > 0 ? q.Dequeue() : null, null));
        }
        foreach (Ventende v in _ventende)
        {
            string tekst = string.IsNullOrEmpty(v.Hvem) ? v.Hva ?? "" : v.Hvem + ": " + v.Hva;
            if (v.Stroket) r.Add(new("v:" + v.Id, v.Id, tekst, "", true, 0, null, null, null));
            // Svaret alene gir ingen poeng i toppen, og viser derfor ingen her
            else if (v.Svart) r.Add(new("v:" + v.Id, v.Id, tekst + " – svarte", Tid.For10(v.SvartDag ?? ""), false, 0, null, null, null));
            for (int i = 0; i < v.Logg.Count; i++) r.Add(new("vl:" + v.Id + ":" + i, null, tekst, v.Logg[i], false, 10, null, null, null));
        }
        foreach (Poengrad p in _poeng)
            r.Add(new("w:" + p.Id, null, p.Tittel ?? "Ekstra", p.Dag, false, p.Poeng, "ekstra" + (p.Kilde == null ? "" : " · " + p.Kilde), p.Naar, null));
        return r;
    }

    /// <summary>«Angre» på en rad i Gjort.</summary>
    public void AngreGjort(Gjortrad rad)
    {
        if (rad.AngreId is not string id) return;
        if (Finn(id) != null) SettTilbake(id);
        else EndreVentende(id, "Tilbake i Venter.", v => { v.Svart = false; v.SvartDag = null; v.Stroket = false; });
    }

    // ---- Historikk ----

    private async Task HentHendelserAsync()
    {
        List<Hendelse> nye;
        int konto = _kontoNr;
        try
        {
            nye = Lest(await _api.VelgAsync("gjoreliste_hendelser", ("select", "*"), ("tid", "gte." + _tid.Legg(IDag, -30)), ("order", "tid.desc"), ("limit", "300")), Hendelse.Les);
        }
        catch (Felles.Core.SupabaseFeil) { return; }
        if (konto != _kontoNr) return;
        // Det Tor nettopp har valgt eller angret, er kanskje ikke med i svaret
        foreach (Hendelse l in _hendelser.Where(l => ErEgen(l.Id) || _ko.Any(o => o.RadId == l.Id)))
        {
            int i = nye.FindIndex(h => h.Id == l.Id);
            if (i >= 0) nye[i] = nye[i].Med(h => h.Angret = l.Angret);
            else nye.Add(l);
        }
        _hendelser = nye;
        Meld();
    }

    private void LoggHendelse(string tekst, string symbol, string? oppgave, Oppgave? forrige = null, string? nyId = null)
    {
        string id = Uuid();
        Hendelse h = Hendelse.Ny(id, _tid.NaaIso(), oppgave, tekst, symbol, forrige, nyId);
        _hendelser.Insert(0, h.Med(x => x.Angret = false));
        IKo(VentendeOp.SettInn("gjoreliste_hendelser", id, h.TilJson()));
        Meld();
    }

    /// <summary>Husarbeid og valgene fra «Claude foreslår», nyeste først. Angre-id-en gis til AngreHistorikk.</summary>
    public IReadOnlyList<Historikkrad> Historikk()
    {
        var r = new List<Historikkrad>();
        foreach (Husarbeid h in _husarbeid)
        {
            if (_tid.Les(h.Naar) is not DateTimeOffset naar) continue;
            Kjeder.GamleKnapper.TryGetValue(h.Steg, out var gammel);
            Kjedesteg? s = Kjeder.Steg(h.Steg);
            r.Add(new("c-" + h.Id, naar, _tid.MedKlokke(naar), gammel.Navn ?? h.Navn ?? s?.Oppgavetekst ?? h.Steg,
                gammel.Symbol ?? s?.Symbol ?? (h.Slag == "bonus" ? "star.fill" : "checkmark"), true, false));
        }
        foreach (Hendelse h in _hendelser)
            if (_tid.Les(h.Naar) is DateTimeOffset naar)
                r.Add(new("h-" + h.Id, naar, _tid.MedKlokke(naar), h.Linje, h.Symbol ?? "sparkles", h.KanAngres, h.Angret));
        return r.OrderByDescending(x => x.Naar).ToList();
    }

    public void AngreHistorikk(Historikkrad rad)
    {
        string id = rad.Id[2..];
        if (rad.Id.StartsWith("c-", StringComparison.Ordinal)) FjernHusarbeid(id);
        else if (_hendelser.FirstOrDefault(h => h.Id == id) is Hendelse h) AngreHendelse(h);
    }

    /// <summary>Oppgaven blir slik den var før valget, og en oppgave valget laget, strykes.</summary>
    private void AngreHendelse(Hendelse h)
    {
        if (!h.KanAngres) return;
        if (Finn(h.NyId) is { Apen: true } ny) Bruk(ny.Med(n => { n.Stroket = true; n.GjortTid = _tid.NaaIso(); }), null);
        if (h.Forrige is Oppgave p && Finn(p.Id) is Oppgave cur)
        {
            bool delt = h.Symbol == "square.split.2x1" && cur.StrykGrunn == "delt_opp";
            if (delt)
                foreach (string steg in _oppgaver.Where(t => t.KjedeId == p.Id && !t.Gjort).Select(t => t.Id).ToList()) FjernOppgave(steg);
            string dag = _tid.LokalDag(h.Naar) ?? IDag;
            Bruk(cur.Med(n =>
            {
                n.Tittel = p.Tittel;
                n.Notat = p.Notat;
                n.BortTil = p.BortTil;
                n.BortGrunn = p.BortGrunn;
                n.Gjort = p.Gjort;
                n.GjortTid = p.GjortTid;
                n.Stroket = p.Stroket;
                n.LangBort = p.LangBort;
                n.LangTil = p.LangTil;
                // «Gjort» på en gjentakende oppgave står i loggen
                if (h.Symbol == "checkmark.circle" && cur.Logg.Count > p.Logg.Count && cur.Logg.ToList() is var logg && logg.LastIndexOf(dag) is int i and >= 0)
                {
                    logg.RemoveAt(i);
                    n.Logg = logg;
                    if (logg.SequenceEqual(p.Logg)) n.Neste = p.Neste;
                }
                if (delt) n.StrykGrunn = p.StrykGrunn;
                if (delt || h.Symbol == "sparkles") n.Forslag = p.Forslag;
            }), null);
            FjernPoeng("utsatt-" + p.Id + "-" + dag);
        }
        int j = _hendelser.FindIndex(x => x.Id == h.Id);
        if (j >= 0) _hendelser[j] = h.Med(x => x.Angret = true);
        IKo("gjoreliste_hendelser", h.Id, ("angret", true));
        Meld();
    }
}
