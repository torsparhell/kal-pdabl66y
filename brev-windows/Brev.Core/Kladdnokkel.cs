namespace Brev.Core;

/// <summary>
/// Hodene iPhone og Mac kjenner igjen en kladd på: nøkkelen (samme kladd på alle enhetene) og revisjonen (ny for hver
/// lagring). Finner de sin egen revisjon igjen, tror de at ingen har skrevet videre – så PC-en må gi den en ny.
/// </summary>
public static class Kladdnokkel
{
    public const string Nokkel = "X-Brev-Kladd";
    public const string Revisjon = "X-Brev-Kladd-Rev";

    /// <summary>Hodene til kladden i Kladd-mappa: har den nøkkel, får den en ny revisjon.</summary>
    public static IReadOnlyDictionary<string, string>? TilKladd(IReadOnlyDictionary<string, string>? hoder)
    {
        if (hoder == null || !hoder.Keys.Any(k => Er(k, Nokkel))) return TilSending(hoder);
        var ut = hoder.Where(h => !Er(h.Key, Revisjon)).ToDictionary(h => h.Key, h => h.Value, StringComparer.OrdinalIgnoreCase);
        ut[Revisjon] = Guid.NewGuid().ToString("D").ToUpperInvariant();
        return ut;
    }

    /// <summary>Hodene til e-posten som sendes: uten nøkkelen og revisjonen.</summary>
    public static IReadOnlyDictionary<string, string>? TilSending(IReadOnlyDictionary<string, string>? hoder) =>
        hoder?.Where(h => !Er(h.Key, Nokkel) && !Er(h.Key, Revisjon)).ToDictionary(h => h.Key, h => h.Value, StringComparer.OrdinalIgnoreCase);

    private static bool Er(string a, string b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
}
