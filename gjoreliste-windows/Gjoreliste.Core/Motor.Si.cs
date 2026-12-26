using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Et valg i «Claude foreslår». Nr brukes når det velges eller tas bort.</summary>
public sealed record SiRad(int Nr, string Type, string Tittel, string? Beskrivelse, bool Valgt);

/// <summary>Det «Si noe om denne» viser for en oppgave.</summary>
/// <param name="Jobber">Vis «Claude jobber med den – ta noe annet imens».</param>
/// <param name="Feil">Claude fikk det ikke til. Vis teksten og feltet på nytt.</param>
public sealed record SiBilde(string RundeId, string Skrevet, bool Jobber, string? Feil, IReadOnlyList<SiRad> Valg);

// «Si noe om denne»: Tor skriver eller sier noe om en oppgave, og Claude svarer med valg.
public sealed partial class Motor
{
    private static readonly string[] VedFerdig = { "legg_bort", "stryk", "gjort" };

    private readonly HashSet<string> _siHold = new();
    private readonly HashSet<string> _siHoldKort = new();
    private readonly Dictionary<string, string> _siFeil = new();
    private List<SiRunde> _si = new();
    private bool _siFolges;

    /// <summary>Claude er ferdig med oppgaven: et lite blaff på raden.</summary>
    public event Action<string>? SiKlar;

    private static bool ErLokal(SiRunde r) => r.Id.StartsWith("lokal-", StringComparison.Ordinal);

    private SiRunde? SiRunden(string rundeId) => _si.FirstOrDefault(r => r.Id == rundeId);

    private void ByttSi(SiRunde ny)
    {
        int i = _si.FindIndex(r => r.Id == ny.Id);
        if (i >= 0) _si[i] = ny;
        Meld();
    }

    /// <summary>Den nyeste runden for oppgaven, eller null når den er lukket.</summary>
    private SiRunde? SiFor(string id) => _si.Where(r => r.OppgaveId == id).MaxBy(r => r.Laget ?? "", StringComparer.Ordinal) is { Lukket: false } r ? r : null;

    /// <summary>Det som skal vises for oppgaven, eller null: vis feltet.</summary>
    public SiBilde? Si(string id)
    {
        if (SiFor(id) is not SiRunde r) return null;
        bool feil = r.Status is not ("jobber" or "klar");
        return new SiBilde(r.Id, r.Skrevet, r.Status == "jobber", feil ? r.Feil ?? "Claude fikk ikke til dette. Prøv igjen." : null,
            r.Status == "klar" ? Synlige(r) : Array.Empty<SiRad>());
    }

    /// <summary>Feilen når sendingen ikke gikk. Teksten ligger i Valg.SiKladd.</summary>
    public string? SiFeil(string id) => _siFeil.GetValueOrDefault(id);

    private List<SiRad> Synlige(SiRunde r)
    {
        IReadOnlyList<SiValg> alle = r.Valg;
        HashSet<int> valgt = r.Valgte.ToHashSet(), bort = r.Bortsveipet.ToHashSet();
        HashSet<string> tatt = alle.Where((_, i) => valgt.Contains(i)).Select(v => v.Type).ToHashSet();
        bool Kan(SiValg v)
        {
            if (v.Type == "legg_bort" && v.Til is string til && !Etter(til, IDag)) return false; // dagen er passert
            if (tatt.Contains("stryk") || tatt.Contains("gjort")) return false;
            if (tatt.Contains("legg_bort") && VedFerdig.Contains(v.Type)) return false;
            if (tatt.Contains("del_opp") && (v.Type is "del_opp" or "omskriv")) return false;
            return !(v.Type == "omskriv" && tatt.Contains("omskriv"));
        }
        return alle.Select((v, i) => (V: v, Nr: i)).Where(x => !bort.Contains(x.Nr) && (valgt.Contains(x.Nr) || Kan(x.V)))
            .Select(x => new SiRad(x.Nr, x.V.Type, Tekst.RelativeDager(x.V.Tittel, IDag), x.V.Beskrivelse is string b ? Tekst.RelativeDager(b, IDag) : null, valgt.Contains(x.Nr)))
            .ToList();
    }

    /// <summary>
    /// Sender det Tor skrev eller sa. «Claude jobber» vises med en gang. Går det ikke, ligger teksten i kladden og feilen i
    /// SiFeil. <paramref name="fortellMer"/>: runden han svarer på; valg som ventet i den, utføres.
    /// </summary>
    public Task<bool> SiSendAsync(string id, string tekst, string? fortellMer = null) => Direkte(() => SiSendNaaAsync(id, tekst, fortellMer));

    private async Task<bool> SiSendNaaAsync(string id, string tekst, string? fortellMer)
    {
        string t = tekst.Trim();
        if (t.Length == 0 || Finn(id) == null) return false;
        _siFeil.Remove(id);
        // Lukkes appen før svaret kommer, ligger teksten i feltet neste gang
        string foer = Valg.SiKladd(id).Trim() == t ? "" : Valg.SiKladd(id), kladd = SlaaSammenKladd(foer, t);
        Valg.SettSiKladd(id, kladd);
        string lokal = "lokal-" + Uuid();
        _si.Add(SiRunde.Lokal(lokal, id, t, _tid.NaaIso()));
        Meld();
        try
        {
            JsonNode? svar = await _api.FunksjonAsync("gjoreliste-si",
                fortellMer == null ? Json.Objekt(("task_id", id), ("tekst", t)) : Json.Objekt(("task_id", id), ("tekst", t), ("forrige", fortellMer)), TimeSpan.FromSeconds(20));
            if (Json.Str((svar as JsonObject)?["id"]) is not { Length: > 0 } nyId)
                throw new SupabaseFeil("Svaret fra Claude kunne ikke leses. Prøv igjen.", null, utenNett: false);
            if (SiRunden(lokal) is SiRunde l)
            {
                _si.Remove(l);
                if (SiRunden(nyId) == null) _si.Add(l.Med(r => r.Id = nyId));
            }
            if (Valg.SiKladd(id) == kladd) Valg.SettSiKladd(id, foer);
            if (fortellMer != null && SiRunden(fortellMer) is SiRunde forrige)
            {
                UtforVentende(id, forrige);
                LukkSi(forrige);
            }
            FolgSi();
            Meld();
            return true;
        }
        catch (Exception feil)
        {
            _si.RemoveAll(r => r.Id == lokal);
            _siFeil[id] = Norsk(feil);
            if (feil is not SupabaseFeil { UtenNett: true }) Logg("Si noe om denne", Norsk(feil), feil);
            Meld();
            return false;
        }
    }

    // ---- Henting ----

    private async Task HentSiAsync()
    {
        List<SiRunde> rader;
        int konto = _kontoNr;
        try
        {
            rader = Lest(await _api.VelgAsync("gjoreliste_si", ("select", "*"), ("lukket", "eq.false"), ("laget", "gte." + _tid.Legg(IDag, -7)), ("order", "laget.asc")), SiRunde.Les);
        }
        catch (SupabaseFeil) { return; }
        if (konto != _kontoNr) return;
        // Bare den nyeste åpne runden per oppgave lever
        Dictionary<string, string> nyeste = rader.GroupBy(r => r.OppgaveId).ToDictionary(g => g.Key, g => g.MaxBy(r => r.Laget ?? "", StringComparer.Ordinal)!.Id);
        foreach (SiRunde g in rader.Where(r => nyeste[r.OppgaveId] != r.Id && r.Status != "jobber").ToList())
        {
            rader.Remove(g);
            _si.RemoveAll(r => r.Id == g.Id);
            IKo("gjoreliste_si", g.Id, ("lukket", true));
        }
        // Lukket på en annen enhet: bort her også
        HashSet<string> finnes = rader.Select(r => r.Id).ToHashSet();
        _si.RemoveAll(r => !ErLokal(r) && r.Status != "jobber" && !finnes.Contains(r.Id));
        TaImotSi(rader);
        if (rader.Any(r => r.Status == "jobber")) FolgSi();
    }

    private void TaImotSi(List<SiRunde> nye)
    {
        foreach (SiRunde n in nye)
        {
            int i = _si.FindIndex(r => r.Id == n.Id);
            if (i < 0) { _si.Add(n); continue; }
            SiRunde gammel = _si[i], ny = n;
            // Trykket Tor på noe mens rundene ble hentet, er svaret eldre enn trykket
            if (ErEgen(n.Id) || _ko.Any(o => o.RadId == n.Id))
                ny = n.Med(r => { r.Lukket = gammel.Lukket; r.Valgte = gammel.Valgte; r.Bortsveipet = gammel.Bortsveipet; });
            _si[i] = ny;
            if (gammel.Status == "jobber" && ny.Status == "klar") SiKlar?.Invoke(ny.OppgaveId);
        }
        Meld();
    }

    /// <summary>Spør hvert tredje sekund så lenge Claude jobber.</summary>
    private void FolgSi()
    {
        if (_siFolges) return;
        _siFolges = true;
        Folg();

        async void Folg()
        {
            try
            {
                while (Innlogget && _si.Any(r => r.Status == "jobber"))
                {
                    await _oppsett.Vent(TimeSpan.FromSeconds(3), CancellationToken.None);
                    List<string> ider = _si.Where(r => r.Status == "jobber" && !ErLokal(r)).Select(r => r.Id).ToList();
                    if (ider.Count == 0) continue;
                    try { TaImotSi(Lest(await _api.VelgAsync("gjoreliste_si", ("select", "*"), ("id", "in.(" + string.Join(',', ider) + ")")), SiRunde.Les)); }
                    catch (SupabaseFeil) { /* nytt forsøk om tre sekunder */ }
                }
            }
            catch (Exception feil) { Logg("Si noe om denne", "Svaret fra Claude kunne ikke hentes.", feil); }
            finally { _siFolges = false; }
        }
    }

    // ---- Valg ----

    /// <summary>
    /// Gjør et valg. Boksen står til Ferdig, så flere kan tas. Legg bort, stryk og gjort utføres først da, så kortet ikke
    /// forsvinner under pekeren.
    /// </summary>
    public void SiVelg(string rundeId, int nr)
    {
        if (SiRunden(rundeId) is not SiRunde r || nr < 0 || nr >= r.Valg.Count || r.Valgte.Contains(nr) || Finn(r.OppgaveId) is not Oppgave cur) return;
        SiValg v = r.Valg[nr];
        List<int> valgte = r.Valgte.Append(nr).ToList();
        ByttSi(r.Med(x => x.Valgte = valgte));
        IKo("gjoreliste_si", r.Id, ("valgte", Tallene(valgte)), ("valgt", nr));
        if (KanKlar(cur)) _siHoldKort.Add(cur.Id);
        _siHold.Add(cur.Id);
        if (VedFerdig.Contains(v.Type)) { Ny(); return; }
        string? nyId = null;
        switch (v.Type)
        {
            case "omskriv" when v.NyTittel is string tittel:
                EndreTekst(cur.Id, tittel, v.NyttNotat ?? cur.Notat ?? "");
                break;
            case "del_opp" when v.Steg.Count > 0:
                var plan = Forslag.Les(Json.Objekt(("id", "si-" + _tid.Naa.ToUnixTimeSeconds()), ("tittel", v.Tittel), ("type", "del_opp"),
                    ("status", "ny"), ("steg", Json.Liste(v.Steg))));
                Bruk(cur.Med(n => n.Forslag = cur.Forslag.Prepend(plan).ToList()), null); // først: Del opp tar den første planen
                DelOppNaa(Finn(cur.Id)!);
                break;
            case "forslag":
                long stempel = _tid.Naa.ToUnixTimeSeconds();
                Bruk(cur.Med(n => n.Forslag = cur.Forslag
                    .Select(f => (f.Status ?? "ny") == "ny" && f.Type != "del_opp" ? f.Med(x => { x.Status = "avvist"; x.SvarTid = _tid.NaaIso(); }) : f)
                    .Concat(v.Forslag.Select((f, k) => f.Med(x => { x.Id = "si" + stempel + "-" + k; x.Status = "ny"; }))).ToList()), "Nye forslag.");
                break;
            case "ny_oppgave" when v.NyTittel is string ny:
                nyId = NyOppgave(ny);
                break;
        }
        LoggHendelse(Hendelsestekst(cur, v), Symbol(v.Type), cur.Id, v.Type == "ny_oppgave" ? null : cur, nyId);
    }

    /// <summary>Et nytt trykk på et valg som er tatt, angrer det.</summary>
    public void SiAngreValg(string rundeId, int nr)
    {
        if (SiRunden(rundeId) is not SiRunde r || !r.Valgte.Contains(nr) || nr >= r.Valg.Count) return;
        List<int> valgte = r.Valgte.Where(n => n != nr).ToList();
        ByttSi(r.Med(x => x.Valgte = valgte));
        IKo("gjoreliste_si", r.Id, ("valgte", Tallene(valgte)));
        Angre = null;
        SiValg v = r.Valg[nr];
        if (VedFerdig.Contains(v.Type)) { Ny(); return; }
        List<Hendelse> egne = _hendelser.Where(h => h.OppgaveId == r.OppgaveId && h.KanAngres).ToList();
        // Navnet kan være skrevet om etterpå, så symbolet er reserven
        string? tekst = Finn(r.OppgaveId) is Oppgave t ? Hendelsestekst(t, v) : null;
        if ((egne.FirstOrDefault(h => h.Linje == tekst) ?? egne.FirstOrDefault(h => h.Symbol == Symbol(v.Type))) is Hendelse treff) AngreHendelse(treff);
        Ny();
    }

    /// <summary>Tar bort et valg som ikke passer. Er bare valgte igjen, er runden ferdig.</summary>
    public void SiSveip(string rundeId, int nr)
    {
        if (SiRunden(rundeId) is not SiRunde r || r.Bortsveipet.Contains(nr)) return;
        List<int> bort = r.Bortsveipet.Append(nr).ToList();
        SiRunde ny = r.Med(x => x.Bortsveipet = bort);
        ByttSi(ny);
        IKo("gjoreliste_si", r.Id, ("bortsveipet", Tallene(bort)));
        if (Synlige(ny).All(v => v.Valgt)) SiFerdig(r.Id);
    }

    /// <summary>«Ferdig»: boksen lukkes, og det som ventet, gjøres nå.</summary>
    public void SiFerdig(string rundeId)
    {
        if (SiRunden(rundeId) is not SiRunde r) return;
        _siHold.Remove(r.OppgaveId);
        _siHoldKort.Remove(r.OppgaveId);
        LukkSi(r);
        foreach (SiRunde g in _si.Where(g => g.OppgaveId == r.OppgaveId && !g.Lukket && g.Status != "jobber").ToList()) LukkSi(g);
        UtforVentende(r.OppgaveId, r);
        Ny();
    }

    private void LukkSi(SiRunde r)
    {
        ByttSi(r.Med(x => x.Lukket = true));
        if (!ErLokal(r)) IKo("gjoreliste_si", r.Id, ("lukket", true));
    }

    private void UtforVentende(string id, SiRunde r)
    {
        foreach (int nr in r.Valgte)
        {
            if (nr < 0 || nr >= r.Valg.Count || !VedFerdig.Contains(r.Valg[nr].Type)) continue;
            if (Finn(id) is not { Apen: true } cur) return;
            SiValg v = r.Valg[nr];
            if (v.Type == "stryk") Stryk(id);
            else if (v.Type == "gjort") Fullfor(id);
            else if (v.Til is string til && Etter(til, IDag))
            {
                if (cur.BortTil == til) continue;
                LeggBort(id, til, "Lagt bort.", grunn: v.Grunn);
            }
            else IkkeNaa(id);
            LoggHendelse(Hendelsestekst(cur, v), Symbol(v.Type), id, cur);
        }
    }

    private static JsonArray Tallene(IEnumerable<int> tall)
    {
        var a = new JsonArray();
        foreach (int t in tall) a.Add(JsonValue.Create(t));
        return a;
    }

    /// <summary>Navnet på symbolet i Apples skrift, som også står i historikken.</summary>
    public static string Symbol(string type) => type switch
    {
        "omskriv" => "pencil", "del_opp" => "square.split.2x1", "forslag" => "sparkles", "legg_bort" => "moon", "stryk" => "xmark",
        "gjort" => "checkmark.circle", "ny_oppgave" => "plus.circle", _ => "arrow.right.circle",
    };

    private string Hendelsestekst(Oppgave t, SiValg v) => v.Type switch
    {
        "legg_bort" => v.Til is string til && Etter(til, IDag) ? t.Tittel + ": lagt bort til " + Tekst.DagOgMaaned(til) : t.Tittel + ": ikke nå",
        "stryk" => t.Tittel + ": strøket",
        "gjort" => t.Tittel + ": gjort",
        "omskriv" => "Skrevet om: " + (v.NyTittel ?? t.Tittel),
        "del_opp" => t.Tittel + ": delt opp i " + v.Steg.Count + " steg",
        "forslag" => t.Tittel + ": nye forslag",
        "ny_oppgave" => "Ny oppgave: " + (v.NyTittel ?? v.Tittel),
        _ => t.Tittel + ": " + v.Tittel,
    };
}
