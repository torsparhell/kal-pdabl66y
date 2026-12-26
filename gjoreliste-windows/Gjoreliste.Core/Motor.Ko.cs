using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

// Køen med endringer som ikke har nådd databasen.
public sealed partial class Motor
{
    private readonly List<VentendeOp> _ko = new();
    private readonly EnOmGangen _sending = new();
    /// <summary>Det som ble sendt mens lista ble hentet. Svaret kan være eldre enn endringene.</summary>
    private List<VentendeOp>? _sendtUnderLasting;

    internal IReadOnlyList<VentendeOp> Koen => _ko;

    /// <summary>Endringer som ikke er sendt, også på handlelista.</summary>
    public bool HarVentende => _ko.Count + Handle.AntallVenter > 0;
    /// <summary>«1 endring» eller «3 endringer».</summary>
    public string VentendeTekst => Tekst.Antall(_ko.Count + Handle.AntallVenter, "endring", "endringer");

    private bool ErEgen(string id) => _egne.TryGetValue(id, out DateTimeOffset t) && _oppsett.Klokke.Naa - t < EgenTid;

    /// <summary>Legger en endring i køen, skriver den til disken og sender den i bakgrunnen.</summary>
    private void IKo(VentendeOp op)
    {
        DateTimeOffset naa = _oppsett.Klokke.Naa;
        foreach (string gammel in _egne.Where(e => naa - e.Value >= EgenTid).Select(e => e.Key).ToList()) _egne.Remove(gammel);
        _egne[op.RadId] = naa;
        Ko.LeggTil(op, _ko, _sending.Paagaar);
        SkrivKo();
        CacheSnart();
        Start(SendKoAsync);
    }

    private void IKo(string tabell, string id, params (string Navn, JsonNode? Verdi)[] felt) => IKo(VentendeOp.Oppdater(tabell, id, Json.Objekt(felt)));

    private Task SendKoAsync() => _sending.Kjor(SendAlleAsync);

    /// <summary>
    /// Sender køen i rekkefølge. Stopper når nettet mangler. Endringer serveren avviser, tas ut, så køen ikke låser seg.
    /// </summary>
    private async Task SendAlleAsync()
    {
        while (_ko.Count > 0 && Innlogget)
        {
            VentendeOp op = _ko[0];
            if (!op.Forsokt)
            {
                op.Forsokt = true;
                SkrivKo();
            }
            try
            {
                switch (op.Art)
                {
                    case OpArt.SettInn:
                        try { await _api.SettInnAsync(op.Tabell, op.Felter); }
                        catch (SupabaseFeil feil) when (feil.Status == 409) { /* finnes alt: sendt før nettet falt */ }
                        break;
                    case OpArt.Oppdater:
                        var felter = (JsonObject)op.Felter.DeepClone();
                        if (op.Stempel) felter["updated_at"] = _tid.NaaIso();
                        await _api.OppdaterAsync(op.Tabell, op.RadId, felter);
                        break;
                    default:
                        await _api.SlettAsync(op.Tabell, op.RadId);
                        break;
                }
                _ko.Remove(op);
                _sendtUnderLasting?.Add(op);
                // Et svar som var underveis da endringen kom fram, kan være eldre enn den, også når den har ventet lenge i køen
                _egne[op.RadId] = _oppsett.Klokke.Naa;
                SkrivKo();
                if (_ko.Count == 0) Meld();
            }
            catch (SupabaseFeil feil) when (feil.Status == 401)
            {
                if (Innlogget)
                {
                    Feil = new Feilbanner("Innloggingen har gått ut. Endringene venter og sendes når du er logget inn.",
                        "Innloggingen (Supabase) · kode 401", blir: false, kanProves: true, null);
                }
                Meld();
                return;
            }
            catch (SupabaseFeil feil) when (Ko.Midlertidig(feil))
            {
                Meld();
                return;
            }
            catch (SupabaseFeil feil)
            {
                _ko.Remove(op);
                SkrivKo();
                // Lista på skjermen viser fortsatt endringen: les raden på nytt ved neste henting
                _serverStempel.Remove(op.RadId);
                if (op is { Art: OpArt.SettInn, Tabell: "tasks" }) LeggTilbakeIKladden(op, feil);
                else VisFeil("En endring ble ikke lagret.", feil);
            }
        }
    }

    /// <summary>Teksten i en oppgave serveren ikke tok imot, er lagt i kladden til «Ny oppgave».</summary>
    public event Action<string>? KladdLagtTilbake;

    /// <summary>To kladder etter hverandre på én linje.</summary>
    public static string SlaaSammenKladd(string foerst, string sa) => foerst.Trim().Length == 0 ? sa : foerst.TrimEnd() + " · " + sa;

    /// <summary>Serveren tok ikke imot en ny oppgave. Det Tor skrev, vises i banneret og ligger klart i «Ny oppgave».</summary>
    private void LeggTilbakeIKladden(VentendeOp op, SupabaseFeil feil)
    {
        // Endringer av en rad som ikke finnes, skal ikke sendes
        _ko.RemoveAll(o => o.Tabell == op.Tabell && o.RadId == op.RadId);
        SkrivKo();
        TaUt(t => t.Id == op.RadId);
        CacheSnart();
        if (Angre != null && (Angre.NyOppgaveId ?? Angre.OppgaveId) == op.RadId) Angre = null;
        string tittel = Json.Str(op.Felter["t"]) ?? "";
        if (Json.Str(op.Felter["origin"]) != "ios")
        {
            VisFeil("Oppgaven «" + tittel + "» ble ikke lagret.", feil);
            return;
        }
        string? lenke = Json.Str(((op.Felter["src"] as JsonArray)?.FirstOrDefault() as JsonObject)?["url"]);
        string tekst = string.Join(" · ", new[] { tittel, Json.Str(op.Felter["w"]), lenke }.Where(s => !string.IsNullOrWhiteSpace(s)));
        tekst = string.Join(" · ", tekst.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
        Valg.NyKladd = SlaaSammenKladd(Valg.NyKladd, tekst);
        VisFeil("Oppgaven «" + tittel + "» ble ikke lagret. Teksten ligger klar i «Ny oppgave».", feil);
        KladdLagtTilbake?.Invoke(tekst);
    }

    // ---- Det som sendes utenom køen ----

    private readonly List<Task> _direkte = new();

    /// <summary>Noe er på vei til serveren utenom køen: det Tor sa til Claude, eller et vedlegg.</summary>
    public bool Sender => _direkte.Count > 0;

    private async Task<T> Direkte<T>(Func<Task<T>> jobb)
    {
        var ferdig = new TaskCompletionSource();
        _direkte.Add(ferdig.Task);
        try { return await jobb(); }
        finally
        {
            _direkte.Remove(ferdig.Task);
            ferdig.SetResult();
        }
    }

    /// <summary>Før appen avsluttes: venter på det som er på vei, og sender køen. Det som ikke kom fram, ligger på disken.</summary>
    public async Task GjorFerdigAsync()
    {
        while (_direkte.Count > 0) await Task.WhenAll(_direkte.ToArray());
        if (Innlogget && HarVentende) await SendVentendeAsync();
    }

    /// <summary>Sender det som venter. Sant når alt kom fram.</summary>
    public async Task<bool> SendVentendeAsync()
    {
        while (_sending.Paagaar) await _sending.Vent();
        await SendKoAsync();
        bool handle = await Handle.SendForUtloggingAsync();
        return _ko.Count == 0 && handle;
    }

    // ---- Det som venter, legges oppå det som er hentet ----

    private IEnumerable<VentendeOp> KoMedSendt => (_sendtUnderLasting ?? new List<VentendeOp>()).Concat(_ko);

    private List<Oppgave> MedKo(List<Oppgave> fraDb) => MedKo(fraDb, "tasks", _oppgaver, t => t.Id, (t, f) => t.MedFelter(f), Oppgave.Les, false);
    private List<Ventende> MedKoVentende(List<Ventende> fraDb) =>
        MedKo(fraDb, "waiting", _ventende, v => v.Id, (v, f) => v.MedFelter(f), Ventende.Les, false);
    private List<Poengrad> MedKoPoeng(List<Poengrad> fraDb) => MedKo(fraDb, "wins", _poeng, p => p.Id, null, Poengrad.Les, false);
    private List<Husarbeid> MedKoHusarbeid(List<Husarbeid> fraDb) => MedKo(fraDb, "chore_log", _husarbeid, h => h.Id, null, LesHusarbeid, true);

    private Husarbeid? LesHusarbeid(JsonNode? n)
    {
        if (n is JsonObject o && o["at"] == null) o["at"] = _tid.NaaIso(); // tidspunktet settes av databasen
        return Husarbeid.Les(n);
    }

    private List<T> MedKo<T>(List<T> fraDb, string tabell, List<T> lokale, Func<T, string> id, Func<T, JsonObject, T>? flett, Func<JsonNode?, T?> les, bool forst)
        where T : Rad
    {
        List<VentendeOp> ops = KoMedSendt.Where(o => o.Tabell == tabell).ToList();
        if (ops.Count == 0) return fraDb;
        var liste = new List<T>(fraDb);
        foreach (VentendeOp op in ops)
        {
            int i = liste.FindIndex(r => id(r) == op.RadId);
            switch (op.Art)
            {
                case OpArt.SettInn when i < 0:
                    // Raden på skjermen, eller den i køen når appen ble lukket før hurtigbufferen ble skrevet
                    if ((lokale.FirstOrDefault(r => id(r) == op.RadId) ?? les(op.Felter.DeepClone())) is T ny)
                    {
                        if (forst) liste.Insert(0, ny);
                        else liste.Add(ny);
                    }
                    break;
                case OpArt.Slett when i >= 0:
                    liste.RemoveAt(i);
                    break;
                case OpArt.Oppdater when i >= 0 && flett != null:
                    liste[i] = flett(liste[i], op.Felter);
                    break;
            }
        }
        return liste;
    }
}
