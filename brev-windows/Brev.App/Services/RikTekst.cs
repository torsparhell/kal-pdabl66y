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

        /// <summary>Tegnet skrivefeltet har der et bilde står inni teksten.</summary>
        public const char Bildetegn = '\uFFFC';

        /// <summary>Et bilde inni teksten: Content-ID-en («cid:…») og størrelsen det vises med (punkter).</summary>
        public sealed record Bilde(string Id, int Bredde, int Hoyde);

        // Hvert bilde i RTF-en: {\pict … \picwgoal<bredde i twips>\pichgoal<høyde i twips> <data>}
        private static readonly Regex BildeIRtf = new Regex(@"\\pict\b(.{0,600}?)\\picwgoal(\d+)\\pichgoal(\d+)",
            RegexOptions.Compiled | RegexOptions.Singleline);

        /// <summary>Teksten i dokumentet som ren tekst (linjeskift som \n, uten det siste tomme avsnittet og uten bilder).</summary>
        public static string Ren(RichEditTextDocument dokument)
        {
            dokument.GetText(TextGetOptions.NoHidden, out string tekst);
            return Normaliser((tekst ?? "").Replace(Bildetegn.ToString(), ""));
        }

        /// <summary>
        /// Bildene som står i dokumentet nå, i rekkefølgen de står. Skrivefeltet husker ikke hvilket bilde som er
        /// hvilket (beskrivelsen blir borte når kladden lagres), men RTF-en har bildene i rekkefølge med størrelsen
        /// de vises med – og hvert bilde i en kladd settes inn med sin egen størrelse. Slik stemmer rekkefølgen også
        /// etter at bilder er flyttet eller tatt ut.
        /// </summary>
        public static List<Bilde> BilderIDokumentet(string? rtf, IReadOnlyList<Bilde> kjente)
        {
            var ut = new List<Bilde>();
            if (string.IsNullOrEmpty(rtf) || kjente.Count == 0)
            {
                return ut;
            }
            var brukt = new HashSet<string>(StringComparer.Ordinal);
            foreach (Match m in BildeIRtf.Matches(rtf))
            {
                if (!int.TryParse(m.Groups[2].Value, out int bredde) || !int.TryParse(m.Groups[3].Value, out int hoyde))
                {
                    continue;
                }
                // Et bilde som er satt inn mens vinduet har stått åpent, har Content-ID-en som beskrivelse
                Bilde? medNavn = null;
                foreach (Bilde b in kjente)
                {
                    if (m.Groups[1].Value.Contains(b.Id, StringComparison.Ordinal))
                    {
                        medNavn = b;
                        break;
                    }
                }
                if (medNavn != null)
                {
                    brukt.Add(medNavn.Id);
                    ut.Add(medNavn);
                    continue;
                }
                // 15 twips per punkt. Først et bilde som ikke er brukt ennå; samme bilde kan stå to ganger (kopiert i teksten)
                Bilde? treff = Finn(kjente, bredde, hoyde, brukt, noyaktig: true)
                    ?? Finn(kjente, bredde, hoyde, brukt, noyaktig: false)
                    ?? Finn(kjente, bredde, hoyde, null, noyaktig: true)
                    ?? Finn(kjente, bredde, hoyde, null, noyaktig: false);
                if (treff != null)
                {
                    brukt.Add(treff.Id);
                    ut.Add(treff);
                }
            }
            return ut;
        }

        private static Bilde? Finn(IReadOnlyList<Bilde> kjente, int breddeTwips, int hoydeTwips, HashSet<string>? brukt, bool noyaktig)
        {
            foreach (Bilde b in kjente)
            {
                if (brukt != null && brukt.Contains(b.Id))
                {
                    continue;
                }
                bool bredde = Math.Abs(b.Bredde * 15 - breddeTwips) <= 8;
                // Kladder fra før høyden ble lagret (0), og bilder Tor har dratt i størrelsen på: bredden holder
                bool hoyde = b.Hoyde > 0 && Math.Abs(b.Hoyde * 15 - hoydeTwips) <= 8;
                if (noyaktig ? bredde && hoyde : bredde || b.Hoyde == 0)
                {
                    return b;
                }
            }
            return null;
        }

        /// <summary>
        /// HTML-utgaven og ren tekst-utgaven av dokumentet. <paramref name="bilder"/>: bildene som er satt inn i
        /// teksten i denne kladden, og <paramref name="rtf"/>: dokumentet som RTF (sier hvilke som står der nå).
        /// </summary>
        public static (string Html, string Tekst) Lag(RichEditTextDocument dokument, IReadOnlyList<Bilde>? bilder = null, string? rtf = null)
        {
            string ren = Ren(dokument);
            try
            {
                IReadOnlyList<Bilde> kjente = bilder ?? new List<Bilde>();
                var ko = new Queue<Bilde>(BilderIDokumentet(rtf, kjente));
                return (LagHtml(dokument, kjente.Count > 0, ko), ren);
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

        private static string LagHtml(RichEditTextDocument dokument, bool harBilder, Queue<Bilde> bilder)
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

                string innhold = Avsnitt(dokument, start, slutt, ref biter, harBilder, bilder);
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
        private static string Avsnitt(RichEditTextDocument dokument, int start, int slutt, ref int biter, bool harBilder, Queue<Bilde> bilder)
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
                if (harBilder)
                {
                    tekst = MedBildetegn(dokument, b0, b1, tekst ?? "");
                }
                tekst = (tekst ?? "").Replace("\r", "").Replace("\n", "").Replace('\v', '\n');

                if (tekst.Length > 0)
                {
                    ITextCharacterFormat format = bit.CharacterFormat;
                    bool fet = format.Bold == FormatEffect.On;
                    bool kursiv = format.Italic == FormatEffect.On;
                    bool understrek = format.Underline != UnderlineType.None && format.Underline != UnderlineType.Undefined;
                    string lenke = LenkeAdresse(bit);

                    string del = WebUtility.HtmlEncode(tekst).Replace("\n", "<br>");
                    bool harBilde = del.IndexOf(Bildetegn) >= 0;
                    if (harBilde)
                    {
                        del = SettInnBilder(del, bilder);
                    }
                    if (harBilde)
                    {
                        understrek = false; // et bilde skal ikke lenkes eller strekes under som tekst
                    }
                    else if (lenke.Length > 0)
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

        /// <summary>
        /// Teksten i biten med et bildetegn der det står et bilde. Skrivefeltet tar ikke bildene med i vanlig tekst,
        /// men gir en beskrivelse («Image») når det blir bedt om det: gir biten mer tekst da, står det bilder i den,
        /// og tegnene sjekkes ett for ett (bare i biter med bilder, så det koster lite).
        /// </summary>
        private static string MedBildetegn(RichEditTextDocument dokument, int b0, int b1, string tekst)
        {
            dokument.GetRange(b0, b1).GetText(TextGetOptions.NoHidden | TextGetOptions.UseObjectText, out string medBilder);
            if ((medBilder ?? "").Length == tekst.Length)
            {
                return tekst;
            }
            var ut = new StringBuilder(tekst.Length + 4);
            for (int p = b0; p < b1 && p - b0 < 20_000; p++)
            {
                ITextRange ett = dokument.GetRange(p, p + 1);
                ett.GetText(TextGetOptions.NoHidden, out string vanlig);
                ett.GetText(TextGetOptions.NoHidden | TextGetOptions.UseObjectText, out string somBilde);
                // Et bilde er ett tegn (et mellomrom i vanlig tekst) som blir til beskrivelsen når den bes om
                if (!string.Equals(vanlig ?? "", somBilde ?? "", StringComparison.Ordinal) && !string.IsNullOrEmpty(somBilde))
                {
                    ut.Append(Bildetegn);
                }
                else
                {
                    ut.Append(vanlig);
                }
            }
            return ut.ToString();
        }

        /// <summary>Bytter hvert bildetegn med bildet som står der (eller ingenting når bildet ikke er kjent).</summary>
        private static string SettInnBilder(string kodet, Queue<Bilde> bilder)
        {
            var ut = new StringBuilder(kodet.Length + 96);
            foreach (char c in kodet)
            {
                if (c != Bildetegn)
                {
                    ut.Append(c);
                    continue;
                }
                if (bilder.Count == 0)
                {
                    continue;
                }
                ut.Append(BildeTagg(bilder.Dequeue()));
            }
            return ut.ToString();
        }

        private static string BildeTagg(Bilde b) =>
            "<img src=\"cid:" + WebUtility.HtmlEncode(b.Id) + "\" alt=\"\""
            + (b.Bredde > 0 ? " width=\"" + b.Bredde + "\"" : "")
            + " style=\"max-width:100%;height:auto\">";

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
