using System;
using System.Collections.Generic;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.UI.Text;

namespace Brev.Win.Services
{
    /// <summary>
    /// Gjør teksten i skrivefeltet (RichEditBox) om til HTML og ren tekst til sending: fet, kursiv, understrek,
    /// punktlister, nummererte lister og lenker. Alt annet (skrifttyper, farger, størrelser) tas bort, så e-posten
    /// ser ut som vanlig e-post hos mottakeren. Går noe galt, sendes teksten som ren tekst med lenker.
    /// </summary>
    public static class RikTekst
    {
        /// <summary>Høyst så mange tekstbiter leses (vern mot evig løkke).</summary>
        private const int MaksBiter = 50_000;

        private static readonly Regex Nettadresse = new Regex(@"\b(https?://[^\s<>""]+|www\.[^\s<>""]+)", RegexOptions.IgnoreCase | RegexOptions.Compiled);

        /// <summary>Teksten i dokumentet som ren tekst (linjeskift som \n, uten det siste tomme avsnittet).</summary>
        public static string Ren(RichEditTextDocument dokument)
        {
            dokument.GetText(TextGetOptions.NoHidden, out string tekst);
            return Normaliser(tekst);
        }

        /// <summary>HTML-utgaven og ren tekst-utgaven av dokumentet.</summary>
        public static (string Html, string Tekst) Lag(RichEditTextDocument dokument)
        {
            string ren = Ren(dokument);
            try
            {
                return (LagHtml(dokument), ren);
            }
            catch (Exception feil)
            {
                Logg.Feil("Gjøre teksten om til HTML", feil);
                return (FraRenTekst(ren), ren);
            }
        }

        /// <summary>Ren tekst som HTML, med lenker der det står nettadresser.</summary>
        public static string FraRenTekst(string tekst)
        {
            var ut = new StringBuilder();
            foreach (string linje in tekst.Split('\n'))
            {
                ut.Append(Lenk(WebUtility.HtmlEncode(linje))).Append("<br>");
            }
            return ut.ToString();
        }

        private static string Normaliser(string tekst) =>
            (tekst ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Replace('\v', '\n').TrimEnd('\n', ' ');

        private static string LagHtml(RichEditTextDocument dokument)
        {
            ITextRange alt = dokument.GetRange(0, 0);
            int lengde = alt.StoryLength;
            var html = new StringBuilder();
            string? apenListe = null; // "ul" eller "ol"
            int pos = 0;
            int biter = 0;

            while (pos < lengde && biter++ < MaksBiter)
            {
                // Ett avsnitt om gangen
                ITextRange avsnitt = dokument.GetRange(pos, pos);
                avsnitt.Expand(TextRangeUnit.Paragraph);
                int start = Math.Max(avsnitt.StartPosition, pos);
                int slutt = avsnitt.EndPosition;
                if (slutt <= start)
                {
                    slutt = Math.Min(lengde, start + 1);
                }

                MarkerType type = avsnitt.ParagraphFormat.ListType;
                string? liste = type switch
                {
                    MarkerType.None or MarkerType.Undefined => null,
                    MarkerType.Bullet => "ul",
                    _ => "ol",
                };
                if (liste != apenListe)
                {
                    if (apenListe != null)
                    {
                        html.Append("</").Append(apenListe).Append('>');
                    }
                    if (liste != null)
                    {
                        html.Append('<').Append(liste).Append(" style=\"margin: 0 0 0 1.4em; padding: 0\">");
                    }
                    apenListe = liste;
                }

                string innhold = Avsnitt(dokument, start, slutt, ref biter);
                if (liste != null)
                {
                    html.Append("<li>").Append(innhold).Append("</li>");
                }
                else
                {
                    html.Append("<div>").Append(innhold.Length == 0 ? "<br>" : innhold).Append("</div>");
                }
                pos = slutt;
            }
            if (apenListe != null)
            {
                html.Append("</").Append(apenListe).Append('>');
            }

            // Det siste tomme avsnittet (RichEditBox har alltid ett) skal ikke gi en tom linje
            string ferdig = html.ToString();
            while (ferdig.EndsWith("<div><br></div>", StringComparison.Ordinal))
            {
                ferdig = ferdig.Substring(0, ferdig.Length - "<div><br></div>".Length);
            }
            return ferdig;
        }

        /// <summary>Ett avsnitt: bitene med lik formatering etter hverandre.</summary>
        private static string Avsnitt(RichEditTextDocument dokument, int start, int slutt, ref int biter)
        {
            var ut = new StringBuilder();
            int pos = start;
            while (pos < slutt && biter++ < MaksBiter)
            {
                ITextRange bit = dokument.GetRange(pos, pos + 1);
                bit.Expand(TextRangeUnit.CharacterFormat);
                int b0 = Math.Max(bit.StartPosition, pos);
                int b1 = Math.Min(bit.EndPosition, slutt);
                if (b1 <= b0)
                {
                    b1 = Math.Min(slutt, b0 + 1);
                }
                bit = dokument.GetRange(b0, b1);
                bit.GetText(TextGetOptions.NoHidden, out string tekst);
                tekst = (tekst ?? "").Replace("\r", "").Replace("\n", "").Replace('\v', '\n');

                if (tekst.Length > 0)
                {
                    ITextCharacterFormat format = bit.CharacterFormat;
                    bool fet = format.Bold == FormatEffect.On;
                    bool kursiv = format.Italic == FormatEffect.On;
                    bool understrek = format.Underline != UnderlineType.None && format.Underline != UnderlineType.Undefined;
                    string lenke = LenkeAdresse(bit);

                    string del = WebUtility.HtmlEncode(tekst).Replace("\n", "<br>");
                    if (lenke.Length > 0)
                    {
                        del = "<a href=\"" + WebUtility.HtmlEncode(lenke) + "\">" + del + "</a>";
                        understrek = false;
                    }
                    else
                    {
                        del = Lenk(del);
                    }
                    if (understrek)
                    {
                        del = "<u>" + del + "</u>";
                    }
                    if (kursiv)
                    {
                        del = "<i>" + del + "</i>";
                    }
                    if (fet)
                    {
                        del = "<b>" + del + "</b>";
                    }
                    ut.Append(del);
                }
                pos = b1;
            }
            return ut.ToString();
        }

        /// <summary>Lenken på biten (RichEditBox lagrer den som «"adresse"»), eller tom tekst.</summary>
        private static string LenkeAdresse(ITextRange bit)
        {
            try
            {
                string lenke = (bit.Link ?? "").Trim().Trim('"').Trim();
                return lenke.StartsWith("http://", StringComparison.OrdinalIgnoreCase)
                    || lenke.StartsWith("https://", StringComparison.OrdinalIgnoreCase)
                    || lenke.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase)
                    ? lenke
                    : "";
            }
            catch (Exception)
            {
                return "";
            }
        }

        /// <summary>Gjør nettadresser i (allerede HTML-kodet) tekst om til lenker.</summary>
        private static string Lenk(string kodet) =>
            Nettadresse.Replace(kodet, m =>
            {
                string adresse = m.Value;
                string slutt = "";
                while (adresse.Length > 0 && ".,;:!?)".IndexOf(adresse[adresse.Length - 1]) >= 0)
                {
                    slutt = adresse[adresse.Length - 1] + slutt;
                    adresse = adresse.Substring(0, adresse.Length - 1);
                }
                string href = adresse.StartsWith("www.", StringComparison.OrdinalIgnoreCase) ? "https://" + adresse : adresse;
                return "<a href=\"" + href + "\">" + adresse + "</a>" + slutt;
            });
    }
}
