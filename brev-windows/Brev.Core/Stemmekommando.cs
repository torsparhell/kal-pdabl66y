using System.Text.RegularExpressions;

namespace Brev.Core;

/// <summary>Korte kommandoer stemmeknappen tar selv, uten Claude (gratis, med en gang).</summary>
public enum Stemmehandling
{
    /// <summary>Ikke en kommando – teksten går til Claude som et svar.</summary>
    Ingen,
    Arkiver,
    Slett,
    Neste,
    Gjoremal,
    Avbryt,
}

public static class Stemmekommando
{
    private static readonly Regex Tegn = new(@"[^\p{L}\p{N}\s]", RegexOptions.Compiled);

    /// <summary>
    /// Tolker det som ble sagt. Bare korte setninger (høyst fire ord) regnes som kommando, så et diktert svar
    /// som begynner med «slett …» aldri sletter noe.
    /// </summary>
    public static Stemmehandling Tolk(string? tale)
    {
        if (string.IsNullOrWhiteSpace(tale)) return Stemmehandling.Ingen;
        // Fyllord som kan stå i en kommando uten å endre den («arkiver den», «slett e-posten»)
        var ord = Tegn.Replace(tale.ToLowerInvariant(), " ")
            .Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Where(o => o is not ("den" or "denne" or "e" or "eposten" or "posten" or "mailen" or "et" or "en" or "bare" or "av"))
            .ToArray();
        if (ord.Length == 0 || ord.Length > 4) return Stemmehandling.Ingen;

        // «takk» og «nå» godtas bare ETTER et kommandoord («arkiver nå», «slett, takk») – aldri alene, så
        // «Nei takk» og «Jeg sender oppgaven nå» blir svar fra Claude (gjennomgang 21.12.2026)
        var kjerne = ord.Where(o => o is not ("takk" or "nå")).ToArray();
        if (kjerne.Length == 0) return Stemmehandling.Ingen;
        var setning = string.Join(' ', kjerne);

        if (kjerne.Length == 1 && kjerne[0] is "arkiver" or "arkivér" or "arkivere") return Stemmehandling.Arkiver;
        if (kjerne.Length == 1 && kjerne[0] is "slett" or "slette" or "kast") return Stemmehandling.Slett;
        if (setning is "neste" or "gå videre" or "videre") return Stemmehandling.Neste;
        if (kjerne[0] is "lag" or "legg" or "opprett" && kjerne.Skip(1).Any(o => o is "gjøremål" or "oppgave")
            && kjerne.Skip(1).All(o => o is "gjøremål" or "oppgave" or "til" or "et" or "en"))
            return Stemmehandling.Gjoremal;
        if (setning is "gjøremål") return Stemmehandling.Gjoremal;
        if (ord.Length == kjerne.Length && setning is "avbryt" or "glem det" or "stopp") return Stemmehandling.Avbryt;
        return Stemmehandling.Ingen;
    }
}
