using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

public sealed record Inntekt(string Id, string Navn, string Dato, long Belop, bool Fast)
{
    internal static Inntekt? Les(JsonElement e) => e.Tekst("id") is not { } id || e.Tekst("dato") is not { } dato ? null
        : new(id, e.Tekst("navn") ?? "Uten navn", dato, e.Ore("belop") ?? 0, e.JaNei("fast") ?? false);
}

/// <summary>En fast inntekt som ikke har kommet ennå.</summary>
public sealed record VentetInntekt(string Navn, int Dag, long Belop)
{
    public string Undertekst => $"ventes ca. {Dag}.";
    internal static VentetInntekt? Les(JsonElement e) =>
        e.Tekst("navn") is { } navn ? new(navn, e.Heltall("dag") ?? 1, e.Ore("belop") ?? 0) : null;
}

public sealed record Inntektstatus(string Tekst, bool Kommet)
{
    public Fargetone Farge => Kommet ? Fargetone.Gronn : Fargetone.Dempet;
}

public sealed record Inntekter(IReadOnlyList<Inntekt> Mottatt, IReadOnlyList<Inntekt> IkkeMed, IReadOnlyList<VentetInntekt> Ventes)
{
    internal static Inntekter Les(JsonElement e) =>
        new(e.Liste("mottatt", Inntekt.Les), e.Liste("ikke_med", Inntekt.Les), e.Liste("ventes", VentetInntekt.Les));

    /// <summary>Linja under «Klar til fordeling»: har de faste inntektene kommet?</summary>
    public Inntektstatus Status(DateTimeOffset naa)
    {
        if (Ventes.Count > 0) return new($"Venter på {Ventes[0].Navn}, ca. {Ventes[0].Dag}.", false);
        if (Mottatt.Where(i => i.Fast).Max(i => i.Dato) is { } fast) return new("Lønn kommet " + Fmt.KortDato(fast, naa), true);
        if (Mottatt.Max(i => i.Dato) is { } sist) return new("Sist inntekt " + Fmt.KortDato(sist, naa), true);
        return new("Ingen inntekt ennå", false);
    }
}

/// <summary>En konto på inntektssiden: bankens siste tall, og appens eget når de ikke stemmer.</summary>
public sealed record Bankrad(Konto Konto, string Belop, string? Hentet, string? Avvik);

/// <summary>Inntektene i én måned.</summary>
public sealed class InntekterSide : Side
{
    public InntekterSide(Lager lager, DateOnly? maned = null) : base(lager) => Maned = maned ?? lager.Maned;

    public DateOnly Maned { get; }
    public string Tittel => "Inntekter " + Fmt.ManedLiten(Maned);

    private Inntekter? _data;
    public Inntekter? Data { get => _data; private set { if (Sett(ref _data, value)) Meld(); } }

    public string? Sum => _data is { } d ? Fmt.Belop(d.Mottatt.Sum(i => i.Belop)) : null;
    public IReadOnlyList<Inntekt> Faste => _data?.Mottatt.Where(i => i.Fast).ToList() ?? new();
    public IReadOnlyList<Inntekt> Andre => _data?.Mottatt.Where(i => !i.Fast).ToList() ?? new();
    public string? Pengealder => Lager.Oversikt?.Pengealder is { } p ? $"{p} dager" : null;
    public string Undertekst(Inntekt i) => Fmt.KortDato(i.Dato, Lager.Naa) + (i.Fast ? " · tatt med" : "");

    /// <summary>«I banken» vises ikke for måneder som er over.</summary>
    public IReadOnlyList<Bankrad> IBanken => Maned < Lager.DenneManed ? Array.Empty<Bankrad>() : Lager.Kontoer.Select(k => new Bankrad(k,
        Fmt.Kolonne(k.SaldoBank ?? k.Saldo), k.SaldoTid == null ? null : "hentet " + Fmt.Klokkeslett(k.SaldoTid, Lager.Naa),
        k.Avvik ? "Appen: " + Fmt.Kolonne(k.Saldo) : null)).ToList();

    public InntekterSide ForrigeManed() => new(Lager, Maned.AddMonths(-1));

    public override Task LastAsync() => HentAsync(async () =>
    {
        var body = new JsonObject { ["maned"] = Dato.Iso(Maned) };
        if (Data == null && Lager.Api.Lagret("inntekter", body) is { } l) Data = Inntekter.Les(l.Data);
        Data = Inntekter.Les((await Lager.Api.KallAsync("inntekter", body)).Data);
    });

    public bool KanTaMed => Lager.InntektKategori != null;

    /// <summary>«Ta med»: teller beløpet som inntekt, med angre.</summary>
    public async Task TaMedAsync(Inntekt i)
    {
        if (Lager.InntektKategori is not { } inn) return;
        if (await Lager.SettKategoriAsync(new[] { i.Id }, inn.Id))
        {
            Lager.TilbyAngre("Tatt med i budsjettet", angre: async () =>
            {
                await Lager.SettKategoriAsync(new[] { i.Id }, null);
                await Lager.LastAsync();
                await LastAsync();
            });
            await Lager.LastAsync();
        }
        await LastAsync();
    }

    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Oversikt)) Meld();
    }
}
