namespace Almanakk.Core;

/// <summary>
/// Nattevaktene i jobbkalenderen i måneden: båndet er én dag bredt og midtstilt over midnatt, så to netter på rad får plass
/// på samme linje. Plassene er i dagkolonner, 0 er starten av første dag i raden.
/// </summary>
public static class Nattbaand
{
    public const string Jobbkalender = "Tor jobbkalender";
    /// <summary>Hvor langt inn i siste dag en dobbelttur tegnes.</summary>
    public const double DobbeltturSlutt = 0.48;

    public static bool Gjelder(Hendelse h, string? kalendernavn)
    {
        double timer = (h.Slutt - h.Start).TotalHours;
        return kalendernavn == Jobbkalender && !h.HeleDagen && timer is > 0 and < 20 && (StarterOmNatta(h) || h.OverMidnatt);
    }

    /// <summary>En vakt som begynner før kl. 4, er natta fra dagen før.</summary>
    public static bool StarterOmNatta(Hendelse h) => !h.HeleDagen && Tid.Lokal(h.Start).Hour < 4;

    public static (double Fra, double Til) Plass(Hendelse h, DateTimeOffset foersteDag, int dager = 7)
    {
        double m = Midte(h, foersteDag);
        return (Math.Max(0, m - 0.5), Math.Min(dager, m + 0.5));
    }

    /// <summary>Resten av en vakt som begynte i uka før.</summary>
    public static bool ErSlutten(Hendelse h, DateTimeOffset foersteDag) => Midte(h, foersteDag) < 0.5;

    /// <summary>Tur med overnatting som slutter før kl. 12 den siste dagen.</summary>
    public static bool ErDobbelttur(Hendelse h, string? kalendernavn) =>
        kalendernavn == Jobbkalender && !h.HeleDagen && (h.Slutt - h.Start).TotalHours is >= 20 and < 72 && h.OverMidnatt && Tid.Lokal(h.Slutt.AddSeconds(-1)).Hour < 12;

    public static int SluttKolonne(Hendelse h, DateTimeOffset foersteDag) => Tid.DagerMellom(foersteDag, h.Slutt.AddSeconds(-1));

    /// <summary>Bredden som trengs for hele navnet, i dagkolonner.</summary>
    public static double BreddeForTekst(string tittel, double dagbredde) => Math.Min(3, (tittel.Length * 6.2 + 11) / dagbredde);

    private static double Midte(Hendelse h, DateTimeOffset foersteDag)
    {
        if (StarterOmNatta(h)) return Tid.DagerMellom(foersteDag, h.Start) + 0.1;
        var midt = h.Start + (h.Slutt - h.Start) / 2;
        return Tid.DagerMellom(foersteDag, midt) + Math.Clamp((midt - Tid.DagStart(midt)).TotalDays, 0, 1);
    }
}
