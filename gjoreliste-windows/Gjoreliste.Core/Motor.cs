using System.ComponentModel;
using System.Text;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Det motoren trenger utenfra. Bare mappa må settes i appen; resten har vanlige standardvalg.</summary>
public sealed class Motoroppsett
{
    /// <summary>Mappa for hurtigbuffer, kø og valg. Null = bare i minnet.</summary>
    public string? Mappe { get; init; }
    public Disk? Disk { get; init; }
    public IKlokke Klokke { get; init; } = new Systemklokke();
    public Func<TimeSpan, CancellationToken, Task> Vent { get; init; } = Task.Delay;
    /// <summary>Et tall fra og med 0 til 1.</summary>
    public Func<double> Tilfeldig { get; init; } = Random.Shared.NextDouble;
    public IFillager? Filer { get; init; }
    /// <summary>Tar imot feil til app_feil: sted, det Tor fikk se, og feilen. Kobles til Felles.Core.Feilko.</summary>
    public Action<string, string, Exception?>? Feillogg { get; init; }
}

/// <summary>Angre-boblen nederst.</summary>
public sealed class Angreboble
{
    internal Angreboble(string tekst) => Tekst = tekst;

    public string Tekst { get; internal set; }
    /// <summary>Teksten sier selv hva som ble gjort. Etter tale vises den i stedet for det som ble hørt.</summary>
    public bool Tydelig { get; internal set; }
    internal string? OppgaveId { get; init; }
    /// <summary>Oppgaven som ble laget.</summary>
    internal string? NyOppgaveId { get; init; }
    /// <summary>Feltene slik de var. Bare de settes tilbake, så andres endringer imens står.</summary>
    internal JsonObject? Felter { get; init; }
    internal string? HusarbeidId { get; init; }
    /// <summary>Poeng som ble gitt samtidig, og som skal bort igjen.</summary>
    internal List<string> Poengrader { get; } = new();
    internal Action? Handling { get; init; }
}

/// <summary>Feilbanneret øverst.</summary>
public sealed class Feilbanner
{
    internal Feilbanner(string tekst, string kode, bool blir, bool kanProves, Func<Task>? prov) =>
        (Tekst, Kode, Blir, KanProves, Prov) = (tekst, kode, blir, kanProves, prov);

    public string Tekst { get; }
    /// <summary>Tjenesten og koden, for eksempel «Databasen (Supabase) · kode 503».</summary>
    public string Kode { get; }
    /// <summary>Vis «Prøv igjen».</summary>
    public bool KanProves { get; }
    /// <summary>En vellykket henting tar den ikke bort.</summary>
    internal bool Blir { get; }
    internal Func<Task>? Prov { get; }
}

/// <summary>Kjører én jobb om gangen. De som spør imens, venter på den som går.</summary>
internal sealed class EnOmGangen
{
    private Task? _paagaar;

    public bool Paagaar => _paagaar != null;
    public Task Vent() => _paagaar ?? Task.CompletedTask;

    public Task Kjor(Func<Task> jobb)
    {
        if (_paagaar != null) return _paagaar;
        var ferdig = new TaskCompletionSource();
        _paagaar = ferdig.Task;
        return Inn();

        async Task Inn()
        {
            try { await jobb(); }
            finally
            {
                _paagaar = null;
                ferdig.SetResult();
            }
        }
    }
}

/// <summary>
/// Hele Gjøremål uten skjermer. Alt brukes fra samme tråd (skjermtråden). Skjermen lytter på <see cref="Endret"/> og leser
/// på nytt; ingen regler trengs i skjermen. Hver handling synes med en gang, legges i køen på disken og sendes når det er nett.
/// </summary>
public sealed partial class Motor : INotifyPropertyChanged
{
    private const string KoFil = "ko.json";
    private const string CacheFil = "cache.json";
    private static readonly TimeSpan EgenTid = TimeSpan.FromSeconds(15);

    private readonly Motoroppsett _oppsett;
    private readonly Api _api;
    private readonly Disk _disk;
    private readonly Lokalt _lokalt;
    private readonly Tid _tid;
    private readonly SynchronizationContext? _kontekst = SynchronizationContext.Current;
    private readonly List<Task> _jobber = new();
    private readonly Dictionary<string, DateTimeOffset> _meldt = new();
    private readonly Dictionary<string, DateTimeOffset> _egne = new();

    private List<Oppgave> _oppgaver = new();
    private List<Ventende> _ventende = new();
    private List<Poengrad> _poeng = new();
    private List<Mote> _moter = new();
    private List<Husarbeid> _husarbeid = new();
    private Dictionary<string, string> _prosjekter = new();
    private Dictionary<string, int>? _plass;
    private int _versjon;
    private bool _endretVenter;
    private CancellationTokenSource? _cacheVenter;
    private long _sisteId;

    public Motor(ISupabase supabase, Motoroppsett? oppsett = null)
    {
        _oppsett = oppsett ?? new Motoroppsett();
        _api = new Api(supabase);
        _disk = _oppsett.Disk ?? new Disk(_oppsett.Mappe, t => Logg("Disken", t, null));
        _lokalt = new Lokalt(_disk);
        _tid = new Tid(_oppsett.Klokke);
        Valg = new Valg(_lokalt);
        Handle = new Handleliste(_api, _disk, _oppsett.Klokke, _oppsett.Vent, Logg);
        Handle.Endret += Meld;
        supabase.InnloggingEndret += (_, _) => PaaTraaden(Meld);
        LesLokalt();
        _tikk = Tikksignatur();
    }

    /// <summary>Noe er endret: les på nytt. Kommer samlet, på skjermtråden.</summary>
    public event Action? Endret;
    public event PropertyChangedEventHandler? PropertyChanged;

    public Valg Valg { get; }
    public Handleliste Handle { get; }
    public Tid Tid => _tid;
    public string IDag => _tid.IDag;

    public bool Innlogget => _api.Supabase.ErInnlogget;
    public string? Konto => _api.Supabase.Konto;
    /// <summary>Henter nytt fra databasen akkurat nå.</summary>
    public bool Laster { get; private set; }
    public Feilbanner? Feil { get; private set; }
    public Angreboble? Angre { get; private set; }
    /// <summary>Når Tor sist gjorde noe selv, og poengene det ga. «+N» i toppen vises i 1,4 sekunder etter dette.</summary>
    public DateTimeOffset SisteHandling { get; private set; } = DateTimeOffset.MinValue;

    public IReadOnlyList<Oppgave> Oppgaver => _oppgaver;
    public IReadOnlyList<Ventende> VentendeRader => _ventende;
    public IReadOnlyList<Poengrad> Poengrader => _poeng;
    public IReadOnlyList<Mote> Moter => _moter;
    public IReadOnlyList<Husarbeid> Husarbeidslogg => _husarbeid;
    public IReadOnlyDictionary<string, string> Prosjekter => _prosjekter;

    public Oppgave? Finn(string? id)
    {
        if (id == null) return null;
        int i = Plass(id);
        return i < 0 ? null : _oppgaver[i];
    }

    private int Plass(string id)
    {
        if (_plass == null)
        {
            _plass = new Dictionary<string, int>(_oppgaver.Count, StringComparer.Ordinal);
            for (int i = 0; i < _oppgaver.Count; i++) _plass.TryAdd(_oppgaver[i].Id, i);
        }
        return _plass.TryGetValue(id, out int p) ? p : -1;
    }

    // ---- Endringer i minnet ----

    private void SettOppgaver(List<Oppgave> nye)
    {
        _oppgaver = nye;
        _plass = null;
        Ny();
    }

    private void Bytt(Oppgave ny)
    {
        int i = Plass(ny.Id);
        if (i < 0) return;
        _oppgaver[i] = ny;
        Ny();
    }

    private void LeggInn(Oppgave ny)
    {
        _oppgaver.Add(ny);
        _plass = null;
        Ny();
    }

    private void TaUt(Func<Oppgave, bool> hvilke)
    {
        if (_oppgaver.RemoveAll(t => hvilke(t)) == 0) return;
        _plass = null;
        Ny();
    }

    /// <summary>Data er endret: hurtigminnene gjelder ikke lenger, og skjermen får beskjed.</summary>
    private void Ny()
    {
        _versjon++;
        Meld();
    }

    private void Meld()
    {
        if (_kontekst == null) { Varsle(); return; }
        if (_endretVenter) return;
        _endretVenter = true;
        _kontekst.Post(_ => { _endretVenter = false; Varsle(); }, null);
    }

    private void Varsle()
    {
        Endret?.Invoke();
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(string.Empty));
    }

    private void PaaTraaden(Action a)
    {
        if (_kontekst == null || SynchronizationContext.Current == _kontekst) a();
        else _kontekst.Post(_ => a(), null);
    }

    // ---- Bakgrunnsjobber ----

    /// <summary>Starter en jobb ingen venter på. En feil havner i loggen, aldri i løse lufta.</summary>
    private void Start(Func<Task> jobb)
    {
        _jobber.RemoveAll(t => t.IsCompleted);
        Task t = Kjor();
        if (!t.IsCompleted) _jobber.Add(t);

        async Task Kjor()
        {
            try { await jobb(); }
            catch (OperationCanceledException) { }
            catch (Exception feil) { Logg("Bakgrunnen", "Noe gikk galt i bakgrunnen.", feil); }
        }
    }

    /// <summary>Utsetter en jobb. Kommer det en ny før tiden er ute, faller den første bort.</summary>
    private void Utsett(ref CancellationTokenSource? venter, TimeSpan tid, Func<Task> jobb)
    {
        venter?.Cancel();
        var min = venter = new CancellationTokenSource();
        Start(async () =>
        {
            await _oppsett.Vent(tid, min.Token);
            if (!min.IsCancellationRequested) await jobb();
        });
    }

    private async void Om(TimeSpan tid, Action a)
    {
        try
        {
            await _oppsett.Vent(tid, CancellationToken.None);
            a();
        }
        catch (Exception feil) { Logg("Bakgrunnen", "Noe gikk galt i bakgrunnen.", feil); }
    }

    /// <summary>Samme feil sendes høyst én gang i minuttet.</summary>
    private void Logg(string sted, string melding, Exception? feil)
    {
        if (_oppsett.Feillogg == null) return;
        DateTimeOffset naa = _oppsett.Klokke.Naa;
        string k = sted + "|" + melding;
        if (_meldt.TryGetValue(k, out DateTimeOffset sist) && naa - sist < TimeSpan.FromMinutes(1)) return;
        if (_meldt.Count > 200) _meldt.Clear();
        _meldt[k] = naa;
        _oppsett.Feillogg(sted, melding, feil);
    }

    // ---- Disken ----

    private void LesLokalt()
    {
        string? kotekst = _disk.Les(KoFil);
        _ko.AddRange(Ko.Les(kotekst, out int tapt));
        if (tapt > 0)
        {
            _disk.TaVarePaa(KoFil);
            Logg("Køen på disken", "Noen endringer som ventet på nett, kunne ikke leses.", null);
        }
        LesInnstillingerLokalt();
        if (_disk.Les(CacheFil) is string tekst)
        {
            if (Json.Les(tekst) is JsonObject c)
            {
                _oppgaver = Lest(c["tasks"], Oppgave.Les);
                _ventende = Lest(c["waiting"], Ventende.Les);
                _poeng = Lest(c["wins"], Poengrad.Les);
                _moter = Lest(c["meetings"], Mote.Les);
                _husarbeid = Lest(c["chores"], Husarbeid.Les);
                _prosjekter = Prosjektkart(c["projects"]);
            }
            else
            {
                Logg("Hurtigbufferen", "Den lagrede lista kunne ikke leses. Den hentes på nytt.", null);
            }
        }
        // Køen skrives før hurtigbufferen. Lukkes appen imellom, legges endringene oppå her
        _oppgaver = MedKo(_oppgaver);
        _ventende = MedKoVentende(_ventende);
        _poeng = MedKoPoeng(_poeng);
        _husarbeid = MedKoHusarbeid(_husarbeid);
        _versjon++;
    }

    private static List<T> Lest<T>(JsonNode? n, Func<JsonNode?, T?> les) where T : Rad
    {
        var ut = new List<T>();
        if (n is JsonArray a) foreach (JsonNode? v in a) if (les(v) is T r) ut.Add(r);
        return ut;
    }

    private static Dictionary<string, string> Prosjektkart(JsonNode? n)
    {
        var ut = new Dictionary<string, string>(StringComparer.Ordinal);
        if (n is JsonArray a)
            foreach (JsonNode? v in a)
                if (v is JsonObject o && Json.Str(o["k"]) is string k && Json.Str(o["n"]) is string navn) ut.TryAdd(k, navn);
        return ut;
    }

    private void SkrivKo() => _disk.Skriv(KoFil, Ko.Skriv(_ko));

    private void CacheSnart() => Utsett(ref _cacheVenter, TimeSpan.FromMilliseconds(500), () => { SkrivCache(); return Task.CompletedTask; });

    private void SkrivCache()
    {
        _cacheVenter?.Cancel();
        _cacheVenter = null;
        // Det som ble ferdig for over 60 dager siden, hentes fra databasen etter start og trenger ikke ligge på disken
        string grense = _tid.Legg(IDag, -60);
        var s = new StringBuilder("{\"savedAt\":\"").Append(_tid.NaaIso()).Append("\",\"tasks\":");
        Rader(s, _oppgaver.Where(t => t.Apen || t.Gjentas != null || string.CompareOrdinal(t.GjortTid ?? "9", grense) >= 0));
        Rader(s.Append(",\"waiting\":"), _ventende);
        Rader(s.Append(",\"wins\":"), _poeng);
        Rader(s.Append(",\"meetings\":"), _moter);
        Rader(s.Append(",\"chores\":"), _husarbeid);
        var p = new JsonArray();
        foreach (var (k, n) in _prosjekter) p.Add(Json.Objekt(("k", k), ("n", n)));
        s.Append(",\"projects\":").Append(Json.Tekst(p)).Append('}');
        _disk.SkrivSnart(CacheFil, s.ToString());

        static void Rader(StringBuilder s, IEnumerable<Rad> rader) => s.Append('[').AppendJoin(',', rader.Select(r => r.Tekst)).Append(']');
    }

    /// <summary>Når vinduet lukkes eller PC-en går i dvale: alt som venter på å bli skrevet, skrives nå.</summary>
    public void SkrivNaa()
    {
        Handle.FullforAngre();
        MerkSidenSistSett();
        if (_cacheVenter != null) SkrivCache();
        SkrivKo();
        _disk.Tom();
    }

    // ---- Angre og feil ----

    private Angreboble VisAngre(Angreboble a, double sekunder = 3)
    {
        Angre = a;
        Meld();
        void Lukk()
        {
            if (!ReferenceEquals(Angre, a)) return;
            if (AngreHoldes?.Invoke() == true) { Om(TimeSpan.FromSeconds(1), Lukk); return; }
            Angre = null;
            Meld();
        }
        Om(TimeSpan.FromSeconds(sekunder), Lukk);
        return a;
    }

    private Func<bool>? _angreHoldes;
    /// <summary>Angre-boblene blir stående så lenge dette er sant. Skjermen svarer på om mikrofonen er i bruk.</summary>
    public Func<bool>? AngreHoldes { get => _angreHoldes; set => _angreHoldes = Handle.HoldAngre = value; }

    private Angreboble VisAngre(string tekst, Action handling, double sekunder = 3) => VisAngre(new Angreboble(tekst) { Handling = handling }, sekunder);

    /// <summary>Angrer det som står i boblen, også fra handlelista. Falsk når det ikke er noe å angre.</summary>
    public bool AngreSiste()
    {
        if (Angre is not Angreboble a) return Handle.AngreSiste();
        Angre = null;
        foreach (string p in a.Poengrader) FjernPoeng(p);
        if (a.Handling != null) a.Handling();
        else if (a.HusarbeidId != null) FjernHusarbeid(a.HusarbeidId);
        else if (a.OppgaveId != null && a.Felter != null && Finn(a.OppgaveId) is Oppgave cur) Bruk(cur.MedFelter(a.Felter), null);
        Meld();
        return true;
    }

    public void LukkAngre()
    {
        Angre = null;
        Meld();
    }

    /// <summary>En feil som ikke gjelder hentingen av lista. Den står til den lukkes eller prøves igjen.</summary>
    private void VisFeil(string tekst, Exception feil, Func<Task>? prov = null)
    {
        Feil = new Feilbanner(tekst + " " + Norsk(feil), Kode(feil), blir: true, kanProves: prov != null, prov);
        Logg("Motoren", tekst, feil);
        Meld();
    }

    public void LukkFeil()
    {
        Feil = null;
        Meld();
    }

    /// <summary>«Prøv igjen» i banneret.</summary>
    public Task ProvIgjenAsync()
    {
        Func<Task>? prov = Feil?.Prov;
        LukkFeil();
        return prov != null ? prov() : LastAsync();
    }

    internal static string Norsk(Exception feil)
    {
        if (feil is SupabaseFeil { Status: int k })
        {
            return k switch
            {
                401 => "Innloggingen har gått ut. Logg inn på nytt.",
                403 => "Du har ikke tilgang til dette.",
                404 => "Fant ikke det som skulle endres i databasen.",
                408 or 429 => "Databasen har mye å gjøre akkurat nå. Prøv igjen om litt.",
                >= 500 => "Databasen svarer ikke akkurat nå. Prøv igjen om litt.",
                _ => "Databasen sa nei (kode " + k + ").",
            };
        }
        return Feiltekst.Norsk(feil);
    }

    internal static string Kode(Exception feil) => feil is SupabaseFeil { Status: int k } ? "Databasen (Supabase) · kode " + k
        : feil is SupabaseFeil { UtenNett: true } ? "Nettet" : Feiltekst.Kode(feil);

    /// <summary>Venter til bakgrunnsjobbene er ferdige (bare tester; jobber som venter på klokka, telles ikke).</summary>
    internal IReadOnlyList<Task> Jobber => _jobber;

    /// <summary>En ny id, som i de andre appene: «i» og tidspunktet i base 36. Aldri den samme to ganger.</summary>
    private string NyId()
    {
        long ms = Math.Max(_oppsett.Klokke.Naa.ToUnixTimeMilliseconds(), _sisteId + 1);
        _sisteId = ms;
        return "i" + Base36(ms);
    }

    internal static string Base36(long n)
    {
        const string tegn = "0123456789abcdefghijklmnopqrstuvwxyz";
        var s = new StringBuilder();
        do { s.Insert(0, tegn[(int)(n % 36)]); n /= 36; } while (n > 0);
        return s.ToString();
    }

    private static string Uuid() => Guid.NewGuid().ToString();
}

/// <summary>Valg som bare gjelder denne PC-en.</summary>
public sealed class Valg
{
    private readonly Lokalt _l;
    internal Valg(Lokalt l) => _l = l;

    /// <summary>Lista som sist var åpen: idag, gjoremal, husarbeid, senere, lagtbort, gjort, venter eller p:PROSJEKT.</summary>
    public string Liste { get => _l.Str("liste") ?? "idag"; set => _l.Sett("liste", value); }
    public bool VisAlleProsjekter { get => _l.Bool("alleProsjekter") == true; set => _l.Sett("alleProsjekter", value); }
    /// <summary>Det Tor har begynt på i «Ny oppgave». «Avbryt» tømmer den.</summary>
    public string NyKladd { get => _l.Str("nyKladd") ?? ""; set => _l.Sett("nyKladd", value.Length == 0 ? null : value); }
    /// <summary>Hvor uka vises: begge, lista eller oppgaven.</summary>
    public string Ukevisning { get => _l.Str("ukevisning") ?? "begge"; set => _l.Sett("ukevisning", value); }
    public IReadOnlyList<string> SkjulteKalendere { get => Strenger("skjulteKalendere"); set => _l.Sett("skjulteKalendere", Json.Liste(value)); }
    /// <summary>Kalendere som er sett i uka, til bryterne i innstillingene.</summary>
    public IReadOnlyList<string> KjenteKalendere { get => Strenger("kjenteKalendere"); internal set => _l.Sett("kjenteKalendere", Json.Liste(value)); }

    /// <summary>Det Tor har begynt på i «Si noe om denne», per oppgave.</summary>
    public string SiKladd(string oppgave) => Json.Str((_l.Node("siKladd") as JsonObject)?[oppgave]) ?? "";

    public void SettSiKladd(string oppgave, string tekst)
    {
        var o = _l.Node("siKladd")?.DeepClone() as JsonObject ?? new JsonObject();
        if (string.IsNullOrWhiteSpace(tekst)) o.Remove(oppgave);
        else o[oppgave] = tekst;
        _l.Sett("siKladd", o.Count == 0 ? null : o);
    }

    internal void TomKladder()
    {
        _l.Sett("siKladd", null);
        _l.Sett("nyKladd", null);
    }

    private List<string> Strenger(string k) => _l.Node(k) is JsonArray a ? a.Select(Json.Str).Where(s => s != null).Select(s => s!).ToList() : new();
}
