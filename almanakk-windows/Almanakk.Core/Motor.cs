using System.Net.Http;
using System.Net.NetworkInformation;
using System.Security.Cryptography;
using System.Text;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>Alt en skjerm trenger, koblet sammen. Lages og brukes på UI-tråden.</summary>
public sealed class Motor : IDisposable
{
    private readonly ISupabase _server;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly Func<DateTimeOffset> _klokke;
    private readonly GoogleNett _nett;
    private readonly NetworkAvailabilityChangedEventHandler _nettTilbake;

    /// <param name="handler">Bare i testene.</param>
    /// <param name="logg">Sted, melding og detaljer til feilloggen (Feilko.Send).</param>
    public Motor(ISupabase server, string mappe, IPosisjon? posisjon = null, Action<string, string, IReadOnlyDictionary<string, string>>? logg = null,
        HttpMessageHandler? handler = null, Func<DateTimeOffset>? klokke = null, Func<TimeSpan, CancellationToken, Task>? vent = null, INokkelleverandor? nokler = null)
    {
        Directory.CreateDirectory(mappe);
        (_server, _klokke, _vent) = (server, klokke ?? (() => DateTimeOffset.Now), vent ?? Task.Delay);
        void Logg(string sted, string melding, string? detalj = null) => logg?.Invoke(sted, melding, detalj == null ? new Dictionary<string, string>() : new Dictionary<string, string> { ["feil"] = detalj });
        nokler ??= new ServerNokler(server, _klokke);
        Innstillinger = new(Path.Combine(mappe, "innstillinger.json"), _klokke, m => Logg("innstillinger", m));
        _nett = new GoogleNett(nokler, handler, vent);
        var google = new GoogleKalender(_nett) { UlestSvar = (_, hva) => Logg("kalender-svar", "Google lagret, men svaret kunne ikke leses.", hva) };
        Kalenderlogg = new(server, mappe, _klokke);
        Kalenderlogg.Foelg(google);
        Lager = new(google, nokler, Innstillinger, mappe, _klokke, vent, logg);
        Oppsett = new(server, Innstillinger, Lager, _klokke, vent, (sted, melding, e) => Logg(sted, melding, e?.Message));
        Forslag = new(server, Lager, Oppsett, mappe, _klokke, vent);
        Endringer = new(server, Lager);
        Epost = new(_nett, Lager);
        Vedlegg = new(new GoogleDisk(_nett, mappe), Lager, _nett);
        Vaertjeneste = new(handler, _klokke);
        Vaer = new(Innstillinger, Vaertjeneste, posisjon, _klokke);
        Kladder = new(mappe, _klokke, Lager.Oversett);
        Navigasjon = new(Innstillinger, _klokke);
        Sok = new(Lager, _klokke, vent);
        var ui = SynchronizationContext.Current;
        _nettTilbake = (_, e) =>
        {
            if (!e.IsAvailable) return;
            void Send(object? _) => Lager.SendNaar();
            if (ui != null) ui.Post(Send, null); else Send(null);
        };
        NetworkChange.NetworkAvailabilityChanged += _nettTilbake;
        _logg = Logg;
        Lager.KanSende = () => _server.ErInnlogget && _eierOk;
        KnyttTilKonto();
    }

    private readonly Action<string, string, string?> _logg;
    private bool _eierOk;

    /// <summary>
    /// Køen hører til kontoen den ble laget med. Kontoen lagres hashet. Er noen andre logget inn, legges det usendte til side.
    /// </summary>
    private void KnyttTilKonto()
    {
        _eierOk = false;
        if (!_server.ErInnlogget || _server.Konto is not { Length: > 0 } konto) return;
        string eier = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(konto.Trim().ToLowerInvariant())))[..32];
        int epoke = Lager.Epoke;
        _eierOk = Lager.SettEier(eier);
        if (!_eierOk) _logg("kalender-ko", "Køen kunne ikke knyttes til kontoen. Ingenting sendes før det går.", null);
        if (epoke == Lager.Epoke) return;
        Oppsett.Nullstill();
        Epost.Nullstill();
        Tilgang.Nullstill();
        Kladder.Toem();
    }

    /// <summary>
    /// Innloggingen er borte eller tilbake. Forsvinner den uten at Tor logget ut (utgått nøkkel, passordet byttet et annet sted),
    /// blir alt stående: kalenderen, køen og kladden. Det sendes når den samme kontoen er inne igjen.
    /// </summary>
    public Task InnloggingEndretAsync()
    {
        KnyttTilKonto();
        return ErInnlogget ? OppdaterAsync() : Task.CompletedTask;
    }

    /// <summary>Det som går tapt om Tor logger ut nå. Skal vises før <see cref="LoggUtAsync"/>.</summary>
    public IReadOnlyList<string> IkkeSendt => Lager.IkkeSendt;

    public Innstillingslager Innstillinger { get; }
    public Kalenderlager Lager { get; }
    public Navigasjon Navigasjon { get; }
    public Oppsettsynk Oppsett { get; }
    public Forslagslager Forslag { get; }
    public Endringsliste Endringer { get; }
    public Epostoppslag Epost { get; }
    public Vedleggshandling Vedlegg { get; }
    public Vaer Vaer { get; }
    public Vaertjeneste Vaertjeneste { get; }
    public Kladdlager Kladder { get; }
    public Kalendersok Sok { get; }
    public Kalenderlogg Kalenderlogg { get; }
    /// <summary>Hva hver Google-konto har gitt tilgang til.</summary>
    public Tilgangsoversikt Tilgang => _nett.Tilgang;
    public DateTimeOffset Naa() => _klokke();

    // ---- Innlogging ----

    public bool ErInnlogget => _server.ErInnlogget;
    public string? Konto => _server.Konto;

    public async Task LoggInnAsync(string epost, string passord)
    {
        await _server.LoggInnAsync(epost, passord);
        KnyttTilKonto();
        await OppdaterAsync();
    }

    /// <summary>
    /// Bare når Tor selv velger «Logg ut»: tar bort kalenderne fra PC-en også. Det i <see cref="IkkeSendt"/> går tapt, så
    /// skjermen viser det og spør først.
    /// </summary>
    public async Task LoggUtAsync()
    {
        await _server.LoggUtAsync();
        _eierOk = false;
        Lager.Toem();
        Kladder.Toem();
        Oppsett.Nullstill();
        Epost.Nullstill();
        Tilgang.Nullstill();
        await Forslag.HentAsync();
    }

    // ---- Oppdatering ----

    /// <summary>Måneden skjermen viser.</summary>
    public DateTimeOffset VistMaaned => Navigasjon.SynligMaaned ?? Navigasjon.Dato;

    /// <summary>Kalles når måneden som vises, endres.</summary>
    public Task VisAsync() => _server.ErInnlogget ? Lager.HentRundtAsync(VistMaaned, vist: true) : Task.CompletedTask;

    /// <summary>«Oppdater»: alt hentes på nytt.</summary>
    public async Task OppdaterAsync()
    {
        if (!_server.ErInnlogget) { await Vaer.OppdaterAsync(); return; }
        await Lager.OppdaterAsync(VistMaaned);
        await Oppsett.SynkAsync();
        await Task.WhenAll(Vaer.OppdaterAsync(), Forslag.HentVedVisningAsync());
    }

    /// <summary>Når vinduet får fokus.</summary>
    public async Task ForgrunnAsync()
    {
        if (!_server.ErInnlogget) return;
        if (!_eierOk) KnyttTilKonto();
        await Lager.OppdaterVedForgrunnAsync(VistMaaned);
        await Oppsett.SynkAsync();
        await Vaer.OppdaterAsync();
    }

    /// <summary>Går så lenge appen er åpen: hvert femte minutt i front, hver halvtime ellers.</summary>
    public async Task LoepAsync(Func<bool> iFront, CancellationToken stopp)
    {
        int minutter = 0;
        while (!stopp.IsCancellationRequested)
        {
            try { await _vent(TimeSpan.FromMinutes(5), stopp); } catch (OperationCanceledException) { return; }
            minutter += 5;
            if (!iFront() && minutter < 30) continue;
            minutter = 0;
            // En uventet feil må ikke stoppe den jevnlige oppdateringen
            try { await ForgrunnAsync(); }
            catch (OperationCanceledException) { }
            catch (Exception e) { _logg("oppdatering", Feiltekst.Norsk(e), e.GetType().Name + ": " + e.Message); }
        }
    }

    /// <summary>Når en hendelse åpnes: ny info fra e-post, og den opprinnelige e-posten.</summary>
    public Task AapneAsync(Hendelse h) => Task.WhenAll(Endringer.HentAsync(h), Epost.HentAsync(h));

    public Skjema NyttSkjema(Utkast u, string? kalender = null) => new(Lager, Kladder, u, kalender, _klokke, _vent);
    /// <param name="idag">Uten dag i teksten blir det i dag, ikke dagen kalenderen viser: panelet i kurven viser ikke kalenderen.</param>
    public Hurtigfelt NyttHurtigfelt(bool tale = false, bool idag = false) => new(Lager, () => idag ? Tid.DagStart(_klokke()) : Navigasjon.Dato, _klokke) { Tale = tale };

    /// <summary>Lenken til en hendelse: finner den, og henter måneden først når den ikke er på PC-en.</summary>
    public async Task<bool> GaaTilAsync(Kalenderlenke.TilHendelse l)
    {
        if (Lager.Hendelse(l.Id) == null && l.Dato is { } d) { Navigasjon.GaaTil(d); await VisAsync(); }
        if (Lager.Hendelse(l.Id) is not { } h) return false;
        Navigasjon.GaaTil(h.Start);
        Navigasjon.Velg(h);
        return true;
    }

    /// <summary>De neste sju dagene med hendelser, til panelet i systemkurven.</summary>
    public IReadOnlyList<(string Tittel, IReadOnlyList<Hendelse> Hendelser)> NesteDager()
    {
        var naa = _klokke();
        return Enumerable.Range(0, 7).Select(n =>
        {
            var dag = Tid.LeggTilDager(Tid.DagStart(naa), n);
            string tittel = n switch { 0 => "I DAG", 1 => "I MORGEN", _ => Norsk.Dato(dag, "EEEE d. MMMM").ToUpperInvariant() };
            return (tittel, (IReadOnlyList<Hendelse>)Lager.Hendelser(dag).Where(h => n > 0 || h.Slutt > naa).ToList());
        }).Where(d => d.Item2.Count > 0).ToList();
    }

    public void Dispose()
    {
        NetworkChange.NetworkAvailabilityChanged -= _nettTilbake;
        Lager.LagreNaa();
    }
}

public sealed partial class Kalenderlager
{
    /// <summary>Sender køen i bakgrunnen, for eksempel når nettet er tilbake.</summary>
    internal void SendNaar() => Bak(NettTilbakeAsync);
}

public enum Menyvalg { Aapne, Rediger, Dupliser, DagenEtter, Kopier, Del, Slett }

/// <summary>Høyreklikk på en hendelse.</summary>
public static class Hendelsesmeny
{
    public static IReadOnlyList<Knappevalg<Menyvalg>> Valg(Hendelse h, Kalenderlager lager)
    {
        if (h.ErForslag) return [new("Åpne i Gjøreliste", Menyvalg.Aapne)];
        if (lager.ErAndresJobbkalender(h.KalenderNokkel)) return [new("Åpne", Menyvalg.Aapne)];
        bool kan = lager.KanEndres(h);
        List<Knappevalg<Menyvalg>> ut = [kan ? new("Rediger", Menyvalg.Rediger) : new("Åpne", Menyvalg.Aapne), new("Dupliser", Menyvalg.Dupliser)];
        if (kan) ut.Add(new("Flytt til dagen etter", Menyvalg.DagenEtter));
        ut.AddRange([new("Kopier", Menyvalg.Kopier), new("Del", Menyvalg.Del)]);
        if (kan) ut.Add(new("Slett", Menyvalg.Slett, Farlig: true));
        return ut;
    }

    /// <summary>Teksten «Kopier» legger på utklippstavla: tittel, tid og sted.</summary>
    public static string Kopitekst(Hendelse h) => string.Join("\n", new[] { h.Tittel, h.NaarTekst, h.Sted }.Where(s => !string.IsNullOrEmpty(s)));
}
