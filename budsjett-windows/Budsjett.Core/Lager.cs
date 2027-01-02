using System.Text.Json;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Budsjett.Core;

/// <summary>En feil til feilloggen (<c>app_feil</c>). Meldingen er den Tor fikk se.</summary>
/// <param name="Loggtekst">Det som skal i loggen når meldingen har beløp eller navn i seg.</param>
public sealed record Feilmelding(string Melding, string Kode, string? Detaljer, string? Loggtekst = null);

/// <summary>Et skjema eller felt som kan stå åpent med noe som ikke er lagret når appen avsluttes.</summary>
internal interface IApentSkjema
{
    void LagreVedAvslutning();
}

/// <summary>
/// Tilstanden i Budsjett: tallene for måneden, køen uten nett, feilbanneret og angre-boblen. Alle sidene bygger på denne.
/// Alt kalles fra skjermens tråd; nettkall går i bakgrunnen og kommer tilbake dit.
/// </summary>
public sealed partial class Lager : Observerbar
{
    private readonly ISupabase _supabase;
    private readonly Ko _kofil;
    private readonly IKlokke _klokke;
    private readonly Innstillingsfil<Innstillinger> _innstillinger;
    private readonly SynchronizationContext? _skjermtrad = SynchronizationContext.Current;
    private readonly List<IApentSkjema> _apneSkjemaer = new();

    /// <param name="mappe">Mappa for lagrede svar og køen, vanligvis <c>Appmapper.Data</c>.</param>
    public Lager(ISupabase supabase, string mappe, Innstillingsfil<Innstillinger> innstillinger, IFilvern? vern = null, IKlokke? klokke = null)
    {
        _supabase = supabase;
        _innstillinger = innstillinger;
        _klokke = klokke ?? new Systemklokke();
        Api = new BudsjettApi(supabase, new Mellomlager(Path.Combine(mappe, "mellomlager"), vern));
        _kofil = new Ko(Path.Combine(mappe, "budsjett-ko.json"), vern);
        _eier = supabase.Konto ?? (innstillinger.Verdi.Epost is { Length: > 0 } epost ? epost : null);
        // En endring uten eier er fra før kontoen ble lagret med, og tilhører den som brukte appen sist
        Endring Eid(Endring e) => e.Konto == null ? e with { Konto = _eier } : e;
        _ko = _kofil.Les().Select(Eid).ToList();
        _usikre.AddRange(_kofil.LesUsikre().Select(Eid));
        _andres.AddRange(_ko.Where(e => !ErMin(e)));
        _ko = _ko.Where(ErMin).ToList();
        _maned = ManedVedStart();
        _innlogget = supabase.ErInnlogget;
        supabase.InnloggingEndret += (_, _) => PaSkjermen(() =>
        {
            if (!supabase.ErInnlogget) Innlogget = false;
        });
        Planlagte = new Planlagte(this);
        // Tallene fra sist vises med en gang; ferske hentes etterpå
        if (Innlogget) VisLagret();
    }

    public BudsjettApi Api { get; }
    public Planlagte Planlagte { get; }
    public Innstillinger Innstillinger => _innstillinger.Verdi;
    public void LagreInnstillinger() => _innstillinger.Lagre();
    public DateTimeOffset Naa => _klokke.Naa;
    internal IKlokke Klokke => _klokke;
    public DateOnly DenneManed => Dato.Maned(_klokke.Naa);
    /// <summary>E-posten til den som er logget inn.</summary>
    public string? Konto => _supabase.Konto;

    /// <summary>En transaksjon, kategori eller konto er lagret eller endret et annet sted. Åpne lister henter på nytt.</summary>
    public event EventHandler? TransaksjonerEndret;
    /// <summary>En feil er vist. Appen sender den til feilloggen.</summary>
    public event Action<Feilmelding>? FeilOppstod;

    internal void MeldEndret() => TransaksjonerEndret?.Invoke(this, EventArgs.Empty);

    private void PaSkjermen(Action f)
    {
        if (_skjermtrad == null || SynchronizationContext.Current == _skjermtrad) f();
        else _skjermtrad.Post(_ => f(), null);
    }

    // ---- Innlogging ----

    private bool _innlogget;
    public bool Innlogget { get => _innlogget; private set => Sett(ref _innlogget, value); }

    /// <summary>
    /// Logger inn og henter tallene. Gir false når det ikke gikk; banneret viser hvorfor. Trengs koden, er svaret false uten
    /// feil, og <see cref="VenterPaaKode"/> er sant.
    /// </summary>
    public async Task<bool> LoggInnAsync(string epost, string passord)
    {
        epost = epost.Trim().ToLowerInvariant();
        try { await _supabase.LoggInnAsync(epost, passord); }
        catch (SupabaseFeil e) when (e.KreverKode)
        {
            if (!_viktig) Feil = null;
            return false;
        }
        catch (SupabaseFeil e) when (e is { UtenNett: false, Status: 400 or 401 or 403 })
        {
            SettFeil("Feil e-post eller passord.", $"Innloggingen (Supabase) · kode {e.Status}", null);
            return false;
        }
        catch (Exception e)
        {
            // Meldingen fra felleskoden er alt på norsk
            SettFeil(Feiltekst.Norsk(e), "Innloggingen (Supabase) · " + Feiltekst.Kode(e), null);
            return false;
        }
        await EtterInnloggingAsync(epost);
        return true;
    }

    /// <summary>Passordet er godtatt, men koden fra kode-appen mangler. Tallene og køen røres ikke før den er godtatt.</summary>
    public bool VenterPaaKode => _supabase.VenterPaaKode;

    /// <summary>Fullfører innloggingen med koden og henter tallene. Kaster <see cref="SupabaseFeil"/> med norsk tekst ved feil kode.</summary>
    public async Task BekreftKodeAsync(string kode)
    {
        await _supabase.BekreftKodeAsync(kode);
        await EtterInnloggingAsync(_supabase.Konto ?? _eier ?? "");
    }

    /// <summary>«Tilbake» fra koden.</summary>
    public void AvbrytKode() => _supabase.AvbrytKode();

    private async Task EtterInnloggingAsync(string epost)
    {
        Innstillinger.Epost = epost;
        LagreInnstillinger();
        if (!_viktig) Feil = null;
        var konto = _supabase.Konto ?? epost;
        if (!SammeKonto(konto, _eier)) TomTallene();   // en annen konto: de gamle tallene er ikke dens
        _eier = konto;
        FordelKoen();
        Innlogget = true;
        VisLagret();
        await LastAsync();
    }

    private bool _loggUtNarSendt;
    /// <summary>Tor har valgt «Logg ut når de er sendt». Logger ut så snart køen er tom.</summary>
    public bool LoggUtNarSendt { get => _loggUtNarSendt; private set => Sett(ref _loggUtNarSendt, value); }

    /// <summary>
    /// Sender det som venter, og logger ut når det er lagret. Sier serveren nei til noe, blir Tor stående innlogget med
    /// beskjeden, ellers ville den blitt borte sammen med tallene.
    /// </summary>
    public async Task LoggUtNarKoErSendtAsync()
    {
        LoggUtNarSendt = true;
        LeggVentendeIKo();
        await SendKoAsync();
        if (LoggUtNarSendt && Ko.Count == 0 && !Sender) await LoggUtAsync();
    }

    /// <summary>En sletting eller godkjenning som venter på angre-tiden, går i køen med en gang.</summary>
    private void LeggVentendeIKo()
    {
        Avslutter = true;
        try { FullforVentende(); }
        finally { Avslutter = false; }
    }

    /// <summary>Logger ut og sletter tallene og køen på PC-en. Spør først når <see cref="Ko"/> ikke er tom.</summary>
    public async Task LoggUtAsync()
    {
        FullforVentende(utfor: false);
        LoggUtNarSendt = false;
        Innlogget = false;
        _utgave++;
        TomTallene();
        Feil = null;
        _usikre.RemoveAll(ErMin);
        SettKo(Array.Empty<Endring>());
        _eier = null;
        LagreInnstillinger();
        try { await _supabase.LoggUtAsync(); }
        catch (Exception e) when (e is not OutOfMemoryException) { /* innloggingen er glemt på PC-en uansett */ }
    }

    private void TomTallene()
    {
        _apneSkjemaer.Clear();
        Oversikt = null;
        Kategorier = Array.Empty<KategoriInfo>();
        Grupper = Array.Empty<GruppeInfo>();
        SkjulteKontoer = Array.Empty<SkjultKonto>();
        Planlagte.Tom();
        _slettet.Clear();
        _godtatt.Clear();
        _sistHentet = DateTimeOffset.MinValue;
        Frakoblet = null;
        Api.Lager.SlettAlt();
        Innstillinger.Forhandshentet = null;
    }

    // ---- Måneden ----

    private DateOnly _maned;
    /// <summary>Måneden som vises (dag 1).</summary>
    public DateOnly Maned
    {
        get => _maned;
        private set
        {
            if (!Sett(ref _maned, value)) return;
            Meld(nameof(ManedNavn));
            Meld(nameof(ErFramtid));
            Meld(nameof(TallForManeden));
            ManedFeilet = !Innlogget && !TallForManeden;
            HuskManed();
        }
    }
    public string ManedIso => Dato.Iso(_maned);
    public string ManedNavn => Fmt.Maned(_maned);
    public bool ErFramtid => _maned > DenneManed;

    private void HuskManed()
    {
        Innstillinger.Maned = ManedIso;
        Innstillinger.ManedVarNaa = _maned == DenneManed;
        LagreInnstillinger();
    }

    /// <summary>
    /// Appen åpner der Tor var. Sto han i måneden som var «nå», åpner den i den nye etter et månedsskifte. Ellers ville
    /// januarlønna blitt fordelt i desember.
    /// </summary>
    private DateOnly ManedVedStart() =>
        Dato.Les(Innstillinger.Maned) is { } sist && !Innstillinger.ManedVarNaa ? Dato.ForsteIManed(sist) : DenneManed;

    private CancellationTokenSource? _manedLasting;

    /// <summary>Bytter måned med en gang. Tallene hentes først når Tor har sluttet å trykke.</summary>
    public Task ByttManed(int antall) => GaTilManed(_maned.AddMonths(antall));
    public Task GaTilDenneManed() => GaTilManed(DenneManed);

    public async Task GaTilManed(DateOnly maned)
    {
        Maned = Dato.ForsteIManed(maned);
        _manedLasting?.Cancel();
        var stopp = _manedLasting = new CancellationTokenSource();
        VisLagret();
        try { await _klokke.Vent(TimeSpan.FromMilliseconds(250), stopp.Token); }
        catch (OperationCanceledException) { return; }
        if (!stopp.IsCancellationRequested) await LastAsync();
    }

    // ---- Tallene ----

    private Oversikt? _oversikt;
    /// <summary>Budsjettet som vises, med køen lagt på. Kan gjelde en annen måned enn <see cref="Maned"/> til tallene er hentet.</summary>
    public Oversikt? Oversikt
    {
        get => _oversikt;
        internal set
        {
            var for_ = TallForManeden;
            if (Sett(ref _oversikt, value) && for_ != TallForManeden) Meld(nameof(TallForManeden));
        }
    }

    private IReadOnlyList<KategoriInfo> _kategorier = Array.Empty<KategoriInfo>();
    public IReadOnlyList<KategoriInfo> Kategorier { get => _kategorier; internal set { if (Sett(ref _kategorier, value)) RegnValgbare(); } }
    private IReadOnlyList<GruppeInfo> _grupper = Array.Empty<GruppeInfo>();
    public IReadOnlyList<GruppeInfo> Grupper { get => _grupper; internal set { if (Sett(ref _grupper, value)) RegnValgbare(); } }

    private IReadOnlyList<Valggruppe> _valgbare = Array.Empty<Valggruppe>();
    /// <summary>Kategoriene Tor kan velge på en transaksjon, gruppert som i budsjettet.</summary>
    public IReadOnlyList<Valggruppe> Valgbare { get => _valgbare; private set => Sett(ref _valgbare, value); }
    private void RegnValgbare() => Valgbare = _grupper.Where(g => !g.Skjult)
        .Select(g => new Valggruppe(g, _kategorier.Where(k => k.GruppeId == g.Id && !k.Skjult && k.Spesial == null).ToList()))
        .Where(v => v.Kategorier.Count > 0).ToList();

    /// <summary>«Inntekt – klar til fordeling»</summary>
    public KategoriInfo? InntektKategori => _kategorier.FirstOrDefault(k => k.Spesial == "inntekt");
    public const string InntektNavn = "Inntekt – klar til fordeling";
    public string? KategoriNavn(string? id) => id == null ? null : _kategorier.FirstOrDefault(k => k.Id == id)?.Navn;
    public IReadOnlyList<Konto> Kontoer => _oversikt?.Kontoer ?? Array.Empty<Konto>();
    public IReadOnlyList<BudsjettKategori> KategorierIBudsjett => _oversikt?.Kategorier.ToList() ?? new List<BudsjettKategori>();

    private bool _laster;
    public bool Laster { get => _laster; private set => Sett(ref _laster, value); }

    private DateTimeOffset? _frakoblet;
    /// <summary>Satt når tallene kommer fra PC-en: når de ble hentet, eller <see cref="DateTimeOffset.MinValue"/> når endringer venter.</summary>
    public DateTimeOffset? Frakoblet { get => _frakoblet; private set { if (Sett(ref _frakoblet, value)) Meld(nameof(FrakobletTekst)); } }
    public string? FrakobletTekst => _frakoblet is not { } f ? null
        : f == DateTimeOffset.MinValue ? "Uten nett – endringer venter" : "Uten nett – tall fra " + Fmt.Tidspunkt(f, Naa);

    private DateTimeOffset _sistHentet = DateTimeOffset.MinValue;

    private Oversikt MedKo(Oversikt o)
    {
        var alle = Api.Lager.AlleTransaksjoner();
        // Et beløp som er på vei nå, vises også. Ellers hoppet det tilbake når tallene kom først
        foreach (var e in _ko.Concat(_underveis.Where(u => SetterBelop(u) && _ko.All(k => k.Id != u.Id))).OrderBy(e => e.Nr)) o = Core.Ko.Anvend(e, o, alle);
        return o;
    }

    /// <summary>Viser det som sist ble hentet for måneden. Gjør ingenting når ingenting er lagret.</summary>
    private void VisLagret()
    {
        if (Api.Lager.Hent("oversikt", new JsonObject { ["maned"] = ManedIso }) is { } l && Oversikt.Les(l.Data) is { } o) Oversikt = MedKo(o);
        if (_kategorier.Count == 0 && Api.Lager.Hent("kategorier", new JsonObject()) is { } k) TaKategorier(k.Data);
    }

    private void TaKategorier(JsonElement data)
    {
        Kategorier = data.Liste("kategorier", KategoriInfo.Les);
        Grupper = data.Liste("grupper", GruppeInfo.Les);
    }

    /// <summary>Henter tallene for måneden som vises. Kommer svaret etter at måneden er byttet, forkastes det.</summary>
    public async Task LastAsync()
    {
        if (!Innlogget) return;
        if (_ko.Count > 0) await SendKoAsync(fraHenting: true);
        if (!Innlogget) return;
        var skrevet = _skrevet;
        ManedFeilet = false;
        Laster = true;
        _lastinger++;
        var maned = _maned;
        try
        {
            var oversikt = Api.KallAsync("oversikt", new JsonObject { ["maned"] = Dato.Iso(maned) });
            var kategorier = Api.KallAsync("kategorier");
            await Task.WhenAll(oversikt, kategorier);
            if (maned != _maned || !Innlogget) return;
            // Noe ble lagret mens tallene var på vei: de kan være fra før det
            if (skrevet != _skrevet)
            {
                if (_lastinger == 1) await LastAsync();
                return;
            }
            var svar = await oversikt;
            var o = Oversikt.Les(svar.Data) ?? throw BudsjettFeil.UkjentSvar();
            // Endringer som fortsatt venter, legges oppå. Ellers hoppet tallene tilbake til de gamle
            Oversikt = MedKo(o);
            TaKategorier((await kategorier).Data);
            Frakoblet = svar.Frakoblet ?? (_ko.All(k => _underveis.Any(u => u.Kolliderer(k))) ? null : DateTimeOffset.MinValue);
            if (svar.Frakoblet != null) return;
            _sistHentet = Naa;
            VisUsikre();
            if (Feil != null && _feilFraHenting) Feil = null;
            if (_ko.Count == 0) _ = ForhandsHentAsync();
        }
        catch (Exception e)
        {
            Vis(e, LastAsync, fraHenting: true);
            if (maned == _maned) ManedFeilet = !TallForManeden;
        }
        finally { Laster = --_lastinger > 0; }
    }
    private bool _manedFeilet;
    /// <summary>Tallene for måneden i tittelen kunne ikke hentes. Vis «Prøv igjen» i stedet for et hjul som aldri stopper.</summary>
    public bool ManedFeilet { get => _manedFeilet; private set => Sett(ref _manedFeilet, value); }
    private int _lastinger;

    /// <summary>
    /// Ved oppstart og når vinduet kommer fram: henter på nytt og fører planlagte som har forfalt. Ikke når en henting pågår,
    /// eller når forrige er under 30 sekunder gammel og ingenting venter.
    /// </summary>
    public async Task FramkomstAsync()
    {
        _lukkes = false;   // avloggingen ble avbrutt
        if (!Innlogget) return;
        if (_maned != DenneManed && Innstillinger.ManedVarNaa)
        {
            // Appen har stått åpen over et månedsskifte
            Maned = DenneManed;
            VisLagret();
            _sistHentet = DateTimeOffset.MinValue;
        }
        if (Laster || (_ko.Count == 0 && Naa - _sistHentet <= TimeSpan.FromSeconds(30))) return;
        await LastAsync();
        if (Innlogget) await Planlagte.KjorForfalteAsync();
    }

    /// <summary>Nettet er tilbake (fra Windows): sender køen.</summary>
    public Task NettetErTilbakeAsync() => _ko.Count > 0 && Innlogget ? LastAsync() : Task.CompletedTask;

    private bool _synker;
    /// <summary>Bankene hentes nå.</summary>
    public bool Synker { get => _synker; private set => Sett(ref _synker, value); }

    /// <summary>«Hent fra banken»</summary>
    public async Task SynkAsync()
    {
        if (Synker) return;
        Synker = true;
        try
        {
            await Api.KallAsync("synk", new JsonObject { ["fra_app"] = true });
            await LastAsync();
            MeldEndret();
        }
        catch (Exception e) { Vis(e, SynkAsync); }
        finally { Synker = false; }
    }

    private bool _forhandsHenter;

    /// <summary>Henter de siste 12 månedene i bakgrunnen (høyst hver 6. time), så alt kan leses uten nett.</summary>
    internal async Task ForhandsHentAsync()
    {
        if (_forhandsHenter || Naa - (Innstillinger.Forhandshentet ?? DateTimeOffset.MinValue) <= TimeSpan.FromHours(6)) return;
        _forhandsHenter = true;
        try
        {
            using var plass = new SemaphoreSlim(4);
            async Task<Svar?> Hent(string handling, JsonObject body)
            {
                await plass.WaitAsync();
                try { return await Api.KallAsync(handling, body); }
                catch (BudsjettFeil) { return null; }
                finally { plass.Release(); }
            }
            var naa = DenneManed;
            var andre = Enumerable.Range(-11, 13).Select(n => Hent("oversikt", new JsonObject { ["maned"] = Dato.Iso(naa.AddMonths(n)) }))
                .Concat(new[] { "plan", "undergrupper", "regler", "koblinger", "planlagte" }.Select(h => Hent(h, new JsonObject())))
                .Append(Hent("historikk", Historikk.Foresporsel())).ToList();
            var maneder = await Task.WhenAll(Enumerable.Range(-11, 12)
                .Select(n => Hent("transaksjoner", new JsonObject { ["maned"] = Dato.Iso(naa.AddMonths(n)), ["limit"] = 1000 })));
            await Task.WhenAll(andre);
            // Bare når alle månedene kom ferske: ellers ville rader manglet uten at noen så det
            if (!Innlogget || maneder.Any(m => m == null || m.Frakoblet != null)) return;
            var alle = maneder.SelectMany(m => m!.Data.Liste("transaksjoner", Transaksjon.Les)).ToList();
            Api.Lager.LagreAlle(Core.Ko.AnvendPaRader(_ko, alle));
            Innstillinger.Forhandshentet = Naa;
            LagreInnstillinger();
        }
        catch (OperationCanceledException) { }
        finally { _forhandsHenter = false; }
    }

    /// <summary>Transaksjoner etter filter, med køen lagt på. Null når hentingen feilet (banneret viser feilen).</summary>
    internal async Task<IReadOnlyList<Transaksjon>?> TransaksjonerAsync(JsonObject filter, Func<Task>? provIgjen = null)
    {
        try
        {
            var svar = await Api.KallAsync("transaksjoner", filter);
            return MedKo(svar.Data.Liste("transaksjoner", Transaksjon.Les), filter);
        }
        catch (Exception e)
        {
            Vis(e, provIgjen, fraHenting: true);
            return null;
        }
    }

    /// <summary>Alle sidene av et filter, 1000 rader om gangen, så eldre rader aldri mangler uten at det synes.</summary>
    internal async Task<IReadOnlyList<Transaksjon>?> AlleSiderAsync(JsonObject filter, Func<Task>? provIgjen = null)
    {
        const int side = 1000;
        var alle = new List<Transaksjon>();
        for (var offset = 0; ; offset += side)
        {
            var f = filter.DeepClone().AsObject();
            f["limit"] = side;
            f["offset"] = offset;
            Svar svar;
            try { svar = await Api.KallAsync("transaksjoner", f); }
            catch (Exception e)
            {
                Vis(e, provIgjen, fraHenting: true);
                return null;
            }
            alle.AddRange(svar.Data.Liste("transaksjoner", Transaksjon.Les));
            var antall = svar.Data.Felt("transaksjoner") is { ValueKind: JsonValueKind.Array } a ? a.GetArrayLength() : 0;
            // Kommer det en ny rad mens sidene hentes, kan samme rad stå på to sider
            if (antall < side) return MedKo(alle.DistinctBy(t => t.Id).ToList(), filter);
        }
    }

    /// <summary>Det som ligger på PC-en for filteret, eller null.</summary>
    internal IReadOnlyList<Transaksjon>? LagredeTransaksjoner(JsonObject filter) =>
        Api.Lagret("transaksjoner", filter) is { } s ? MedKo(s.Data.Liste("transaksjoner", Transaksjon.Les), filter) : null;

    private IReadOnlyList<Transaksjon> MedKo(IReadOnlyList<Transaksjon> liste, JsonObject filter)
    {
        if (_ko.Count == 0) return liste;
        var rort = _ko.Where(e => e.Handling == "transaksjon_lagre").SelectMany(e => new[] { (string?)e.Body["id"], (string?)e.Body["ny_id"] }).ToHashSet();
        var ny = Core.Ko.AnvendPaRader(_ko, liste)
            .Where(t => !rort.Contains(t.Id) || Mellomlager.Utvalg(new[] { t }, filter).Any())
            .Select(t => t is { KategoriId: not null, Kategori: null } ? t with { Kategori = KategoriNavn(t.KategoriId) } : t)
            .Select(t => t.Konto == null ? t with { Konto = Kontoer.FirstOrDefault(k => k.Id == t.KontoId)?.Navn } : t)
            .Select(t => t is { OverforingKontoId: { } o, OverforingKonto: null } ? t with { OverforingKonto = Kontoer.FirstOrDefault(k => k.Id == o)?.Navn } : t);
        // Bare det køen kan ha endret, filtreres på nytt. Resten av filteret kan serveren mer om enn PC-en
        var status = new JsonObject();
        foreach (var n in new[] { "kategori_id", "ikke_godkjent", "ukategorisert" })
            if (filter[n] is { } v) status[n] = v.DeepClone();
        return Mellomlager.Utvalg(ny, status).ToList();
    }

    // ---- Feilbanneret ----

    private string? _feil;
    /// <summary>Teksten i feilbanneret, eller null.</summary>
    public string? Feil
    {
        get => _feil;
        private set
        {
            if (value == null)
            {
                _provIgjen = null;
                _feilFraHenting = _viktig = false;
                FeilKode = null;
            }
            Sett(ref _feil, value);
            Meld(nameof(KanProveIgjen));
        }
    }
    private string? _feilKode;
    /// <summary>Tjenesten og feilkoden under teksten.</summary>
    public string? FeilKode { get => _feilKode; private set => Sett(ref _feilKode, value); }

    private Func<Task>? _provIgjen;
    private bool _feilFraHenting;
    public bool KanProveIgjen => _feil != null && _provIgjen != null;
    public void LukkFeil() => Feil = null;

    /// <summary>«Prøv igjen» gjør det som feilet på nytt, ikke bare hentingen av tallene.</summary>
    public async Task ProvIgjenAsync()
    {
        var f = _provIgjen;
        Feil = null;
        if (f != null) await f();
    }

    /// <summary>Øker for hver feil, også når teksten er den samme som sist.</summary>
    public int FeilNr { get; private set; }
    /// <summary>Banneret sier fra om noe som ikke ble lagret, eller kanskje ble det. Det skal ikke forsvinne av seg selv.</summary>
    private bool _viktig;

    private void SettFeil(string melding, string kode, string? detaljer, Func<Task>? provIgjen = null, bool fraHenting = false, bool viktig = false, string? logg = null)
    {
        FeilNr++;
        if (_viktig && _feil is { } forrige)
        {
            if (fraHenting) return;
            melding = forrige.Contains(melding, StringComparison.Ordinal) ? forrige : forrige + "\n" + melding;
            viktig = true;
        }
        _viktig = viktig;
        _provIgjen = provIgjen;
        _feilFraHenting = fraHenting;
        FeilKode = kode;
        Feil = melding;
        FeilOppstod?.Invoke(new Feilmelding(melding, kode, detaljer, logg));
    }

    /// <summary>Viser feilen. Avbrutt henting er ikke en feil, og manglende innlogging viser innloggingen.</summary>
    internal void Vis(Exception e, Func<Task>? provIgjen = null, bool fraHenting = false)
    {
        if (e is OperationCanceledException) return;
        var f = BudsjettFeil.Fra(e, _supabase.ErInnlogget);
        if (f.Type == Feiltype.IkkeInnlogget)
        {
            Innlogget = false;
            return;
        }
        SettFeil(f.Message, f.Kode, f.InnerException?.ToString() ?? f.ToString(), provIgjen, fraHenting);
    }

    /// <summary>Beløpet i feltet kan ikke leses: si fra i stedet for å hoppe over det.</summary>
    internal void UgyldigBelop(string tekst) =>
        SettFeil($"Fant ikke et beløp i «{tekst.Trim()}». Skriv f.eks. 1 500 eller -30 000.", "Budsjett · beløp", null, logg: "Fant ikke et beløp i feltet.");
    internal void UgyldigRente(string tekst) => SettFeil($"Fant ikke en rente i «{tekst.Trim()}». Skriv f.eks. 5,25.", "Budsjett · rente", null);

    // ---- Køen ----

    private IReadOnlyList<Endring> _ko;
    /// <summary>Endringene som venter på nett.</summary>
    public IReadOnlyList<Endring> Ko { get => _ko; private set => Sett(ref _ko, value); }
    private bool _senderKo;
    private DateTimeOffset _sisteKoForsok = DateTimeOffset.MinValue;
    private DateTimeOffset _sistSkrevet = DateTimeOffset.MinValue;

    private void SettKo(IReadOnlyList<Endring> ko)
    {
        Ko = ko;
        LagreKoen();
    }

    /// <summary>
    /// Endringer som gir dobbel virkning om de utføres to ganger. Nye rader har <c>ny_id</c>, så serveren kjenner dem igjen.
    /// </summary>
    internal static bool KanIkkeGjentas(string handling, JsonObject body) => handling switch
    {
        "flytt" => true,
        "transaksjon_lagre" => body["id"] == null && body["ny_id"] == null,
        _ => false,
    };

    /// <summary>Det som ikke skal sendes av seg selv senere: det ville gitt dobbel virkning, eller kommet overraskende.</summary>
    private static bool SendesIkkeSenere(Endring e) => e.Handling is "fordel_smart" or "fordel_ki" or "skill_ut" or "avstem" || KanIkkeGjentas(e.Handling, e.Body);

    // Endringer får et løpenummer når de gjøres. Køen holdes i den rekkefølgen, uansett hvilket svar som kommer først
    private long _nr;
    private readonly Dictionary<string, long> _sistSkrevetTil = new();
    /// <summary>Sendt, men uten svar ennå.</summary>
    private readonly List<Endring> _underveis = new();
    /// <summary>Kan være utført og kan ikke sendes igjen. Tor må få se tallene og vite om det.</summary>
    private readonly List<Endring> _usikre = new();
    /// <summary>Venter på at en annen konto logger inn igjen.</summary>
    private readonly List<Endring> _andres = new();
    private readonly HashSet<string> _ikkeLagret = new();
    /// <summary>Den som eier tallene og endringene, også etter at innloggingen har gått ut.</summary>
    private string? _eier;
    /// <summary>Øker ved utlogging: det som var på vei da, er kastet.</summary>
    private int _utgave;
    /// <summary>Øker når serveren har lagret noe, så tall hentet før det, ikke vises etterpå.</summary>
    private int _skrevet;
    /// <summary>Appen lukkes: ingen ser beskjedene, så de spares til neste start.</summary>
    private bool _lukkes;

    /// <summary>Noe er på vei til serveren akkurat nå.</summary>
    public bool Sender => _underveis.Count > 0 || _senderKo;

    private static bool SammeKonto(string? a, string? b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
    private bool ErMin(Endring e) => SammeKonto(e.Konto, _eier);

    private Endring Ny(string handling, JsonObject body)
    {
        var e = new Endring { Handling = handling, Body = body.DeepClone().AsObject(), Maned = (string?)body["maned"], Konto = _eier, Nr = ++_nr };
        foreach (var n in e.Berorer) _sistSkrevetTil[n] = e.Nr;
        return e;
    }

    private bool FinnesNyere(Endring e) => _sistSkrevetTil.Any(p => p.Value > e.Nr && e.Berorer.Any(b => Endring.Likt(b, p.Key)));

    /// <summary>Skriver køen til disken. En flytting som er på vei, står for seg selv: den skal aldri sendes av seg selv igjen.</summary>
    private void LagreKoen(bool stille = false)
    {
        if (_samler) return;
        var sendes = _underveis.Where(SendesIkkeSenere).ToList();
        var ko = _ko.Where(e => sendes.All(s => s.Id != e.Id)).Concat(_andres).ToList();
        if (!_kofil.Skriv(ko, _usikre.Concat(sendes).DistinctBy(e => e.Id).ToList()) && !stille)
            SettFeil("Endringen kunne ikke lagres på PC-en. Hold appen åpen til den er sendt.", "Budsjett · køen", null);
    }

    private bool _samler;

    /// <summary>Flere endringer lagres på disken i én omgang: alle eller ingen, og uten å stoppe skjermen for hver av dem.</summary>
    private void SamletIKo(Action leggInn)
    {
        _samler = true;
        try { leggInn(); }
        finally
        {
            _samler = false;
            LagreKoen();
        }
    }

    private void FjernFraKoen(string id)
    {
        _andres.RemoveAll(e => e.Id == id);
        SettKo(_ko.Where(e => e.Id != id).ToList());
    }

    /// <summary>Deler endringene mellom den som er logget inn, og andre som har brukt PC-en.</summary>
    private void FordelKoen()
    {
        var alle = _ko.Concat(_andres).ToList();
        _andres.Clear();
        _andres.AddRange(alle.Where(e => !ErMin(e)));
        SettKo(alle.Where(ErMin).ToList());
    }

    private enum Utfall { Vent, Usikker, Avvist, Ukjent }

    private static Utfall Vurder(BudsjettFeil f, Endring e)
    {
        if (f.Type == Feiltype.IkkeInnlogget || f.SikkertIkkeSendt) return Utfall.Vent;
        if (f.Avvist) return Utfall.Avvist;
        // Et tidsavbrudd eller en feil på serveren kan komme etter at pengene er flyttet
        if (KanIkkeGjentas(e.Handling, e.Body)) return f.Type == Feiltype.Server && f.Status is >= 400 and < 500 and not 408 ? Utfall.Ukjent : Utfall.Usikker;
        return f.Type == Feiltype.Nett || f.Midlertidig ? Utfall.Vent : Utfall.Ukjent;
    }

    /// <summary>
    /// Sender en endring og følger den til svaret er kommet, så avslutningen vet om den. Kaster <see cref="BudsjettFeil"/>.
    /// Alt som endrer noe på serveren, går gjennom her eller <see cref="SendKoAsync"/>.
    /// </summary>
    internal Task<Svar> SendNaAsync(string handling, JsonObject body) => SendNaAsync(Ny(handling, body));

    private async Task<Svar> SendNaAsync(Endring e)
    {
        _underveis.Add(e);
        if (SendesIkkeSenere(e)) LagreKoen(stille: true);
        try
        {
            var svar = await Api.KallAsync(e.Handling, e.Body);
            _sistSkrevet = Naa;
            _skrevet++;
            // Appen ble bedt om å lukke imens, og la den i køen
            if (_ko.Concat(_andres).Any(k => k.Id == e.Id)) FjernFraKoen(e.Id);
            return svar;
        }
        finally { ErFerdig(e); }
    }

    private void ErFerdig(Endring e)
    {
        _underveis.RemoveAll(k => k.Id == e.Id);
        if (SendesIkkeSenere(e)) LagreKoen(stille: true);
        // Det som ventet på dette svaret, kan gå nå. Kom det ikke noe svar, ligger den først i køen
        if (_ko.Any(k => k.Nr > e.Nr) && _ko.All(k => k.Id != e.Id)) Start(LastAsync);
    }

    /// <summary>
    /// Sender en endring. Uten nett legges den i køen og regnes ut på PC-en med en gang. Gir false når den ikke ble lagret;
    /// da viser banneret hvorfor. Er noe som gjelder det samme på vei, venter den på tur, så siste endring alltid vinner.
    /// </summary>
    internal Task<bool> SkrivAsync(string handling, JsonObject body) => SkrivAsync(Ny(handling, body));

    private async Task<bool> SkrivAsync(Endring e)
    {
        if (_ko.Count > 0 || _underveis.Any(u => u.Kolliderer(e)))
        {
            LeggIKo(e);
            // Høyst hvert 15. sekund, så ikke hvert trykk venter på et nett som er borte
            if (Naa - _sisteKoForsok > TimeSpan.FromSeconds(15)) await SendKoAsync();
            return !_ikkeLagret.Remove(e.Id);
        }
        var utgave = _utgave;
        BudsjettFeil? f = null;
        var utfall = Utfall.Vent;
        _underveis.Add(e);
        if (SendesIkkeSenere(e)) LagreKoen(stille: true);
        try
        {
            await Api.KallAsync(e.Handling, e.Body);
            _sistSkrevet = Naa;
            _skrevet++;
            // Appen ble bedt om å lukke imens, og la den i køen
            if (_ko.Concat(_andres).Any(k => k.Id == e.Id)) FjernFraKoen(e.Id);
        }
        catch (OperationCanceledException) { return false; }
        catch (Exception x)
        {
            if (utgave != _utgave) return false;   // logget ut, og endringen er kastet
            f = BudsjettFeil.Fra(x, _supabase.ErInnlogget);
            utfall = Vurder(f, e);
            // Appen lukkes: neste start tar seg av svaret, også når det var nei
            if (_lukkes && utfall != Utfall.Usikker) utfall = Utfall.Vent;
            if (utfall == Utfall.Vent)
            {
                // Før noe annet får gå, så den som ble gjort etterpå, også sendes etterpå
                LeggIKo(e);
                Frakoblet ??= DateTimeOffset.MinValue;
                if (f.Type == Feiltype.IkkeInnlogget && ErMin(e)) Innlogget = false;   // sendes når Tor har logget inn igjen
            }
            else if (utfall == Utfall.Usikker) _usikre.Add(e);
            else FjernFraKoen(e.Id);
        }
        finally { ErFerdig(e); }
        if (f == null || utfall == Utfall.Vent) return true;
        if (utfall != Utfall.Usikker) Vis(f, () => ProvEndringIgjenAsync(e));
        else
        {
            await LastAsync();
            if (_usikre.Any(u => u.Id == e.Id)) VisUsikre(f.Kode, hentet: false);
        }
        return false;
    }

    /// <summary>Flere like endringer. Alle ligger i køen fra start, så ingen går tapt om appen lukkes midt i.</summary>
    internal async Task<IReadOnlyList<bool>> SkrivAlleAsync(string handling, IReadOnlyList<JsonObject> liste)
    {
        if (liste.Count == 1) return new[] { await SkrivAsync(handling, liste[0]) };
        var endringer = liste.Select(b => Ny(handling, b)).ToList();
        SamletIKo(() => { foreach (var e in endringer) LeggIKo(e); });
        await SendKoAsync();
        return endringer.Select(e => !_ikkeLagret.Remove(e.Id)).ToList();
    }

    /// <summary>«Prøv igjen» på en endring. Har Tor skrevet noe nyere samme sted, gjelder det.</summary>
    private async Task ProvEndringIgjenAsync(Endring e)
    {
        if (!FinnesNyere(e) && ErMin(e) && !await SkrivAsync(e.Handling, e.Body)) return;
        if (_ko.Count == 0) await LastAsync();
    }

    /// <summary>
    /// Sier fra om det som kanskje er lagret og kanskje ikke, når tallene er hentet. Ligger på disken til det er vist, så det
    /// også kommer fram når appen ble lukket før svaret.
    /// </summary>
    private void VisUsikre(string kode = "Budsjett · uten svar", bool hentet = true)
    {
        var mine = _usikre.Where(ErMin).ToList();
        if (_lukkes || mine.Count == 0) return;
        _usikre.RemoveAll(ErMin);
        LagreKoen(stille: true);
        var hva = string.Join(", ", mine.Select(Beskriv));
        SettFeil($"Fikk ikke svar fra serveren på {hva}, så det er kanskje lagret og kanskje ikke. "
            + (hentet ? "Tallene er hentet på nytt. Sjekk dem før du prøver igjen." : "Sjekk tallene når de er hentet, før du prøver igjen."), kode, null, viktig: true,
            logg: "Uten svar: " + string.Join(", ", mine.Select(e => e.Handling)));
    }

    /// <summary>Hva endringen var, til beskjedene om det som ikke ble lagret.</summary>
    internal string Beskriv(Endring e)
    {
        string? T(string navn) => e.Body[navn] is JsonValue v && v.GetValueKind() == JsonValueKind.String ? (string?)v : null;
        string Belop() => e.Body["belop"] is JsonValue v && v.GetValueKind() == JsonValueKind.Number ? Fmt.BelopKr(Math.Abs(v.Deserialize<decimal>())) : "et beløp";
        string Kat(string? id) => id == null ? "Klar til fordeling" : Oversikt?.Kategori(id)?.Navn ?? KategoriNavn(id) ?? "en kategori";
        var maned = Dato.Les(e.Maned) is { } m ? Fmt.ManedLiten(m) : "måneden";
        var antall = e.Ider.Count;
        string Rad(string en) => (T("navn") ?? T("motpart")) is { Length: > 0 } n ? $"{en} «{n}»" : en;
        return e.Handling switch
        {
            "fordel" => $"{Belop()} fordelt til {Kat(T("kategori_id"))} i {maned}",
            "flytt" => $"flyttingen av {Belop()} fra {Kat(T("fra_kategori_id"))} til {Kat(T("til_kategori_id"))} i {maned}",
            "fordel_flere" or "auto_fordel" or "fordel_smart" or "fordel_ki" => $"fordelingen for {maned}",
            "sett_kategori" => antall == 1 ? "kategorien på en transaksjon" : $"kategorien på {antall} transaksjoner",
            "godkjenn" => antall == 1 ? "godkjenningen av en transaksjon" : $"godkjenningen av {antall} transaksjoner",
            "transaksjon_lagre" => Rad("transaksjonen") + " på " + Belop(),
            "transaksjon_slett" => "slettingen av en transaksjon",
            "planlagt_lagre" => Rad("den planlagte transaksjonen"),
            "planlagt_slett" => "slettingen av en planlagt transaksjon",
            "langtidsmal_lagre" => Rad("målet"),
            "langtidsmal_slett" => "slettingen av et mål",
            "kategori_lagre" => Rad("kategorien"),
            "gruppe_lagre" => Rad("gruppen"),
            "konto_lagre" => Rad("kontoen"),
            "kobling_slett" => "fjerningen av bankkoblingen",
            "regel_slett" => "slettingen av en regel",
            "prognose_sett" => $"anslaget for {maned}",
            "skill_ut" => Rad("den nye kategorien"),
            "avstem" => "avstemmingen av en konto",
            _ => "en endring",
        };
    }

    /// <summary>Legger endringen i køen på plassen den ble gjort, og regner den ut på skjermen.</summary>
    private void LeggIKo(Endring e)
    {
        if (_ko.Concat(_andres).Any(k => k.Id == e.Id)) return;
        if (!ErMin(e))
        {
            _andres.Add(e);
            LagreKoen();
            return;
        }
        var alle = Api.Lager.AlleTransaksjoner();
        if (e.Handling == "sett_kategori")
        {
            var ider = e.Ider;
            e = e with { Gamle = alle.Where(t => ider.Contains(t.Id)).DistinctBy(t => t.Id).ToDictionary(t => t.Id, Core.Ko.ForEndring) };
        }
        e = e with { Fjernes = Core.Ko.AntallFjernes(e, alle) };   // før radene endres under
        var ko = _ko.ToList();
        var plass = ko.FindIndex(k => k.Nr > e.Nr);
        ko.Insert(plass < 0 ? ko.Count : plass, e);
        SettKo(ko);
        if (Oversikt is { } o)
        {
            o = Core.Ko.Anvend(e, o, alle);
            // Beløpene som er satt etterpå, gjelder fortsatt
            foreach (var senere in ko.Where(k => k.Nr > e.Nr && SetterBelop(k))) o = Core.Ko.Anvend(senere, o, alle);
            Oversikt = o;
        }
        if (e.Handling is "sett_kategori" or "godkjenn" or "transaksjon_slett")
            Api.Lager.LagreAlle(Core.Ko.AnvendPaRader(new[] { e }, alle));
    }

    private static bool SetterBelop(Endring e) => e.Handling is "fordel" or "fordel_flere";

    /// <summary>
    /// Sender køen i rekkefølge. Bare én sending om gangen, så ingen endring går to ganger. En midlertidig feil sletter aldri
    /// noe; det serveren avviser, tas ut og sies fra om. Feiler den samme gang på gang, slipper de andre forbi.
    /// </summary>
    internal async Task SendKoAsync(bool fraHenting = false)
    {
        if (_senderKo || !Innlogget) return;
        _senderKo = true;
        bool ikkeLagret = false, listerEndret = false;
        try
        {
            var utgave = _utgave;
            var hoppet = new List<Endring>();
            // Det som alt er på vei, må få svar først. Da sendes køen igjen
            while (_ko.FirstOrDefault(k => hoppet.Concat(_underveis).All(h => h.Id != k.Id && !h.Kolliderer(k))) is { } e)
            {
                _sisteKoForsok = Naa;
                _underveis.Add(e);
                if (SendesIkkeSenere(e)) LagreKoen(stille: true);
                BudsjettFeil? f = null;
                try { await Api.KallAsync(e.Handling, e.Body); }
                catch (OperationCanceledException) { return; }
                catch (Exception x) { f = BudsjettFeil.Fra(x, _supabase.ErInnlogget); }
                finally { _underveis.RemoveAll(k => k.Id == e.Id); }
                if (utgave != _utgave) return;   // logget ut imens: køen er alt tømt
                if (f == null)
                {
                    FjernFraKoen(e.Id);
                    _sistSkrevet = Naa;
                    _skrevet++;
                    listerEndret |= e.Handling == "transaksjon_lagre";
                    if (!Innlogget) return;
                    continue;
                }
                var utfall = Vurder(f, e);
                if (_lukkes && utfall == Utfall.Avvist) utfall = Utfall.Vent;   // sies fra om ved neste start
                switch (utfall)
                {
                    case Utfall.Usikker:
                        _usikre.Add(e);
                        FjernFraKoen(e.Id);
                        ikkeLagret = true;
                        _ikkeLagret.Add(e.Id);
                        continue;
                    case Utfall.Avvist:
                        FjernFraKoen(e.Id);
                        ikkeLagret = true;
                        listerEndret |= e.Handling == "transaksjon_lagre";
                        _ikkeLagret.Add(e.Id);
                        VisIgjen(e);
                        SettFeil($"Dette ble ikke lagret: {Beskriv(e)}. {f.Message}", f.Kode, f.InnerException?.ToString(), viktig: true,
                            logg: $"Ikke lagret: {e.Handling}. {f.Message}");
                        continue;
                }
                LagreKoen(stille: true);
                if (f.Type == Feiltype.IkkeInnlogget)
                {
                    if (ErMin(e)) Innlogget = false;
                    return;
                }
                if (f.Type == Feiltype.Nett && f.SikkertIkkeSendt) return;
                SettKo(_ko.Select(k => k.Id == e.Id ? k with { Forsok = k.Forsok + 1 } : k).ToList());
                if (f.Type != Feiltype.Nett && e.Forsok == 0)
                    SettFeil("Serveren hadde en feil, så en endring venter. Den sendes på nytt senere.", f.Kode, f.InnerException?.ToString());
                if (e.Forsok < 4) return;
                hoppet.Add(e);
            }
            if (_ko.Count == 0) _sisteKoForsok = DateTimeOffset.MinValue;
        }
        finally
        {
            _senderKo = false;
            if (ikkeLagret && LoggUtNarSendt)
            {
                // Ellers var beskjeden borte sammen med tallene
                LoggUtNarSendt = false;
                SettFeil("Du er ikke logget ut.", FeilKode ?? "Budsjett · køen", null, viktig: true);
            }
            if (listerEndret && !_lukkes) MeldEndret();
            if (ikkeLagret && !fraHenting && !_lukkes) Start(LastAsync);
        }
        if (LoggUtNarSendt && _ko.Count == 0 && _underveis.Count == 0) await LoggUtAsync();
    }

    /// <summary>Det serveren sa nei til å slette eller godkjenne, kommer tilbake i listene.</summary>
    private void VisIgjen(Endring e)
    {
        if (e.Handling.EndsWith("_slett", StringComparison.Ordinal) && (string?)e.Body["id"] is { } id) Skjul(_slettet, new[] { id }, false);
        else if (e.Handling == "godkjenn") Skjul(_godtatt, e.Ider, false);
    }

    /// <summary>
    /// Sender en ny rad (konto, mål, kategori) etter at skjemaet er lukket, så Lagre ikke venter på nettet. Raden får
    /// <c>ny_id</c>, så et nytt forsøk ikke lager to.
    /// </summary>
    internal async Task<bool> SendNyAsync(string handling, JsonObject body)
    {
        if (body["id"] == null)
        {
            body.Remove("id");
            body["ny_id"] ??= Json.NyId();
        }
        if (!await SkrivAsync(handling, body)) return false;
        MeldEndret();
        if (_ko.Count == 0) await LastAsync();
        return true;
    }

    /// <summary>
    /// «Gjør til egen kategori». Serveren har ingen id fra appen her, så den legges aldri i køen; «Prøv igjen» er trygt i ti
    /// minutter, fordi serveren da kjenner igjen navnet.
    /// </summary>
    internal async Task<bool> SkillUtAsync(string detalj, string navn)
    {
        try
        {
            await SendNaAsync("skill_ut", new JsonObject { ["detalj"] = detalj, ["navn"] = navn });
            MeldEndret();
            await LastAsync();
            return true;
        }
        catch (Exception e)
        {
            Vis(e, () => SkillUtAsync(detalj, navn));
            return false;
        }
    }

    // ---- Avslutning ----

    internal bool Avslutter { get; private set; }
    internal void Registrer(IApentSkjema s) { if (!_apneSkjemaer.Contains(s)) _apneSkjemaer.Add(s); }
    internal void Avregistrer(IApentSkjema s) => _apneSkjemaer.Remove(s);

    /// <summary>
    /// Kalles rett før appen lukkes. Ingenting kan vente på nettet da, så det som er skrevet i åpne skjemaer og det som venter
    /// på angre-tiden, legges i køen på disken og sendes ved neste start.
    /// </summary>
    /// <remarks>
    /// Det som er sendt uten svar, legges også dit. Bekreftes det før appen er borte, tas det ut igjen. En flytting legges for seg
    /// selv, og neste start sier fra om den. Er innloggingen gått ut, venter alt på at samme konto logger inn.
    /// </remarks>
    public void Avslutt()
    {
        if (_eier == null) return;   // logget ut
        _lukkes = Avslutter = true;
        try
        {
            SamletIKo(() =>
            {
                foreach (var s in _apneSkjemaer.ToList()) s.LagreVedAvslutning();
                FullforVentende();
                foreach (var e in _underveis.Where(e => !SendesIkkeSenere(e)).ToList()) LeggIKo(e);
            });
        }
        finally { Avslutter = false; }
    }

    /// <summary>
    /// Etter <see cref="Avslutt"/>: gir det som er på vei, og køen, noen sekunder til å bli ferdig. Alt ligger på disken uansett.
    /// </summary>
    public async Task SendFerdigAsync(TimeSpan lengst)
    {
        using var stopp = new CancellationTokenSource();
        var slutt = _klokke.Vent(lengst, stopp.Token);
        while (Sender && !slutt.IsCompleted) await Task.WhenAny(slutt, _klokke.Vent(TimeSpan.FromMilliseconds(50), stopp.Token));
        if (!slutt.IsCompleted && Innlogget && _ko.Count > 0) await Task.WhenAny(slutt, SendKoAsync(fraHenting: true));
        stopp.Cancel();
    }

    /// <summary>Legger en endring rett i køen på disken uten å prøve nettet. Bare for avslutning.</summary>
    internal void SkrivNa(string handling, JsonObject body)
    {
        if (handling is "transaksjon_lagre" or "kategori_lagre" or "konto_lagre" or "gruppe_lagre" or "langtidsmal_lagre" && body["id"] == null)
        {
            body.Remove("id");
            body["ny_id"] ??= Json.NyId();
        }
        LeggIKo(Ny(handling, body));
    }

    // ---- Live ----

    /// <summary>Tallene ligger på PC-en: da sier ikke skyens signal noe, og PC-en spørres jevnlig.</summary>
    public Func<bool>? TallPaPc { get; set; }

    /// <summary>Tor holder på å skrive noe. Da venter det som kommer utenfra til han er ferdig (bare med PC-en).</summary>
    public Func<bool>? Opptatt { get; set; }

    /// <summary>
    /// Følger med på endringer gjort andre steder til <paramref name="avbryt"/>. Med live-forbindelse spørres serveren bare når
    /// noe er endret, og hvert 10. minutt for sikkerhets skyld; uten spørres den hvert 30. sekund. Bare mens vinduet er synlig.
    /// </summary>
    public async Task FolgMedAsync(Func<bool> synlig, ILivesignal? live, CancellationToken avbryt)
    {
        string? forrige = null;
        DateTimeOffset sistSpurt = DateTimeOffset.MinValue, ventTil = DateTimeOffset.MinValue;
        try
        {
            while (!avbryt.IsCancellationRequested)
            {
                var vises = synlig();
                if (!Innlogget) live?.Steng();
                else if (vises) live?.KobleTil();
                var naa = Naa;
                // En endring som venter på at serveren skal bli frisk, prøves igjen av seg selv
                if (Innlogget && _ko.Count > 0 && !Sender && naa - _sisteKoForsok >= TimeSpan.FromMinutes(1)) await LastAsync();
                var paPc = TallPaPc?.Invoke() == true;
                bool Vent() => paPc && Opptatt?.Invoke() == true;
                if (vises && Innlogget && _ko.Count == 0 && naa >= ventTil && !Vent()
                    && SkalSporre(!paPc && live?.Tilkoblet == true, !paPc && live?.Endret == true, naa - sistSpurt, naa - _sistSkrevet))
                {
                    sistSpurt = naa;
                    if (live != null) live.Endret = false;
                    try
                    {
                        var ny = (await Api.KallAsync("stempel", null, avbryt)).Data.Tekst("s");
                        // Begynte han å skrive mens svaret var på vei, tas endringen ved neste spørsmål
                        if (ny != null && !(forrige != null && forrige != ny && Vent()))
                        {
                            if (forrige != null && forrige != ny)
                            {
                                Pc.PcKlient.Bakgrunn.Value = true;
                                try
                                {
                                    await LastAsync();
                                    MeldEndret();
                                }
                                finally { Pc.PcKlient.Bakgrunn.Value = false; }
                            }
                            forrige = ny;
                        }
                    }
                    catch (BudsjettFeil)
                    {
                        // Stille: uten nett skal det ikke komme et banner hvert halve minutt
                        if (live != null) live.Endret = true;
                        ventTil = Naa + TimeSpan.FromSeconds(30);
                    }
                }
                await _klokke.Vent(TimeSpan.FromSeconds(2), avbryt);
            }
        }
        catch (OperationCanceledException) { }
        finally { live?.Steng(); }
    }

    /// <summary>Egne lagringer venter 5 sekunder, så flere etter hverandre gir én henting.</summary>
    internal static bool SkalSporre(bool tilkoblet, bool endret, TimeSpan sidenSpurt, TimeSpan sidenSkrevet) =>
        !tilkoblet ? sidenSpurt >= TimeSpan.FromSeconds(30)
        : (endret && sidenSkrevet >= TimeSpan.FromSeconds(5)) || sidenSpurt >= TimeSpan.FromMinutes(10);
}
