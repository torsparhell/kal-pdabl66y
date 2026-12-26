using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Tallene bak grafene, måned for måned.</summary>
public sealed record Historikk(IReadOnlyList<DateOnly> Maneder, IReadOnlyList<Historikk.Rad> Utgifter, IReadOnlyList<Historikk.Rad> Inntekt, IReadOnlyList<Historikk.Rad> Nettoformue)
{
    /// <summary>Navnet er kategorien, hvem inntekten er fra, eller tomt.</summary>
    public sealed record Rad(DateOnly Maned, string Navn, decimal Sum);

    internal static JsonObject Foresporsel() => new() { ["maneder"] = 18 };

    internal static Historikk Les(JsonElement e)
    {
        IReadOnlyList<Rad> Rader(string felt, string navn, string ellers) => e.Liste(felt, r =>
            Dato.Les(r.Tekst("maned")) is { } m ? new Rad(m, (navn.Length == 0 ? null : r.Tekst(navn)) ?? ellers, r.Desimal("sum") ?? 0) : null);
        var maneder = e.Felt("maneder") is { ValueKind: JsonValueKind.Array } a
            ? a.EnumerateArray().Select(m => m.ValueKind == JsonValueKind.String ? Dato.Les(m.GetString()) : null).OfType<DateOnly>().ToList() : new();
        return new(maneder, Rader("utgifter", "kategori", "Uten navn"), Rader("inntekt", "hvem", "Annet"), Rader("nettoformue", "", ""));
    }

    /// <summary>Hvem inntekten er fra, slik databasen sier det, med «Annet» sist.</summary>
    public IReadOnlyList<string> InntektHvem => Inntekt.Select(i => i.Navn).Distinct().OrderBy(h => h == "Annet").ThenBy(h => h, OverTid.Alfabetisk).ToList();
    public static string InntektNavn(string hvem) => hvem == "Annet" ? "Annen inntekt" : hvem + "s lønn";
}

public enum Visning { Inntekt, Utgifter, Nettoformue }

public sealed record Punkt(DateOnly Maned, string Serie, decimal Sum);

/// <summary>Grafen «Over tid», ferdig regnet for ett valg.</summary>
public sealed class OverTid
{
    public const string Samlet = "Valgte kategorier", Resten = "Øvrige", Netto = "Nettoformue";
    internal static readonly StringComparer Alfabetisk = StringComparer.Create(CultureInfo.GetCultureInfo("nb-NO"), ignoreCase: true);

    public IReadOnlyList<string> AlleKategorier { get; }
    public IReadOnlyList<Punkt> Punkter { get; }
    /// <summary>Seriene i den rekkefølgen de får farge og står i forklaringen. «Øvrige» skal være grå.</summary>
    public IReadOnlyList<string> Serier { get; }
    /// <summary>Glidende snitt over 12 måneder, eller så mange som finnes. Stiplet i grafen.</summary>
    public IReadOnlyList<Punkt> Trend { get; }
    /// <summary>Snitt per måned, eller siste måned for nettoformuen.</summary>
    public decimal Snitt { get; }
    public string SnittTekst { get; }
    public string? TrendForklaring { get; }

    public OverTid(Historikk d, Visning visning, IReadOnlySet<string> skjulteHvem, IReadOnlySet<string> valgteKategorier, bool femStorste, DateTimeOffset naa)
    {
        AlleKategorier = d.Utgifter.Select(u => u.Navn).Distinct().OrderBy(k => k, Alfabetisk).ToList();
        switch (visning)
        {
            case Visning.Inntekt:
                Punkter = PerManed(d.Inntekt.Where(i => !skjulteHvem.Contains(i.Navn)).Select(i => new Punkt(i.Maned, Historikk.InntektNavn(i.Navn), i.Sum)));
                Serier = d.InntektHvem.Where(h => !skjulteHvem.Contains(h)).Select(Historikk.InntektNavn).ToList();
                break;
            case Visning.Utgifter:
                var rader = d.Utgifter.Where(u => valgteKategorier.Count == 0 || valgteKategorier.Contains(u.Navn)).ToList();
                if (femStorste)
                {
                    // De fem største i hele perioden. Flere linjer enn det kan ikke skilles fra hverandre
                    var storst = rader.GroupBy(r => r.Navn).OrderByDescending(g => g.Sum(r => r.Sum)).ThenBy(g => g.Key, StringComparer.Ordinal)
                        .Take(5).Select(g => g.Key).ToList();
                    Punkter = PerManed(rader.Select(r => new Punkt(r.Maned, storst.Contains(r.Navn) ? r.Navn : Resten, r.Sum)));
                    Serier = Punkter.Any(p => p.Serie == Resten) ? storst.Append(Resten).ToList() : storst;
                }
                else
                {
                    Punkter = PerManed(rader.Select(r => new Punkt(r.Maned, Samlet, r.Sum)));
                    Serier = new[] { Samlet };
                }
                break;
            default:
                Punkter = PerManed(d.Nettoformue.Select(n => new Punkt(n.Maned, Netto, n.Sum)));
                Serier = new[] { Netto };
                break;
        }
        var total = Punkter.GroupBy(p => p.Maned).OrderBy(g => g.Key).Select(g => (Maned: g.Key, Sum: g.Sum(p => p.Sum))).ToList();
        // Måneden som ikke er ferdig, holdes utenfor snitt og trend
        var ferdige = total.Where(t => t.Maned < Dato.Maned(naa)).ToList();
        var hele = visning == Visning.Nettoformue || ferdige.Count == 0 ? total : ferdige;
        Trend = hele.Select((t, n) => new Punkt(t.Maned, "Trend (12 mnd snitt)", hele.Skip(Math.Max(0, n - 11)).Take(Math.Min(n + 1, 12)).Average(h => h.Sum))).ToList();
        Snitt = hele.Count == 0 ? 0 : visning == Visning.Nettoformue ? hele[^1].Sum : hele.Average(h => h.Sum);
        SnittTekst = (visning == Visning.Nettoformue ? "Nå: " : "Snitt per måned: ") + Fmt.BelopKr(Snitt);
        TrendForklaring = visning == Visning.Nettoformue ? null
            : "Den stiplede linjen er snittet for de siste 12 månedene, så du ser om det går opp eller ned.";
    }

    /// <summary>Ett punkt per serie og måned.</summary>
    private static IReadOnlyList<Punkt> PerManed(IEnumerable<Punkt> p) => p.GroupBy(x => (x.Maned, x.Serie))
        .Select(g => new Punkt(g.Key.Maned, g.Key.Serie, g.Sum(x => x.Sum))).OrderBy(x => x.Maned).ThenBy(x => x.Serie, StringComparer.Ordinal).ToList();

    /// <summary>Merkene på beløpsaksen: «25k».</summary>
    public static string Aksetekst(decimal kr) => Fmt.KolonneKr(kr / 1000) + "k";
}

public sealed record InnUtManed(DateOnly Maned, decimal Inn, decimal Ut)
{
    public decimal TilOvers => Inn - Ut;
    public string Navn => Fmt.Maned(Maned);
    public string TilOversTekst => Fmt.BelopKr(TilOvers);
    public Fargetone Farge => TilOvers < 0 ? Fargetone.Oransje : Fargetone.Dempet;
}

/// <summary>Rapporten «Inntekt mot utgift».</summary>
public sealed class InntektMotUtgift : Side
{
    public const string Forklaring = "Inntekt er lønn og annen inntekt på budsjettkontoene. Utgift er alt som er ført på kategorier, uten overføringer.";
    public InntektMotUtgift(Lager lager) : base(lager) { }

    private IReadOnlyList<InnUtManed>? _maneder;
    /// <summary>Eldste først, som i grafen. Null til de er hentet.</summary>
    public IReadOnlyList<InnUtManed>? Maneder { get => _maneder; private set { if (Sett(ref _maneder, value)) Meld(); } }
    public bool IngenTall => _maneder != null && _maneder.All(m => m is { Inn: 0, Ut: 0 });
    public IReadOnlyList<InnUtManed> NyesteForst => _maneder?.Reverse().ToList() ?? new();

    /// <summary>Snittet av de hele månedene. Den siste er ikke ferdig.</summary>
    internal decimal Snitt => _maneder is { Count: > 1 } m ? m.Take(m.Count - 1).Average(x => x.TilOvers) : 0;
    public string SnittTekst => Fmt.BelopKr(Snitt);
    public Fargetone SnittFarge => Snitt < 0 ? Fargetone.Oransje : Fargetone.Gronn;

    public override Task LastAsync() => HentAsync(async () =>
    {
        if (Maneder == null && Lager.Api.Lagret("historikk", Historikk.Foresporsel()) is { } l) Maneder = Regn(Historikk.Les(l.Data));
        Maneder = Regn(Historikk.Les((await Lager.Api.KallAsync("historikk", Historikk.Foresporsel())).Data));
    });

    internal static IReadOnlyList<InnUtManed> Regn(Historikk h)
    {
        var inn = h.Inntekt.ToLookup(r => r.Maned, r => r.Sum);
        var ut = h.Utgifter.ToLookup(r => r.Maned, r => r.Sum);
        return h.Maneder.Select(m => new InnUtManed(m, inn[m].Sum(), ut[m].Sum())).ToList();
    }
}

public sealed record Alderspunkt(DateOnly Maned, int Dager);

/// <summary>Rapporten «Alder på pengene».</summary>
public sealed class PengealderSide : Side
{
    public const int Mal = 30;
    public const string Forklaring = "Hvor mange dager det i snitt gikk fra en krone kom inn til den ble brukt. Over 30 dager betyr at du lever på forrige måneds lønn.";
    public PengealderSide(Lager lager) : base(lager) { }

    /// <summary>Dager nå. Null når det ikke er brukt noe ennå.</summary>
    public int? Naa => Lager.Oversikt?.Pengealder;
    private IReadOnlyList<Alderspunkt>? _punkter;
    public IReadOnlyList<Alderspunkt>? Punkter { get => _punkter; private set => Sett(ref _punkter, value); }

    public override Task LastAsync() => HentAsync(async () =>
    {
        var body = new JsonObject { ["maneder"] = 18 };
        static IReadOnlyList<Alderspunkt> Les(JsonElement e) =>
            e.Liste("alder", p => Dato.Les(p.Tekst("maned")) is { } m && p.Heltall("dager") is { } d ? new Alderspunkt(m, d) : null);
        if (Punkter == null && Lager.Api.Lagret("pengealder_historikk", body) is { } l) Punkter = Les(l.Data);
        Punkter = Les((await Lager.Api.KallAsync("pengealder_historikk", body)).Data);
    });

    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Oversikt)) Meld(nameof(Naa));
    }
}
