using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Lager siden som vises i leseren (WebView2) av innholdet i en e-post:
    ///  – HTML-e-post vises som den er; ren tekst blir HTML med klikkbare lenker.
    ///  – Bilder i teksten («cid:») byttes med selve bildet, så de vises uten nett.
    ///  – Har e-posten ingen egen bakgrunn, får den mørk bakgrunn og lys tekst (som resten av Brev).
    ///    Har den egen bakgrunn (nyhetsbrev o.l.), snus fargene så den også blir mørk, og bildene snus tilbake
    ///    (som Brev på iPhone og Mac, 16.12.2026 – før ble den vist på hvitt).
    ///  – Skript kjøres aldri (slås også av i WebView2). Bilder fra nett vises, som i Spark.
    /// </summary>
    public static class EpostHtml
    {
        private static readonly Regex Hode = new Regex(@"<head(\s[^>]*)?>", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex Html = new Regex(@"<html(\s[^>]*)?>", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex Kropp = new Regex(@"<body(\s[^>]*)?>", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex Cid = new Regex(@"cid:([^""'\s)>]+)", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex EgenBakgrunn = new Regex(
            @"bgcolor\s*=|background(-color)?\s*:|background\s*=",
            RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex Lenke = new Regex(
            @"\b(https?://[^\s<>""]+[^\s<>"".,;:!?)\]])",
            RegexOptions.IgnoreCase | RegexOptions.Compiled);

        private const string Grunnstil =
            "html,body{margin:0;padding:0}" +
            "body{padding:16px 24px 32px 24px;font-family:'Segoe UI Variable Text','Segoe UI',sans-serif;font-size:14px;" +
            "line-height:1.45;overflow-wrap:anywhere;word-wrap:break-word}" +
            "img{max-width:100%;height:auto}" +
            "pre.brev-tekst{white-space:pre-wrap;font-family:inherit;margin:0}" +
            ".brev-info{font-family:'Segoe UI Variable Text','Segoe UI',sans-serif;font-size:15px;line-height:1.45;" +
            "border-left:3px solid #4a7fd9;padding:6px 0 6px 12px;margin:0 0 16px 0}";

        private const string MorkStil =
            "html{background:#161617;color:#e6e6e8}" +
            "a{color:#6ea2ff}" +
            "blockquote{border-left:3px solid #3a3a3c;margin-left:0;padding-left:12px;color:#b4b4b8}" +
            "hr{border:none;border-top:1px solid #3a3a3c}";

        // Mørk modus også for e-post med egen (lys) bakgrunn (Tor 16.12.2026: «og ikke dark mode»): hele siden snus,
        // så hvitt blir Brevs mørke bakgrunn (#161617), og bildene snus tilbake. Samme metode som Brev på iPhone og Mac
        // (HTMLView.invertLevel): p = 1 − lysheten til bakgrunnen (0,914), kontrast 1/(2p − 1) for bildene.
        private const string LysStil =
            "html{background:#ffffff;color:#1a1a1a;filter:invert(0.914) hue-rotate(180deg)}" +
            "img,video,picture img,[style*=\"background-image\"],[background]{filter:invert(1) contrast(1.208) hue-rotate(180deg)}";

        /// <summary>
        /// Hele HTML-siden som skal vises. Siden blir aldri tom: er e-posten en møteinvitasjon eller et møtesvar,
        /// står en norsk linje om møtet øverst («Kari har godtatt: Styremøte · ons. 3. feb. 2027 kl. 09:00»),
        /// og har den verken tekst eller HTML å vise, står en kort linje om hva den inneholder.
        /// </summary>
        /// <param name="avsender">Navnet på avsenderen, brukt når kalenderdelen ikke sier hvem som svarte.</param>
        public static string Lag(MessageBody innhold, string? avsender = null)
        {
            string info = Kalender.Linje(Kalender.Les(innhold.Calendar), avsender);
            bool harHtml = Lesetekst.HarInnhold(innhold.Html);
            bool harTekst = !string.IsNullOrWhiteSpace(innhold.Text);
            if (info.Length == 0 && !harHtml && !harTekst)
            {
                info = Lesetekst.Tom(innhold);
            }
            string infoHtml = info.Length == 0 ? "" : "<div class=\"brev-info\">" + WebUtility.HtmlEncode(info) + "</div>";

            string html;
            if (harHtml)
            {
                html = ByttInnBilder(innhold.Html!, innhold.InlineImages);
                if (infoHtml.Length > 0)
                {
                    Match kropp = Kropp.Match(html);
                    html = kropp.Success ? html.Insert(kropp.Index + kropp.Length, infoHtml) : infoHtml + html;
                }
            }
            else
            {
                html = infoHtml + (harTekst ? "<pre class=\"brev-tekst\">" + TekstTilHtml(innhold.Text!.Trim('\r', '\n')) + "</pre>" : "");
            }

            bool lys = EgenBakgrunn.IsMatch(html);
            string stil = "<meta charset=\"utf-8\">" +
                "<meta name=\"color-scheme\" content=\"" + (lys ? "light" : "dark") + "\">" +
                "<style>" + Grunnstil + (lys ? LysStil : MorkStil) + "</style>";

            return MedSperrer(MedStil(html, stil));
        }

        /// <summary>
        /// Hva siden får laste: aldri skript, og bilder, skrifter og stilark bare fra nettet eller e-posten selv. En adresse
        /// til en fil eller nettverksmappe (file:, \\server\mappe) er sperret – ellers kunne en e-post få Windows til å
        /// logge på en fremmed maskin. Står aller først (rett etter doctype), så ingenting i e-posten kommer foran.
        /// </summary>
        private const string Sperrer =
            "<meta http-equiv=\"Content-Security-Policy\" content=\"script-src 'none'; object-src 'none'; frame-src 'none'; " +
            "connect-src 'none'; img-src http: https: data:; media-src http: https: data:; font-src http: https: data:; " +
            "style-src 'unsafe-inline' http: https: data:\">";

        private static readonly Regex Doctype = new Regex(@"^\s*<!doctype[^>]*>", RegexOptions.IgnoreCase | RegexOptions.Compiled);

        private static string MedSperrer(string html)
        {
            Match doctype = Doctype.Match(html);
            return html.Insert(doctype.Success ? doctype.Length : 0, Sperrer);
        }

        private static string MedStil(string html, string stil)
        {
            // Vår stil først i <head>, så e-postens egen stil vinner der den sier noe annet
            Match hode = Hode.Match(html);
            if (hode.Success)
            {
                return html.Insert(hode.Index + hode.Length, stil);
            }
            Match rot = Html.Match(html);
            if (rot.Success)
            {
                return html.Insert(rot.Index + rot.Length, "<head>" + stil + "</head>");
            }
            return "<!DOCTYPE html><html><head>" + stil + "</head><body>" + html + "</body></html>";
        }

        /// <summary>Siden som vises når innholdet ikke kunne hentes eller er tomt.</summary>
        public static string Tom() =>
            "<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>" + Grunnstil + MorkStil + "</style></head><body></body></html>";

        private static string ByttInnBilder(string html, IReadOnlyDictionary<string, InlineImage> bilder)
        {
            if (bilder == null || bilder.Count == 0)
            {
                return html;
            }
            var oppslag = new Dictionary<string, InlineImage>(StringComparer.OrdinalIgnoreCase);
            foreach (KeyValuePair<string, InlineImage> par in bilder)
            {
                oppslag[par.Key.Trim('<', '>')] = par.Value;
            }
            return Cid.Replace(html, treff =>
            {
                string id = WebUtility.UrlDecode(treff.Groups[1].Value).Trim('<', '>');
                if (oppslag.TryGetValue(id, out InlineImage? bilde) && bilde.Data.Length > 0)
                {
                    string type = string.IsNullOrWhiteSpace(bilde.ContentType) ? "image/png" : bilde.ContentType;
                    return "data:" + type + ";base64," + Convert.ToBase64String(bilde.Data);
                }
                return treff.Value;
            });
        }

        private static string TekstTilHtml(string tekst)
        {
            var ut = new StringBuilder();
            int forrige = 0;
            foreach (Match treff in Lenke.Matches(tekst))
            {
                ut.Append(WebUtility.HtmlEncode(tekst.Substring(forrige, treff.Index - forrige)));
                string adresse = WebUtility.HtmlEncode(treff.Value);
                ut.Append("<a href=\"").Append(adresse).Append("\">").Append(adresse).Append("</a>");
                forrige = treff.Index + treff.Length;
            }
            ut.Append(WebUtility.HtmlEncode(tekst.Substring(forrige)));
            return ut.ToString();
        }
    }
}
