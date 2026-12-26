using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Merket «(digitalt)» i tittelen på digitale møter. Det ligger hos Google, så det synes også der kalenderen deles.</summary>
public static partial class Digitalt
{
    public const string Merke = "(digitalt)";
    private const string GammeltMerke = "\U0001F4BB ";

    [GeneratedRegex(@"\b(digital[te]?|teams|zoom|google meet|webex|videomøte|nettmøte)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Merkeord();
    [GeneratedRegex(@"\b(teams|zoom|google meet|webex|whereby|digital[te]?|videomøte|nettmøte)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Stedord();

    public static bool ErMerket(string tittel) => Merkeord().IsMatch(tittel);

    internal static bool HarGammeltMerke(string tittel) => tittel.StartsWith(GammeltMerke, StringComparison.Ordinal);

    public static bool ErDigital(string? sted, string? notat, string? video)
    {
        // Booket møterom er et fysisk møte, også når Google har lagt til en Meet-lenke av seg selv
        if (sted?.Contains("møterom", StringComparison.OrdinalIgnoreCase) == true) return false;
        return video != null || Hendelse.FinnVideolenke(sted, notat) != null || (sted != null && Stedord().IsMatch(sted));
    }

    public static bool ErDigital(Hendelse h) => ErDigital(h.Sted, h.Notat, h.Videolenke);

    public static string Tittel(string tittel, bool digital)
    {
        string t = HarGammeltMerke(tittel) ? tittel[GammeltMerke.Length..] : tittel;
        return digital && !ErMerket(t) ? t + " " + Merke : t;
    }

    public static string Tittel(Utkast u, string tittel) => Tittel(tittel, ErDigital(u.Sted, u.Notat, u.Eksisterende?.Videolenke));
}
