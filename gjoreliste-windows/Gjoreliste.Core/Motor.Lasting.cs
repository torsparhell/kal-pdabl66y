using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Stor grønn feiring når noen trykker på en knapp hjemme. Vis i 1,2 sekunder, eller 0,45 når flere venter.</summary>
public sealed record Feiring(string Tekst, int Poeng);

// Henting fra databasen, og det som kommer fra andre enheter mens appen er åpen.
public sealed partial class Motor
{
    /// <summary>Tabellene appen skal følge med Felles.Core.Sanntid.</summary>
    public static readonly IReadOnlyList<string> LiveTabeller = new[] { "tasks", "waiting", "wins", "meetings", "chore_log", "tellere" };

    private static readonly string[] Config = { Innstillingsrad, "dagsmal-plan", "gjoreliste-personer", Laertrad, "dagsmal-nadd", "hjemme-mal" };
    private const string Innstillingsrad = "gjoreliste-innstillinger";
    private const string Laertrad = "gjoreliste-laert";

    private readonly EnOmGangen _lasting = new();
    private readonly Dictionary<string, Oppgave> _serverRader = new(StringComparer.Ordinal);
    private readonly Dictionary<string, string> _serverStempel = new(StringComparer.Ordinal);
    private readonly HashSet<string> _endredeTabeller = new();
    private readonly HashSet<string> _feiret = new();
    private DateTimeOffset _sistHelt = DateTimeOffset.MinValue;
    private DateTimeOffset _spillHentet = DateTimeOffset.MinValue;
    private CancellationTokenSource? _liveVenter;
    private bool _delvis;
    private bool _nettfeil;
    private string _tikk = "";

    /// <summary>Et trykk på en knapp hjemme, meldt av databasen.</summary>
    public event Action<Feiring>? Feiring;

    public IReadOnlyList<Teller> Tellere { get; private set; } = Array.Empty<Teller>();
    /// <summary>Navnene i «Gi til», fra databasen.</summary>
    public IReadOnlyList<string> Personer { get; private set; } = Array.Empty<string>();
    public IReadOnlyList<Laert> Laert { get; private set; } = Array.Empty<Laert>();
    public DagsmalPlan? Plan { get; private set; }
    private HjemmeMal? _hjemmeMal;
    private Dictionary<string, string> _nadd = new();

    /// <summary>
    /// Sender det som venter, og henter alt på nytt. Ved oppstart, F5, når vinduet hentes fram, og når Sanntid melder null.
    /// Et kall mens en henting går, venter på den.
    /// </summary>
    public async Task LastAsync()
    {
        while (_lasting.Paagaar && _delvis) await _lasting.Vent();
        await _lasting.Kjor(LastAltAsync);
    }

    private async Task LastAltAsync()
    {
        if (!Innlogget) return;
        Laster = true;
        Meld();
        try
        {
            // Rett etter dvale er nettet ofte ikke klart: to forsøk til
            for (int forsok = 0; ; forsok++)
            {
                await HentAsync(null);
                if (!_nettfeil || forsok == 2 || !Innlogget) break;
                await _oppsett.Vent(TimeSpan.FromSeconds(forsok == 0 ? 1.5 : 4), CancellationToken.None);
            }
        }
        finally
        {
            Laster = false;
            Meld();
        }
        if (!Innlogget) return;
        // Det lista ikke trenger for å vises
        Start(HentTellereAsync);
        Start(HentSpillAsync);
        Start(HentHendelserAsync);
        Start(() => Handle.LastAsync());
    }

    /// <summary>
    /// Noe er endret på en annen enhet. Kobles til <c>Sanntid.Endret</c> og kalles på skjermtråden. Null = hent alt.
    /// Flere endringer på rad gir én henting, ett sekund etter den siste.
    /// </summary>
    public void MeldEndring(string? tabell)
    {
        if (tabell == null) { Start(LastAsync); return; }
        if (tabell == "tellere") { Start(HentTellereAsync); return; }
        _endredeTabeller.Add(tabell);
        // En knapp hjemme skal feires med en gang
        Utsett(ref _liveVenter, TimeSpan.FromSeconds(tabell == "chore_log" ? 0.2 : 1), HentEndredeAsync);
    }

    private async Task HentEndredeAsync()
    {
        while (_lasting.Paagaar) await _lasting.Vent();
        if (!Innlogget || _endredeTabeller.Count == 0) return;
        var tabeller = new HashSet<string>(_endredeTabeller);
        _endredeTabeller.Clear();
        await _lasting.Kjor(async () =>
        {
            _delvis = true;
            try { await HentAsync(tabeller); }
            finally { _delvis = false; }
        });
    }

    private async Task HentAsync(HashSet<string>? bare)
    {
        _nettfeil = false;
        await SendKoAsync();
        if (!Innlogget) return;
        _sendtUnderLasting = new List<VentendeOp>();
        int konto = _kontoNr;
        string dag = IDag;
        try
        {
            bool Med(string t) => bare == null || bare.Contains(t);
            Task<List<Oppgave>>? oppgaver = Med("tasks") ? HentOppgaverAsync() : null;
            Task<JsonArray>? ventende = Med("waiting") ? _api.VelgAsync("waiting", ("select", "*")) : null;
            Task<List<JsonNode?>>? poeng = Med("wins") ? _api.VelgAlleAsync("wins") : null;
            Task<JsonArray>? moter = Med("meetings") ? _api.VelgAsync("meetings", ("select", "*")) : null;
            Task<JsonArray>? prosjekter = bare == null ? _api.VelgAsync("projects", ("select", "*")) : null;
            Task<JsonArray>? husarbeid = Med("chore_log") ? _api.VelgAsync("chore_log", ("select", "*"), ("order", "at.desc"), ("limit", "500")) : null;
            Task innstillinger = HentInnstillingerAsync();
            Task si = HentSiAsync();
            await Task.WhenAll(new Task?[] { oppgaver, ventende, poeng, moter, prosjekter, husarbeid, innstillinger, si }.Where(t => t != null).Select(t => t!));

            // Logget ut imens: svaret hører til en annen konto
            if (konto != _kontoNr) { GlemServerRader(); return; }
            if (oppgaver != null) SettOppgaver(MedKo(await oppgaver));
            if (ventende != null) _ventende = MedKoVentende(Lest(await ventende, Ventende.Les));
            if (poeng != null) _poeng = MedKoPoeng((await poeng).Select(Poengrad.Les).Where(p => p != null).Select(p => p!).ToList());
            if (moter != null) _moter = Lest(await moter, Mote.Les);
            if (prosjekter != null) _prosjekter = Prosjektkart(await prosjekter);
            if (husarbeid != null)
            {
                List<Husarbeid> nye = MedKoHusarbeid(Lest(await husarbeid, Husarbeid.Les));
                if (bare != null) Feir(nye);
                _husarbeid = nye;
            }
            if (bare == null) _dagHentet = dag;
            Ny();
            CacheSnart();
            if (Feil is { Blir: false }) LukkFeil();
            RyddVarsler();
            EtterEndring();
        }
        catch (SupabaseFeil feil) when (feil.Status == 401)
        {
            if (Innlogget) SettHentefeil("Innloggingen har gått ut. Logg inn på nytt.", feil);
            Meld();
        }
        catch (SupabaseFeil feil) when (feil.Status == null && feil.UtenNett)
        {
            _nettfeil = true;
            SettHentefeil("Uten nett – viser sist lagrede liste. Endringer sendes når appen får kontakt.", feil);
        }
        catch (Exception feil)
        {
            SettHentefeil(Norsk(feil), feil);
            Logg("Hente lista", Norsk(feil), feil);
        }
        finally
        {
            _sendtUnderLasting = null;
        }
    }

    private void SettHentefeil(string tekst, Exception feil)
    {
        if (Feil is { Blir: true }) return;
        Feil = new Feilbanner(tekst, Kode(feil), blir: false, kanProves: true, null);
        Meld();
    }

    /// <summary>
    /// Alle oppgavene. Første gang og hver sjette time hentes hele tabellen. Ellers id og tidsstempel for alle, og så bare
    /// radene som er nye eller endret. Da er også slettede rader borte.
    /// Tidsstempelet er til å stole på: triggeren tasks_touch i databasen (BEFORE UPDATE) setter updated_at ved hver endring, også
    /// når den kommer fra serveren selv.
    /// </summary>
    private async Task<List<Oppgave>> HentOppgaverAsync()
    {
        if (_serverRader.Count == 0 || _oppsett.Klokke.Naa - _sistHelt > TimeSpan.FromHours(6)) return await HentAlleOppgaverAsync();
        List<JsonNode?> stempler = await _api.VelgAlleAsync("tasks", 1000, "id,updated_at");
        var ider = new List<(string Id, string? Stempel)>();
        foreach (JsonNode? n in stempler)
            if (n is JsonObject o && Json.Str(o["id"]) is string id) ider.Add((id, Json.Str(o["updated_at"])));
        List<string> nye = ider.Where(i => i.Stempel == null || _serverStempel.GetValueOrDefault(i.Id) != i.Stempel).Select(i => i.Id).ToList();
        if (nye.Count > 100) return await HentAlleOppgaverAsync();
        if (nye.Count > 0)
        {
            JsonArray svar = await _api.VelgAsync("tasks", ("select", "*"), ("id", Api.IdListe(nye)));
            foreach (string id in nye) { _serverRader.Remove(id); _serverStempel.Remove(id); }
            TaImot(svar);
        }
        return ider.Where(i => _serverRader.ContainsKey(i.Id)).Select(i => _serverRader[i.Id]).ToList();
    }

    private async Task<List<Oppgave>> HentAlleOppgaverAsync()
    {
        List<JsonNode?> svar = await _api.VelgAlleAsync("tasks");
        GlemServerRader();
        TaImot(svar);
        _sistHelt = _oppsett.Klokke.Naa;
        return _serverRader.Values.ToList();
    }

    private void TaImot(IEnumerable<JsonNode?> svar)
    {
        foreach (JsonNode? n in svar)
        {
            // En rad som ikke kan leses, hoppes over. Den stopper aldri resten av lista
            if (Oppgave.Les(n) is not Oppgave t) continue;
            _serverRader[t.Id] = t;
            if (Json.Str(t.Felt("updated_at")) is string s) _serverStempel[t.Id] = s;
        }
    }

    private void GlemServerRader()
    {
        _serverRader.Clear();
        _serverStempel.Clear();
        _sistHelt = DateTimeOffset.MinValue;
    }

    private void Feir(List<Husarbeid> nye)
    {
        HashSet<string> kjent = _husarbeid.Select(h => h.Id).ToHashSet();
        foreach (Husarbeid h in nye.AsEnumerable().Reverse())
        {
            if (!h.Feires || kjent.Contains(h.Id) || _tid.Les(h.Naar) is not DateTimeOffset naar) continue;
            if (_tid.Naa - naar > TimeSpan.FromMinutes(2) || !_feiret.Add(h.Id)) continue;
            Feiring?.Invoke(new Feiring(h.Navn ?? "Gjort", h.FeiresPoeng));
        }
    }

    // ---- Innstillinger og planer ----

    private void LesInnstillingerLokalt()
    {
        Innstillinger = Innstillinger.Les(_lokalt.Node("innstillinger"));
        Plan = Rad.LesObjekt<DagsmalPlan>(_lokalt.Node("dagsmalPlan"));
        _hjemmeMal = Rad.LesObjekt<HjemmeMal>(_lokalt.Node("hjemmeMal"));
        _nadd = Kart(_lokalt.Node("dagsmalNadd"));
        Personer = Navneliste(_lokalt.Node("personer"));
        Laert = Rad.LesListe<Laert>(_lokalt.Node("laert"));
    }

    private static Dictionary<string, string> Kart(JsonNode? n)
    {
        var ut = new Dictionary<string, string>(StringComparer.Ordinal);
        if (n is JsonObject o) foreach (var (k, v) in o) if (Json.Str(v) is string s) ut[k] = s;
        return ut;
    }

    private static List<string> Navneliste(JsonNode? n) =>
        n is JsonArray a ? a.Select(Json.Str).Where(s => !string.IsNullOrWhiteSpace(s)).Select(s => s!.Trim()).ToList() : new();

    /// <summary>Innstillingene feiler stille: de gamle gjelder til neste henting.</summary>
    private async Task HentInnstillingerAsync()
    {
        JsonArray svar;
        int konto = _kontoNr;
        try { svar = await _api.VelgAsync("config", ("select", "id,tekst"), ("id", "in.(" + string.Join(',', Config) + ")")); }
        catch (SupabaseFeil) { return; }
        if (konto != _kontoNr) return;
        var rader = new Dictionary<string, JsonNode>();
        foreach (JsonNode? n in svar)
            if (n is JsonObject o && Json.Str(o["id"]) is string id && Json.Les(Json.Str(o["tekst"])) is JsonNode v) rader[id] = v;

        if (rader.GetValueOrDefault("gjoreliste-personer") is JsonArray p)
        {
            Personer = Navneliste(p);
            _lokalt.Sett("personer", Json.Liste(Personer));
        }
        if (rader.GetValueOrDefault("hjemme-mal") is JsonObject h)
        {
            _hjemmeMal = Rad.Lag<HjemmeMal>(h);
            _lokalt.Sett("hjemmeMal", h);
        }
        if (rader.GetValueOrDefault("dagsmal-plan") is JsonObject d)
        {
            Plan = Rad.Lag<DagsmalPlan>(d);
            _lokalt.Sett("dagsmalPlan", d);
        }
        if (rader.GetValueOrDefault("dagsmal-nadd") is JsonObject nadd)
        {
            // Den tidligste tiden vinner: appen kan ha sett målet nådd før serveren rakk det
            Dictionary<string, string> ny = Kart(nadd);
            foreach (var (dag, tid) in _nadd)
                if (!ny.TryGetValue(dag, out string? s) || (_tid.Les(tid) is DateTimeOffset a && _tid.Les(s) is DateTimeOffset b && a < b)) ny[dag] = tid;
            string grense = _tid.Legg(IDag, -14);
            _nadd = ny.Where(k => string.CompareOrdinal(k.Key, grense) >= 0).ToDictionary(k => k.Key, k => k.Value);
            LagreNadd();
        }
        // Har Tor endret noe mens det ble hentet, er svaret eldre enn endringen
        if (rader.GetValueOrDefault(Laertrad) is JsonArray l && !EgenConfig(Laertrad))
        {
            Laert = Rad.LesListe<Laert>(l);
            _lokalt.Sett("laert", l);
        }
        if (rader.GetValueOrDefault(Innstillingsrad) is JsonObject i && !EgenConfig(Innstillingsrad))
        {
            Innstillinger = Innstillinger.Les(i);
            _lokalt.Sett("innstillinger", i);
        }
        Ny();
    }

    private void LagreNadd()
    {
        var o = new JsonObject();
        foreach (var (k, v) in _nadd) o[k] = v;
        _lokalt.Sett("dagsmalNadd", o);
    }

    private bool EgenConfig(string id) => ErEgen(id) || _ko.Any(o => o.Tabell == "config" && o.RadId == id);

    private async Task HentTellereAsync()
    {
        if (!Innlogget) return;
        int konto = _kontoNr;
        List<Teller> nye;
        try { nye = Lest(await _api.VelgAsync("tellere_vis", ("select", "*"), ("order", "rekkefolge")), Teller.Les); }
        catch (SupabaseFeil) { return; }
        if (konto != _kontoNr) return;
        Tellere = nye;
        Meld();
    }

    private async Task HentSpillAsync()
    {
        if (_oppsett.Klokke.Naa - _spillHentet < TimeSpan.FromMinutes(5)) return;
        List<JsonNode?> svar;
        int konto = _kontoNr;
        try { svar = await _api.VelgAlleAsync("spill_logg", sporring: ("dag", "gte." + _tid.Legg(IDag, -30))); }
        catch (SupabaseFeil) { return; }
        if (konto != _kontoNr) return;
        _spillHentet = _oppsett.Klokke.Naa;
        List<SpillHendelse> nye = svar.Select(SpillHendelse.Les).Where(h => h != null).Select(h => h!).ToList();
        // Det som er logget mens svaret var underveis, beholdes
        HashSet<string> kjent = nye.Select(h => h.Id).ToHashSet();
        nye.AddRange(_spill.Where(h => !kjent.Contains(h.Id) && (ErEgen(h.Id) || _ko.Any(o => o.RadId == h.Id))));
        _spill = nye;
        Meld();
    }

    // ---- Tida går ----

    private string Tikksignatur() => IDag + "|" + string.Join(',', _oppgaver.Where(ErApen).Select(t => t.Id));

    /// <summary>
    /// Kalles hvert halve minutt. Et klokkeslett kan være nådd, et møte over eller dagen ny. Er innboksene på og sanntid
    /// ikke tilkoblet, hentes de her. Kalenderen leses på nytt hvert femte minutt.
    /// </summary>
    public async Task TikkAsync(bool sanntid = true)
    {
        string s = Tikksignatur();
        if (s != _tikk)
        {
            _tikk = s;
            _versjon++;
            EtterEndring();
            Meld();
        }
        if (!Innlogget) return;
        if (_ko.Count > 0) Start(SendKoAsync);
        HentNyDag();
        if (!sanntid && Innstillinger.Innbokser && _oppsett.Klokke.Naa - _tellereHentet >= TimeSpan.FromMinutes(1))
        {
            _tellereHentet = _oppsett.Klokke.Naa;
            await HentTellereAsync();
        }
        bool hent = _oppsett.Klokke.Naa - _borteHentet >= TimeSpan.FromMinutes(5);
        await OppdaterBorteAsync(hent);
    }

    private static readonly TimeSpan MellomForsok = TimeSpan.FromMinutes(3);
    private string? _dagHentet;
    private string _dagProvd = "";
    private DateTimeOffset _dagForsok = DateTimeOffset.MinValue;

    /// <summary>
    /// Står appen åpen over midnatt, hentes alt når datoen skifter. Serveren kan lage planen for dagen litt senere: den spørres
    /// det etter hvert tredje minutt til den er kommet.
    /// </summary>
    private void HentNyDag()
    {
        string dag = IDag;
        bool alt = _dagHentet != dag;
        if ((!alt && (DagsmalIDag != null || !Aktiv(Eksperiment.Dagsmal))) || _lasting.Paagaar) return;
        DateTimeOffset naa = _oppsett.Klokke.Naa;
        if (_dagProvd == dag && naa - _dagForsok < MellomForsok) return;
        (_dagProvd, _dagForsok) = (dag, naa);
        if (alt) Start(LastAsync);
        else Start(async () => { await HentInnstillingerAsync(); EtterEndring(); });
    }

    private DateTimeOffset _tellereHentet = DateTimeOffset.MinValue;
    private DateTimeOffset _borteHentet = DateTimeOffset.MinValue;
}
