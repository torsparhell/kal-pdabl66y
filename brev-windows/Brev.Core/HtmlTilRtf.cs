using System.Globalization;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;

namespace Brev.Core;

/// <summary>Et bilde i teksten til skrivefeltet: selve fila og størrelsen det vises med (punkter).</summary>
public sealed record RtfBilde(byte[] Data, string Type, int Bredde, int Hoyde);

/// <summary>
/// Gjør HTML-en i en kladd fra serveren om til RTF, som er det skrivefeltet på Windows kan lese. Tar vare på det
/// skrivefeltet selv kan lage: fet, kursiv, understrek, lenker, lister, avsnitt og bilder (PNG og JPEG). Farger,
/// skrifter og tabeller blir vanlig tekst. Teksten er hvit, for skrivefeltet er alltid mørkt.
/// </summary>
public static class HtmlTilRtf
{
    private static readonly Regex Biter = new(@"<!--.*?-->|<!\[.*?\]>|<!?/?[a-zA-Z][^<>""']*(?:""[^""]*""[^<>""']*|'[^']*'[^<>""']*)*>|<!?/?[a-zA-Z][^<>]*>|[^<]+|<",
        RegexOptions.Singleline | RegexOptions.CultureInvariant, TimeSpan.FromSeconds(5));
    private static readonly Regex Navn = new(@"^</?([a-zA-Z][a-zA-Z0-9]*)", RegexOptions.CultureInvariant);
    private static readonly HashSet<string> Blokker = new(StringComparer.Ordinal)
    {
        "p", "div", "tr", "table", "tbody", "thead", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "ul", "ol", "li",
        "section", "article", "header", "footer", "center", "pre", "address", "hr", "body", "html", "dl", "dt", "dd",
    };
    private static readonly HashSet<string> Skjult = new(StringComparer.Ordinal) { "style", "script", "head", "title" };

    /// <summary>
    /// RTF-en, eller null når HTML-en ikke har noe innhold. Bildene slås opp på Content-ID; et bilde som ikke finnes
    /// der, hoppes over.
    /// </summary>
    public static string? Lag(string? html, IReadOnlyDictionary<string, RtfBilde>? bilder = null)
    {
        if (string.IsNullOrWhiteSpace(html)) return null;
        var s = new Skriver(bilder ?? new Dictionary<string, RtfBilde>());
        string? hopp = null;
        foreach (Match m in Biter.Matches(html))
        {
            var bit = m.Value;
            if (bit.Length > 1 && bit[0] == '<')
            {
                var navnet = Navn.Match(bit);
                if (!navnet.Success) continue; // kommentar, doctype
                var tag = navnet.Groups[1].Value.ToLowerInvariant();
                var slutt = bit[1] == '/';
                if (hopp != null)
                {
                    if (slutt && tag == hopp) hopp = null;
                    continue;
                }
                if (Skjult.Contains(tag))
                {
                    if (!slutt && !bit.EndsWith("/>", StringComparison.Ordinal)) hopp = tag;
                    continue;
                }
                if (slutt) s.Lukk(tag); else s.Apne(tag, bit);
            }
            else if (hopp == null)
            {
                s.Tekst(WebUtility.HtmlDecode(bit));
            }
        }
        return s.Ferdig();
    }

    /// <summary>Bredden HTML-en oppgir for bildet med denne Content-ID-en (width="…"), eller null.</summary>
    public static int? OppgittBredde(string html, string cid)
    {
        foreach (Match m in Regex.Matches(html ?? "", "<img\\b[^<>]*>", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
        {
            if (m.Value.Contains("cid:" + cid, StringComparison.Ordinal)
                && int.TryParse((Attributt(m.Value, "width") ?? "").Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out var b) && b > 0)
                return b;
        }
        return null;
    }

    /// <summary>Verdien av et attributt i en tagg, eller null.</summary>
    private static string? Attributt(string tagg, string navn)
    {
        var m = Regex.Match(tagg, @"\s" + navn + @"\s*=\s*(?:""([^""]*)""|'([^']*)'|([^\s>]+))", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        if (!m.Success) return null;
        return WebUtility.HtmlDecode(m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Success ? m.Groups[2].Value : m.Groups[3].Value);
    }

    private sealed class Skriver
    {
        private sealed record Tagg(string Navn, bool Fet, bool Kursiv, bool Strek, string? Lenke);

        private readonly IReadOnlyDictionary<string, RtfBilde> _bilder;
        private readonly StringBuilder _ut = new();
        private readonly StringBuilder _avsnitt = new();
        private readonly List<Tagg> _apne = new();
        private readonly List<string> _lister = new();
        private int _sitat, _pre, _antall;
        private bool _iPunkt, _luftFoer, _mellomrom, _linjeskiftSist, _harNoe;

        public Skriver(IReadOnlyDictionary<string, RtfBilde> bilder) { _bilder = bilder; }

        public void Apne(string tag, string tagg)
        {
            switch (tag)
            {
                case "br":
                    _avsnitt.Append("\\line ");
                    _linjeskiftSist = true;
                    _mellomrom = false;
                    return;
                case "img":
                    Bilde(tagg);
                    return;
                case "hr":
                    Avslutt();
                    return;
                case "td" or "th":
                    _mellomrom = true;
                    return;
                case "meta" or "link" or "input" or "col" or "wbr" or "base":
                    return;
            }
            if (Blokker.Contains(tag)) Avslutt();
            if (tag is "ul" or "ol") _lister.Add(tag);
            if (tag == "li") _iPunkt = true;
            if (tag == "blockquote") _sitat++;
            if (tag == "pre") _pre++;
            if (tag == "p" && _harNoe && !_iPunkt) _luftFoer = true;
            if (tagg.EndsWith("/>", StringComparison.Ordinal) && !Blokker.Contains(tag)) return;

            var over = _apne.Count > 0 ? _apne[^1] : new Tagg("", false, false, false, null);
            var stil = (Attributt(tagg, "style") ?? "").Replace(" ", "").ToLowerInvariant();
            var fet = over.Fet || tag is "b" or "strong" or "h1" or "h2" or "h3" or "h4" or "h5" or "h6" or "th";
            if (stil.Contains("font-weight:bold") || Regex.IsMatch(stil, "font-weight:[6-9]00")) fet = true;
            else if (stil.Contains("font-weight:normal") || stil.Contains("font-weight:400")) fet = false;
            var kursiv = over.Kursiv || tag is "i" or "em" || stil.Contains("font-style:italic");
            var strek = over.Strek || tag is "u" or "ins" || (tag != "a" && stil.Contains("text-decoration:underline"));
            var lenke = over.Lenke;
            if (tag == "a")
            {
                var href = (Attributt(tagg, "href") ?? "").Trim();
                if (href.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || href.StartsWith("https://", StringComparison.OrdinalIgnoreCase)
                    || href.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase))
                    lenke = href;
            }
            _apne.Add(new Tagg(tag, fet, kursiv, strek, lenke));
        }

        public void Lukk(string tag)
        {
            if (tag == "br") { Apne("br", "<br>"); return; }
            var i = _apne.FindLastIndex(t => t.Navn == tag);
            if (Blokker.Contains(tag)) Avslutt();
            if (i < 0) return; // en sluttagg uten start
            _apne.RemoveRange(i, _apne.Count - i);
            if (tag is "ul" or "ol" && _lister.Count > 0) _lister.RemoveAt(_lister.Count - 1);
            if (tag is "ul" or "ol" or "li") _iPunkt = false;
            if (tag == "blockquote" && _sitat > 0) _sitat--;
            if (tag == "pre" && _pre > 0) _pre--;
            if (tag == "p" && _harNoe && !_iPunkt) _luftFoer = true;
        }

        public void Tekst(string tekst)
        {
            if (_pre > 0)
            {
                var linjer = tekst.ReplaceLineEndings("\n").Split('\n');
                for (var i = 0; i < linjer.Length; i++)
                {
                    if (i > 0) { _avsnitt.Append("\\line "); _linjeskiftSist = true; }
                    if (linjer[i].Length > 0) Bit(linjer[i]);
                }
                return;
            }
            var ren = new StringBuilder(tekst.Length);
            foreach (var c in tekst)
            {
                if (c is ' ' or '\t' or '\r' or '\n' or '\f') { _mellomrom = true; continue; }
                if (c is '\u200B' or '\uFEFF') continue;
                // Mellomrom først på en linje vises ikke i HTML
                if (_mellomrom && ren.Length > 0) ren.Append(' ');
                else if (_mellomrom && _avsnitt.Length > 0 && !_linjeskiftSist) _avsnitt.Append(' '); // utenfor lenken eller det fete
                _mellomrom = false;
                ren.Append(c);
            }
            if (ren.Length > 0) Bit(ren.ToString());
        }

        private void Bit(string tekst)
        {
            var f = _apne.Count > 0 ? _apne[^1] : new Tagg("", false, false, false, null);
            var kode = (f.Fet ? "\\b" : "") + (f.Kursiv ? "\\i" : "") + (f.Strek ? "\\ul" : "");
            var kjerne = "{" + kode + (kode.Length > 0 ? " " : "") + Kod(tekst) + "}";
            if (f.Lenke != null && tekst.Trim().Length > 0)
            {
                kjerne = "{\\field{\\*\\fldinst{HYPERLINK \"" + Kod(f.Lenke.Replace("\"", "%22")) + "\"}}{\\fldrslt" + kjerne + "}}";
            }
            _avsnitt.Append(kjerne);
            _linjeskiftSist = false;
        }

        private void Bilde(string tagg)
        {
            var src = (Attributt(tagg, "src") ?? "").Trim();
            if (!src.StartsWith("cid:", StringComparison.OrdinalIgnoreCase)) return;
            var id = src[4..].Trim('<', '>');
            if (!_bilder.TryGetValue(id, out var b) && !_bilder.TryGetValue(WebUtility.UrlDecode(id), out b)) return;
            var type = b.Type.ToLowerInvariant() switch { "image/png" => "\\pngblip", "image/jpeg" or "image/jpg" => "\\jpegblip", _ => null };
            if (type == null || b.Data.Length == 0) return;
            // 15 twips per punkt, som skrivefeltet selv lagrer det (se RikTekst.BilderIDokumentet)
            _avsnitt.Append("{\\pict").Append(type)
                .Append("\\picw").Append((b.Bredde * 2646 + 50) / 100).Append("\\pich").Append((b.Hoyde * 2646 + 50) / 100)
                .Append("\\picwgoal").Append(b.Bredde * 15).Append("\\pichgoal").Append(b.Hoyde * 15).Append(' ')
                .Append(Convert.ToHexString(b.Data).ToLowerInvariant()).Append('}');
            _mellomrom = false;
            _linjeskiftSist = false;
        }

        /// <summary>Avslutter avsnittet som er i gang (ingenting når det er tomt).</summary>
        private void Avslutt()
        {
            _mellomrom = false;
            if (_avsnitt.Length == 0) return;
            var innhold = _avsnitt.ToString();
            _avsnitt.Clear();
            // Det siste linjeskiftet i en blokk gir ingen egen linje i HTML; «<div><br></div>» er én tom linje
            if (_linjeskiftSist && innhold.EndsWith("\\line ", StringComparison.Ordinal)) innhold = innhold[..^6];
            _linjeskiftSist = false;
            if (_luftFoer && _antall > 0) _ut.Append("\\pard\\par\n");
            _luftFoer = false;
            _ut.Append("\\pard");
            var innrykk = _sitat * 360;
            if (_iPunkt && _lister.Count > 0)
            {
                _ut.Append(_lister[^1] == "ol"
                    ? "{\\*\\pn\\pnlvlbody\\pnf0\\pnindent0\\pnstart1\\pndec{\\pntxta.}}"
                    : "{\\*\\pn\\pnlvlblt\\pnf1\\pnindent0{\\pntxtb\\'B7}}");
                _ut.Append("\\fi-360\\li").Append(innrykk + 360 * (_lister.Count + 1));
            }
            else if (innrykk > 0)
            {
                _ut.Append("\\li").Append(innrykk);
            }
            _ut.Append(' ').Append(innhold).Append("\\par\n");
            _antall++;
            _harNoe = true;
        }

        public string? Ferdig()
        {
            Avslutt();
            if (_antall == 0) return null;
            // Det siste avsnittet lukkes av selve dokumentet
            var kropp = _ut.ToString().TrimEnd('\n');
            if (kropp.EndsWith("\\par", StringComparison.Ordinal)) kropp = kropp[..^4];
            return "{\\rtf1\\ansi\\ansicpg1252\\deff0{\\fonttbl{\\f0\\fnil Segoe UI;}{\\f1\\fnil\\fcharset2 Symbol;}}{\\colortbl;\\red255\\green255\\blue255;}\\uc1\\f0\\fs21\\cf1 " + kropp + "}";
        }

        private static string Kod(string tekst)
        {
            var ut = new StringBuilder(tekst.Length + 16);
            foreach (var c in tekst)
            {
                if (c is '\\' or '{' or '}') ut.Append('\\').Append(c);
                else if (c == '\t') ut.Append("\\tab ");
                else if (c < ' ') continue;
                else if (c < 128) ut.Append(c);
                else ut.Append("\\u").Append(((short)c).ToString(CultureInfo.InvariantCulture)).Append('?');
            }
            return ut.ToString();
        }
    }
}

/// <summary>Leser bredde og høyde fra en PNG- eller JPEG-fil.</summary>
public static class Bildemaal
{
    public static (int Bredde, int Hoyde)? Les(byte[]? d)
    {
        if (d == null || d.Length < 24) return null;
        if (d[0] == 0x89 && d[1] == 'P' && d[2] == 'N' && d[3] == 'G')
        {
            return Gyldig(d[16] << 24 | d[17] << 16 | d[18] << 8 | d[19], d[20] << 24 | d[21] << 16 | d[22] << 8 | d[23]);
        }
        if (d[0] != 0xFF || d[1] != 0xD8) return null;
        var i = 2;
        while (i + 9 < d.Length)
        {
            if (d[i] != 0xFF) return null;
            var merke = d[i + 1];
            if (merke == 0xFF) { i++; continue; }
            if (merke is >= 0xC0 and <= 0xCF and not 0xC4 and not 0xC8 and not 0xCC)
                return Gyldig(d[i + 7] << 8 | d[i + 8], d[i + 5] << 8 | d[i + 6]);
            i += 2 + (d[i + 2] << 8 | d[i + 3]);
        }
        return null;
    }

    private static (int, int)? Gyldig(int b, int h) => b > 0 && h > 0 ? (b, h) : null;
}
