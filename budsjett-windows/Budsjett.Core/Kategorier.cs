using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Kjøpene i én tidligere måned.</summary>
public sealed record Kjopsmaned(string Navn, IReadOnlyList<Kjopsrad> Kjop);

/// <summary>Et kjøp under en kategori. Av et oppdelt kjøp vises delen som hører hit, så radene stemmer med «brukt».</summary>
public sealed record Kjopsrad(Transaksjon Transaksjon, long Belop, Forslagsvalg? Forslag)
{
    public string Dag => (Dato.Les(Transaksjon.Dato)?.Day ?? 0).ToString(CultureInfo.InvariantCulture);
    public string BelopTekst => Belop > 0 ? "+" + Fmt.Kolonne(Belop) : Fmt.Kolonne(-Belop);
    public Fargetone Farge => Belop > 0 ? Fargetone.Gronn : Fargetone.Vanlig;
    /// <summary>«av 900» når bare en del av kjøpet hører hit.</summary>
    public string? AvTekst => Belop == Transaksjon.Belop ? null : "av " + Fmt.Kolonne(Math.Abs(Transaksjon.Belop));
    /// <summary>Oppdelte kjøp flyttes i skjemaet.</summary>
    public bool KanFlyttes => !Transaksjon.ErDelt;
}

/// <summary>«Betal tilbake» på kategorien felles skylder penger. Månedens faste sparing teller ikke som tilbakebetaling.</summary>
public sealed class TilbakebetalingBuffer
{
    private readonly Lager _lager;
    private readonly BudsjettKategori _kategori;
    private readonly TilGode _skyld;

    internal TilbakebetalingBuffer(Lager lager, BudsjettKategori kategori, TilGode skyld)
    {
        _lager = lager;
        _kategori = kategori;
        _skyld = skyld;
    }

    /// <summary>Det faste som ikke er fordelt ennå denne måneden.</summary>
    internal long Mangler => Math.Max(0, (_skyld.Fast ?? 0) - _kategori.Fordelt);
    public string HeleTekst => "Betal tilbake " + Fmt.Belop(_skyld.Belop);
    public string? FastTekst => Mangler > 0 ? $"Månedens faste {Fmt.Belop(Mangler)} fordeles i tillegg" : null;

    public Task BetalHeleAsync() => BetalAsync(_skyld.Belop);
    public static bool KanBetale(string del) => Tolk.Belop(del) > 0;

    /// <summary>Betaler en del, aldri mer enn det felles skylder. Gir false når beløpet ikke kan brukes.</summary>
    public async Task<bool> BetalDelAsync(string del)
    {
        if (Tolk.Belop(del) is not { } v || v <= 0) return false;
        await BetalAsync(Math.Min(v, _skyld.Belop));
        return true;
    }

    private Task BetalAsync(long belop) => _lager.FordelMedAngreAsync(_kategori, _kategori.Fordelt + Mangler + belop);
}

/// <summary>«Flytt penger» mellom kategorien og en annen, eller Klar til fordeling.</summary>
public sealed class FlyttSkjema : Observerbar
{
    /// <summary>Nøkkelen til «Klar til fordeling» i <see cref="Valg"/>.</summary>
    public const string Klar = "klar";
    private readonly Lager _lager;
    private readonly string _kategori;

    internal FlyttSkjema(Lager lager, string kategori)
    {
        _lager = lager;
        _kategori = kategori;
    }

    private bool _hent = true;
    /// <summary>Hent penger hit, ellers send herfra.</summary>
    public bool HentHit { get => _hent; set { if (Sett(ref _hent, value)) { Meld(nameof(AnnenTekst)); Meld(nameof(OverforbrukTekst)); } } }
    public string AnnenTekst => _hent ? "Fra" : "Til";
    private string _annen = Klar;
    public string Annen { get => _annen; set => Sett(ref _annen, value ?? Klar); }
    private string _belop = "";
    public string BelopTekst { get => _belop; set { if (Sett(ref _belop, value)) Meld(nameof(KanFlytte)); } }
    public bool KanFlytte => Tolk.Belop(_belop) > 0 && _lager.TallForManeden;

    public IReadOnlyList<Kategorivalg> Valg => new[] { new Kategorivalg(Klar, $"Klar til fordeling ({Fmt.Belop(_lager.Oversikt?.KlarTilFordeling ?? 0)})") }
        .Concat((_lager.Oversikt?.Grupper ?? Array.Empty<Gruppe>()).SelectMany(g => g.Kategorier.Where(k => k.Id != _kategori)
            .Select(k => new Kategorivalg(k.Id, $"{k.Navn} ({Fmt.Belop(k.Tilgjengelig)})", g.Navn)))).ToList();

    private long Overforbruk => Math.Max(0, -(_lager.Oversikt?.Kategori(_kategori)?.Tilgjengelig ?? 0));
    public string? OverforbrukTekst => _hent && Overforbruk > 0 ? $"Bruk overforbruket ({Fmt.Belop(Overforbruk)})" : null;
    public void BrukOverforbruk() => BelopTekst = Fmt.Felt(Overforbruk);

    /// <summary>Tømmer feltet med en gang, så et nytt trykk ikke flytter to ganger.</summary>
    public async Task<bool> FlyttAsync()
    {
        if (Tolk.Belop(_belop) is not { } b || b <= 0 || !_lager.TallForManeden) return false;
        BelopTekst = "";
        var annen = _annen == Klar ? null : _annen;
        return await (_hent ? _lager.FlyttAsync(annen, _kategori, b) : _lager.FlyttAsync(_kategori, annen, b));
    }
}

/// <summary>Målet på en kategori. Lagres av seg selv når siden lukkes eller kategorien byttes.</summary>
public sealed class MalSkjema : Observerbar, IApentSkjema
{
    /// <summary>Måltypene med navn og forklaring.</summary>
    public static readonly IReadOnlyList<(string Type, string Navn, string? Forklaring)> Typer = new (string, string, string?)[]
    {
        ("ingen", "Ingen mål", null),
        ("manedlig", "Fast beløp hver måned", "For regninger og lommepenger: samme beløp hver måned."),
        ("innen_dato", "Spar opp innen en dato", "For sanne utgifter som jul, ferie og forsikring: appen regner ut hvor mye du må sette av hver måned."),
        ("saldo", "Hold en saldo", "For buffer: hold alltid minst dette beløpet i kategorien."),
    };

    private readonly Lager _lager;
    private readonly string _kategori;
    private readonly string _vist = "";
    private string _lagret;

    internal MalSkjema(Lager lager, string kategori)
    {
        _lager = lager;
        _kategori = kategori;
        var i = Info;
        var k = lager.Oversikt?.Kategori(kategori);
        _type = i?.MalType ?? k?.MalType ?? "ingen";
        if ((i?.MalBelop ?? k?.MalBelop) is { } b) _belop = _vist = Fmt.Kolonne(b);
        _dato = Dato.Les(i?.MalDato ?? k?.MalDato) ?? Dato.Dag(lager.Naa).AddMonths(6);
        _lagret = Tilstand;
        lager.Registrer(this);
    }

    private KategoriInfo? Info => _lager.Kategorier.FirstOrDefault(k => k.Id == _kategori);
    private string Tilstand => $"{_type}|{_belop}|{Dato.Iso(_dato)}";

    private string _type;
    /// <summary>En ukjent måltype fra serveren beholdes til Tor velger en annen.</summary>
    public string Type { get => _type; set { if (Sett(ref _type, value ?? "ingen")) { Meld(nameof(KanLagre)); Meld(nameof(HarBelop)); Meld(nameof(HarDato)); Meld(nameof(Forklaring)); } } }
    private string _belop = "";
    public string BelopTekst { get => _belop; set { if (Sett(ref _belop, value)) Meld(nameof(KanLagre)); } }
    private DateOnly _dato;
    public DateOnly InnenDato { get => _dato; set => Sett(ref _dato, value); }
    public bool HarBelop => _type != "ingen";
    public bool HarDato => _type == "innen_dato";
    public string? Forklaring => Typer.FirstOrDefault(t => t.Type == _type).Forklaring;
    public string? FremdriftTekst => _lager.Oversikt?.Kategori(_kategori)?.MalFremdrift is { } f ? $"{(int)(f * 100)} % av målet" : null;

    /// <summary>Et valgt mål uten gyldig beløp kan ikke lagres. Ellers ville målet blitt slettet stille.</summary>
    public bool KanLagre => !HarBelop || Tolk.Belop(_belop) != null;

    public async Task<bool> LagreAsync()
    {
        if (Rad() is not { } rad) return false;
        _lagret = Tilstand;
        return await _lager.LagreKategoriAsync(rad);
    }

    private KategoriInfo? Rad()
    {
        if (Info is not { } i || !KanLagre) return null;
        if (!HarBelop) return i with { MalType = null, MalBelop = null, MalDato = null };
        // Står beløpet urørt, beholdes det lagrede med øre. Ukjent måltype beholder også datoen
        var belop = (_belop == _vist ? i.MalBelop : null) ?? Tolk.Belop(_belop);
        var kjent = Typer.Any(t => t.Type == _type);
        return i with { MalType = _type, MalBelop = belop, MalDato = HarDato ? Dato.Iso(_dato) : kjent ? null : i.MalDato };
    }

    internal void Lukk()
    {
        _lager.Avregistrer(this);
        if (Tilstand != _lagret && KanLagre) _lager.Start(LagreAsync);
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (Tilstand == _lagret || Rad() is not { } rad) return;
        _lagret = Tilstand;
        _lager.SkrivNa("kategori_lagre", rad.Json());
    }
}

/// <summary>Én kategori i måneden som vises: tallene, kjøpene, målet og flytting.</summary>
public sealed class KategoriSide : Side
{
    private string _vist = "", _hentetFor = "";
    private int _eldreGrense = 100;
    private IReadOnlyList<Transaksjon> _kjop = Array.Empty<Transaksjon>(), _eldre = Array.Empty<Transaksjon>();
    private Dictionary<string, string> _forslag = new();

    public KategoriSide(Lager lager, string kategoriId) : base(lager)
    {
        KategoriId = kategoriId;
        Flytt = new FlyttSkjema(lager, kategoriId);
        Mal = new MalSkjema(lager, kategoriId);
        _hentetFor = Stempel;
    }

    public string KategoriId { get; }
    public FlyttSkjema Flytt { get; }
    public MalSkjema Mal { get; }

    /// <summary>Tallene for måneden. Null når kategorien ikke finnes i den (for eksempel nettopp skjult).</summary>
    public BudsjettKategori? Kategori => Lager.Oversikt?.Kategori(KategoriId);
    /// <summary>Tallene er fra en annen måned enn den som er valgt. Vis at de hentes; ingenting kan endres så lenge.</summary>
    public bool HenterManeden => Lager.Oversikt != null && !Lager.TallForManeden;
    public string Navn => Kategori?.Navn ?? Lager.KategoriNavn(KategoriId) ?? "Kategori";
    public string? Undertekst => Kategori is { } k ? $"{Fmt.Belop(-k.Aktivitet)} brukt · {Fmt.Belop(k.Tilgjengelig)} igjen" : null;
    /// <summary>Det «Framover» regnet med for måneden, og hvorfor.</summary>
    public Anslag? Anslag => Lager.Oversikt?.Anslag.FirstOrDefault(a => a.KategoriId == KategoriId);
    public string? Snitt12Tekst => Kategori?.Snitt12 is { } s ? Fmt.Belop(s) : null;
    public bool HarUndergrupper => Kategori?.Navn == "Diverse";

    // ---- Fordel-knappen ----

    /// <summary>
    /// Beløpet kategorien får med ett trykk: dekk det som er brukt, og i denne måneden og framover også målet. En måned som er
    /// over, fylles bare opp til faktisk forbruk.
    /// </summary>
    public long FordelBelop
    {
        get
        {
            if (Kategori is not { } k) return 0;
            var mal = Lager.Maned < Lager.DenneManed ? 0 : k.MalBehov ?? 0;
            return k.Fordelt + Math.Max(0, Math.Max(mal, k.Spesial == null ? -k.Tilgjengelig : 0));
        }
    }
    public bool ErFordelt => Kategori is not { } k || FordelBelop == k.Fordelt;
    public string FordelTekst => (ErFordelt ? "Fordelt " : "Fordel ") + Fmt.Kolonne(FordelBelop);
    public string? SnittValg => Kategori?.Snitt12 is { } s and > 50 ? "Snitt 12 måneder  " + Fmt.Kolonne(s) : null;

    public Task FordelMedAngreAsync() => SettFordeltAsync(FordelBelop);
    public Task FordelSnittAsync() => Kategori?.Snitt12 is { } s ? SettFordeltAsync(s) : Task.CompletedTask;
    public Task NullstillAsync() => SettFordeltAsync(0);
    public Task SettFordeltAsync(long belop) => Kategori is { } k ? Lager.FordelMedAngreAsync(k, belop) : Task.CompletedTask;

    /// <summary>«Skriv beløp». Gir false når teksten ikke er et beløp.</summary>
    public async Task<bool> SkrivBelopAsync(string tekst)
    {
        if (Kategori is not { } k || !Lager.TallForManeden) return false;
        if (Tolk.Belop(tekst, k.Fordelt) is not { } b)
        {
            Lager.UgyldigBelop(tekst);
            return false;
        }
        await Lager.FordelMedAngreAsync(k, b);
        return true;
    }

    public TilbakebetalingBuffer? Tilbakebetaling =>
        Lager.Oversikt?.SkylderBuffer is { } s && s.KategoriId == KategoriId && Kategori is { } k ? new(Lager, k, s) : null;

    // ---- Kjøpene ----

    private string _sok = "";
    /// <summary>Filtrerer kjøpene på mottakeren.</summary>
    public string Sok { get => _sok; set { if (Sett(ref _sok, value ?? "")) MeldKjop(); } }

    public IReadOnlyList<Kjopsrad> Kjop => Rader(_kjop);
    public IReadOnlyList<Kjopsmaned> Eldre => Rader(_eldre).GroupBy(r => r.Transaksjon.Dato[..7])
        .Select(g => new Kjopsmaned(Dato.Les(g.Key + "-01") is { } m ? Fmt.Maned(m) : g.Key, g.ToList())).ToList();
    private bool _lastet;
    /// <summary>Hentet minst én gang: først da kan det stå «Ingen transaksjoner».</summary>
    public bool Lastet { get => _lastet; private set => Sett(ref _lastet, value); }
    private bool _finnesEldre;
    public bool FinnesEldre { get => _finnesEldre; private set => Sett(ref _finnesEldre, value); }
    /// <summary>Kategoriene et kjøp kan flyttes til.</summary>
    public IReadOnlyList<Kategorivalg> Flyttevalg => Kategorivalg.Liste(Lager, inntekt: false).Where(v => v.Nokkel != KategoriId).ToList();

    private List<Kjopsrad> Rader(IReadOnlyList<Transaksjon> liste) => liste
        .Where(t => !Lager.ErSlettet(t.Id) && (_sok.Length == 0 || t.Tittel.Contains(_sok, StringComparison.CurrentCultureIgnoreCase)))
        .Select(t => new Kjopsrad(t, t.BelopI(KategoriId),
            !t.ErDelt && _forslag.TryGetValue(t.Id, out var til) && til != KategoriId && Lager.KategoriNavn(til) is { } navn ? new(til, navn) : null)).ToList();

    private void MeldKjop()
    {
        Meld(nameof(Kjop));
        Meld(nameof(Eldre));
    }

    /// <summary>Flytter kjøp til en annen kategori, med angre. Sier serveren nei, kommer de tilbake i lista.</summary>
    public async Task FlyttAsync(IReadOnlyList<string> ider, string til)
    {
        var delte = _kjop.Concat(_eldre).Where(t => t.ErDelt).Select(t => t.Id).ToHashSet();
        ider = ider.Where(i => !delte.Contains(i)).ToList();
        if (ider.Count == 0 || til == KategoriId) return;
        var (forKjop, forEldre, liste) = (_kjop, _eldre, _vist);
        _kjop = _kjop.Where(t => !ider.Contains(t.Id)).ToList();
        _eldre = _eldre.Where(t => !ider.Contains(t.Id)).ToList();
        MeldKjop();
        if (!await Lager.SettKategoriAsync(ider, til))
        {
            if (_vist == liste)
            {
                (_kjop, _eldre) = (forKjop, forEldre);
                MeldKjop();
            }
            return;
        }
        Lager.TilbyAngre("Flyttet til " + (Lager.KategoriNavn(til) ?? "annen kategori"), angre: async () =>
        {
            await Lager.SettKategoriAsync(ider, KategoriId);
            await Lager.LastAsync();
        });
        await Lager.LastAsync();
    }

    public override Task LastAsync() => HentAsync(async () =>
    {
        _hentetFor = Stempel;
        var maned = Lager.ManedIso;
        var filter = new JsonObject { ["kategori_id"] = KategoriId, ["maned"] = maned };
        if (_vist != maned)
        {
            _vist = maned;
            var lagret = Lager.LagredeTransaksjoner(filter);
            _kjop = lagret ?? Array.Empty<Transaksjon>();
            Lastet = lagret != null;
            _eldre = Array.Empty<Transaksjon>();
            _forslag = new();
            FinnesEldre = false;
            _eldreGrense = 100;
            MeldKjop();
        }
        var liste = await Lager.TransaksjonerAsync(filter, LastAsync);
        if (_vist != maned) return;
        if (liste != null)
        {
            _kjop = liste;
            Lastet = true;
            MeldKjop();
        }
        await HentEldreAsync();
        // Forslagene er bare pynt på lista. Uten svar vises det vanlige valget
        try
        {
            var svar = await Lager.Api.KallAsync("flytt_forslag", new JsonObject { ["maned"] = maned, ["kategori_id"] = KategoriId });
            if (_vist != maned || svar.Data.Felt("forslag") is not { ValueKind: JsonValueKind.Object } f) return;
            _forslag = f.EnumerateObject().Where(p => p.Value.ValueKind == JsonValueKind.String).ToDictionary(p => p.Name, p => p.Value.GetString()!);
            MeldKjop();
        }
        catch (BudsjettFeil) { }
    });

    /// <summary>«Vis eldre»: 200 til, høyst 900.</summary>
    public Task VisEldreAsync()
    {
        _eldreGrense += 200;
        return HentAsync(HentEldreAsync);
    }

    private async Task HentEldreAsync()
    {
        var (maned, grense) = (_vist, _eldreGrense);
        var filter = new JsonObject { ["kategori_id"] = KategoriId, ["for_dato"] = maned, ["limit"] = grense };
        if (_eldre.Count == 0 && Lager.LagredeTransaksjoner(filter) is { } l)
        {
            _eldre = l;
            Meld(nameof(Eldre));
        }
        if (await Lager.TransaksjonerAsync(filter, LastAsync) is not { } liste || _vist != maned || _eldreGrense != grense) return;
        _eldre = liste.Where(t => string.CompareOrdinal(t.Dato, maned) < 0).ToList();
        FinnesEldre = liste.Count >= grense && grense < 900;
        Meld(nameof(Eldre));
    }

    private string Stempel => Lager.ManedIso + "|" + Kategori?.Aktivitet;
    protected override void VedSkjult() => MeldKjop();
    protected override void VedLager(string navn)
    {
        if (navn is not (nameof(Core.Lager.Oversikt) or nameof(Core.Lager.Maned) or nameof(Core.Lager.ManedFeilet))) return;
        Meld();
        // Bare når forbruket eller måneden er endret, ikke ved hver fordeling
        if (Stempel != _hentetFor && Lager.Oversikt?.Maned == Lager.Maned) Lager.Start(LastAsync);
    }

    public override void Dispose()
    {
        Mal.Lukk();
        base.Dispose();
    }
}

/// <summary>Undergruppene i Diverse, som kan skilles ut som egne kategorier.</summary>
public sealed class UndergrupperSide : Side
{
    public UndergrupperSide(Lager lager) : base(lager) { }

    private IReadOnlyList<Undergruppe> _grupper = Array.Empty<Undergruppe>();
    public IReadOnlyList<Undergruppe> Grupper { get => _grupper; private set => Sett(ref _grupper, value); }

    public override Task LastAsync() => HentAsync(async () =>
        Grupper = (await Lager.Api.KallAsync("undergrupper")).Data.Liste("undergrupper", Undergruppe.Les));

    /// <summary>Lager kategorien under Variable kostnader. Sier serveren nei, kommer gruppen tilbake.</summary>
    public async Task<bool> SkillUtAsync(Undergruppe g, string navn)
    {
        navn = navn.Trim();
        if (navn.Length == 0) navn = g.Detalj;
        if (!KategorierSide.GyldigNavn(navn)) return false;
        var for_ = Grupper;
        Grupper = for_.Where(x => x.Detalj != g.Detalj).ToList();
        if (await Lager.SkillUtAsync(g.Detalj, navn)) return true;
        Grupper = for_;
        return false;
    }
}

public sealed record Kategorigruppe(GruppeInfo Gruppe, IReadOnlyList<KategoriInfo> Kategorier);

/// <summary>Kategorier og grupper i Innstillinger.</summary>
public sealed class KategorierSide : Side
{
    public const string Hjelpetekst = "Høyst 24 tegn";

    public KategorierSide(Lager lager) : base(lager) { }

    /// <summary>Gruppene med alle kategoriene, også de skjulte. Kort- og inntektskategoriene styres av serveren og er ikke med.</summary>
    public IReadOnlyList<Kategorigruppe> Grupper => Lager.Grupper.Where(g => !g.Skjult).OrderBy(g => g.Sortering)
        .Select(g => new Kategorigruppe(g, Lager.Kategorier.Where(k => k.GruppeId == g.Id && k.Spesial == null).OrderBy(k => k.Sortering ?? 0).ToList())).ToList();

    public static bool GyldigNavn(string? navn) =>
        navn?.Trim() is { Length: > 0 } n && new StringInfo(n).LengthInTextElements <= KategoriInfo.MaksNavn;

    public async Task<bool> NyKategoriAsync(string gruppe, string navn)
    {
        if (!GyldigNavn(navn)) return false;
        var sortering = Lager.Kategorier.Where(k => k.GruppeId == gruppe).Max(k => k.Sortering) ?? 0;
        return await Lager.NyKategoriAsync(gruppe, navn.Trim(), sortering + 1) != null;
    }

    public async Task<bool> NyGruppeAsync(string navn) => navn.Trim() is { Length: > 0 } n
        && await Lager.NyGruppeAsync(n, Lager.Grupper.Select(g => g.Sortering).DefaultIfEmpty(0).Max() + 1) != null;

    public Task<bool> EndreNavnAsync(KategoriInfo k, string navn) =>
        GyldigNavn(navn) ? Lager.LagreKategoriAsync(k with { Navn = navn.Trim() }) : Task.FromResult(false);

    public async Task SettSkjultAsync(KategoriInfo k, bool skjult)
    {
        if (await Lager.LagreKategoriAsync(k with { Skjult = skjult }))
            Lager.TilbyAngre($"{k.Navn} er {(skjult ? "skjult" : "vist igjen")}", angre: () => Lager.LagreKategoriAsync(k));
    }

    public override Task LastAsync() => Lager.LastAsync();
    protected override void VedEndring() { }
    protected override void VedLager(string navn)
    {
        if (navn is nameof(Core.Lager.Kategorier) or nameof(Core.Lager.Grupper)) Meld(nameof(Grupper));
    }
}
