using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Brev.Core;

/// <summary>
/// Gjør teksten under emnet i lista (forhåndsvisningen) ren: ingen markdown, lenker, HTML-rester eller
/// usynlige fylltegn. Samme regler som brev-ios (MailStore.renForhandsvisning og HTMLText.rensTegn),
/// så iPhone, Mac og Windows viser det samme (Tor 13.12.2026: Windows viste «![logo](https://…)»).
/// </summary>
public static class Forhandsvisning
{
    /// <summary>Hvor mye som tas vare på. Lista viser én linje, så resten er bortkastet.</summary>
    public const int MaksLengde = 160;

    private static readonly TimeSpan Tidsgrense = TimeSpan.FromMilliseconds(200);

    private static Regex R(string m, RegexOptions ekstra = RegexOptions.None) =>
        new(m, RegexOptions.CultureInvariant | RegexOptions.Compiled | ekstra, Tidsgrense);

    private static readonly Regex Entitet = R(@"&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z]{2,8});");
    private static readonly Regex Usynlige = R("[­͏؜ᅟᅠ឴឵᠎​-‏‪-‮⁠-⁯ㅤ﻿ﾠ]");
    private static readonly Regex RareMellomrom = R("[  -   　]");

    // HTML (når tekstdelen mangler og serveren ga HTML)
    private static readonly Regex[] HtmlBlokker =
    {
        R(@"<style\b[^>]*>.*?(</style\s*>|$)", RegexOptions.IgnoreCase | RegexOptions.Singleline),
        R(@"<script\b[^>]*>.*?(</script\s*>|$)", RegexOptions.IgnoreCase | RegexOptions.Singleline),
        R(@"<head\b[^>]*>.*?(</head\s*>|$)", RegexOptions.IgnoreCase | RegexOptions.Singleline),
        R(@"<!--.*?(-->|$)", RegexOptions.Singleline),
    };
    private static readonly Regex HtmlLinjeskift = R(@"<br\s*/?>|</p>|</div>|</tr>|</li>|</h[1-6]>", RegexOptions.IgnoreCase);
    private static readonly Regex HtmlTagg = R(@"<[^>]*>");
    private static readonly Regex LignerHtml = R(@"</?[a-zA-Z][a-zA-Z0-9]*(\s[^<>]{0,500})?/?>|<!--");
    private static readonly Regex HalvTagg = R(@"<[a-zA-Z/!][^>]*$");

    // CSS som har sneket seg med (stilark som ble kuttet av før </style>)
    private static readonly Regex CssRegel = R(@"[^{}\n]{0,300}\{[^{}]{0,2000}\}");
    private static readonly Regex CssAt = R(@"@(media|import|font-face|charset)[^{;]*[;{]", RegexOptions.IgnoreCase);

    // Markdown – lenka kan ha mellomrom eller linjeskift inni seg, og kan være kuttet av før «)»
    private static readonly Regex MdBilde = R(@"!\[[^\]]{0,200}\]\([^)]{0,600}(\)|$)");
    private static readonly Regex MdBildeUtenLenke = R(@"!\[[^\]]{0,200}\]");
    private static readonly Regex MdLenke = R(@"\[([^\]]{1,200})\]\([^)]{0,600}(\)|$)");

    private static readonly Regex[] Bort =
    {
        // HTML-attributter i tekstdelen (som MailStore.renForhandsvisning på iPhone, 15.12.2026: Make viste «( href=" )»)
        R(@"\b(href|src)\s*=\s*(""[^""\s]{0,600}""|'[^'\s]{0,600}'|[^\s)>]+)?", RegexOptions.IgnoreCase),
        R(@"\|"),                                              // tabellstreker
        R(@"(^|\s)[-=_*~]{3,}(?=\s|$)"),                      // --- skillelinjer
        R(@"(^|\s)#{1,6}(?=\s|$)"),                           // # overskrifter
        R(@"\*\*|__"),                                         // fet skrift
        R(@"(^|\n)[ \t]*(>[ \t]*)+"),                          // > sitat først på linja
        R(@"<[a-zA-Z][a-zA-Z0-9+.-]*:[^>\s]*>?", RegexOptions.IgnoreCase), // <https://…>, <mailto:…>
        R(@"\[(image|cid|bilde)[^\]]*\]", RegexOptions.IgnoreCase),        // [image: Logo]
        R(@"\b(https?|mailto|ftp):[^\s<>()\[\]]*", RegexOptions.IgnoreCase), // nakne lenker
        R(@"\bwww\.[^\s<>()\[\]]{2,}", RegexOptions.IgnoreCase),          // www.… uten https
        R(@"\(\s*\)"), R(@"\[\s*\]"),                          // tomme parenteser som ble igjen
    };

    // Nyhetsbrev-støy helt først (som Notifications.cleanPreview på iPhone)
    private static readonly Regex[] StoyForst =
    {
        R(@"^har du problemer med å se (denne )?e-?posten\??\s*((vis|se|åpne) (denne e-?posten )?i (nettleseren|nettleser)( din)?\.?)?\s*", RegexOptions.IgnoreCase),
        R(@"^(se|vis|åpne) (denne )?e-?posten i (nettleseren|nettleser)( din)?\.?\s*", RegexOptions.IgnoreCase),
        R(@"^(having trouble viewing this (e-?mail|message)\??|view (this e-?mail )?in (your )?browser\.?)\s*", RegexOptions.IgnoreCase),
    };

    private static readonly Regex Mellomrom = R(@"\s+");

    private static readonly Dictionary<string, string> Navngitte = new(StringComparer.Ordinal)
    {
        ["nbsp"] = " ", ["amp"] = "&", ["lt"] = "<", ["gt"] = ">", ["quot"] = "\"", ["apos"] = "'",
        ["aring"] = "å", ["Aring"] = "Å", ["oslash"] = "ø", ["Oslash"] = "Ø", ["aelig"] = "æ", ["AElig"] = "Æ",
        ["eacute"] = "é", ["egrave"] = "è", ["auml"] = "ä", ["ouml"] = "ö", ["uuml"] = "ü", ["Auml"] = "Ä", ["Ouml"] = "Ö", ["Uuml"] = "Ü",
        ["hellip"] = "…", ["ndash"] = "–", ["mdash"] = "—", ["rsquo"] = "’", ["lsquo"] = "‘", ["rdquo"] = "”", ["ldquo"] = "“", // kutt-ok: dekoder &hellip; i e-postteksten, kutter ikke noe
        ["laquo"] = "«", ["raquo"] = "»", ["bull"] = "•", ["middot"] = "·", ["copy"] = "©", ["reg"] = "®", ["trade"] = "™", ["euro"] = "€",
        ["zwnj"] = "", ["zwj"] = "", ["shy"] = "", ["lrm"] = "", ["rlm"] = "", ["ensp"] = " ", ["emsp"] = " ", ["thinsp"] = " ",
    };

    /// <summary>
    /// Ren forhåndsvisning av en e-post: tekstdelen når den finnes, ellers teksten i HTML-delen.
    /// Gir aldri null og kaster aldri.
    /// </summary>
    public static string Lag(string? tekst, string? html = null)
    {
        var t = !string.IsNullOrWhiteSpace(tekst) ? tekst! : FraHtml(html);
        return Rens(t);
    }

    /// <summary>Rensker teksten (fra tekstdelen eller fra serverens forhåndsvisning) og kutter den til <see cref="MaksLengde"/>.</summary>
    public static string Rens(string? tekst)
    {
        if (string.IsNullOrEmpty(tekst)) return "";
        try
        {
            var t = tekst.Length > 4000 ? tekst[..4000] : tekst;

            // HTML som har kommet med (noen servere gir rå HTML som forhåndsvisning)
            if (t.Contains('<') && LignerHtml.IsMatch(t)) t = FraHtml(t);
            t = RensTegn(t);
            if (t.Contains('{') && t.Contains('}')) t = CssAt.Replace(CssRegel.Replace(t, " "), " ");

            t = MdBilde.Replace(t, " ");
            t = MdBildeUtenLenke.Replace(t, " ");
            t = MdLenke.Replace(t, "$1");
            foreach (var m in Bort) t = m.Replace(t, " ");
            t = Mellomrom.Replace(t, " ").Trim();
            for (var i = 0; i < 2; i++)
                foreach (var m in StoyForst) t = m.Replace(t, "").TrimStart();

            return Kutt(t, MaksLengde);
        }
        catch (RegexMatchTimeoutException)
        {
            // Rart innhold – vis heller ingenting enn rot
            return "";
        }
    }

    /// <summary>Grov HTML → tekst: uten style, script og head, med linjeskift der avsnittene slutter.</summary>
    public static string FraHtml(string? html)
    {
        if (string.IsNullOrEmpty(html)) return "";
        try
        {
            var s = html.Length > 150_000 ? html[..150_000] : html;
            foreach (var m in HtmlBlokker) s = m.Replace(s, " ");
            s = HtmlLinjeskift.Replace(s, "\n");
            s = HtmlTagg.Replace(s, " ");
            s = HalvTagg.Replace(s, " ");
            return RensTegn(s).Trim();
        }
        catch (RegexMatchTimeoutException)
        {
            return "";
        }
    }

    /// <summary>HTML-tegn (også dobbelt kodede som &amp;amp;zwnj;) gjøres om, og usynlige fylltegn fjernes.</summary>
    public static string RensTegn(string tekst)
    {
        var s = tekst;
        for (var runde = 0; runde < 2 && s.Contains('&'); runde++)
        {
            s = Entitet.Replace(s, m =>
            {
                var navn = m.Groups[1].Value;
                if (navn.StartsWith('#'))
                {
                    var tall = navn[1..];
                    var hex = tall.StartsWith('x') || tall.StartsWith('X');
                    if (int.TryParse(hex ? tall[1..] : tall, hex ? NumberStyles.HexNumber : NumberStyles.None, CultureInfo.InvariantCulture, out var kode)
                        && kode is > 0 and <= 0x10FFFF and not (>= 0xD800 and <= 0xDFFF))
                        return char.ConvertFromUtf32(kode);
                    return " ";
                }
                return Navngitte.TryGetValue(navn, out var v) || Navngitte.TryGetValue(navn.ToLowerInvariant(), out v) ? v : m.Value;
            });
        }
        s = Usynlige.Replace(s, "");
        return RareMellomrom.Replace(s, " ");
    }

    /// <summary>Kutter ved et ordskille (uten «…» – lista kutter selv som i Mail).</summary>
    private static string Kutt(string t, int maks)
    {
        if (t.Length <= maks) return t;
        var kutt = t.LastIndexOf(' ', maks);
        if (kutt < maks / 2) kutt = maks;
        if (char.IsHighSurrogate(t[kutt - 1])) kutt--;
        return t[..kutt].TrimEnd();
    }
}
