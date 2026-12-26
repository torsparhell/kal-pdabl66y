using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Finner dagen eller hendelsen Tor nevner med stemmen: «i morgen», «neste uke», «møtet med Per på fredag».</summary>
internal sealed class Talefinner(Motor m)
{
    private const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    private static readonly HashSet<string> Fyll = [.. "den det de denne dette disse min mitt mine vår vårt med på hos i til fra av om og for meg jeg oss vi en et hendelsen hendelse avtalen avtale".Split(' ')];

    /// <summary>Dagen teksten nevner, og det som er igjen av den. <paramref name="Uke"/> og <paramref name="Maaned"/> når det var hele perioden.</summary>
    public sealed record Dagtreff(DateTimeOffset? Dag, Visning? Visning, string Resten, DateTimeOffset? Tid = null);

    public Dagtreff Dag(string tekst)
    {
        string t = " " + Regex.Replace(tekst, @"[.,!?]+(?=\s|$)", "") + " ";
        var idag = Tid.DagStart(m.Naa());
        Dagtreff? Prov(string moenster, Func<Match, (DateTimeOffset, Visning)?> f) =>
            Regex.Match(t, @"\s(?:i\s+)?" + moenster + @"(?=\s)", O) is { Success: true } x && f(x) is var (d, v) ? new(d, v, t.Remove(x.Index, x.Length).Trim()) : null;
        int Retning(Match x) => x.Groups[1].Value.ToLowerInvariant() switch { "neste" => 1, "forrige" or "sist" => -1, _ => 0 };
        return Prov(@"(neste|denne|forrige)\s+(?:uke|uka|uken)", x => (Tid.LeggTilDager(idag, 7 * Retning(x)), Visning.Uke))
            ?? Prov(@"(neste|denne|forrige)\s+(?:måned|måneden)", x => (Tid.LeggTilMaaneder(Tid.MaanedStart(idag), Retning(x)), Visning.Maaned))
            ?? Prov(@"uke\s+(\d{1,2})", x =>
            {
                int nr = int.Parse(x.Groups[1].Value);
                var man = Tid.Mandag(idag);
                for (int n = -4; n < 50; n++) if (Tid.Ukenummer(Tid.LeggTilDager(man, 7 * n)) == nr) return (Tid.LeggTilDager(man, 7 * n), Visning.Uke);
                return null;
            })
            ?? Prov(@"(?:helga|helgen)", _ => (Tid.LeggTilDager(Tid.Mandag(idag), 5), Visning.Uke))
            ?? Prov(@"går", _ => (Tid.LeggTilDager(idag, -1), Visning.Dag))
            ?? (Hurtigtolk.Tolk(t, m.Naa(), tale: true) is { FantTid: true } r ? new(Tid.DagStart(r.Start), Visning.Dag, r.Tittel, r.HeleDagen ? null : r.Start) : new(null, null, t.Trim()));
    }

    private static string[] Ord(string t) => Regex.Matches(Norsk.Foldet(t), @"[\p{L}\d]+").Select(x => x.Value).ToArray();
    private static readonly HashSet<string> Foldetfyll = Fyll.Select(Norsk.Foldet).ToHashSet();
    /// <summary>Ordene som sier hvilken hendelse det er.</summary>
    public static string[] Kjerne(string t) => Ord(t).Where(o => !Foldetfyll.Contains(o)).ToArray();

    /// <summary>«møtet» finner «Styremøte», «tannlegen» finner «Tannlege».</summary>
    private static IEnumerable<string> Stammer(string o)
    {
        yield return o;
        foreach (var (hale, av) in new[] { ("ene", 3), ("ene", 2), ("en", 2), ("en", 1), ("et", 2), ("et", 1), ("a", 1) })
            if (o.Length - av >= 3 && o.EndsWith(hale, StringComparison.Ordinal)) yield return o[..^av];
    }

    private static bool Passer(Hendelse h, string[] sok)
    {
        var har = Ord(string.Join(" ", h.Deltakere.Where(d => !d.Meg).Select(d => d.Visningsnavn).Prepend(h.Sted ?? "").Prepend(h.Tittel)));
        return sok.All(o => Stammer(o).Any(s => har.Any(t => t == s || (s.Length >= 4 && (t.StartsWith(s, StringComparison.Ordinal) || t.EndsWith(s, StringComparison.Ordinal))))));
    }

    public sealed record Svar(Hendelse? Funnet, int Antall, DateTimeOffset? Dag);

    /// <param name="valgt">Hendelsen som er åpen. Den gjelder når Tor bare sier «den» eller «møtet».</param>
    public async Task<Svar> HendelseAsync(string tekst, Hendelse? valgt)
    {
        var d = Dag(tekst);
        string[] sok = Kjerne(d.Resten);
        bool bareMotet = sok.Length > 0 && sok.All(o => o is "motet" or "mote" || o == Norsk.Foldet("møtet") || o == Norsk.Foldet("møte"));
        if (d.Dag == null && (sok.Length == 0 || bareMotet) && valgt != null) return new(valgt, 1, null);
        if (d.Dag == null && sok.Length == 0) return new(null, 0, null);
        if (d.Dag is { } dag && m.ErInnlogget) await m.Lager.HentRundtAsync(dag);
        var aktuelle = d.Dag is { } dd
            ? Enumerable.Range(0, d.Visning switch { Visning.Uke => 7, Visning.Maaned => 31, _ => 1 })
                .SelectMany(n => m.Lager.Hendelser(Tid.LeggTilDager(d.Visning == Visning.Uke ? Tid.Mandag(dd) : dd, n))).DistinctBy(h => h.Id).ToList()
            : m.Lager.AlleHendelser.Where(h => h.Slutt > m.Naa() && m.Lager.ErSynlig(h)).ToList();
        var treff = aktuelle.Where(h => Passer(h, sok)).ToList();
        // «møtet i morgen» kan hete noe annet enn møte
        if (treff.Count == 0 && bareMotet) treff = aktuelle.Where(h => !h.HeleDagen).ToList();
        if (treff.Count > 1 && d.Tid is { } kl && treff.Where(h => h.Start == kl).ToList() is { Count: > 0 } samme) treff = samme;
        return new(treff.Count == 1 ? treff[0] : null, treff.Count, d.Dag);
    }

    /// <summary>Søketeksten: «tannlegen» gir ingen treff når hendelsen heter «Tannlege».</summary>
    public string Soketekst(string t)
    {
        string raa = string.Join(' ', t.Split(' ', StringSplitOptions.RemoveEmptyEntries).Where(o => !Foldetfyll.Contains(Norsk.Foldet(o.Trim('.', ',', '?', '!'))))).Trim('.', ',', '?', '!', ' ');
        if (raa == "" || m.Lager.LokaleTreff(raa).Count > 0) return raa;
        return Regex.Match(raa, "(?:en|et)$") is { Success: true } && m.Lager.LokaleTreff(raa[..^1]).Count > 0 ? raa[..^1]
            : Regex.Match(raa, "(?:en|et)$") is { Success: true } && m.Lager.LokaleTreff(raa[..^2]).Count > 0 ? raa[..^2] : raa;
    }
}
