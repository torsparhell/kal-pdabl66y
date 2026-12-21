namespace Brev.Core;

/// <summary>Avmeldingslenkene i hodet på en e-post (List-Unsubscribe), som «Meld av» i Brev på iPhone og Mac bruker.</summary>
/// <param name="EttTrykk">Avsenderen tar imot avmelding med ett trykk (RFC 8058, List-Unsubscribe-Post).</param>
public sealed record AvmeldLenker(IReadOnlyList<Uri> Https, IReadOnlyList<Uri> Mailto, bool EttTrykk)
{
    public static readonly AvmeldLenker Ingen = new(Array.Empty<Uri>(), Array.Empty<Uri>(), false);

    /// <summary>E-posten har en avmelding («Meld av» vises).</summary>
    public bool Finnes => Https.Count > 0 || Mailto.Count > 0;
}

public static class Avmelding
{
    /// <summary>Leser «List-Unsubscribe» (lenker i vinkelparenteser, skilt med komma) og «List-Unsubscribe-Post».</summary>
    public static AvmeldLenker Les(string? listUnsubscribe, string? listUnsubscribePost)
    {
        if (string.IsNullOrWhiteSpace(listUnsubscribe)) return AvmeldLenker.Ingen;
        var https = new List<Uri>();
        var mailto = new List<Uri>();
        foreach (var del in listUnsubscribe.Split(','))
        {
            var verdi = del.Trim(' ', '<', '>', '\t', '\r', '\n');
            if (verdi.Length == 0 || !Uri.TryCreate(verdi, UriKind.Absolute, out var uri)) continue;
            if (uri.Scheme == Uri.UriSchemeHttps || uri.Scheme == Uri.UriSchemeHttp) https.Add(uri);
            else if (uri.Scheme == Uri.UriSchemeMailto) mailto.Add(uri);
        }
        bool ettTrykk = (listUnsubscribePost ?? "").Contains("one-click", StringComparison.OrdinalIgnoreCase);
        return https.Count == 0 && mailto.Count == 0 ? AvmeldLenker.Ingen : new AvmeldLenker(https, mailto, ettTrykk);
    }

    /// <summary>Adressen i en mailto-lenke, eller null når den ikke er en e-postadresse.</summary>
    public static string? Mottaker(Uri mailto)
    {
        var tekst = mailto.OriginalString;
        int kolon = tekst.IndexOf(':');
        if (kolon < 0) return null;
        tekst = tekst[(kolon + 1)..];
        int spor = tekst.IndexOf('?');
        if (spor >= 0) tekst = tekst[..spor];
        tekst = Uri.UnescapeDataString(tekst).Trim();
        return tekst.Contains('@') && !tekst.Any(char.IsWhiteSpace) && !tekst.Contains(',') ? tekst : null;
    }

    /// <summary>Emnet avsenderen ber om i mailto-lenka (subject=…), ellers «unsubscribe».</summary>
    public static string Emne(Uri mailto)
    {
        var tekst = mailto.OriginalString;
        int spor = tekst.IndexOf('?');
        if (spor >= 0)
        {
            foreach (var par in tekst[(spor + 1)..].Split('&'))
            {
                int er = par.IndexOf('=');
                if (er > 0 && string.Equals(par[..er], "subject", StringComparison.OrdinalIgnoreCase))
                {
                    var emne = Uri.UnescapeDataString(par[(er + 1)..].Replace('+', ' ')).Trim();
                    if (emne.Length > 0) return emne;
                }
            }
        }
        return "unsubscribe";
    }
}
