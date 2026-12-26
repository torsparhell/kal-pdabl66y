using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

public sealed record Planlagt
{
    public string Id { get; init; } = Core.Json.NyId();
    public string KontoId { get; init; } = "";
    public long Belop { get; init; }
    public string? Motpart { get; init; }
    public string? KategoriId { get; init; }
    public string? Notat { get; init; }
    /// <summary>yyyy-MM-dd</summary>
    public required string Neste { get; init; }
    /// <summary>Slik serveren kjenner den. En ukjent verdi fra en nyere utgave beholdes.</summary>
    public string Gjentakelse { get; init; } = "manedlig";
    internal IReadOnlyDictionary<string, JsonElement>? Ukjent { get; init; }

    public static readonly IReadOnlyList<string> Gjentakelser = new[] { "aldri", "ukentlig", "annenhver", "manedlig", "kvartal", "arlig" };
    public static string GjentakelseNavn(string g) => g switch
    {
        "aldri" => "Én gang", "ukentlig" => "Hver uke", "annenhver" => "Annenhver uke", "manedlig" => "Hver måned",
        "kvartal" => "Hvert kvartal", "arlig" => "Hvert år", _ => "Annet",
    };

    public string Navn => string.IsNullOrEmpty(Motpart) ? "Uten navn" : Motpart;
    public string BelopTekst => Fmt.Belop(Belop, true);
    public Fargetone Farge => Belop > 0 ? Fargetone.Gronn : Fargetone.Vanlig;
    public string GjentasTekst => GjentakelseNavn(Gjentakelse);

    internal static Planlagt? Les(JsonElement e) => e.Tekst("id") is not { } id || e.Tekst("neste") is not { Length: >= 10 } neste ? null : new()
    {
        Id = id, KontoId = e.Tekst("konto_id") ?? "", Belop = e.Ore("belop") ?? 0, Motpart = e.Tekst("motpart"), KategoriId = e.Tekst("kategori_id"),
        Notat = e.Tekst("notat"), Neste = neste[..10], Gjentakelse = e.Tekst("gjentakelse") ?? "manedlig",
        Ukjent = e.Ukjente("id", "konto_id", "belop", "motpart", "kategori_id", "notat", "neste", "gjentakelse"),
    };

    internal JsonObject Json() => new JsonObject
    {
        ["id"] = Id, ["konto_id"] = KontoId, ["belop"] = Core.Json.Kr(Belop), ["motpart"] = Motpart, ["kategori_id"] = KategoriId,
        ["notat"] = Notat, ["neste"] = Neste, ["gjentakelse"] = Gjentakelse,
    }.MedUkjente(Ukjent);
}

/// <summary>Planlagte og gjentakende transaksjoner. Serveren fører dem på datoen.</summary>
public sealed class Planlagte : Observerbar
{
    public const string TomTittel = "Ingen planlagte";
    public const string TomTekst = "Husleie, strøm og lønn kan legges inn her. De føres av seg selv på datoen.";
    private readonly Lager _lager;
    private List<Planlagt> _alle = new();

    internal Planlagte(Lager lager)
    {
        _lager = lager;
        lager.SkjultEndret += (_, _) => Meld(nameof(Rader));
    }

    /// <summary>Etter dato, uten dem som er slettet.</summary>
    public IReadOnlyList<Planlagt> Rader => _alle.Where(p => !_lager.ErSlettet(p.Id)).OrderBy(p => p.Neste, StringComparer.Ordinal).ToList();
    internal bool Finnes(string id) => _alle.Any(p => p.Id == id);
    public string DatoTekst(Planlagt p) => Fmt.KortDato(p.Neste, _lager.Naa);
    public string KategoriTekst(Planlagt p) => _lager.KategoriNavn(p.KategoriId) ?? "Uten kategori";

    internal void Tom() => Ta(new());
    private void Ta(List<Planlagt> l)
    {
        _alle = l;
        Meld(nameof(Rader));
    }

    public async Task HentAsync()
    {
        try
        {
            var liste = (await _lager.Api.KallAsync("planlagte")).Data.Liste("planlagte", Planlagt.Les).ToList();
            // Endringer som venter i køen, legges oppå
            foreach (var e in _lager.Ko.Where(e => e.Handling is "planlagt_lagre" or "planlagt_slett"))
            {
                var body = JsonSerializer.SerializeToElement(e.Body);
                liste.RemoveAll(p => p.Id == body.Tekst("id"));
                if (e.Handling == "planlagt_lagre" && Planlagt.Les(body) is { } ny) liste.Add(ny);
            }
            Ta(liste);
        }
        catch (Exception e) { _lager.Vis(e, HentAsync, fraHenting: true); }
    }

    /// <summary>Fører det som har forfalt. Stille uten nett: det gjøres neste gang.</summary>
    internal async Task KjorForfalteAsync()
    {
        try
        {
            var fort = (await _lager.Api.KallAsync("planlagte_kjor")).Data.Heltall("fort") ?? 0;
            if (fort <= 0) return;
            await _lager.LastAsync();
            await HentAsync();
            _lager.MeldEndret();
        }
        catch (Exception e)
        {
            if (BudsjettFeil.Fra(e, true) is not { Type: Feiltype.Nett }) _lager.Vis(e);
        }
    }

    /// <param name="apnet">Raden slik den sto da skjemaet ble åpnet, eller null for en ny.</param>
    internal async Task LagreAsync(Planlagt p, Planlagt? apnet)
    {
        var json = Endring(p, apnet);
        var i = _alle.FindIndex(x => x.Id == p.Id);
        // Er datoen ikke rørt i skjemaet, gjelder den som står i lista nå: betalingen kan være ført imens
        if (i >= 0 && apnet?.Neste == p.Neste) p = p with { Neste = _alle[i].Neste };
        var ny = _alle.ToList();
        if (i >= 0) ny[i] = p; else ny.Add(p);
        Ta(ny);
        if (!await _lager.SkrivAsync("planlagt_lagre", json)) await HentAsync();
    }

    /// <summary>
    /// <c>neste_sett</c> er datoen skjemaet åpnet med. Er betalingen ført imens, ser serveren det og legger ikke den gamle
    /// datoen tilbake. Ellers ville betalingen blitt ført to ganger.
    /// </summary>
    internal static JsonObject Endring(Planlagt p, Planlagt? apnet)
    {
        var json = p.Json();
        if (apnet != null) json["neste_sett"] = apnet.Neste;
        return json;
    }

    public void Slett(IReadOnlyList<Planlagt> rader)
    {
        if (rader.Count == 0) return;
        _lager.SlettRader("planlagt_slett", rader.Select(p => p.Id).ToList(),
            rader.Count > 1 ? $"{rader.Count} planlagte er slettet" : (string.IsNullOrEmpty(rader[0].Motpart) ? "Planlagt" : rader[0].Motpart) + " slettet");
    }

    public PlanlagtSkjema Ny() => new(_lager, null);
    public PlanlagtSkjema Rediger(Planlagt p) => new(_lager, p);
}

/// <summary>Ny eller endret planlagt transaksjon. En som finnes, lagres av seg selv når skjemaet lukkes.</summary>
public sealed class PlanlagtSkjema : Observerbar, IApentSkjema
{
    private readonly Lager _lager;
    private readonly Planlagt? _apnet;
    private Planlagt _start;
    private string _vist;
    private bool _ferdig;

    internal PlanlagtSkjema(Lager lager, Planlagt? p)
    {
        _lager = lager;
        _apnet = p;
        _start = p ?? new Planlagt { KontoId = lager.Kontoer.FirstOrDefault(k => k.PaBudsjett)?.Id ?? "", Neste = Dato.Iso(Dato.Dag(lager.Naa)) };
        _konto = _start.KontoId;
        _ut = _start.Belop <= 0;
        _belop = _vist = _start.Belop == 0 ? "" : Fmt.Felt(Math.Abs(_start.Belop));
        _mottaker = _start.Motpart ?? "";
        _kategori = _start.KategoriId ?? "";
        _notat = _start.Notat ?? "";
        _neste = Dato.Les(_start.Neste) ?? Dato.Dag(lager.Naa);
        _gjentakelse = _start.Gjentakelse;
        lager.Registrer(this);
    }

    public bool ErNy => _apnet == null;
    private string _konto, _belop, _mottaker, _kategori, _notat, _gjentakelse;
    private bool _ut;
    private DateOnly _neste;
    public bool Utgift { get => _ut; set => Sett(ref _ut, value); }
    public string BelopTekst { get => _belop; set { if (Sett(ref _belop, value ?? "")) Meld(nameof(KanLagre)); } }
    public string Mottaker { get => _mottaker; set => Sett(ref _mottaker, (value ?? "").ReplaceLineEndings(" ")); }
    public string Konto { get => _konto; set { if (Sett(ref _konto, value ?? "")) Meld(nameof(KanLagre)); } }
    /// <summary>Kategoriens id, eller tom. En overføring kan ikke planlegges.</summary>
    public string Kategori { get => _kategori; set => Sett(ref _kategori, value ?? ""); }
    public string Notat { get => _notat; set => Sett(ref _notat, value ?? ""); }
    public DateOnly Neste { get => _neste; set => Sett(ref _neste, value); }
    public string Gjentakelse { get => _gjentakelse; set => Sett(ref _gjentakelse, value ?? "manedlig"); }

    public IReadOnlyList<Konto> Kontoer => _lager.Kontoer;
    public IReadOnlyList<Kategorivalg> Kategorivalg => Core.Kategorivalg.Liste(_lager, "Uten kategori");
    /// <summary>Verdi og navn. En ukjent gjentakelse står i lista, så den ikke byttes stille.</summary>
    public IReadOnlyList<(string Verdi, string Navn)> Gjentakelsesvalg => Planlagt.Gjentakelser
        .Concat(Planlagt.Gjentakelser.Contains(_start.Gjentakelse) ? Array.Empty<string>() : new[] { _start.Gjentakelse })
        .Select(g => (g, Planlagt.GjentakelseNavn(g))).ToList();
    public bool KanLagre => Tolk.Belop(_belop) != null && _konto.Length > 0;

    private Planlagt Raden()
    {
        static string? Tom(string s) => s.Trim().Length == 0 ? null : s.Trim();
        // Urørt beløp og felt beholdes som de er; et beløp som ikke kan leses, beholder det gamle
        var tall = _belop == _vist ? Math.Abs(_start.Belop) : Tolk.Belop(_belop) is { } b ? Math.Abs(b) : Math.Abs(_start.Belop);
        return _start with
        {
            KontoId = _konto, Belop = _ut ? -tall : tall, Motpart = _mottaker == (_start.Motpart ?? "") ? _start.Motpart : Tom(_mottaker),
            KategoriId = _kategori.Length == 0 ? null : _kategori, Notat = _notat == (_start.Notat ?? "") ? _start.Notat : Tom(_notat),
            Neste = Dato.Iso(_neste), Gjentakelse = _gjentakelse,
        };
    }

    /// <summary>Legger til en ny. Skjemaet kan lukkes med en gang.</summary>
    public bool LeggTil()
    {
        if (!ErNy || !KanLagre || _ferdig) return false;
        Slutt();
        var p = Raden();
        _lager.Start(() => _lager.Planlagte.LagreAsync(p, null));
        return true;
    }

    public void Lukk()
    {
        if (_ferdig) return;
        Slutt();
        if (ErNy || Raden() is not { } p || p == _start) return;
        if (_belop != _vist && Tolk.Belop(_belop) == null) _lager.UgyldigBelop(_belop);
        _lager.Start(() => _lager.Planlagte.LagreAsync(p, _apnet));
    }

    public void Forkast() => Slutt();

    public void Slett()
    {
        if (_apnet == null || _ferdig) return;
        Slutt();
        _lager.Planlagte.Slett(new[] { _apnet });
    }

    private void Slutt()
    {
        _ferdig = true;
        _lager.Avregistrer(this);
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (_ferdig || ErNy || Raden() is not { } p || p == _start) return;
        _lager.SkrivNa("planlagt_lagre", Planlagte.Endring(p, _apnet));
        _start = p;   // skjemaet lever videre når en avlogging blir avbrutt
        _vist = _belop;
    }
}
