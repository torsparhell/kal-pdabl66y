namespace Almanakk.Core;

/// <summary>Et varsel som skal vises på et bestemt tidspunkt.</summary>
/// <param name="Id">Samme id erstatter det gamle varselet.</param>
/// <param name="Sted">Satt når varselet skal ha knappen «Vis veien».</param>
public sealed record Varsel(string Id, string Tittel, string Tekst, DateTimeOffset Naar, string HendelseId, string? Sted)
{
    public const string UtsettKnapp = "Om 10 min", VeiKnapp = "Vis veien";

    /// <summary>«Om 10 min». Egen id, så det ikke forsvinner når varslene planlegges på nytt.</summary>
    public Varsel Utsatt(DateTimeOffset naa) => this with { Id = Id.StartsWith("utsatt-") ? Id : "utsatt-" + Id, Naar = naa.AddMinutes(10) };
}

public static class Varselplan
{
    /// <summary>Varslene de neste sju dagene, høyst 50, tidligste først. Reisevarsler er med også når vanlige varsler er av.</summary>
    public static IReadOnlyList<Varsel> Lag(IEnumerable<Hendelse> hendelser, Innstillinger inn, DateTimeOffset naa)
    {
        var grense = naa.AddDays(7);
        var ut = new List<Varsel>();
        if (inn.Varsler)
            foreach (var h in hendelser)
            {
                if (h.Slutt <= naa || h.Varsel == -1) continue;
                var tid = h.HeleDagen && h.Varsel == null ? Tid.Kl(h.Start, 9) : h.Start.AddMinutes(-(h.Varsel ?? inn.VarselMinutter));
                if (tid <= naa || tid >= grense) continue;
                int dager = Tid.DagerMellom(tid, h.Start);
                bool sted = !string.IsNullOrEmpty(h.Sted);
                string tekst = h.HeleDagen ? dager <= 0 ? "I dag" : dager == 1 ? "I morgen" : Norsk.StorForst(Norsk.Dato(h.Start, "EEEE d. MMMM"))
                    : $"{Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}" + (sted ? " · " + h.Sted : "");
                ut.Add(new("event-" + h.Id, h.Tittel, tekst, tid, h.Id, sted ? h.Sted : null));
            }
        ut.AddRange(inn.Reisevarsler.Values.Where(r => r.Naar > naa && r.Naar < grense)
            .Select(r => new Varsel("reisevarsel-" + r.HendelseId, r.Tittel, r.Tekst, r.Naar, r.HendelseId, r.Sted)));
        return ut.OrderBy(v => v.Naar).ThenBy(v => v.Id, StringComparer.Ordinal).Take(50).ToList();
    }
}

/// <summary>Regner ut kjøretiden. Windows har ingen innebygd tjeneste, så skallet må gi en, eller null.</summary>
public interface IReisetid
{
    Task<int?> MinutterAsync(string sted, DateTimeOffset ankomst, CancellationToken avbryt = default);
}

public static class Reisetid
{
    /// <summary>Bare hendelser de neste to døgnene med et ekte sted.</summary>
    public static bool Aktuell(Hendelse h, DateTimeOffset naa) => !h.HeleDagen && !string.IsNullOrWhiteSpace(h.Sted)
        && !h.Sted.Trim().StartsWith("http", StringComparison.OrdinalIgnoreCase) && h.Videolenke == null
        && h.Start > naa && h.Start < naa.AddHours(48);

    /// <summary>«Vis veien»: ruta i nettleseren. Null når stedet mangler eller er en lenke.</summary>
    public static string? Kartlenke(Hendelse h) => string.IsNullOrWhiteSpace(h.Sted) || h.Sted.Trim().StartsWith("http", StringComparison.OrdinalIgnoreCase) ? null
        : "https://www.google.com/maps/dir/?api=1&destination=" + Uri.EscapeDataString(h.Sted.Trim());

    public static string Varighet(int m) => m < 60 ? $"{m} min" : m % 60 == 0 ? $"{m / 60} t" : $"{m / 60} t {m % 60} min";
    public static string Tekst(int minutter) => "Reisetid ca. " + Varighet(minutter);
    public static string DraTekst(Hendelse h, int minutter) => "Dra kl. " + Norsk.Klokke(h.Start.AddMinutes(-minutter));

    /// <summary>Fem minutter før Tor må dra, og minst ett minutt fram i tid.</summary>
    public static Reisevarsel Varsel(Hendelse h, int minutter, DateTimeOffset naa) =>
        new(h.Id, "Tid å dra: " + h.Tittel, h.Start, Tid.Maks(h.Start.AddMinutes(-minutter - 5), naa.AddMinutes(1)), $"{Tekst(minutter)}. {DraTekst(h, minutter)}.", h.Sted ?? "");
}
