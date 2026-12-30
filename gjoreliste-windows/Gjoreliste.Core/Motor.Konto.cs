using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

// Innlogging, innstillinger og plakaten.
public sealed partial class Motor
{
    /// <summary>Innstillingene for lista, felles for alle enhetene.</summary>
    public Innstillinger Innstillinger { get; private set; } = new();

    /// <summary>Øker når kontoen tømmes, så et svar som var underveis, ikke havner hos neste konto.</summary>
    private int _kontoNr;

    /// <summary>Lagringen til pausespillene: <c>new Tall2048(motor.Spillager)</c>.</summary>
    public Lokalt Spillager => _lokalt;

    // ---- Innstillinger ----

    /// <summary>Endrer innstillingene. Virker straks og går til de andre enhetene.</summary>
    public void EndreInnstillinger(Action<Innstillinger> endre)
    {
        Innstillinger ny = Innstillinger.Med(endre);
        if (ny.Equals(Innstillinger)) return;
        Innstillinger = ny;
        _lokalt.Sett("innstillinger", ny.TilJson());
        LagreConfig(Innstillingsrad, ny.Tekst);
        Ny();
        EtterEndring();
    }

    private void LagreConfig(string id, string tekst) =>
        IKo(VentendeOp.Oppdater("config", id, Json.Objekt(("tekst", tekst), ("oppdatert", _tid.NaaIso())), stempel: false));

    /// <summary>auto, pa eller av.</summary>
    public void SettModus(Eksperiment e, string modus) => EndreInnstillinger(i => i.SettSpill(e.Nokkel, modus));

    /// <summary>«Glem» en regel Claude har lært.</summary>
    public void Glem(string id)
    {
        IReadOnlyList<Laert> for_ = Laert;
        if (for_.All(l => l.Id != id)) return;
        SettLaert(for_.Where(l => l.Id != id).ToList());
        VisAngre("Glemt.", () => SettLaert(for_));
    }

    private void SettLaert(IReadOnlyList<Laert> l)
    {
        Laert = l;
        JsonArray a = Json.Liste(l);
        _lokalt.Sett("laert", a);
        LagreConfig(Laertrad, Json.Tekst(a));
        Meld();
    }

    // ---- Plakaten ----

    /// <summary>Plakaten som dekker gjøremålene i dag, eller null.</summary>
    public Plakat? Plakat => Innlogget ? Innstillinger.Plakat.Oppe(IDag) : null;

    /// <summary>Dagens plakat når den er tatt ned, så den kan settes opp igjen.</summary>
    public Plakat? PlakatTattNed => Innlogget && Innstillinger.Plakat.Nede == IDag ? Innstillinger.Plakat.Dagen(IDag) : null;

    /// <summary>«Ring meg»-oppgavene synes gjennom plakaten.</summary>
    public IReadOnlyList<Oppgave> PlakatOppgaver() => Apne(uansettTid: true).Where(t => t.Ring).ToList();

    public void SettPlakat(bool nede) => EndrePlakat(p => p.Nede = nede ? IDag : "");
    public void EndrePlakat(Action<PlakatValg> endre) => EndreInnstillinger(i => i.Plakat = i.Plakat.Med(endre));

    // ---- Innlogging ----

    /// <summary>
    /// Logger inn og henter lista. Gir en norsk feiltekst, eller null når det gikk. Er det samme konto som før (innloggingen
    /// gikk ut), beholdes endringene som venter. Trengs koden, er svaret tomt og <see cref="VenterPaaKode"/> sant.
    /// </summary>
    public async Task<string?> LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
    {
        try { await _api.Supabase.LoggInnAsync(epost.Trim(), passord, avbryt); }
        catch (SupabaseFeil feil) when (feil.KreverKode)
        {
            Meld();
            return null;
        }
        catch (SupabaseFeil feil) { return feil.Status is 400 or 401 or 422 ? "Feil e-post eller passord." : Norsk(feil); }
        await EtterInnloggingAsync();
        return null;
    }

    /// <summary>Passordet er godtatt, men koden fra kode-appen mangler. Lista og køen røres ikke før den er godtatt.</summary>
    public bool VenterPaaKode => _api.Supabase.VenterPaaKode;

    /// <summary>Fullfører innloggingen med koden og henter lista. Kaster <see cref="SupabaseFeil"/> med norsk tekst ved feil kode.</summary>
    public async Task BekreftKodeAsync(string kode, CancellationToken avbryt = default)
    {
        await _api.Supabase.BekreftKodeAsync(kode, avbryt);
        await EtterInnloggingAsync();
    }

    /// <summary>«Tilbake» fra koden.</summary>
    public void AvbrytKode()
    {
        _api.Supabase.AvbrytKode();
        Meld();
    }

    private async Task EtterInnloggingAsync()
    {
        string? ny = Konto;
        if (_lokalt.Str("konto") is string gammel && !string.Equals(gammel, ny, StringComparison.OrdinalIgnoreCase)) TomAlt();
        _lokalt.Sett("konto", ny);
        if (Feil != null) LukkFeil();
        Meld();
        await LastAsync();
    }

    /// <summary>
    /// Sender det som venter og logger ut. Er noe ikke sendt, logges det ikke ut og svaret er falskt, med mindre
    /// <paramref name="forkast"/> er valgt.
    /// </summary>
    public async Task<bool> LoggUtAsync(bool forkast = false)
    {
        if (!await SendVentendeAsync() && !forkast) return false;
        await _api.Supabase.LoggUtAsync();
        TomAlt();
        _lokalt.Sett("konto", null);
        return true;
    }

    /// <summary>Alt som hører til kontoen, tas bort fra PC-en.</summary>
    private void TomAlt()
    {
        _kontoNr++;
        foreach (Varsel v in Varsler()) TaVarsel(v.OppgaveId);
        _liveVenter?.Cancel();
        _cacheVenter?.Cancel();
        _cacheVenter = null;
        _endredeTabeller.Clear();
        _ko.Clear();
        _egne.Clear();
        _ventende = new();
        _poeng = new();
        _moter = new();
        _husarbeid = new();
        _prosjekter = new();
        _hendelser = new();
        _spill = new();
        _si = new();
        _uker.Clear();
        _siHold.Clear();
        _siHoldKort.Clear();
        _siFeil.Clear();
        _klarApen.Clear();
        _nadd = new();
        _spillHentet = DateTimeOffset.MinValue;
        _dagHentet = null;
        _visHjemmeLikevel = false;
        Tellere = Array.Empty<Teller>();
        Personer = Array.Empty<string>();
        Laert = Array.Empty<Laert>();
        (Plan, _hjemmeMal, SidenSist, Angre, Feil, Sporsmal) = (null, null, null, null, null, null);
        Innstillinger = new Innstillinger();
        foreach (string k in new[] { "innstillinger", "dagsmalPlan", "hjemmeMal", "dagsmalNadd", "personer", "laert", "ajourHist", "sidenSistDag", "sidenSistSett", "sidenSistVist", "varsler", "kjenteKalendere" })
            _lokalt.Sett(k, null);
        Valg.TomKladder();
        GlemServerRader();
        Handle.TomAlt();
        _disk.Slett(KoFil);
        _disk.Slett(CacheFil);
        SettOppgaver(new());
    }

    /// <summary>Vinduet er hentet fram: hent det nyeste og se hva som er gjort imens.</summary>
    public async Task HentFramAsync()
    {
        await LastAsync();
        if (Innlogget) SjekkSidenSist();
    }
}
