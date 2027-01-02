using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Teksten i angre-boblen.</summary>
public sealed record AngreTilbud(string Tekst)
{
    internal Guid Id { get; } = Guid.NewGuid();
}

/// <summary>Hvordan pengene fordeles for hele måneden på én gang.</summary>
public enum Autofordeling { Mal, Forrige, BruktForrige }

public sealed partial class Lager
{
    // ---- Fordeling ----

    /// <summary>
    /// Tallene hører til måneden i tittelen. Er måneden nettopp byttet, ville et beløp regnet ut fra forrige måneds tall
    /// blitt lagret i den nye. Feltene, hurtigvalgene og «Fordel» er sperret så lenge denne er usann, og motoren sier også nei.
    /// </summary>
    public bool TallForManeden => Oversikt?.Maned == _maned;

    /// <summary>Gir false når tallene er fra en annen måned. Da hentes de, men ingenting endres: Tor har ikke sett dem ennå.</summary>
    private async Task<bool> RiktigManedAsync()
    {
        if (TallForManeden) return true;
        await LastAsync();
        return false;
    }

    /// <summary>
    /// Setter det fordelte beløpet på en kategori. Tallene endres på skjermen før serveren har svart; gikk det ikke, hentes de
    /// riktige. <paramref name="maned"/> er måneden beløpet ble skrevet i, når den kan være en annen enn den som vises.
    /// </summary>
    public async Task<bool> FordelAsync(string kategori, long belop, DateOnly? maned = null)
    {
        if (maned == null && !TallForManeden)
        {
            await LastAsync();
            return false;
        }
        var iso = Dato.Iso(maned ?? _maned);
        var body = new JsonObject { ["kategori_id"] = kategori, ["maned"] = iso, ["belop"] = Json.Kr(belop) };
        if (Oversikt is { } o)
            Oversikt = Core.Ko.Anvend(new Endring { Handling = "fordel", Body = body, Maned = iso }, o, Array.Empty<Transaksjon>());
        var ok = await SkrivAsync("fordel", body);
        if (!ok || _ko.Count == 0) await LastAsync();
        return ok;
    }

    /// <param name="k">Raden beløpet er regnet ut fra. Er den fra en annen måned enn den som vises, lagres ingenting.</param>
    /// <summary>Som <see cref="FordelAsync"/>, med angre-boble som legger det gamle beløpet tilbake.</summary>
    public async Task FordelMedAngreAsync(BudsjettKategori k, long belop)
    {
        if (!await RiktigManedAsync() || (k.Maned != default && k.Maned != _maned)) return;
        // Det gamle beløpet kan være endret siden raden ble tegnet
        k = Oversikt!.Kategori(k.Id) ?? k;
        if (belop == k.Fordelt) return;
        var maned = _maned;
        if (await FordelAsync(k.Id, belop, maned))
            TilbyAngre($"{k.Navn}: fordelt {Fmt.Kolonne(belop)}", angre: () => FordelAsync(k.Id, k.Fordelt, maned));
    }

    /// <summary>Flytter penger mellom to kategorier. Null er «Klar til fordeling».</summary>
    public async Task<bool> FlyttAsync(string? fra, string? til, long belop, DateOnly? maned = null)
    {
        if (belop <= 0 || fra == til) return false;
        if (maned == null && !await RiktigManedAsync()) return false;
        var ok = await SkrivAsync("flytt", new JsonObject
        {
            ["maned"] = Dato.Iso(maned ?? _maned), ["belop"] = Json.Kr(belop), ["fra_kategori_id"] = fra, ["til_kategori_id"] = til,
        });
        if (ok && _ko.Count == 0) await LastAsync();
        return ok;
    }

    /// <summary>Som <see cref="FlyttAsync"/>, med angre-boble. Brukes av talte kommandoer.</summary>
    public async Task FlyttMedAngreAsync(string? fra, string? til, long belop)
    {
        if (!await RiktigManedAsync()) return;
        var maned = _maned;
        string Navn(string? id) => id == null ? "Klar til fordeling" : Oversikt?.Kategori(id)?.Navn ?? KategoriNavn(id) ?? "kategorien";
        if (await FlyttAsync(fra, til, belop, maned))
            TilbyAngre($"Flyttet {Fmt.Belop(belop)} fra {Navn(fra)} til {Navn(til)}", angre: () => FlyttAsync(til, fra, belop, maned));
    }

    /// <summary>Hurtigvalg for hele måneden. Serveren øker bare; den tar aldri penger bort.</summary>
    public async Task<bool> AutoFordelAsync(Autofordeling valg) =>
        await AutoFordelAsync(valg switch { Autofordeling.Mal => "mal", Autofordeling.Forrige => "forrige", _ => "brukt_forrige" });

    private async Task<bool> AutoFordelAsync(string modus)
    {
        if (!await RiktigManedAsync()) return false;
        if (!await SkrivAsync("auto_fordel", new JsonObject { ["maned"] = ManedIso, ["modus"] = modus })) return false;
        if (_ko.Count == 0) await LastAsync();
        return true;
    }

    private bool _fordeler;
    /// <summary>«Dekk mål og forbruk» pågår.</summary>
    public bool Fordeler { get => _fordeler; private set => Sett(ref _fordeler, value); }

    /// <summary>
    /// «Dekk mål og forbruk»: serveren fyller ut hele måneden. Legges ikke i køen: en fordeling som kommer av seg selv flere
    /// timer senere, ville overrasket. Angre legger de gamle beløpene tilbake.
    /// </summary>
    public Task FordelSmartAsync() => FordelAsync("fordel_smart", "er fordelt");

    /// <summary>Den egne knappen «Spør Lokal KI» (2.1.2027): det eneste stedet KI foreslår fordelingen.</summary>
    public Task FordelKiAsync() => FordelAsync("fordel_ki", "er fordelt av Lokal KI");

    private bool _sporKi;
    /// <summary>«Spør Lokal KI» pågår.</summary>
    public bool SporKi { get => _sporKi; private set => Sett(ref _sporKi, value); }

    private async Task FordelAsync(string handling, string ferdig)
    {
        if (Fordeler) return;
        SporKi = handling == "fordel_ki";
        Fordeler = true;
        var maned = _maned;
        try
        {
            if (!await RiktigManedAsync()) return;
            var gamle = Oversikt!.Kategorier.ToList();
            await SendNaAsync(handling, new JsonObject { ["maned"] = Dato.Iso(maned) });
            await LastAsync();
            TilbyAngre($"{Fmt.Maned(maned)} {ferdig}", angre: () => LeggTilbakeAsync(maned, gamle));
        }
        catch (Exception e)
        {
            // Har Tor bladd videre imens, gjelder «Prøv igjen» fortsatt måneden som feilet
            Vis(e, async () =>
            {
                if (_maned != maned) await GaTilManed(maned);
                await FordelAsync(handling, ferdig);
            });
        }
        finally { Fordeler = false; SporKi = false; }
    }

    private async Task LeggTilbakeAsync(DateOnly maned, IEnumerable<BudsjettKategori> gamle) =>
        await FordelFlereAsync(maned, gamle.Select(k => (k.Id, k.Fordelt)));

    private async Task<bool> FordelFlereAsync(DateOnly maned, IEnumerable<(string Id, long Belop)> rader)
    {
        var belop = new JsonObject();
        foreach (var (id, ore) in rader) belop[id] = Json.Kr(ore);
        if (belop.Count == 0) return true;
        if (!await SkrivAsync("fordel_flere", new JsonObject { ["maned"] = Dato.Iso(maned), ["belop"] = belop })) return false;
        if (_ko.Count == 0) await LastAsync();
        return true;
    }

    /// <summary>
    /// Fordeler snittet av de siste 12 månedene. Øker bare, som de andre hurtigvalgene for hele måneden: en kategori som alt
    /// har fått mer, eller som er trukket ned under null, røres ikke.
    /// </summary>
    public async Task FordelSnitt12Async()
    {
        if (!await RiktigManedAsync()) return;
        await FordelFlereAsync(_maned, Oversikt!.Kategorier
            .Where(k => k.Snitt12 > 50 && k.Fordelt >= 0 && k.Snitt12 - k.Fordelt > 50).Select(k => (k.Id, k.Snitt12!.Value)));
    }

    /// <summary>Nullstiller fordelingen for måneden. Angre legger de gamle beløpene tilbake.</summary>
    public async Task NullstillMedAngreAsync()
    {
        if (!await RiktigManedAsync()) return;
        var maned = _maned;
        var gamle = Oversikt!.Kategorier.Where(k => k.Fordelt != 0).ToList();
        if (await AutoFordelAsync("null"))
            TilbyAngre($"Fordelingen for {Fmt.ManedLiten(maned)} er nullstilt", angre: () => LeggTilbakeAsync(maned, gamle));
    }

    // ---- Transaksjoner ----

    /// <summary>Setter kategori og godkjenner. Med <paramref name="husk"/> lages en fast regel for mottakeren.</summary>
    internal Task<bool> SettKategoriAsync(IEnumerable<string> ider, string? kategori, string? husk = null)
    {
        var b = new JsonObject { ["ids"] = Json.Ider(ider), ["kategori_id"] = kategori };
        if (!string.IsNullOrEmpty(husk) && kategori != null)
        {
            b["husk"] = true;
            b["motpart"] = husk;
        }
        return SkrivAsync("sett_kategori", b);
    }

    internal Task<bool> GodkjennAsync(IEnumerable<string> ider) => SkrivAsync("godkjenn", new JsonObject { ["ids"] = Json.Ider(ider) });

    /// <summary>Lagrer en transaksjon. En ny må ha <c>ny_id</c> fra skjemaet, så et nytt forsøk ikke lager to.</summary>
    internal async Task<bool> LagreTransaksjonAsync(JsonObject t)
    {
        if (!await SkrivAsync("transaksjon_lagre", t)) return false;
        MeldEndret();
        return true;
    }

    // ---- Det som er skjult mens angre-boblen står ----

    private readonly HashSet<string> _slettet = new();
    private readonly HashSet<string> _godtatt = new();
    public bool ErSlettet(string id) => _slettet.Contains(id);
    public bool ErGodtatt(string id) => _godtatt.Contains(id);
    /// <summary>Noe er slettet, godtatt eller hentet tilbake: listene tegnes på nytt uten å hentes.</summary>
    public event EventHandler? SkjultEndret;

    private void Skjul(HashSet<string> mengde, IEnumerable<string> ider, bool skjul)
    {
        if (skjul) mengde.UnionWith(ider); else mengde.ExceptWith(ider);
        SkjultEndret?.Invoke(this, EventArgs.Empty);
    }

    /// <summary>Sletter transaksjoner. Kjøp fra banken kan ikke slettes og skal være silt ut før kallet.</summary>
    public void SlettMedAngre(IReadOnlyList<string> ider) =>
        SlettRader("transaksjon_slett", ider, ider.Count == 1 ? "Transaksjonen er slettet" : $"{ider.Count} transaksjoner er slettet");

    /// <summary>Skjuler radene med en gang og sletter dem etter angre-tiden. Sier serveren nei, vises de igjen.</summary>
    internal void SlettRader(string handling, IReadOnlyList<string> ider, string tekst)
    {
        if (ider.Count == 0) return;
        JsonObject Body(string id) => new() { ["id"] = id };
        TilbyAngre(tekst,
            utfor: async () =>
            {
                var ok = await SkrivAlleAsync(handling, ider.Select(Body).ToList());
                for (var i = 0; i < ider.Count; i++)
                    if (!ok[i]) Skjul(_slettet, new[] { ider[i] }, false);
                if (_ko.Count == 0) await LastAsync();
            },
            angre: () => { Skjul(_slettet, ider, false); return Task.CompletedTask; },
            vedAvslutning: () => { foreach (var id in ider) SkrivNa(handling, Body(id)); });
        Skjul(_slettet, ider, true);
    }

    /// <summary>Godtar forslag i «Til gjennomgang».</summary>
    internal void GodtaMedAngre(IReadOnlyList<string> ider)
    {
        if (ider.Count == 0) return;
        TilbyAngre(ider.Count == 1 ? "1 forslag godtatt" : $"{ider.Count} forslag godtatt",
            utfor: async () =>
            {
                // Sa serveren nei, kommer de tilbake i lista
                if (!await GodkjennAsync(ider)) Skjul(_godtatt, ider, false);
                if (_ko.Count == 0) await LastAsync();
            },
            angre: () => { Skjul(_godtatt, ider, false); return Task.CompletedTask; },
            vedAvslutning: () => SkrivNa("godkjenn", new JsonObject { ["ids"] = Json.Ider(ider) }));
        Skjul(_godtatt, ider, true);
    }

    public void SlettMalMedAngre(string id, string navn) => SlettRader("langtidsmal_slett", new[] { id }, $"«{navn}» er slettet");

    /// <summary>Fjerner bankkoblingen. Kontoene og transaksjonene blir liggende.</summary>
    public void FjernKoblingMedAngre(Kobling k) => SlettRader("kobling_slett", new[] { k.Id }, $"Koblingen til {k.Bank} er fjernet");

    // ---- Kategorier ----

    private readonly Dictionary<string, string> _nyeIder = new();

    /// <summary>
    /// Lager en kategori og gir id-en, eller null når det ikke gikk. Et nytt trykk med samme navn etter en feil sender samme
    /// id, så serveren aldri lager to.
    /// </summary>
    internal Task<string?> NyKategoriAsync(string gruppe, string navn, int sortering) =>
        LagAsync("kategori_lagre", $"k|{gruppe}|{navn}", new() { ["gruppe_id"] = gruppe, ["navn"] = navn, ["sortering"] = sortering });

    internal Task<string?> NyGruppeAsync(string navn, int sortering) =>
        LagAsync("gruppe_lagre", "g|" + navn, new() { ["navn"] = navn, ["sortering"] = sortering });

    private async Task<string?> LagAsync(string handling, string nokkel, JsonObject body)
    {
        if (!_nyeIder.TryGetValue(nokkel, out var id)) _nyeIder[nokkel] = id = Json.NyId();
        body["ny_id"] = id;
        try { await SendNaAsync(handling, body); }
        catch (Exception e)
        {
            Vis(e);
            return null;
        }
        _nyeIder.Remove(nokkel);
        await LastAsync();
        return id;
    }

    /// <summary>Lagrer hele kategoriraden (navn, mål, skjult).</summary>
    internal async Task<bool> LagreKategoriAsync(KategoriInfo k)
    {
        if (!await SkrivAsync("kategori_lagre", k.Json())) return false;
        if (_ko.Count == 0) await LastAsync();
        return true;
    }

    // ---- Kontoer ----

    private IReadOnlyList<SkjultKonto> _skjulteKontoer = Array.Empty<SkjultKonto>();
    public IReadOnlyList<SkjultKonto> SkjulteKontoer { get => _skjulteKontoer; private set => Sett(ref _skjulteKontoer, value); }

    /// <summary>Uten nett beholdes forrige liste, uten banner.</summary>
    public async Task HentSkjulteKontoerAsync()
    {
        try { SkjulteKontoer = (await Api.KallAsync("skjulte_kontoer")).Data.Liste("kontoer", SkjultKonto.Les); }
        catch (BudsjettFeil) { }
    }

    public async Task SkjulKontoAsync(Konto k)
    {
        var s = new SkjultKonto(k.Id, k.Navn, k.Type, k.PaBudsjett, k.Bank);
        if (await SettLukketAsync(s, true)) TilbyAngre($"{k.Navn} skjult", angre: () => VisKontoIgjenAsync(s));
    }

    public async Task VisKontoIgjenAsync(SkjultKonto s)
    {
        SkjulteKontoer = _skjulteKontoer.Where(k => k.Id != s.Id).ToList();
        await SettLukketAsync(s, false);
    }

    private async Task<bool> SettLukketAsync(SkjultKonto s, bool lukket)
    {
        var ok = true;
        try
        {
            await SendNaAsync("konto_lagre", Kontorad(s.Id, s.Navn, s.Type, s.PaBudsjett, lukket));
            await LastAsync();
        }
        catch (Exception e)
        {
            Vis(e);
            ok = false;
        }
        await HentSkjulteKontoerAsync();
        return ok;
    }

    /// <summary>Endrer navn, type eller «I budsjettet». Vises med en gang; feiler lagringen, legges det gamle tilbake.</summary>
    public async Task EndreKontoAsync(Konto k, string? navn = null, string? type = null, bool? paBudsjett = null)
    {
        navn = navn?.Trim();
        if (navn == "") return;
        var ny = k with { Navn = navn ?? k.Navn, Type = type ?? k.Type, PaBudsjett = paBudsjett ?? k.PaBudsjett };
        if (ny == k) return;
        void Bytt(Konto til)
        {
            if (Oversikt is { } o) Oversikt = o with { Kontoer = o.Kontoer.Select(x => x.Id == k.Id ? til : x).ToList() };
        }
        Bytt(ny);
        try
        {
            await SendNaAsync("konto_lagre", Kontorad(k.Id, ny.Navn, ny.Type, ny.PaBudsjett, false));
            await LastAsync();
        }
        catch (Exception e)
        {
            Bytt(k);
            Vis(e, () => EndreKontoAsync(k, navn, type, paBudsjett));
        }
    }

    private static JsonObject Kontorad(string id, string navn, string type, bool paBudsjett, bool lukket) =>
        new() { ["id"] = id, ["navn"] = navn, ["type"] = type, ["pa_budsjett"] = paBudsjett, ["lukket"] = lukket };

    // ---- Angre-boblen ----
    // Det som ikke kan angres på serveren (sletting, godkjenning), venter i 6 sekunder og skjules så lenge. Trykker Tor
    // Angre, sendes det aldri.

    private AngreTilbud? _angreTilbud;
    /// <summary>Sann så lenge angretilbudet skal bli stående, også etter seks sekunder (mens Tor snakker).</summary>
    public Func<bool>? AngreHoldes { get; set; }
    public AngreTilbud? AngreTilbud { get => _angreTilbud; private set => Sett(ref _angreTilbud, value); }
    private Func<Task>? _utfor, _angre;
    private Action? _vedAvslutning;
    private CancellationTokenSource? _angreTid;

    /// <summary>Det som er satt i gang i bakgrunnen, så testene kan vente på det.</summary>
    internal Task Bakgrunn { get; private set; } = Task.CompletedTask;

    internal void Start(Func<Task> f)
    {
        async Task Kjor()
        {
            try { await f(); }
            catch (Exception e) { Vis(e); }
        }
        Bakgrunn = Bakgrunn.IsCompleted ? Kjor() : Task.WhenAll(Bakgrunn, Kjor());
    }

    /// <summary>
    /// Viser boblen i 6 sekunder. <paramref name="utfor"/> kjøres når tiden er ute eller et nytt tilbud kommer,
    /// <paramref name="angre"/> når Tor trykker Angre, og <paramref name="vedAvslutning"/> når appen lukkes imens.
    /// </summary>
    internal void TilbyAngre(string tekst, Func<Task>? utfor = null, Func<Task>? angre = null, Action? vedAvslutning = null)
    {
        FullforVentende();
        _utfor = utfor;
        _angre = angre;
        _vedAvslutning = vedAvslutning;
        AngreTilbud = new AngreTilbud(tekst);
        var tid = _angreTid = new CancellationTokenSource();
        _ = Tell();
        async Task Tell()
        {
            try { await _klokke.Vent(TimeSpan.FromSeconds(6), tid.Token); }
            catch (OperationCanceledException) { return; }
            // Tor snakker: «angre» skal gjelde det som sto i bobla da han begynte
            while (AngreHoldes?.Invoke() == true && !tid.IsCancellationRequested) await _klokke.Vent(TimeSpan.FromMilliseconds(250));
            if (!tid.IsCancellationRequested) FullforVentende();
        }
    }

    /// <summary>Utfører det som venter, og tar bort boblen.</summary>
    public void FullforVentende() => FullforVentende(true);

    private void FullforVentende(bool utfor)
    {
        var (gjor, straks) = (_utfor, _vedAvslutning);
        TomAngre();
        if (!utfor) return;
        if (Avslutter && straks != null) straks();
        else if (gjor != null) Start(gjor);
    }

    /// <summary>«Angre» i boblen.</summary>
    public void Angre() => Start(AngreAsync);

    /// <summary>Som <see cref="Angre"/>, men ferdig først når det er lagret eller har feilet.</summary>
    public async Task AngreAsync()
    {
        var angre = _angre;
        TomAngre();
        if (angre != null) await angre();
    }

    private void TomAngre()
    {
        _angreTid?.Cancel();
        _angreTid = null;
        _utfor = _angre = null;
        _vedAvslutning = null;
        AngreTilbud = null;
    }
}
