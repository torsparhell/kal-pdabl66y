using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

public sealed record Prognosepost(string Id, string Navn, string Gruppe, long Belop, string Kilde, long? MalBelop, long? Spart, bool KanAngres)
{
    internal static Prognosepost? Les(JsonElement e) => e.Tekst("id") is not { } id ? null
        : new(id, e.Tekst("navn") ?? "Uten navn", e.Tekst("gruppe") ?? "Annet", e.Ore("belop") ?? 0, e.Tekst("kilde") ?? "",
            e.Ore("mal_belop"), e.Ore("spart"), e.JaNei("kan_angres") ?? false);

    public string? Undertekst => MalBelop is { } m && Spart is { } s ? $"spart {Fmt.Kolonne(s)} av {Fmt.Kolonne(m)}" : Kilde switch
    {
        "snitt" => Belop > 0 ? "snitt 12 md" : null, "mal" => "mål", "endret" => "endret av deg", "videre" => "videreført", "fordelt" => "fordelt", _ => null,
    };
}

/// <summary>Anslaget for én måned framover.</summary>
public sealed record Prognosemaned
{
    public DateOnly Maned { get; init; }
    public long Inn { get; init; }
    public bool InnEndret { get; init; }
    public bool InnVidere { get; init; }
    public bool InnKanAngres { get; init; }
    public long Ut { get; init; }
    public long TilOvers { get; init; }
    /// <summary>Til rådighet innen da.</summary>
    public long Samlet { get; init; }
    public IReadOnlyList<Prognosepost> Poster { get; init; } = Array.Empty<Prognosepost>();

    public string Navn => Fmt.Maned(Maned);
    public string TilOversTekst => "til overs " + Fmt.Kolonne(TilOvers);
    public Fargetone TilOversFarge => TilOvers < 0 ? Fargetone.Oransje : Fargetone.Dempet;
    public string SamletTekst => Fmt.Kolonne(Samlet);
    public Fargetone SamletFarge => Samlet < 0 ? Fargetone.Oransje : Fargetone.Vanlig;

    internal static Prognosemaned? Les(JsonElement e) => Dato.Les(e.Tekst("maned")) is not { } m ? null : new()
    {
        Maned = m, Inn = e.Ore("inn") ?? 0, InnEndret = e.JaNei("inn_endret") ?? false, InnVidere = e.JaNei("inn_videre") ?? false,
        InnKanAngres = e.JaNei("inn_kan_angres") ?? false, Ut = e.Ore("ut") ?? 0, TilOvers = e.Ore("til_overs") ?? 0,
        Samlet = e.Ore("samlet") ?? 0, Poster = e.Liste("poster", Prognosepost.Les),
    };
    internal static JsonObject Foresporsel(DateOnly til) => new() { ["til"] = Dato.Iso(til) };
    internal static IReadOnlyList<Prognosemaned> LesAlle(JsonElement e) => e.Liste("maneder", Les);
}

/// <summary>Ett år framover.</summary>
public sealed class FramoverSide : Side
{
    public FramoverSide(Lager lager) : base(lager) { }

    private IReadOnlyList<Prognosemaned> _maneder = Array.Empty<Prognosemaned>();
    public IReadOnlyList<Prognosemaned> Maneder { get => _maneder; private set => Sett(ref _maneder, value); }

    public override Task LastAsync() => HentAsync(async () =>
    {
        var body = Prognosemaned.Foresporsel(Lager.DenneManed.AddMonths(12));
        if (Maneder.Count == 0 && Lager.Api.Lagret("prognose", body) is { } l) Maneder = Prognosemaned.LesAlle(l.Data);
        Maneder = Prognosemaned.LesAlle((await Lager.Api.KallAsync("prognose", body)).Data);
    });
}

/// <summary>En linje under en åpen rad: en inntekt, en tur eller en måneds forbruk.</summary>
public sealed record Historikklinje(string Tekst, string? Dato, string Belop);

/// <summary>Inntekten eller en post i en framtidig måned.</summary>
public sealed record Prognoserad(string Nokkel, string Navn, long Belop, string? Undertekst, bool KanTilbakestilles, bool KanEndres, bool AngrerForslag)
{
    public const string Inntekt = "inntekt";
    public string BelopTekst => Fmt.Kolonne(Belop);
}

public sealed record Prognosegruppe(string Navn, IReadOnlyList<Prognoserad> Rader);

/// <summary>Én framtidig måned. Anslagene endres her uten å røre pengene som kan fordeles nå.</summary>
public sealed class PrognoseSide : Side, IApentSkjema
{
    private readonly Dictionary<string, IReadOnlyList<Historikklinje>> _historikk = new();
    private readonly HashSet<string> _turer = new();
    private string _poster;

    public PrognoseSide(Lager lager, DateOnly maned) : base(lager)
    {
        Maned = Dato.ForsteIManed(maned);
        _poster = Poststempel();
    }

    public DateOnly Maned { get; }
    public string Tittel => Fmt.Maned(Maned);

    private Prognosemaned? _data;
    public Prognosemaned? Data { get => _data; private set { if (Sett(ref _data, value)) Meld(); } }

    public string OverskriftTekst => "Forventet til overs i " + Fmt.ManedLiten(Maned);
    public string? TilOvers => _data is { } d ? Fmt.Belop(d.TilOvers) : null;
    public Fargetone TilOversFarge => _data?.TilOvers < 0 ? Fargetone.Oransje : Fargetone.Gronn;
    public string? TilRadighet => _data is { } d ? "Til rådighet innen da: " + Fmt.Belop(d.Samlet) : null;
    public const string Forklaring = "Tar ingenting av pengene du har nå";
    public string? Utgifter => _data is { } d ? Fmt.Kolonne(d.Ut) : null;

    public Prognoserad? Inntekt => _data is { } d
        ? new(Prognoserad.Inntekt, "Inntekt", d.Inn, d.InnVidere ? "videreført" : null, d.InnEndret || d.InnKanAngres, true, d.InnKanAngres) : null;

    /// <summary>Postene i den rekkefølgen serveren gir gruppene.</summary>
    public IReadOnlyList<Prognosegruppe> Grupper => _data == null ? Array.Empty<Prognosegruppe>()
        : _data.Poster.GroupBy(p => p.Gruppe).Select(g => new Prognosegruppe(g.Key, g.Select(p => new Prognoserad(p.Id, p.Navn, p.Belop, p.Undertekst,
            p.Kilde == "endret" || p.KanAngres, p.Kilde != "fordelt", p.KanAngres)).ToList())).ToList();   // fordelte penger endres i det vanlige budsjettet

    public override Task LastAsync() => HentAsync(async () =>
    {
        var body = Prognosemaned.Foresporsel(Maned);
        Prognosemaned? Denne(JsonElement e) => Prognosemaned.LesAlle(e).LastOrDefault(m => m.Maned == Maned);
        if (Data == null && Lager.Api.Lagret("prognose", body) is { } l) Data = Denne(l.Data);
        Data = Denne((await Lager.Api.KallAsync("prognose", body)).Data) ?? throw BudsjettFeil.UkjentSvar();
        if (Apen != null) await HentHistorikkAsync(Apen);
    });

    // ---- Endre et beløp ----

    private string? _redigerer;
    /// <summary>Raden som redigeres, eller null.</summary>
    public string? Redigerer { get => _redigerer; private set => Sett(ref _redigerer, value); }
    private string _tekst = "", _vist = "";
    public string Tekst { get => _tekst; set => Sett(ref _tekst, value); }

    /// <summary>Åpner beløpet for endring og viser historikken under.</summary>
    public async Task RedigerAsync(Prognoserad rad)
    {
        if (!rad.KanEndres) return;
        var forrige = LagreAsync();
        Tekst = _vist = Fmt.Kolonne(rad.Belop);
        Redigerer = rad.Nokkel;
        Lager.Registrer(this);
        await forrige;
        await VisHistorikkAsync(rad.Nokkel);
    }

    /// <summary>Enter, eller Tor gikk ut av feltet. Et urørt beløp lagres ikke.</summary>
    public async Task LagreAsync()
    {
        if (TaEndring() is not { } e) return;
        await SettAsync(e);
    }

    public void AvbrytRedigering()
    {
        Redigerer = null;
        Lager.Avregistrer(this);
    }

    private JsonObject? TaEndring()
    {
        if (Redigerer is not { } nokkel) return null;
        AvbrytRedigering();
        if (Tekst.Trim() == _vist) return null;
        if (Tolk.Belop(Tekst) is not { } ny || ny < 0)
        {
            Lager.UgyldigBelop(Tekst);
            return null;
        }
        var gammel = nokkel == Prognoserad.Inntekt ? _data?.Inn : _data?.Poster.FirstOrDefault(p => p.Id == nokkel)?.Belop;
        return ny == gammel ? null : Endring(nokkel, ny, false);
    }

    private JsonObject Endring(string nokkel, long? belop, bool forslag)
    {
        var b = new JsonObject { ["maned"] = Dato.Iso(Maned), ["belop"] = Json.Kr(belop) };
        if (nokkel != Prognoserad.Inntekt) b["kategori_id"] = nokkel;
        if (forslag) b["forslag"] = true;
        return b;
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (TaEndring() is { } e) Lager.SkrivNa("prognose_sett", e);
    }

    /// <summary>Pila tilbake til forslaget. Ble beløpet satt i en måned som er passert, settes forslaget tilbake herfra.</summary>
    public Task TilbakeTilForslagAsync(Prognoserad rad) => SettAsync(Endring(rad.Nokkel, null, rad.AngrerForslag));

    private async Task SettAsync(JsonObject body)
    {
        try { await Lager.SendNaAsync("prognose_sett", body); }
        catch (Exception e)
        {
            Lager.Vis(e, () => SettAsync(body));
            return;
        }
        await LastAsync();
    }

    // ---- Historikken under raden ----

    private string? _apen;
    /// <summary>Raden som viser historikken sin, eller null.</summary>
    public string? Apen { get => _apen; private set { if (Sett(ref _apen, value)) Meld(nameof(Linjer)); } }
    /// <summary>Linjene under den åpne raden. Null mens de hentes.</summary>
    public IReadOnlyList<Historikklinje>? Linjer => _apen != null && _historikk.TryGetValue(_apen, out var l) ? l : null;
    public string TomTekst => _apen == null || _apen == Prognoserad.Inntekt ? "Ingen inntekter ført ennå" : _turer.Contains(_apen) ? "Ingen turer ført ennå" : "Ingen kjøp ført ennå";

    /// <summary>Trykk på raden: åpner eller lukker historikken.</summary>
    public Task VeksleHistorikkAsync(string nokkel)
    {
        if (Apen != nokkel) return VisHistorikkAsync(nokkel);
        Apen = null;
        return Task.CompletedTask;
    }

    private async Task VisHistorikkAsync(string nokkel)
    {
        Apen = nokkel;
        try { await HentHistorikkAsync(nokkel); }
        catch (Exception e) { Lager.Vis(e); }
    }

    private async Task HentHistorikkAsync(string nokkel)
    {
        var body = nokkel == Prognoserad.Inntekt ? new JsonObject() : new JsonObject { ["kategori_id"] = nokkel };
        if (!_historikk.ContainsKey(nokkel) && Lager.Api.Lagret("prognose_historikk", body) is { } l) Ta(l.Data);
        Ta((await Lager.Api.KallAsync("prognose_historikk", body)).Data);
        void Ta(JsonElement e)
        {
            if (e.JaNei("turer") == true) _turer.Add(nokkel);
            _historikk[nokkel] = e.Liste("rader", LesLinje);
            Meld(nameof(Linjer));
            Meld(nameof(TomTekst));
        }
    }

    private static Historikklinje? LesLinje(JsonElement e)
    {
        var dato = e.Tekst("dato") ?? "";
        var dag = Dato.Les(dato);
        var belop = Fmt.Kolonne(e.Ore("belop") ?? 0);
        return e.Tekst("navn") is { } navn
            ? new(navn, dato.Length == 0 ? null : dag is { } d ? Fmt.MedAr(d) : dato, belop)
            : new(dag is { } m ? Fmt.Maned(m) : dato, null, belop);
    }

    /// <summary>Endres en post (ny, skjult, nytt navn), hentes anslaget på nytt.</summary>
    private string Poststempel() => string.Concat(Lager.Kategorier.Select(k => k.Id + k.Skjult + k.Navn));

    protected override void VedLager(string navn)
    {
        if (navn != nameof(Core.Lager.Kategorier) || Poststempel() is var ny && ny == _poster) return;
        _poster = ny;
        Lager.Start(LastAsync);
    }

    public override void Dispose()
    {
        if (Redigerer != null) Lager.Start(LagreAsync);
        base.Dispose();
    }
}
