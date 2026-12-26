using System.Net;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Google lagrer ofte notatet som HTML. Her blir det lesbar tekst, og lenkene plukkes ut én gang hver.</summary>
public static partial class Notattekst
{
    [GeneratedRegex(@"<[a-zA-Z/][^>]*>")] private static partial Regex NoeTagg();
    [GeneratedRegex(@"(?is)<(style|script)[^>]*>.*?</\1>")] private static partial Regex Stil();
    [GeneratedRegex(@"(?i)<br\s*/?>|</p>|</div>|</li>|</tr>")] private static partial Regex Linjeskift();
    [GeneratedRegex(@"<[^>]+>")] private static partial Regex Tagger();
    [GeneratedRegex(@"[ \t]+\n")] private static partial Regex Hale();
    [GeneratedRegex(@"\n{3,}")] private static partial Regex Tomme();
    [GeneratedRegex(@"(?i)</?(br|p|div|a|ul|ol|li|b|i|u|span|strong|em|html|body|table|tr|td|h[1-6])(\s[^>]*)?/?>|&(amp|nbsp|lt|gt|quot|#39);")] private static partial Regex Html();
    [GeneratedRegex(@"(?is)<a\s[^>]*?href\s*=\s*[""']([^""']+)[""'][^>]*>(.*?)</a>")] private static partial Regex Lenketagg();
    [GeneratedRegex(@"(?i)href\s*=\s*[""']([^""']+)[""']")] private static partial Regex Href();
    [GeneratedRegex(@"(?i)^(https?://|mailto:)?(www\.)?")] private static partial Regex Forstavelse();
    [GeneratedRegex(@"(?i)(?<![\p{L}\d@./-])(?:(?<epost>[a-z0-9._%+-]+@[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,})|(?<url>https?://[^\s<>""]+|www\.[^\s<>""]+|(?:[a-z0-9-]+\.)+(?:no|com|org|net|eu|se|dk|io|info)(?:/[^\s<>""]*)?(?![\p{L}\d@.-]*[\p{L}\d@])))")]
    private static partial Regex Adresser();

    /// <summary>Linjeskift for br og p, uten tagger, og vanlige tegn i stedet for &amp;amp; osv.</summary>
    public static string Lesbar(string notat)
    {
        if (!NoeTagg().IsMatch(notat) && !notat.Contains('&')) return notat;
        string t = Stil().Replace(notat.Replace("\r\n", "\n"), "");
        t = Linjeskift().Replace(t, "\n");
        t = Tagger().Replace(t, "");
        t = WebUtility.HtmlDecode(t).Replace('\u00a0', ' ');
        return Tomme().Replace(Hale().Replace(t, "\n"), "\n\n").Trim();
    }

    /// <summary>
    /// Teksten i notatfeltet når en hendelse redigeres. Adressen bak en lenke står i parentes, så den ikke forsvinner om
    /// teksten endres. Vanlig tekst røres ikke.
    /// </summary>
    public static string Redigerbar(string notat)
    {
        if (!Html().IsMatch(notat)) return notat;
        static string Kjerne(string s) => Forstavelse().Replace(s.ToLowerInvariant(), "").TrimEnd('/');
        return Lesbar(Lenketagg().Replace(notat, m =>
        {
            string adresse = m.Groups[1].Value, tekst = Tagger().Replace(m.Groups[2].Value, "");
            return tekst == "" ? adresse : Kjerne(tekst) == Kjerne(adresse) ? tekst : $"{tekst} ({adresse})";
        }));
    }

    /// <summary>Det som lagres når feltet viser <see cref="Redigerbar"/>: er teksten urørt, beholdes originalen med HTML.</summary>
    public static string FraFeltet(string skrevet, string original) => skrevet == Redigerbar(original) ? original : skrevet;

    /// <summary>Lenke andre kan ha laget (vedlegg, videomøte): bare https, så en invitasjon ikke kan starte andre programmer.</summary>
    public static Uri? Trygg(string tekst) =>
        Uri.TryCreate(tekst.Trim(), UriKind.Absolute, out var u) && u.Scheme == "https" && u.Host.Length > 0 ? u : null;

    /// <summary>En bit av teksten, med lenke når den er klikkbar.</summary>
    public readonly record struct Bit(string Tekst, string? Lenke);

    /// <summary>Teksten delt i vanlige og klikkbare biter (http, https og mailto).</summary>
    public static List<Bit> Biter(string tekst)
    {
        var ut = new List<Bit>();
        int fra = 0;
        foreach (Match m in Adresser().Matches(tekst))
        {
            string t = m.Value.TrimEnd('.', ',', ';', ':', '!', '?', '»', '\'');
            if (t.EndsWith(')') && !t.Contains('(')) t = t.TrimEnd(')');
            if (t.Length == 0) continue;
            string lenke = m.Groups["epost"].Success ? "mailto:" + t : t.StartsWith("http", StringComparison.OrdinalIgnoreCase) && t.Contains("://") ? t : "http://" + t;
            if (!Uri.TryCreate(lenke, UriKind.Absolute, out _)) continue;
            if (m.Index > fra) ut.Add(new(tekst[fra..m.Index], null));
            ut.Add(new(t, lenke));
            fra = m.Index + t.Length;
        }
        if (fra < tekst.Length) ut.Add(new(tekst[fra..], null));
        return ut;
    }

    /// <summary>Nettadressene i notatet, høyst seks. Samme side teller én gang, også som «www.x.no» og «http://x.no/».</summary>
    public static List<Uri> Lenker(string notat, int maks = 6)
    {
        var kandidater = Href().Matches(notat).Select(m => m.Groups[1].Value.Replace("&amp;", "&"))
            .Concat(Biter(Lesbar(notat)).Where(b => b.Lenke != null).Select(b => b.Lenke!));
        var sett = new HashSet<string>();
        var ut = new List<Uri>();
        foreach (string k in kandidater)
        {
            if (!Uri.TryCreate(k, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https")) continue;
            string vert = u.Host.ToLowerInvariant();
            if (vert.StartsWith("www.")) vert = vert[4..];
            if (!sett.Add(vert + Uri.UnescapeDataString(u.AbsolutePath).TrimEnd('/') + u.Query)) continue;
            ut.Add(u);
            if (ut.Count == maks) break;
        }
        return ut;
    }
}
