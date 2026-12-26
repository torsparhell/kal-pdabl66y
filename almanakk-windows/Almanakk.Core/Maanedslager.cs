namespace Almanakk.Core;

/// <summary>
/// Det som er hentet, én fil per måned, så alt Tor har sett vises med en gang neste gang, også uten nett. Bare måneder som
/// er endret, skrives. Ødelagte filer hoppes over og hentes på nytt fra Google.
/// </summary>
public sealed class Maanedslager(string mappe)
{
    private readonly Dictionary<string, int> _skrevet = [];
    private readonly object _laas = new();

    private string Fil(string navn) => Path.Combine(mappe, navn + ".json");

    /// <summary>Månedene hendelsen dekker, høyst 24.</summary>
    public static List<string> Maaneder(Hendelse h)
    {
        var siste = Tid.MaanedStart(Tid.Maks(h.Start, h.Slutt.AddSeconds(-1)));
        var ut = new List<string>();
        for (var m = Tid.MaanedStart(h.Start); m <= siste && ut.Count < 24; m = Tid.LeggTilMaaneder(m, 1)) ut.Add(Tid.MaanedNokkel(m));
        return ut;
    }

    public List<Kalender>? LesKalendere() => Js.LesFil<List<Kalender>>(Fil("kalendere"));
    public List<Googlekonto>? LesKontoer() => Js.LesFil<List<Googlekonto>>(Fil("kontoer"));

    public (List<Hendelse> Hendelser, HashSet<string> Funnet) Les(IEnumerable<string> maaneder)
    {
        var ut = new List<Hendelse>();
        var funnet = new HashSet<string>();
        foreach (string m in maaneder)
        {
            if (Js.LesFil<List<Hendelse>>(Fil(m)) is not { } liste) continue;
            ut.AddRange(liste);
            funnet.Add(m);
            lock (_laas) _skrevet.TryAdd(m, Sum(liste));
        }
        return (ut, funnet);
    }

    /// <summary>Trygt fra en bakgrunnstråd.</summary>
    public void Skriv(IEnumerable<Hendelse> hendelser, IReadOnlySet<string> maaneder, IReadOnlyList<Kalender> kalendere, IReadOnlyList<Googlekonto> kontoer)
    {
        var per = maaneder.ToDictionary(m => m, _ => new List<Hendelse>());
        foreach (var h in hendelser)
            foreach (string m in Maaneder(h))
                if (per.TryGetValue(m, out var l)) l.Add(h);
        lock (_laas)
        {
            foreach (var (m, liste) in per)
            {
                liste.Sort((a, b) => a.Start != b.Start ? a.Start.CompareTo(b.Start) : string.CompareOrdinal(a.Id, b.Id));
                Endret(m, Sum(liste), liste);
            }
            Endret("kalendere", Sum(kalendere), kalendere);
            Endret("kontoer", Sum(kontoer), kontoer);
        }
    }

    private void Endret<T>(string navn, int sum, T verdi)
    {
        if (_skrevet.TryGetValue(navn, out int s) && s == sum) return;
        if (Js.SkrivFil(Fil(navn), verdi)) _skrevet[navn] = sum;
    }

    private static int Sum<T>(IEnumerable<T> liste)
    {
        var h = new HashCode();
        foreach (var x in liste) h.Add(x);
        return h.ToHashCode();
    }

    /// <summary>Sletter alt (utlogging).</summary>
    public void Toem()
    {
        lock (_laas)
        {
            _skrevet.Clear();
            try { if (Directory.Exists(mappe)) Directory.Delete(mappe, true); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* skrives over neste gang */ }
        }
    }
}
