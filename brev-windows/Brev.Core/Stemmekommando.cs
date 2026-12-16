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
        var ord = Tegn.Replace(tale.ToLowerInvariant(), " ")
            .Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Where(o => o is not ("den" or "denne" or "e" or "eposten" or "e-posten" or "mailen" or "et" or "en" or "takk" or "bare" or "nå"))
            .ToArray();
        if (ord.Length == 0 || ord.Length > 4) return Stemmehandling.Ingen;
        var setning = string.Join(' ', ord);
        if (ord[0] is "arkiver" or "arkivér" or "arkivere") return Stemmehandling.Arkiver;
        if (ord[0] is "slett" or "slette" or "kast") return Stemmehandling.Slett;
        if (ord[0] is "neste" || setning is "gå videre" or "videre") return Stemmehandling.Neste;
        if (setning.Contains("gjøremål") || setning.Contains("oppgave")) return Stemmehandling.Gjoremal;
        if (setning is "avbryt" or "glem det" or "nei") return Stemmehandling.Avbryt;
        return Stemmehandling.Ingen;
    }
}
