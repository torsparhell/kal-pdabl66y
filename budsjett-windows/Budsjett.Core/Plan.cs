using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

public sealed record Snitt(string Id, string Navn, string? Gruppe, string? Spesial, long PerManed)
{
    internal static Snitt? Les(JsonElement e) => e.Tekst("id") is not { } id ? null
        : new(id, e.Tekst("navn") ?? "Uten navn", e.Tekst("gruppe"), e.Tekst("spesial"), e.Ore("snitt_mnd") ?? 0);
}

public sealed record Gjeld(string Id, string Navn, string Type, decimal? Rente, long Saldo)
{
    public bool ErLan => Type == "lan";
    public string? RenteTekst => Rente is { } r ? Fmt.Rente(r) + " % rente" : null;
    public string Gjenstar => Fmt.Belop(-Saldo);
    internal static Gjeld? Les(JsonElement e) => e.Tekst("id") is not { } id ? null
        : new(id, e.Tekst("navn") ?? "Uten navn", e.Tekst("type") ?? "", e.Desimal("rente"), e.Ore("saldo") ?? 0);
}

public sealed record Langtidsmal
{
    public required string Id { get; init; }
    public required string Navn { get; init; }
    public long? Malbelop { get; init; }
    public string? Dato { get; init; }
    public string? KontoId { get; init; }
    public string? KategoriId { get; init; }
    public long? Manedlig { get; init; }
    public string? Notat { get; init; }
    public bool Ferdig { get; init; }
    /// <summary>Alt annet på raden, for eksempel <c>type</c>. Serveren skriver hele raden, så det må sendes tilbake.</summary>
    internal IReadOnlyDictionary<string, JsonElement>? Ukjent { get; init; }

    internal static Langtidsmal? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", Malbelop = e.Ore("malbelop"), Dato = e.Tekst("dato"), KontoId = e.Tekst("konto_id"),
        KategoriId = e.Tekst("kategori_id"), Manedlig = e.Ore("manedlig"), Notat = e.Tekst("notat"), Ferdig = e.JaNei("ferdig") ?? false,
        Ukjent = e.Ukjente("id", "navn", "malbelop", "dato", "konto_id", "kategori_id", "manedlig", "notat", "ferdig"),
    };
}

/// <summary>Langtidsmålet med det som er spart til nå.</summary>
public sealed record Malrad(Langtidsmal Mal, long Naa, DateTimeOffset Tid)
{
    public string Navn => Mal.Navn;
    public bool Ferdig => Mal.Ferdig;
    public string? SpartTekst => Mal.Malbelop is { } m ? $"{Fmt.Belop(Naa)} av {Fmt.Belop(m)}" : null;
    public double? Fremdrift => Mal.Malbelop is > 0 and { } m ? Math.Clamp(Naa / (double)m, 0, 1) : null;
    private DateOnly? Frist => Core.Dato.Les(Mal.Dato);
    public string? InnenTekst => Frist is { } d ? "Innen " + Fmt.MedAr(d) : null;

    /// <summary>Kroner i måneden for å rekke målet, eller det faste beløpet når målet ikke har frist.</summary>
    internal decimal? Behov => Mal.Malbelop is { } m && Frist is { } d
        ? Math.Max(0, Penger.Kroner(m - Naa) / Math.Max(1, Core.Dato.ManederTil(Core.Dato.Dag(Tid), d))) : Mal.Manedlig is { } f ? Penger.Kroner(f) : null;
    public string? BehovTekst => Behov is > 0.5m and { } b ? Fmt.BelopKr(b) + " i måneden" : null;
}

/// <summary>«Plan»: grafen over tid, snittet, gjelda og langtidsmålene.</summary>
public sealed class PlanSide : Side
{
    private IReadOnlyList<Snitt> _snitt = Array.Empty<Snitt>();
    private IReadOnlyList<Langtidsmal> _mal = Array.Empty<Langtidsmal>();
    private Historikk? _data;
    private readonly HashSet<string> _skjulteHvem = new(), _valgteKategorier = new();

    public PlanSide(Lager lager) : base(lager) { }

    // ---- Over tid ----

    private Visning _visning = Visning.Utgifter;
    public Visning Visning { get => _visning; set { if (Sett(ref _visning, value)) Regn(); } }
    private bool _linjer = true;
    /// <summary>Linjer, ellers søyler. Nettoformuen er alltid en flate.</summary>
    public bool Linjer { get => _linjer; set => Sett(ref _linjer, value); }
    public bool FemStorste
    {
        get => Lager.Innstillinger.FemStorste;
        set
        {
            if (value == FemStorste) return;
            Lager.Innstillinger.FemStorste = value;
            Lager.LagreInnstillinger();
            Meld();
            Regn();
        }
    }

    private OverTid? _overTid;
    /// <summary>Null til historikken er hentet.</summary>
    public OverTid? OverTid { get => _overTid; private set => Sett(ref _overTid, value); }

    public bool ErValgt(string kategori) => _valgteKategorier.Contains(kategori);
    /// <summary>Ingen valgte er det samme som alle.</summary>
    public void VelgKategori(string kategori, bool valgt) => Bytt(_valgteKategorier, kategori, valgt);
    public void VelgAlleKategorier()
    {
        _valgteKategorier.Clear();
        Meld(nameof(KategoriTekst));
        Regn();
    }
    public string KategoriTekst => _valgteKategorier.Count switch { 0 => "Alle kategorier", 1 => "1 kategori", var n => $"{n} kategorier" };

    public IReadOnlyList<string> Hvem => _data?.InntektHvem ?? Array.Empty<string>();
    public bool VisesHvem(string hvem) => !_skjulteHvem.Contains(hvem);
    public void VisHvem(string hvem, bool vis) => Bytt(_skjulteHvem, hvem, !vis);

    private void Bytt(HashSet<string> sett, string navn, bool med)
    {
        if (med ? sett.Add(navn) : sett.Remove(navn))
        {
            Meld(nameof(KategoriTekst));
            Regn();
        }
    }

    private void Regn() => OverTid = _data == null ? null
        : new OverTid(_data, _visning, _skjulteHvem, _valgteKategorier, FemStorste, Lager.Naa);

    // ---- Snitt per måned (tre siste hele måneder) ----

    private long Inntekt => -_snitt.Where(s => s.Spesial == "inntekt").Sum(s => s.PerManed);
    public IReadOnlyList<Snitt> Utgifter => _snitt.Where(s => s.Spesial == null && s.PerManed > 50).OrderByDescending(s => s.PerManed).ToList();
    private long SumUtgifter => Utgifter.Sum(s => s.PerManed);
    public string SnittInntekt => Fmt.Belop(Inntekt);
    public string SnittUtgifter => Fmt.Belop(SumUtgifter);
    public string SnittTilOvers => Fmt.Belop(Inntekt - SumUtgifter);
    public Fargetone SnittTilOversFarge => Inntekt < SumUtgifter ? Fargetone.Oransje : Fargetone.Gronn;
    public string? SnittTomTekst => _planHentet && _snitt.Count == 0 ? "Snittet regnes ut når du har minst én hel måned med transaksjoner." : null;
    private bool _planHentet;

    // ---- Til gode, gjeld og mål ----

    public TilGode? TilGode => Lager.Oversikt?.TilGode;
    public string? TilGodeTekst => TilGode is { Betalt: >= 50 } t ? $"Betalt {Fmt.Belop(t.Betalt)} i {Fmt.BareManed(Lager.Maned)}" : null;
    public IReadOnlyList<Gjeld> Gjeld { get; private set; } = Array.Empty<Gjeld>();
    public const string IngenGjeld = "Ingen gjeld registrert";
    public IReadOnlyList<Malrad> Mal => _mal.Where(m => !Lager.ErSlettet(m.Id)).Select(m => new Malrad(m, Spart(m), Lager.Naa)).ToList();
    public const string IngenMal = "For ting som ligger lenger fram: buffer, ny bil, oppussing, ferie neste sommer.";

    private long Spart(Langtidsmal m) => Lager.Kontoer.FirstOrDefault(k => k.Id == m.KontoId)?.Saldo ?? Lager.Oversikt?.Kategori(m.KategoriId)?.Tilgjengelig ?? 0;

    public LangtidsmalSkjema NyttMal() => new(Lager, null);
    public LangtidsmalSkjema Rediger(Malrad m) => new(Lager, m.Mal);

    // ---- Henting ----

    public override Task LastAsync() => HentAsync(async () =>
    {
        if (!_planHentet && Lager.Api.Lagret("plan", new()) is { } p) TaPlan(p.Data);
        if (_data == null && Lager.Api.Lagret("historikk", Historikk.Foresporsel()) is { } h) TaHistorikk(h.Data);
        var plan = Lager.Api.KallAsync("plan");
        var historikk = Lager.Api.KallAsync("historikk", Historikk.Foresporsel());
        // Feiler den ene, vises den andre likevel
        try { TaPlan((await plan).Data); }
        finally { TaHistorikk((await historikk).Data); }
    });

    private void TaPlan(JsonElement e)
    {
        _snitt = e.Liste("snitt", Snitt.Les);
        Gjeld = e.Liste("gjeld", Core.Gjeld.Les);
        _mal = e.Liste("mal", Langtidsmal.Les);
        _planHentet = true;
        Meld();
    }

    private void TaHistorikk(JsonElement e)
    {
        _data = Historikk.Les(e);
        Meld(nameof(Hvem));
        Regn();
    }

    protected override void VedSkjult() => Meld(nameof(Mal));
    protected override void VedLager(string navn)
    {
        if (navn is not (nameof(Core.Lager.Oversikt) or nameof(Core.Lager.Maned))) return;
        foreach (var n in new[] { nameof(TilGode), nameof(TilGodeTekst), nameof(Mal) }) Meld(n);
    }
}

/// <summary>Nytt eller endret langtidsmål. Et mål som finnes, lagres av seg selv når skjemaet lukkes.</summary>
public sealed class LangtidsmalSkjema : Observerbar, IApentSkjema
{
    private readonly Lager _lager;
    private readonly Langtidsmal? _mal;
    private readonly string _vist = "";
    private string _lagret;
    private bool _ferdig;

    internal LangtidsmalSkjema(Lager lager, Langtidsmal? mal)
    {
        _lager = lager;
        _mal = mal;
        _dato = Core.Dato.Les(mal?.Dato) ?? Core.Dato.Dag(lager.Naa);
        if (mal is { } m)
        {
            _navn = m.Navn;
            if (m.Malbelop is { } b) _belop = _vist = Fmt.Kolonne(b);
            _harFrist = Core.Dato.Les(m.Dato) != null;
            _kobling = m.KontoId is { } k ? "k:" + k : m.KategoriId is { } c ? "c:" + c : "";
            _notat = m.Notat ?? "";
            _nadd = m.Ferdig;
        }
        _lagret = Tilstand;
        lager.Registrer(this);
    }

    public bool ErNy => _mal == null;
    private string _navn = "", _belop = "", _kobling = "", _notat = "";
    private bool _harFrist, _nadd;
    private DateOnly _dato;
    public string Navn { get => _navn; set { if (Sett(ref _navn, value ?? "")) Meld(nameof(KanLagre)); } }
    public string BelopTekst { get => _belop; set => Sett(ref _belop, value ?? ""); }
    public bool HarFrist { get => _harFrist; set => Sett(ref _harFrist, value); }
    public DateOnly Frist { get => _dato; set => Sett(ref _dato, value); }
    /// <summary>«k:» og kontoens id, «c:» og kategoriens id, eller tom.</summary>
    public string Kobling { get => _kobling; set => Sett(ref _kobling, value ?? ""); }
    public string Notat { get => _notat; set => Sett(ref _notat, value ?? ""); }
    public bool Nadd { get => _nadd; set => Sett(ref _nadd, value); }
    public bool KanLagre => _navn.Trim().Length > 0;

    public IReadOnlyList<Kategorivalg> Koblingsvalg => new[] { new Kategorivalg("", "Ingen") }
        .Concat(_lager.Kontoer.Select(k => new Kategorivalg("k:" + k.Id, k.Navn, "Kontoer")))
        .Concat(_lager.KategorierIBudsjett.Select(k => new Kategorivalg("c:" + k.Id, k.Navn, "Kategorier"))).ToList();

    private string Tilstand => string.Join('|', _navn, _belop, _harFrist, Core.Dato.Iso(_dato), _kobling, _notat, _nadd);

    /// <summary>Legger til et nytt mål. Skjemaet kan lukkes med en gang; det sendes i bakgrunnen.</summary>
    public bool LeggTil()
    {
        if (!ErNy || !KanLagre || _ferdig) return false;
        Slutt();
        Send();
        return true;
    }

    /// <summary>Lukker skjemaet. Et endret mål lagres, men aldri uten navn.</summary>
    public void Lukk()
    {
        if (_ferdig) return;
        Slutt();
        if (!ErNy && Tilstand != _lagret && KanLagre) Send();
    }

    public void Forkast() => Slutt();

    public void Slett()
    {
        if (_mal == null || _ferdig) return;
        Slutt();
        _lager.SlettMalMedAngre(_mal.Id, _mal.Navn);
    }

    private void Slutt()
    {
        _ferdig = true;
        _lager.Avregistrer(this);
    }

    private void Send()
    {
        var b = Felter();
        _lager.Start(() => _lager.SendNyAsync("langtidsmal_lagre", b));
    }

    private JsonObject Felter()
    {
        // Et beløp som ikke kan leses, sletter ikke det som var. Urørt beløp beholder øre
        var belop = _belop == _vist ? _mal?.Malbelop : Tolk.Belop(_belop);
        if (belop == null && _belop.Trim().Length > 0)
        {
            _lager.UgyldigBelop(_belop);
            belop = _mal?.Malbelop;
        }
        return new JsonObject
        {
            ["id"] = _mal?.Id, ["navn"] = _navn.Trim(), ["malbelop"] = Json.Kr(belop), ["dato"] = _harFrist ? Core.Dato.Iso(_dato) : null,
            ["notat"] = _notat.Trim().Length == 0 ? null : _notat.Trim(), ["ferdig"] = _nadd, ["manedlig"] = Json.Kr(_mal?.Manedlig),
            ["konto_id"] = _kobling.StartsWith("k:", StringComparison.Ordinal) ? _kobling[2..] : null,
            ["kategori_id"] = _kobling.StartsWith("c:", StringComparison.Ordinal) ? _kobling[2..] : null,
        }.MedUkjente(_mal?.Ukjent);
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (_ferdig || ErNy || Tilstand == _lagret || !KanLagre) return;
        _lagret = Tilstand;   // skjemaet lever videre når en avlogging blir avbrutt
        _lager.SkrivNa("langtidsmal_lagre", Felter());
    }
}

public sealed record Gjeldspunkt(DateOnly Maned, decimal Saldo);

/// <summary>Nedbetalingsplanen for ett lån eller kort: når det er betalt, og hva rentene koster. Regnes på PC-en og lagres ikke.</summary>
public sealed class Nedbetaling : Observerbar
{
    public const int Trinn = 250;
    private readonly Gjeld _gjeld;
    private readonly DateOnly _fra;

    public Nedbetaling(Gjeld gjeld, DateTimeOffset naa)
    {
        _gjeld = gjeld;
        _fra = Dato.Maned(naa);
        _rente = gjeld.Rente is { } r ? Fmt.Rente(r) : "";
        _manedlig = Math.Clamp(Math.Ceiling(Saldo / 24 / Trinn) * Trinn, Minst, Mest);
        Regn();
    }

    private decimal Saldo => Penger.Kroner(-_gjeld.Saldo);
    public string Navn => _gjeld.Navn;
    public string Gjenstar => Fmt.Belop(-_gjeld.Saldo);
    public decimal Minst => 500;
    public decimal Mest => Math.Max(5000, Math.Min(30000, Saldo));

    private string _rente;
    /// <summary>Effektiv rente i prosent. Kan den ikke leses, regnes det med renten på kontoen.</summary>
    public string RenteTekst { get => _rente; set { if (Sett(ref _rente, value ?? "")) Regn(); } }
    private decimal _manedlig;
    public decimal Manedlig { get => _manedlig; set { if (Sett(ref _manedlig, Math.Clamp(value, Minst, Mest))) Regn(); } }
    public string ManedligTekst => Fmt.BelopKr(_manedlig);

    public IReadOnlyList<Gjeldspunkt> Punkter { get; private set; } = Array.Empty<Gjeldspunkt>();
    /// <summary>Måneden gjelda er borte, eller null når betalingen ikke dekker rentene.</summary>
    public DateOnly? Ferdig { get; private set; }
    public decimal Renter { get; private set; }
    public string? GjeldfriTekst => Ferdig is { } f ? Fmt.ManedLiten(f) : null;
    public string? RenterTekst => Ferdig == null ? null : Fmt.BelopKr(Renter);
    public string? Advarsel => Ferdig == null ? "Beløpet dekker ikke rentene. Øk nedbetalingen." : null;
    public const string Forklaring = "Budsjetter beløpet i kategorien «Nedbetaling forbrukslån» hver måned, så ser du at gjelda går ned uten å logge inn i banken.";

    private void Regn()
    {
        var s = Saldo;
        var d = _fra;
        var punkter = new List<Gjeldspunkt> { new(d, s) };
        var perManed = (Tolk.Rente(_rente) ?? _gjeld.Rente ?? 0) / 100 / 12;
        Renter = 0;
        Ferdig = null;
        for (var n = 0; n < 600; n++)
        {
            var rente = s * perManed;
            if (_manedlig <= rente) break;
            Renter += rente;
            s += rente - _manedlig;
            d = d.AddMonths(1);
            punkter.Add(new(d, Math.Max(0, s)));
            if (s > 0) continue;
            Ferdig = d;
            break;
        }
        Punkter = punkter;
        Meld();
    }
}
