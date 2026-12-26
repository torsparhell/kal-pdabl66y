using System.Security.Cryptography;
using System.Text;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>
/// Kalenderen: alt som vises, og alle endringer. Endringer vises med en gang, legges i en kø på disken og sendes til Google
/// i rekkefølge, også når nettet kommer tilbake senere.
/// <para>Alle kall skjer på UI-tråden, og hendelsene kommer der. Bare nettet og disken går utenom.</para>
/// </summary>
public sealed partial class Kalenderlager
{
    private readonly IGoogleKalender _google;
    private readonly INokkelleverandor _nokler;
    private readonly Innstillingslager _inn;
    private readonly Maanedslager _disk;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly Action<string, string, IReadOnlyDictionary<string, string>>? _logg;

    private Dictionary<string, Hendelse> _alle = [];
    private Dictionary<DateTime, List<Hendelse>> _dager = [];
    private readonly HashSet<string> _hentet = [], _hentes = [];
    private HashSet<string> _kjente = [];
    private readonly Dictionary<string, IReadOnlyList<string>> _serieregler = [];
    private bool _kalendereHentet;
    private int _hentRunde;
    private DateTimeOffset _sistMaaned;
    private DateTimeOffset? _vistMaaned, _egenEndring;
    private (DateTimeOffset Tid, DateTimeOffset Maaned)? _sistFullHentet;

    /// <param name="mappe">Mappa for måneder og kø. Slettes innholdet, hentes alt på nytt.</param>
    /// <param name="klokke">Klokka (testene stiller den).</param>
    /// <param name="vent">Pausene: angrefristen, samlet lagring og varsler.</param>
    /// <param name="logg">Feilloggen: sted, melding og detaljer.</param>
    public Kalenderlager(IGoogleKalender google, INokkelleverandor nokler, Innstillingslager innstillinger, string mappe,
        Func<DateTimeOffset>? klokke = null, Func<TimeSpan, CancellationToken, Task>? vent = null,
        Action<string, string, IReadOnlyDictionary<string, string>>? logg = null)
    {
        (_google, _nokler, _inn, _logg) = (google, nokler, innstillinger, logg);
        _naa = klokke ?? (() => DateTimeOffset.Now);
        _vent = vent ?? Task.Delay;
        _disk = new Maanedslager(Path.Combine(mappe, "kalender-maaneder"));
        _kolager = new(Path.Combine(mappe, "almanakk-ko.json"), m => Logg("kalender-ko", m));
        _kolager.Les(out _);
        _sistMaaned = Tid.MaanedStart(_naa());
        Kontoer = _disk.LesKontoer() ?? [];
        Kalendere = _disk.LesKalendere() ?? [];
        var (hendelser, funnet) = _disk.Les(Enumerable.Range(-6, 25).Select(n => Tid.MaanedNokkel(Tid.LeggTilMaaneder(_sistMaaned, n))));
        var slettet = SlettedeIder();
        foreach (var h in hendelser)
            if (!slettet.Contains(h.Id) && (Kalendere.Count == 0 || Kalender(h.KalenderNokkel) != null)) _alle[h.Id] = h;
        _kjente = funnet;
        VisVentende();
        _inn.Endret += _ => { _dobbelt = null; Endret?.Invoke(); PlanleggVarsler(); };
        Bygg(lagre: false);
    }

    public Meldinger Meldinger { get; } = new();
    public Innstillinger Innstillinger => _inn.Verdi;
    public IReadOnlyList<Googlekonto> Kontoer { get; private set; }
    public IReadOnlyList<Kalender> Kalendere { get; private set; }
    /// <summary>Kontoene som må logges inn igjen. Kalenderne og det som venter i køen, blir stående.</summary>
    public IReadOnlySet<Guid> TrengerInnlogging { get; private set; } = new HashSet<Guid>();
    /// <summary>Gjøreliste-kontoen er ikke logget inn, så ingenting kan hentes. Skal synes i hovedvinduet.</summary>
    public bool ManglerServerinnlogging { get; private set; }
    /// <summary>Kalenderne som ikke ble hentet sist. Det som var lagret, vises fortsatt.</summary>
    public IReadOnlyList<string> IkkeHentet { get; private set; } = [];
    public bool Henter { get; private set; }
    public DateTimeOffset? SistHentet => _sistFullHentet?.Tid;
    /// <summary>Teller opp for hver endring, så skjermen kan mellomlagre utregninger.</summary>
    public int Versjon { get; private set; }

    /// <summary>Noe som vises er endret: tegn på nytt.</summary>
    public event Action? Endret;

    // ---- Bakgrunnsarbeid ----

    private readonly List<Task> _bak = [];

    private void Bak(Func<Task> jobb)
    {
        _bak.RemoveAll(t => t.IsCompleted);
        _bak.Add(Kjor());
        async Task Kjor()
        {
            try { await jobb(); }
            catch (OperationCanceledException) { }
            catch (Exception e) { Logg("bakgrunn", Feiltekst.Norsk(e), e); }
        }
    }

    /// <summary>Venter til alt som er satt i gang i bakgrunnen, er ferdig (testene, og når appen lukkes).</summary>
    public async Task BakgrunnFerdigAsync()
    {
        while (_bak.FirstOrDefault(t => !t.IsCompleted) is { } t) await t;
    }

    private void Logg(string sted, string melding, Exception? feil = null, params (string, string)[] detaljer)
    {
        var d = detaljer.ToDictionary(x => x.Item1, x => x.Item2);
        if (feil != null) d["feil"] = feil.GetType().Name + ": " + feil.Message;
        if (feil is GoogleFeil { Raa: { } raa }) d["svar"] = raa;
        if (Kode(feil) is { } k) d["kode"] = k;
        _logg?.Invoke(sted, melding, d);
    }

    internal static string? Kode(Exception? e) => e switch { null => null, GoogleFeil g => g.Kode, _ => Feiltekst.Kode(e) };
    internal static string Beskriv(Exception e) => e is GoogleFeil ? e.Message : Feiltekst.Norsk(e);

    /// <summary>Viser feilen i banneret og skriver den i loggen.</summary>
    public void MeldFeil(string tekst, Exception? feil = null, string tjeneste = "Google Kalender", string sted = "kalender", params (string, string)[] detaljer)
    {
        Logg(sted, tekst, feil, detaljer);
        Meldinger.Feil = new(tekst, tjeneste, Kode(feil));
    }

    /// <summary>«Prøv igjen»: sender alle endringene Google avviste på nytt, i samme rekkefølge. Er det ingen, hentes alt igjen.</summary>
    public async Task ProvIgjenAsync()
    {
        Meldinger.Feil = null;
        if (_avviste.Count > 0)
        {
            foreach (var op in _avviste)
                _ko.Add(op.Slett ? op with { Hendelse = Gjeldende(op.Hendelse!) } : op.Utkast!.Eksisterende is not { } e ? op
                    : op with { Utkast = op.Utkast with { Eksisterende = Gjeldende(e) }, VistId = op.TilKalender + "|" + Gjeldende(e).HendelseId });
            _avviste.Clear();
            LagreKo();
            VisVentende();
            Bygg();
            await SendKoAsync();
            return;
        }
        _nokler.Nullstill();
        await HentKalendereAsync();
        await HentPaaNyttAsync();
    }

    // ---- Kalenderne ----

    public Kalender? Kalender(string? nokkel) => nokkel == null ? null : Kalendere.FirstOrDefault(k => k.Id == nokkel);
    public Googlekonto? Konto(Guid id) => Kontoer.FirstOrDefault(k => k.Id == id);
    public string Epost(Kalender k) => Konto(k.KontoId)?.Epost.ToLowerInvariant() ?? "";
    public IEnumerable<Kalender> Skrivbare => Kalendere.Where(k => k.KanSkrive);

    /// <summary>Kalenderen nye hendelser havner i.</summary>
    public Kalender? Standard => Kalender(Innstillinger.Standardkalender) is { KanSkrive: true } k ? k
        : Skrivbare.FirstOrDefault(x => x.Primaer) ?? Skrivbare.FirstOrDefault();

    // Kontonavnet er hashet fordi repoet er offentlig
    private const string Privatkonto = "c4bff184bb2d8392f159abb44f0c0d87bb12dc4dd1bbaa27e8dd512d970e7462";
    private readonly Dictionary<string, bool> _privat = [];
    private bool ErPrivat(Kalender k)
    {
        string navn = Epost(k).Split('@')[0];
        if (_privat.TryGetValue(navn, out bool p)) return p;
        return _privat[navn] = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(navn))).Equals(Privatkonto, StringComparison.OrdinalIgnoreCase);
    }
    private static bool Heter(Kalender k, string ord) => k.Navn.Contains(ord, StringComparison.OrdinalIgnoreCase);

    public Kalender? Privatkalender => Skrivbare.FirstOrDefault(k => k.Primaer && ErPrivat(k)) ?? Skrivbare.FirstOrDefault(k => k.Primaer && !Heter(k, "jobb"));
    public Kalender? Jobbkalender => Skrivbare.FirstOrDefault(k => Heter(k, "jobb") && ErPrivat(k)) ?? Skrivbare.FirstOrDefault(k => Heter(k, "jobb"));
    public Kalender? Kassererkalender => Skrivbare.FirstOrDefault(k => Heter(k, "kasserer")) ?? Skrivbare.FirstOrDefault(k => k.Primaer && Epost(k).Contains("kasserer"));

    /// <summary>Privat, Jobb og Kasserer: ett klikk i skjemaet og hurtigfeltet.</summary>
    public IReadOnlyList<Kalender> Hurtigkalendere => new[] { Privatkalender, Jobbkalender, Kassererkalender }.OfType<Kalender>().DistinctBy(k => k.Id).ToList();

    /// <summary>Resten, privatkontoens først.</summary>
    public IReadOnlyList<Kalender> AndreKalendere
    {
        get
        {
            var hurtig = Hurtigkalendere.Select(k => k.Id).ToHashSet();
            return Skrivbare.Where(k => !hurtig.Contains(k.Id)).OrderBy(k => ErPrivat(k) ? 0 : 1).ToList();
        }
    }

    public string Hurtignavn(Kalender k) => k.Id == Jobbkalender?.Id ? "Jobb" : k.Id == Kassererkalender?.Id ? "Kasserer" : k.Primaer ? "Privat" : k.Navn;

    // ---- Hva som vises ----

    // Samme Google-kalender fra flere kontoer: bare den beste kopien vises
    private (HashSet<string> Skjult, Dictionary<string, string> Synlig)? _dobbelt;
    private HashSet<string> _tvillinger = [];
    private static string GoogleId(string nokkel) => nokkel[(nokkel.IndexOf('|') + 1)..].ToLowerInvariant();
    private static string Tvilling(Hendelse h) => GoogleId(h.KalenderNokkel) + "#" + h.HendelseId;

    private (HashSet<string> Skjult, Dictionary<string, string> Synlig) Dobbelt
    {
        get
        {
            if (_dobbelt is { } d) return d;
            var sett = Innstillinger.Aktivt?.Kalendere.ToHashSet();
            int Rang(Kalender k) => (sett?.Contains(k.Id) ?? true ? 0 : 2) + (k.KanSkrive ? 0 : 1);
            var skjult = new HashSet<string>();
            var synlig = new Dictionary<string, string>();
            foreach (var g in Kalendere.GroupBy(k => k.KalenderId.ToLowerInvariant()))
            {
                var beste = g.MinBy(Rang)!;
                foreach (var k in g.Where(k => k.Id != beste.Id)) { skjult.Add(k.Id); synlig[g.Key] = beste.Id; }
            }
            _dobbelt = (skjult, synlig);
            return _dobbelt.Value;
        }
    }

    /// <summary>Kalenderne i sidemenyen, uten dobbeltkopiene.</summary>
    public IEnumerable<Kalender> SynligeKalendere => Kalendere.Where(k => !Dobbelt.Skjult.Contains(k.Id));

    private bool IVisning(Hendelse h)
    {
        string nokkel = h.KalenderNokkel;
        if (Dobbelt.Skjult.Contains(nokkel))
        {
            // Finnes den bare i den skjulte kopien (nettopp laget der), vises den som om den lå i den synlige
            if (_tvillinger.Contains(Tvilling(h)) || !Dobbelt.Synlig.TryGetValue(GoogleId(nokkel), out string? synlig)) return false;
            nokkel = synlig;
        }
        return Innstillinger.Aktivt is not { } sett || sett.Kalendere.Contains(nokkel);
    }

    public bool ErSkjult(Hendelse h) => Innstillinger.SkjulteHendelser.Contains(h.HendelseId) || (h.SerieId is { } s && Innstillinger.SkjulteHendelser.Contains(s));

    public bool ErSynlig(Hendelse h) => !(Innstillinger.SkjulBursdager && h.ErBursdag) && !ErSkjult(h) && IVisning(h);

    /// <summary>Hendelsene på dagen, heldags først. Uten forslaget fra Gjøreliste.</summary>
    public IReadOnlyList<Hendelse> Hendelser(DateTimeOffset dag) =>
        _dager.TryGetValue(Tid.Lokal(dag).Date, out var l) ? l.Where(ErSynlig).ToList() : [];

    /// <summary>Det dagene skal vise, med forslaget fra Gjøreliste på plassen sin.</summary>
    public IReadOnlyList<Hendelse> VisteHendelser(DateTimeOffset dag)
    {
        var liste = Hendelser(dag);
        if (Forslag is not { } f || !Tid.SammeDag(f.Start, dag)) return liste;
        var h = f.SomHendelse();
        int i = f.HeleDagen ? 0 : liste.TakeWhile(x => x.HeleDagen || x.Start <= f.Start).Count();
        return [.. liste.Take(i), h, .. liste.Skip(i)];
    }

    public Hendelse? Hendelse(string? id) => id != null && _alle.TryGetValue(id, out var h) ? h : null;
    public IEnumerable<Hendelse> AlleHendelser => _alle.Values;

    /// <summary>Appens utgave av hendelsene nå: slettede er borte, og endringer er med.</summary>
    public List<Hendelse> Ferske(IEnumerable<Hendelse> treff) => treff.Select(t => Hendelse(t.Id)).OfType<Hendelse>().Where(ErSynlig).ToList();

    /// <summary>Forrige og neste hendelse som begynner samme dag.</summary>
    public (Hendelse? Forrige, Hendelse? Neste) Naboer(Hendelse h)
    {
        var l = Hendelser(h.Start).Where(x => Tid.SammeDag(x.Start, h.Start)).OrderBy(x => x.Start).ThenBy(x => x.HeleDagen ? 0 : 1).ThenBy(x => x.Tittel, StringComparer.Ordinal).ToList();
        int i = l.FindIndex(x => x.Id == h.Id);
        return i < 0 ? (null, null) : (i > 0 ? l[i - 1] : null, i + 1 < l.Count ? l[i + 1] : null);
    }

    internal static Dictionary<DateTime, List<Hendelse>> Indeks(IEnumerable<Hendelse> hendelser)
    {
        var ut = new Dictionary<DateTime, List<Hendelse>>();
        foreach (var h in hendelser)
        {
            DateTime foerste = Tid.Lokal(h.Start).Date, slutt = Tid.Lokal(h.Slutt), siste = slutt.Date;
            if (h.HeleDagen || slutt == slutt.Date) siste = siste.AddDays(-1);
            if (siste < foerste) siste = foerste;
            var d = foerste;
            for (int n = 0; d <= siste && n < 800; n++, d = d.AddDays(1))
            {
                if (!ut.TryGetValue(d, out var l)) ut[d] = l = [];
                l.Add(h);
            }
        }
        foreach (var l in ut.Values)
            l.Sort((a, b) => a.HeleDagen != b.HeleDagen ? (a.HeleDagen ? -1 : 1) : a.Start != b.Start ? a.Start.CompareTo(b.Start) : string.CompareOrdinal(a.Id, b.Id));
        return ut;
    }

    private void Bygg(bool lagre = true)
    {
        var sett = new Dictionary<string, string>();
        var tvillinger = new HashSet<string>();
        foreach (var h in _alle.Values)
        {
            string t = Tvilling(h);
            if (!sett.TryAdd(t, h.KalenderNokkel) && sett[t] != h.KalenderNokkel) tvillinger.Add(t);
        }
        _tvillinger = tvillinger;
        _dager = Indeks(_alle.Values);
        Versjon++;
        if (lagre) LagreMaaneder();
        Endret?.Invoke();
        PlanleggVarsler();
    }

    private CancellationTokenSource? _lagring;
    private void LagreMaaneder()
    {
        _lagring?.Cancel();
        var ct = (_lagring = new()).Token;
        Bak(async () =>
        {
            await _vent(TimeSpan.FromSeconds(1), ct);
            ct.ThrowIfCancellationRequested();
            Hendelse[] alle = [.. _alle.Values];
            HashSet<string> maaneder = [.. _kjente];
            var (kalendere, kontoer) = (Kalendere, Kontoer);
            await Task.Run(() => _disk.Skriv(alle, maaneder, kalendere, kontoer), CancellationToken.None);
        });
    }

    /// <summary>Skriver til disken med en gang (når appen lukkes).</summary>
    public void LagreNaa()
    {
        LagreKo();
        _lagring?.Cancel();
        _disk.Skriv([.. _alle.Values], _kjente, Kalendere, Kontoer);
    }

    /// <summary>
    /// Bare når Tor selv logger ut: alt på PC-en slettes, også det som venter i køen. Vis <see cref="IkkeSendt"/> først.
    /// </summary>
    public void Toem() { _kolager.Bytt(new()); Nullstill(); }

    /// <summary>
    /// Knytter køen til kontoen som er logget inn. En annen konto enn sist: det usendte legges til side for den forrige og
    /// kommer fram igjen når den logger inn. Usant når det ikke gikk; da må ingenting sendes.
    /// </summary>
    public bool SettEier(string eier)
    {
        if (!LesKo()) return false;
        if (_kolager.Alt.Eier == eier) return true;
        if (_kolager.Alt.Eier == null) { _kolager.Alt.Eier = eier; LagreKo(); return true; }
        if (!_kolager.ByttEier(eier)) return false;
        Nullstill();
        VisVentende();
        Bygg(lagre: false);
        return true;
    }

    private void Nullstill()
    {
        _epoke++;
        _hentRunde++;
        _lagring?.Cancel();
        _holdt.Clear();
        _tpoHoldt.Clear();
        _nyligSlettet.Clear();
        _nyligLagret.Clear();
        _alle = [];
        _hentet.Clear(); _hentes.Clear(); _kjente = []; _serieregler.Clear();
        (Kontoer, Kalendere, _kalendereHentet, _sistFullHentet, _dobbelt) = ([], [], false, null, null);
        TrengerInnlogging = new HashSet<Guid>();
        Meldinger.Feil = null;
        Meldinger.Boble = null;
        _disk.Toem();
        Bygg(lagre: false);
    }
}
