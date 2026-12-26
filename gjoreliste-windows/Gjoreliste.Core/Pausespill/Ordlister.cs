namespace Gjoreliste.Core.Pausespill;

/// <summary>
/// Ordlistene. Laget av ordfrekvenslista for bokmål i wordfreq (Robyn Speer m.fl.), data under CC BY-SA 4.0:
/// https://github.com/rspeer/wordfreq. Kilden må stå i appens «Om».
/// </summary>
public static class Ordlister
{
    private static readonly Lazy<string[][]> Lister = new(() =>
    {
        using Stream s = typeof(Ordlister).Assembly.GetManifestResourceStream("ordlister.txt") ?? throw new InvalidOperationException("Ordlistene mangler.");
        using var r = new StreamReader(s);
        return r.ReadToEnd().Replace("\r", "").Split('\n').Select(l => l.Split(' ', StringSplitOptions.RemoveEmptyEntries)).ToArray();
    });
    private static readonly Lazy<string[]> SvarLat = new(() =>
    {
        HashSet<string> ikke = Lister.Value[1].ToHashSet();
        return Lister.Value[0].Where(o => !ikke.Contains(o)).ToArray();
    });
    private static readonly Lazy<HashSet<string>> GjettLat = new(() => Lister.Value[2].Concat(Lister.Value[0]).ToHashSet());
    private static readonly Lazy<HashSet<string>> OrdbokLat = new(() => Lister.Value[3].ToHashSet());

    /// <summary>Ord som kan være svaret i Ordet, i fast rekkefølge.</summary>
    public static IReadOnlyList<string> Svar => SvarLat.Value;
    /// <summary>Alle ord med fem bokstaver som godtas.</summary>
    public static IReadOnlySet<string> Gjett => GjettLat.Value;
    /// <summary>Ord med 2–8 bokstaver til bokstavbrikkene.</summary>
    public static IReadOnlySet<string> Ordbok => OrdbokLat.Value;
}
