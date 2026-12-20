namespace Brev.Core;

/// <summary>Svaret i et svar på en møteinvitasjon.</summary>
public enum Moteinnsvar
{
    Ja,
    Kanskje,
    Nei,
}

/// <summary>
/// Svar på møteinvitasjoner samlet i én rad (som MailStore.kalenderSvar/svarOppsummering på iPhone/Mac,
/// Tor 16.12.2026): flere svar fra samme person samme dag blir «Kanskje på 6 møter» med møtene i linja under.
/// </summary>
public static class Motesvarrad
{
    private static readonly (string Prefiks, Moteinnsvar Svar)[] Prefikser =
    {
        ("accepted:", Moteinnsvar.Ja), ("godtatt:", Moteinnsvar.Ja), ("akseptert:", Moteinnsvar.Ja),
        ("tentatively accepted:", Moteinnsvar.Kanskje), ("tentative:", Moteinnsvar.Kanskje), ("foreløpig godtatt:", Moteinnsvar.Kanskje),
        ("foreløpig:", Moteinnsvar.Kanskje), ("kanskje:", Moteinnsvar.Kanskje),
        ("declined:", Moteinnsvar.Nei), ("avslått:", Moteinnsvar.Nei), ("avvist:", Moteinnsvar.Nei),
    };

    /// <summary>Svaret og møtetittelen ut fra emnet («Tentative: Styremøte»), ellers null.</summary>
    public static (Moteinnsvar Svar, string Tittel)? Les(string? emne)
    {
        string s = (emne ?? "").Trim();
        string l = s.ToLowerInvariant();
        foreach ((string p, Moteinnsvar svar) in Prefikser)
        {
            if (l.StartsWith(p, StringComparison.Ordinal))
            {
                string tittel = s[p.Length..].Trim();
                return (svar, tittel.Length == 0 ? "møte" : tittel);
            }
        }
        return null;
    }

    /// <summary>Er e-posten et svar på en invitasjon? Emnet, og et vedlegg (invitasjonsfila).</summary>
    public static bool ErSvar(MessageSummary e) => e.HasAttachments && Les(e.RawSubject.Length > 0 ? e.RawSubject : e.Subject) != null;

    /// <summary>Tittel og linje for flere svar fra samme person, eller null når det ikke bare er svar.</summary>
    public static (string Tittel, string Linje)? Oppsummering(IReadOnlyList<MessageSummary> gruppe)
    {
        if (gruppe.Count < 2) return null;
        var svar = gruppe.Select(e => Les(e.RawSubject.Length > 0 ? e.RawSubject : e.Subject)).ToList();
        if (svar.Any(s => s == null)) return null;
        var liste = svar.Select(s => s!.Value).ToList();
        int n = liste.Count;
        var tall = liste.GroupBy(s => s.Svar).ToDictionary(g => g.Key, g => g.Count());
        string tittel;
        if (tall.Count == 1)
        {
            tittel = tall.Keys.First() switch
            {
                Moteinnsvar.Ja => $"Ja til {n} møter",
                Moteinnsvar.Kanskje => $"Kanskje på {n} møter",
                _ => $"Nei til {n} møter",
            };
        }
        else
        {
            var deler = new[] { (Moteinnsvar.Ja, "ja"), (Moteinnsvar.Kanskje, "kanskje"), (Moteinnsvar.Nei, "nei") }
                .Where(d => tall.ContainsKey(d.Item1)).Select(d => $"{tall[d.Item1]} {d.Item2}");
            tittel = $"Svar på {n} møter: " + string.Join(", ", deler);
        }
        var rekkefolge = new List<string>();
        var antall = new Dictionary<string, int>();
        foreach (var s in Enumerable.Reverse(liste))
        {
            if (!antall.ContainsKey(s.Tittel)) rekkefolge.Add(s.Tittel);
            antall[s.Tittel] = antall.GetValueOrDefault(s.Tittel) + 1;
        }
        string linje = string.Join(" · ", rekkefolge.Select(t => antall[t] > 1 ? $"{t} ({antall[t]})" : t));
        return (tittel, linje);
    }
}
