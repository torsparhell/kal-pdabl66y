using System.Globalization;

namespace Almanakk.Core;

/// <summary>Tidspunktet Gjøreliste foreslår for et gjøremål: almanakk://forslag?dato=2027-01-08&amp;kl=14:30&amp;tittel=…&amp;id=….</summary>
public sealed record Gjoremalsforslag(DateTimeOffset Start, bool HeleDagen, string Tittel, string? GjoremalId)
{
    internal const string Nokkel = "__gjoreliste_forslag";

    /// <summary>Lenken til gjøremålet, der «Godta» står.</summary>
    public string Lenke => GjoremalId == null ? "gjoreliste://open" : "gjoreliste://task/" + Uri.EscapeDataString(GjoremalId);
    public const string MangerGjoreliste = "Gjøreliste er ikke installert her.";

    public Hendelse SomHendelse() => new()
    {
        KalenderNokkel = Nokkel, HendelseId = Nokkel, Tittel = "Forslag: " + Tittel, Start = Start,
        Slutt = HeleDagen ? Tid.LeggTilDager(Start, 1) : Start.AddHours(1), HeleDagen = HeleDagen,
    };
}

public sealed partial record Hendelse
{
    /// <summary>Forslaget fra Gjøreliste. Tegnes med egen kant, og et klikk åpner gjøremålet.</summary>
    [System.Text.Json.Serialization.JsonIgnore] public bool ErForslag => HendelseId == Gjoremalsforslag.Nokkel;
}

/// <summary>Lenkene appen svarer på.</summary>
public abstract record Kalenderlenke
{
    public sealed record Ny : Kalenderlenke;
    public sealed record IDag : Kalenderlenke;
    public sealed record TilHendelse(string Id, DateTimeOffset? Dato) : Kalenderlenke;
    public sealed record Forslag(Gjoremalsforslag Verdi) : Kalenderlenke;

    /// <summary>Null når lenken er ukjent eller ugyldig.</summary>
    public static Kalenderlenke? Les(string lenke)
    {
        if (!Uri.TryCreate(lenke, UriKind.Absolute, out var u) || u.Scheme != "almanakk") return null;
        var p = new Dictionary<string, string>();
        foreach (string del in u.Query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            int i = del.IndexOf('=');
            if (i > 0) p[del[..i]] = Uri.UnescapeDataString(del[(i + 1)..].Replace('+', ' '));
        }
        string? Verdi(string n) => p.TryGetValue(n, out string? v) && v != "" ? v : null;
        switch (u.Host.ToLowerInvariant())
        {
            case "new": return new Ny();
            case "today": return new IDag();
            case "event" when Verdi("id") is { } id:
                return new TilHendelse(id, double.TryParse(Verdi("dato"), NumberStyles.Float, CultureInfo.InvariantCulture, out double e) && e is > 0 and < 1e11
                    ? DateTimeOffset.FromUnixTimeSeconds((long)e) : null);
            case "forslag":
                if (!DateTime.TryParseExact(Verdi("dato"), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dag) || dag.Year is < 2000 or > 2100) return null;
                bool harKl = TimeOnly.TryParseExact(Verdi("kl"), ["HH:mm", "H:mm"], CultureInfo.InvariantCulture, DateTimeStyles.None, out var kl);
                if (Verdi("kl") != null && !harKl) return null;
                return new Forslag(new(Tid.FraLokal(harKl ? dag + kl.ToTimeSpan() : dag), !harKl, Verdi("tittel") ?? "Gjøremål", Verdi("id")));
            default: return null;
        }
    }
}
