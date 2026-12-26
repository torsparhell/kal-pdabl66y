using System.Text.RegularExpressions;
using Felles.Core;

namespace Budsjett.Core;

public enum Talehandling
{
    /// <summary>Ikke forstått. <see cref="Talekommando.Svar"/> sier hva som mangler.</summary>
    Ukjent,
    /// <summary>Navnet passer flere kategorier. Vis <see cref="Talekommando.Kandidater"/> og la Tor velge.</summary>
    FlereTreff,
    VisManed, VisSide, VisKategori, Sok, NyTransaksjon, HentFraBanken, Oppdater,
    FordelAutomatisk, Fordel, LeggTil, Flytt, GodtaAlle, Angre, Avbryt,
}

public enum Taleside { Budsjett, TilGjennomgang, Transaksjoner, Plan, Framover, Inntekter, Innstillinger }

/// <summary>
/// En talt kommando, tolket på PC-en. Den gjør aldri noe den er usikker på, og sletting, nullstilling, bankkobling og
/// utlogging finnes ikke her: en feilhørt kommando skal ikke kunne gjøre noe stort.
/// </summary>
public sealed partial record Talekommando(Talehandling Handling)
{
    public DateOnly? Maned { get; init; }
    public Taleside? Side { get; init; }
    /// <summary>Kategorien pengene går til, eller den som skal vises. Null ved flytting er «Klar til fordeling».</summary>
    public BudsjettKategori? Kategori { get; init; }
    public BudsjettKategori? Fra { get; init; }
    public long? Belop { get; init; }
    public string? Tekst { get; init; }
    public string? Svar { get; init; }
    public IReadOnlyList<BudsjettKategori> Kandidater { get; init; } = Array.Empty<BudsjettKategori>();

    private static readonly Talekommandoer Faste = Registrer();

    private static Talekommandoer Registrer()
    {
        static Task Ingen(string _) => Task.CompletedTask;
        return new Talekommandoer("budsjettet", "siden", "åpne", "vis", "gå", "til")
            .Legg("neste", Ingen, "neste måned").Legg("forrige", Ingen, "forrige måned").Legg("denne", Ingen, "måned", "måneden", "i dag")
            .Legg("side:Budsjett", Ingen, "budsjett").Legg("side:TilGjennomgang", Ingen, "gjennomgang", "innboks")
            .Legg("side:Transaksjoner", Ingen, "transaksjoner", "alle transaksjoner").Legg("side:Plan", Ingen, "plan", "planen")
            .Legg("side:Framover", Ingen, "framover", "fremover").Legg("side:Inntekter", Ingen, "inntekter").Legg("side:Innstillinger", Ingen, "innstillinger")
            .Legg("ny", Ingen, "ny transaksjon", "nytt kjøp").Legg("bank", Ingen, "hent fra banken", "hent fra bank").Legg("oppdater", Ingen, "oppdater")
            .Legg("auto", Ingen, "fordel automatisk", "dekk mål og forbruk").Legg("godta", Ingen, "godta alle", "godta alt")
            .Legg("angre", Ingen, "angre").Legg("avbryt", Ingen, Talekommandoer.Avbrytord).Legg("søk", Ingen, "søk etter *", "søk *", "finn *");
    }

    [GeneratedRegex(@"^(?<verb>fordel|sett av|sett|legg til|legg)\s+(?<belop>[\d\s.,]*\d)\s*(?:kroner|kr)?\s+(?:ekstra\s+)?(?:til|på|i)\s+(?<kategori>.+)$", RegexOptions.IgnoreCase)]
    private static partial Regex FordelUttrykk();
    [GeneratedRegex(@"^flytt\s+(?<belop>[\d\s.,]*\d)\s*(?:kroner|kr)?\s+fra\s+(?<resten>.+)$", RegexOptions.IgnoreCase)]
    private static partial Regex FlyttUttrykk();
    [GeneratedRegex(@"^(?:gå til|vis|åpne)\s+(?<maned>\p{L}+)(?:\s+(?<ar>\d{4}))?$", RegexOptions.IgnoreCase)]
    private static partial Regex ManedUttrykk();
    [GeneratedRegex(@"^(?:vis|åpne|gå til)\s+(?<kategori>.+)$", RegexOptions.IgnoreCase)]
    private static partial Regex VisUttrykk();

    public static Talekommando Tolk(string? tale, Lager lager)
    {
        var t = Regex.Replace(tale ?? "", @"\s+", " ").Trim().TrimEnd('.', '!', '?', ' ');
        if (t.Length == 0) return Usikker("Jeg hørte ingenting.");
        if (Faste.Tolk(t) is { } valg)
        {
            if (valg.Navn.StartsWith("side:", StringComparison.Ordinal)) return new(Talehandling.VisSide) { Side = Enum.Parse<Taleside>(valg.Navn[5..]) };
            return valg.Navn switch
            {
                "neste" => new(Talehandling.VisManed) { Maned = lager.Maned.AddMonths(1) },
                "forrige" => new(Talehandling.VisManed) { Maned = lager.Maned.AddMonths(-1) },
                "denne" => new(Talehandling.VisManed) { Maned = lager.DenneManed },
                "ny" => new(Talehandling.NyTransaksjon),
                "bank" => new(Talehandling.HentFraBanken),
                "oppdater" => new(Talehandling.Oppdater),
                "auto" => Sperret(lager) ?? new(Talehandling.FordelAutomatisk),
                "godta" => new(Talehandling.GodtaAlle),
                "angre" => new(Talehandling.Angre),
                "søk" => new(Talehandling.Sok) { Tekst = valg.Resten },
                _ => new(Talehandling.Avbryt),
            };
        }

        if (FordelUttrykk().Match(t) is { Success: true } f)
        {
            if (Sperret(lager) is { } vent) return vent;
            if (Core.Tolk.Belop(f.Groups["belop"].Value) is not { } b || b <= 0) return Usikker("Jeg forsto ikke beløpet.");
            var handling = f.Groups["verb"].Value.StartsWith("legg", StringComparison.OrdinalIgnoreCase) ? Talehandling.LeggTil : Talehandling.Fordel;
            return MedKategori(f.Groups["kategori"].Value, lager, k => new(handling) { Kategori = k, Belop = b });
        }

        if (FlyttUttrykk().Match(t) is { Success: true } m)
        {
            if (Sperret(lager) is { } vent) return vent;
            if (Core.Tolk.Belop(m.Groups["belop"].Value) is not { } b || b <= 0) return Usikker("Jeg forsto ikke beløpet.");
            return TolkFlytting(m.Groups["resten"].Value, b, lager);
        }

        if (ManedUttrykk().Match(t) is { Success: true } d && Fmt.ManedNummer(d.Groups["maned"].Value) is { } nr)
        {
            if (int.TryParse(d.Groups["ar"].Value, out var ar)) return ar is < 2000 or > 2100 ? Usikker("Jeg forsto ikke året.")
                : new(Talehandling.VisManed) { Maned = new DateOnly(ar, nr, 1) };
            // Uten årstall: den som ligger nærmest i tid. Like langt fram som tilbake gir den framover
            var naa = lager.DenneManed;
            return new(Talehandling.VisManed) { Maned = Enumerable.Range(-5, 12).Select(n => naa.AddMonths(n)).First(x => x.Month == nr) };
        }
        if (VisUttrykk().Match(t) is { Success: true } v)
            return MedKategori(v.Groups["kategori"].Value, lager, k => new(Talehandling.VisKategori) { Kategori = k });
        return Usikker("Jeg forsto ikke kommandoen.");
    }

    private static Talekommando TolkFlytting(string resten, long belop, Lager lager)
    {
        // Ordet «til» kan stå i navnet, så alle delingene prøves
        Talekommando? beste = null;
        for (var i = resten.IndexOf(" til ", StringComparison.OrdinalIgnoreCase); i >= 0; i = resten.IndexOf(" til ", i + 1, StringComparison.OrdinalIgnoreCase))
        {
            string fra = resten[..i], til = resten[(i + 5)..];
            var (fraTreff, tilTreff) = (ErKlar(fra) ? null : Finn(fra, lager), ErKlar(til) ? null : Finn(til, lager));
            if (fraTreff is { Count: 0 } || tilTreff is { Count: 0 } || (fraTreff == null && tilTreff == null)) continue;
            if (fraTreff is { Count: > 1 } || tilTreff is { Count: > 1 })
            {
                var (navn, liste) = fraTreff is { Count: > 1 } ? (fra, fraTreff) : (til, tilTreff!);
                beste ??= new(Talehandling.FlereTreff) { Kandidater = liste, Tekst = navn, Belop = belop, Svar = $"Flere kategorier passer til «{navn}». Velg én." };
                continue;
            }
            if (fraTreff?[0].Id == tilTreff?[0].Id) continue;
            return new(Talehandling.Flytt) { Fra = fraTreff?[0], Kategori = tilTreff?[0], Belop = belop };
        }
        return beste ?? Usikker("Jeg fant ikke kategoriene.");
    }

    private static Talekommando MedKategori(string navn, Lager lager, Func<BudsjettKategori, Talekommando> lag)
    {
        var treff = Finn(navn, lager);
        return treff.Count switch
        {
            0 => Usikker($"Jeg fant ingen kategori som heter «{navn}»."),
            1 => lag(treff[0]),
            _ => new(Talehandling.FlereTreff) { Kandidater = treff, Tekst = navn, Svar = $"Flere kategorier passer til «{navn}». Velg én." },
        };
    }

    private static bool ErKlar(string navn) => Rens(navn) is "klar til fordeling" or "klar";
    private static string Rens(string s) => Regex.Replace(s.ToLowerInvariant(), @"[^\p{L}\p{Nd}]+", " ").Trim();

    /// <summary>Helt likt navn vinner. Ellers alle der ordene som ble sagt, begynner et ord i navnet.</summary>
    private static List<BudsjettKategori> Finn(string navn, Lager lager)
    {
        var sagt = Rens(navn);
        var alle = lager.KategorierIBudsjett.Where(k => k.Spesial != "inntekt").ToList();
        if (sagt.Length == 0) return new();
        var like = alle.Where(k => Rens(k.Navn) == sagt).ToList();
        return like.Count > 0 ? like : alle.Where(k => (" " + Rens(k.Navn)).Contains(" " + sagt, StringComparison.Ordinal)).ToList();
    }

    /// <summary>Beløp kan ikke endres før tallene for måneden er hentet: «legg til 200» ville regnet fra forrige måned.</summary>
    private static Talekommando? Sperret(Lager lager) => lager.TallForManeden ? null
        : Usikker($"Tallene for {Fmt.ManedLiten(lager.Maned)} er ikke hentet ennå. Prøv igjen når de er kommet.");

    private static Talekommando Usikker(string svar) => new(Talehandling.Ukjent) { Svar = svar };

    /// <summary>
    /// Gjør det kommandoen sier når det bare gjelder tallene. Gir false når skjermen må gjøre det (åpne en side, søke, godta
    /// i «Til gjennomgang», spørre).
    /// </summary>
    public async Task<bool> UtforAsync(Lager lager)
    {
        switch (Handling)
        {
            case Talehandling.VisManed when Maned is { } m: await lager.GaTilManed(m); return true;
            case Talehandling.HentFraBanken: await lager.SynkAsync(); return true;
            case Talehandling.Oppdater: await lager.LastAsync(); return true;
            case Talehandling.FordelAutomatisk: await lager.FordelSmartAsync(); return true;
            case Talehandling.Fordel when Kategori is { } k && Belop is { } b: await lager.FordelMedAngreAsync(k, b); return true;
            case Talehandling.LeggTil when Kategori is { } k && Belop is { } b: await lager.FordelMedAngreAsync(k, k.Fordelt + b); return true;
            case Talehandling.Flytt when Belop is { } b: await lager.FlyttMedAngreAsync(Fra?.Id, Kategori?.Id, b); return true;
            case Talehandling.Angre when lager.AngreTilbud != null: await lager.AngreAsync(); return true;
            default: return false;
        }
    }
}
