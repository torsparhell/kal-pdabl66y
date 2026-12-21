using MailKit.Search;

namespace Brev.Core;

/// <summary>
/// Et søk slik Tor skriver det (som MailSearchQuery på iPhone/Mac): vanlige ord, "eksakt frase",
/// fra:navn, til:navn og emne:ord. Verdier med mellomrom står i anførselstegn: fra:"Ola Nordmann".
/// Alle delene må treffe.
/// </summary>
public sealed class Sokesporsmal
{
    public List<string> Ord { get; } = new();
    public List<string> Fraser { get; } = new();
    public List<string> Fra { get; } = new();
    public List<string> Til { get; } = new();
    public List<string> Emne { get; } = new();

    public Sokesporsmal(string? tekst)
    {
        var rest = (tekst ?? "").AsSpan();
        while (true)
        {
            rest = rest.TrimStart();
            if (rest.Length == 0) break;

            string? op = null;
            var mellomrom = IndexOfWhitespace(rest);
            var kolon = rest.IndexOf(':');
            if (kolon > 0 && kolon < mellomrom)
            {
                var nokkel = rest[..kolon].ToString().ToLowerInvariant();
                if (nokkel is "fra" or "from" or "til" or "to" or "emne" or "subject")
                {
                    op = nokkel;
                    rest = rest[(kolon + 1)..];
                }
            }

            string verdi;
            var sitert = false;
            if (rest.Length > 0 && (rest[0] == '"' || rest[0] == '“' || rest[0] == '«'))
            {
                var slutt = rest[0] == '«' ? '»' : rest[0] == '“' ? '”' : '"';
                var inni = rest[1..];
                var ende = inni.IndexOfAny(slutt, '"');
                if (ende >= 0)
                {
                    verdi = inni[..ende].ToString();
                    rest = inni[(ende + 1)..];
                }
                else
                {
                    verdi = inni.ToString();
                    rest = ReadOnlySpan<char>.Empty;
                }
                sitert = true;
            }
            else
            {
                var ende = IndexOfWhitespace(rest);
                verdi = rest[..ende].ToString();
                rest = rest[ende..];
            }

            verdi = verdi.Trim();
            if (verdi.Length == 0) continue;
            switch (op)
            {
                case "fra" or "from": Fra.Add(verdi); break;
                case "til" or "to": Til.Add(verdi); break;
                case "emne" or "subject": Emne.Add(verdi); break;
                default:
                    if (sitert) Fraser.Add(verdi); else Ord.Add(verdi);
                    break;
            }
        }
    }

    private static int IndexOfWhitespace(ReadOnlySpan<char> s)
    {
        for (var i = 0; i < s.Length; i++)
        {
            if (char.IsWhiteSpace(s[i])) return i;
        }
        return s.Length;
    }

    public bool ErTomt => Ord.Count == 0 && Fraser.Count == 0 && Fra.Count == 0 && Til.Count == 0 && Emne.Count == 0;

    /// <summary>Alle søkeverdiene med små bokstaver (til grovsøket i det lokale lageret).</summary>
    public IEnumerable<string> AlleVerdier() =>
        Ord.Concat(Fraser).Concat(Fra).Concat(Til).Concat(Emne).Select(v => v.ToLowerInvariant());

    /// <summary>
    /// Treffer søket denne e-posten? <paramref name="tekst"/> er teksten i e-posten med små bokstaver
    /// (fra det lokale lageret), eller null når bare hodet er kjent.
    /// </summary>
    public bool Passer(MessageSummary m, string? tekst = null)
    {
        var avsender = (m.FromName + " " + m.FromAddress).ToLowerInvariant();
        var mottakere = string.Join(" ", m.To.Concat(m.Cc).Select(a => a.Name + " " + a.Address)).ToLowerInvariant();
        var emne = (m.Subject + " " + m.RawSubject).ToLowerInvariant();
        foreach (var f in Fra)
        {
            if (!avsender.Contains(f.ToLowerInvariant(), StringComparison.Ordinal)) return false;
        }
        foreach (var t in Til)
        {
            if (!mottakere.Contains(t.ToLowerInvariant(), StringComparison.Ordinal)) return false;
        }
        foreach (var e in Emne)
        {
            if (!emne.Contains(e.ToLowerInvariant(), StringComparison.Ordinal)) return false;
        }
        if (Ord.Count + Fraser.Count == 0) return true;
        var alt = emne + " " + avsender + " " + mottakere + " " + m.Preview.ToLowerInvariant();
        foreach (var o in Ord.Concat(Fraser))
        {
            var ord = o.ToLowerInvariant();
            if (!alt.Contains(ord, StringComparison.Ordinal) && !(tekst?.Contains(ord, StringComparison.Ordinal) ?? false)) return false;
        }
        return true;
    }

    /// <summary>Søket slik IMAP-serveren forstår det (TEXT leter i både hodet og innholdet).</summary>
    public SearchQuery TilImap()
    {
        SearchQuery? q = null;
        void Og(SearchQuery del) => q = q == null ? del : q.And(del);
        foreach (var f in Fra) Og(SearchQuery.FromContains(f));
        foreach (var t in Til) Og(SearchQuery.ToContains(t));
        foreach (var e in Emne) Og(SearchQuery.SubjectContains(e));
        foreach (var o in Ord.Concat(Fraser)) Og(SearchQuery.MessageContains(o));
        return q ?? SearchQuery.All;
    }
}
