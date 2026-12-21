using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Møter i leseren (som Brev på iPhone og Mac):
    ///  • invitasjonskortet med tid, sted og arrangør, «Ja», «Kanskje», «Nei» (svaret sendes til arrangøren som
    ///    kalender-e-post) og «Legg i kalender»,
    ///  • flere møtesvar samlet i én rad vises som korte linjer (ett svar per linje, klikk åpner svaret),
    ///  • møter Claude Haiku finner i teksten (brev-hendelse), med «Ser etter møter i e-posten» mens den leser.
    /// Uka rundt møtet vises ikke: Brev på Windows har ingen kalender å lese fra.
    /// </summary>
    public sealed partial class Leser
    {
        /// <summary>De andre møtesvarene raden står for (verten vet det: HovedSide slår dem sammen i lista).</summary>
        public Func<MessageSummary, IReadOnlyList<MessageSummary>>? FinnMotesvar { get; set; }

        private static readonly Regex KanHaMote = new Regex(
            @"\b(mandag|tirsdag|onsdag|torsdag|fredag|lørdag|søndag|i morgen|kl\.?\s*\d{1,2}|\d{1,2}\.\s*(januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember)|\d{1,2}[./]\d{1,2}[./]\d{2,4})\b",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>Det Claude fant i e-posten (null = ikke noe møte), per e-post, så hver e-post leses én gang mens Brev er åpen.</summary>
        private static readonly Dictionary<string, Moteforslag?> Moteforslagene = new Dictionary<string, Moteforslag?>(StringComparer.Ordinal);

        private sealed record Moteforslag(string Tittel, DateTimeOffset Start, DateTimeOffset Slutt, bool Heldag, string? Sted);

        private void ByggKalender(EpostRad rad, Account konto, MessageBody innhold, int versjon)
        {
            // Raden står for flere møtesvar: korte linjer, ett svar per linje
            IReadOnlyList<MessageSummary>? andre = FinnMotesvar?.Invoke(rad.Epost);
            if (andre != null && andre.Count > 0)
            {
                Tillegg.Children.Add(Motesvarlinjer(rad.Epost, andre));
            }

            KalenderInfo? info = Kalender.Les(innhold.Calendar);
            if (info != null)
            {
                if (info.Metode is "REQUEST" or "PUBLISH" or "")
                {
                    Tillegg.Children.Add(Invitasjonskort(rad, konto, innhold.Calendar!, info));
                    // Kortet viser alt: Googles gjentatte dato, gjesteliste, svarknapper og bunntekst ryddes bort i e-posten under
                    _ryddInvitasjon = !_visInvitasjonUrort;
                }
                return;
            }
            if (Motesvarrad.Les(rad.Epost.RawSubject) != null || SpecialFolders.IsSpamName(rad.Epost.Folder) || !Kontohenting.ErInnlogget)
            {
                return;
            }
            string tekst = RenTekst(innhold, 4000);
            string nokkel = Epostnokkel(rad.Epost);
            if (Moteforslagene.TryGetValue(nokkel, out Moteforslag? kjent))
            {
                if (kjent != null)
                {
                    Tillegg.Children.Add(Moteforslagkort(kjent));
                }
                return;
            }
            if (KanHaMote.IsMatch(rad.Epost.Subject + " " + tekst))
            {
                _ = SeEtterMoterAsync(rad, tekst, nokkel, versjon);
            }
        }

        // ---- Samlede møtesvar ----

        private UIElement Motesvarlinjer(MessageSummary hode, IReadOnlyList<MessageSummary> andre)
        {
            var flate = new StackPanel { Spacing = 2 };
            var tider = new List<(MessageSummary Svar, TextBlock Linje)>();
            foreach (MessageSummary svar in new[] { hode }.Concat(andre).OrderByDescending(m => m.Date))
            {
                (Moteinnsvar Svar, string Tittel)? lest = Motesvarrad.Les(svar.RawSubject.Length > 0 ? svar.RawSubject : svar.Subject);
                if (lest == null)
                {
                    continue;
                }
                (string glyf, Windows.UI.Color farge, string ord) = lest.Value.Svar switch
                {
                    Moteinnsvar.Ja => ("\uE73E", Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0xC7, 0x59), "Ja"),
                    Moteinnsvar.Kanskje => ("\uE897", Farger.Fest, "Kanskje"),
                    _ => ("\uE711", Microsoft.UI.ColorHelper.FromArgb(255, 0x8E, 0x8E, 0x93), "Nei"),
                };
                var linje = new Grid { ColumnSpacing = 10 };
                linje.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                linje.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                linje.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                linje.Children.Add(new FontIcon { Glyph = glyf, FontSize = 13, Foreground = new SolidColorBrush(farge), VerticalAlignment = VerticalAlignment.Center });
                // Møtetittelen, og under den når møtet er («ons. 3. feb. 2027 kl. 09:00») – hentes fra kalenderdelen i svaret
                var tekster = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
                tekster.Children.Add(new TextBlock { Text = lest.Value.Tittel, TextWrapping = TextWrapping.Wrap });
                var naar = new TextBlock { FontSize = 12, Opacity = 0.7, TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };
                if (Motetider.TryGetValue(svar.Id, out string? kjent))
                {
                    naar.Text = kjent;
                    naar.Visibility = kjent.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
                }
                else
                {
                    tider.Add((svar, naar));
                }
                tekster.Children.Add(naar);
                Grid.SetColumn(tekster, 1);
                linje.Children.Add(tekster);
                var pil = new FontIcon { Glyph = "\uE76C", FontSize = 10, Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center };
                Grid.SetColumn(pil, 2);
                linje.Children.Add(pil);
                var knapp = new Button
                {
                    Content = linje,
                    HorizontalAlignment = HorizontalAlignment.Stretch,
                    HorizontalContentAlignment = HorizontalAlignment.Stretch,
                    Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
                    BorderThickness = new Thickness(0),
                    Padding = new Thickness(6, 5, 6, 5),
                };
                Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(knapp, ord + ": " + lest.Value.Tittel);
                ToolTipService.SetToolTip(knapp, "Vis svaret");
                MessageSummary valgt = svar;
                // Hodet har fått oppsummeringen som emne i lista – svaret selv vises med sitt eget emne
                knapp.Click += (_, _) => FoldUt(valgt with { Subject = valgt.RawSubject.Length > 0 ? valgt.RawSubject : valgt.Subject });
                flate.Children.Add(knapp);
            }
            if (tider.Count > 0)
            {
                _ = HentMotetiderAsync(tider);
            }
            return Tilleggskort(flate);
        }

        /// <summary>Møtetidspunktet per møtesvar (e-postens id → «ons. 3. feb. 2027 kl. 09:00», tom = finnes ikke i svaret).</summary>
        private static readonly Dictionary<string, string> Motetider = new Dictionary<string, string>(StringComparer.Ordinal);

        /// <summary>
        /// Henter kalenderdelen i hvert møtesvar (høyst 20, ett om gangen) og skriver møtetidspunktet under tittelen.
        /// Stille ved feil: linja står da med bare tittelen.
        /// </summary>
        private static async Task HentMotetiderAsync(List<(MessageSummary Svar, TextBlock Linje)> tider)
        {
            foreach ((MessageSummary svar, TextBlock linje) in tider.Take(20))
            {
                if (Epost.Finn(svar.AccountId) is not Account konto)
                {
                    continue;
                }
                try
                {
                    MessageBody innhold = await Epost.Tjeneste.FetchBodyAsync(konto, svar);
                    KalenderInfo? info = Kalender.Les(innhold.Calendar);
                    string tid = info?.Start == null ? "" : Kalender.Naar(info);
                    if (tid.Length > 0 && !string.IsNullOrWhiteSpace(info!.Sted))
                    {
                        tid += " · " + info.Sted!.Trim();
                    }
                    Motetider[svar.Id] = tid;
                    linje.Text = tid;
                    linje.Visibility = tid.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Hente møtetidspunktet i et møtesvar", feil);
                }
            }
        }

        // ---- Invitasjonskortet ----

        private UIElement Invitasjonskort(EpostRad rad, Account konto, string ics, KalenderInfo info)
        {
            string nokkel = Kalendersvar.Uid(ics) ?? Epostnokkel(rad.Epost);
            var flate = new StackPanel { Spacing = 8 };

            var hode = new Grid { ColumnSpacing = 10 };
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            hode.Children.Add(new FontIcon { Glyph = "\uE787", FontSize = 20, Foreground = new SolidColorBrush(Farger.Blaa), VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 2, 0, 0) });
            var tekster = new StackPanel { Spacing = 2 };
            tekster.Children.Add(new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(info.Tittel) ? "Møte" : info.Tittel,
                FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                FontSize = 15,
                TextWrapping = TextWrapping.Wrap,
                IsTextSelectionEnabled = true,
            });
            string naar = info.Start == null ? "" : Kalender.Naar(info);
            if (naar.Length > 0)
            {
                tekster.Children.Add(new TextBlock { Text = naar, TextWrapping = TextWrapping.Wrap });
            }
            if (!string.IsNullOrWhiteSpace(info.Sted))
            {
                tekster.Children.Add(new TextBlock { Text = info.Sted!.Trim(), TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true });
            }
            (string? arrangor, IReadOnlyList<string> deltakere) = Kalendersvar.Adresser(ics);
            string fra = !string.IsNullOrWhiteSpace(info.Arrangor) ? info.Arrangor! : arrangor ?? rad.Epost.FromDisplay;
            tekster.Children.Add(new TextBlock
            {
                Text = "Fra " + fra + (deltakere.Count > 1 ? " · " + deltakere.Count + " deltakere" : ""),
                Opacity = 0.7,
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
            });
            if (deltakere.Count > 1)
            {
                ToolTipService.SetToolTip(tekster, string.Join("\n", deltakere));
            }
            Grid.SetColumn(tekster, 1);
            hode.Children.Add(tekster);
            flate.Children.Add(hode);

            var knapper = new Flytpanel { Mellomrom = 6, Linjeavstand = 6 };
            var svarLinje = new TextBlock { FontSize = 12, TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };
            void VisSvar(string? partstat)
            {
                (string tekst, Windows.UI.Color farge) = partstat switch
                {
                    "ACCEPTED" => ("Du har svart ja", Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0xC7, 0x59)),
                    "TENTATIVE" => ("Du har svart kanskje", Farger.Fest),
                    "DECLINED" => ("Du har svart nei", Microsoft.UI.ColorHelper.FromArgb(255, 0x8E, 0x8E, 0x93)),
                    _ => ("", Microsoft.UI.Colors.Transparent),
                };
                svarLinje.Text = tekst;
                svarLinje.Foreground = new SolidColorBrush(farge);
                svarLinje.Visibility = tekst.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
            }

            if (arrangor != null && info.Metode == "REQUEST")
            {
                foreach ((string partstat, string glyf, string tekst, string hjelp) in new[]
                {
                    ("ACCEPTED", "\uE73E", "Ja, kommer", "Svar arrangøren at du kommer"),
                    ("TENTATIVE", "\uE897", "Kanskje", "Svar arrangøren at du kanskje kommer"),
                    ("DECLINED", "\uE711", "Nei, kommer ikke", "Svar arrangøren at du ikke kommer"),
                })
                {
                    Button knapp = Kortknapp(glyf, tekst, hjelp, blaa: partstat == "ACCEPTED");
                    knapp.Click += async (_, _) =>
                    {
                        foreach (UIElement barn in knapper.Children)
                        {
                            if (barn is Button b)
                            {
                                b.IsEnabled = false;
                            }
                        }
                        try
                        {
                            await SvarInvitasjonAsync(rad, konto, ics, info, arrangor, deltakere, partstat);
                            (Innstillinger.Felles.MotesvarSendt ??= new Dictionary<string, string>())[nokkel] = partstat;
                            Innstillinger.Felles.Lagre();
                            VisSvar(partstat);
                            Melding?.Invoke(this, new Varsel(partstat switch
                            {
                                "ACCEPTED" => "Svarte ja til «" + info.Tittel + "»",
                                "TENTATIVE" => "Svarte kanskje til «" + info.Tittel + "»",
                                _ => "Svarte nei til «" + info.Tittel + "»",
                            }));
                        }
                        catch (Exception feil)
                        {
                            Feilbanner.Vis("Svar på invitasjon", feil);
                        }
                        finally
                        {
                            foreach (UIElement barn in knapper.Children)
                            {
                                if (barn is Button b)
                                {
                                    b.IsEnabled = true;
                                }
                            }
                        }
                    };
                    knapper.Children.Add(knapp);
                }
            }
            Button kalender = Kortknapp("\uE8D1", "Legg i kalender", "Åpner møtet i kalenderprogrammet på PC-en, så du kan lagre det der");
            kalender.Click += (_, _) => AapneKalenderfil(ics, info.Tittel);
            knapper.Children.Add(kalender);
            flate.Children.Add(knapper);
            flate.Children.Add(svarLinje);
            // «Ryddet av Brev · Vis original» (som iPhone/Mac): vises først når noe faktisk er ryddet bort i e-posten
            var ryddet = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, Visibility = Visibility.Collapsed };
            ryddet.Children.Add(new TextBlock { Text = "Ryddet av Brev", FontSize = 12, Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
            var visOriginal = new HyperlinkButton { Content = "Vis original", FontSize = 12, Padding = new Thickness(4, 0, 4, 0) };
            ToolTipService.SetToolTip(visOriginal, "Vis e-posten slik Google sendte den, med alt");
            visOriginal.Click += (_, _) =>
            {
                _visInvitasjonUrort = true;
                _innholdId = rad.Id; // innholdet er alt hentet
                _ = VisAsync(rad, _samtale, _serverKladd);
            };
            ryddet.Children.Add(visOriginal);
            flate.Children.Add(ryddet);
            _ryddetLinje = ryddet;
            VisSvar(Innstillinger.Felles.MotesvarSendt != null && Innstillinger.Felles.MotesvarSendt.TryGetValue(nokkel, out string? lagret) ? lagret : null);
            return Tilleggskort(flate);
        }

        /// <summary>Sender svaret til arrangøren som kalender-e-post (METHOD:REPLY), slik Mail, Outlook og Google Kalender gjør.</summary>
        private static async Task SvarInvitasjonAsync(EpostRad rad, Account konto, string ics, KalenderInfo info, string arrangor,
            IReadOnlyList<string> deltakere, string partstat)
        {
            var egne = new HashSet<string>(Epost.Alle.Select(k => k.Email.ToLowerInvariant()), StringComparer.Ordinal);
            // Adressen invitasjonen faktisk ble sendt til (f.eks. tor@sparhell.no), ellers kontoen e-posten ligger i
            string deltaker = deltakere.FirstOrDefault(egne.Contains)
                ?? rad.Epost.To.Concat(rad.Epost.Cc).Select(a => a.Address.ToLowerInvariant()).FirstOrDefault(egne.Contains)
                ?? konto.Email.ToLowerInvariant();
            string navn = string.IsNullOrWhiteSpace(konto.DisplayName) ? deltaker : konto.DisplayName;
            string svar = Kalendersvar.Lag(ics, partstat, deltaker, navn)
                ?? throw new InvalidOperationException("Invitasjonen mangler det som trengs for å svare (UID). Svar arrangøren med en vanlig e-post.");
            (string prefiks, string verb) = partstat switch
            {
                "ACCEPTED" => ("Godtatt", "godtatt"),
                "TENTATIVE" => ("Foreløpig godtatt", "foreløpig godtatt"),
                _ => ("Avslått", "avslått"),
            };
            var melding = new OutgoingMessage
            {
                AccountId = konto.Id,
                From = new EmailAddress(konto.DisplayName, konto.Email),
                To = new[] { new EmailAddress("", arrangor) },
                Subject = prefiks + ": " + info.Tittel,
                TextBody = navn + " har " + verb + " invitasjonen «" + info.Tittel + "».",
                Attachments = new[] { new OutgoingAttachment("invite.ics", "text/calendar; method=REPLY; charset=UTF-8", Encoding.UTF8.GetBytes(svar)) },
            };
            await Epost.Tjeneste.SendAsync(konto, melding);
        }

        /// <summary>«Legg i kalender»: kalenderfila åpnes i programmet Windows bruker for kalenderfiler.</summary>
        private void AapneKalenderfil(string ics, string tittel)
        {
            try
            {
                string mappe = Path.Combine(Path.GetTempPath(), "Brev", "kalender");
                Directory.CreateDirectory(mappe);
                string navn = Path.GetFileNameWithoutExtension(KladdLager.TryggtFilnavn((string.IsNullOrWhiteSpace(tittel) ? "Møte" : tittel) + ".x"));
                string fil = Path.Combine(mappe, (navn.Length > 80 ? navn.Substring(0, 80) : navn) + ".ics");
                File.WriteAllText(fil, ics, new UTF8Encoding(false));
                Process.Start(new ProcessStartInfo(fil) { UseShellExecute = true });
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Legg i kalender", Feilbanner.Kode(feil),
                    "Kalenderfila kunne ikke åpnes: " + Feiltekst.Norsk(feil) + " Har PC-en et kalenderprogram som tar .ics-filer?", null, feil);
            }
        }

        // ---- Googles invitasjonstekst ryddes (som ryddJS punkt 9 i brev-ios/Brev/Models/Historikk.swift) ----

        private bool _ryddInvitasjon;
        private bool _visInvitasjonUrort;
        private string? _urortFor;
        private StackPanel? _ryddetLinje;

        /// <summary>
        /// Bare Googles egne invitasjoner (lenke til Google Kalender), og bare hele etiketter eller kjente setninger:
        /// blokka rundt tas bort når den er kort (høyst 350 tegn) og ikke har lenke til selve møtet (Meet, Teams, Zoom)
        /// eller til Drive/Docs. Gir antall blokker som ble fjernet.
        /// </summary>
        private const string RyddInvitasjonJs = @"(function(){
  var body=document.body; if(!body||!body.querySelector('a[href*=""calendar.google.com""]')) return 0;
  var STOY=/^(invitasjon fra google kalender|invitation from google calendar|du mottar denne e-posten|you are receiving this|videresending av denne invitasjonen|forwarding this invitation|svar for |reply for |vis all informasjon om aktiviteten|view all event details|vis alle gjesteopplysninger|view all guest info)/i;
  var ETIKETT=/^(gjester|guests|deltakere|når|when|arrangør|organi[sz]er|ja|nei|kanskje|yes|no|maybe|flere alternativer|more options|finn ut mer|learn more)$/i;
  var BLOKK=/^(DIV|P|TABLE|TBODY|TR|SECTION|ARTICLE|UL|OL|LI|H[1-6]|CENTER)$/;
  function rent(t){return (t||'').replace(/\s+/g,' ').trim();}
  function trygg(el){return !el.querySelector('a[href*=""meet.google.com""],a[href*=""teams.microsoft.com""],a[href*=""zoom.us""],a[href*=""drive.google.com""],a[href*=""docs.google.com""]');}
  var fjern=[], gaa=document.createTreeWalker(body,NodeFilter.SHOW_TEXT), tn;
  while((tn=gaa.nextNode())){
    var tt=rent(tn.data);
    if(!(STOY.test(tt)||ETIKETT.test(tt))) continue;
    var el=tn.parentNode, best=null;
    while(el&&el!==body){
      if(BLOKK.test(el.nodeName)||el.nodeName==='TD'){
        if(rent(el.textContent).length>350||!trygg(el)) break;
        best=el;
        if(el.querySelector('a[href*=""calendar.google.com""]')) break;
      }
      el=el.parentNode;
    }
    if(best&&fjern.indexOf(best)<0) fjern.push(best);
  }
  var n=0;
  fjern.forEach(function(el){ if(el.isConnected){ el.parentNode.removeChild(el); n++; } });
  return n;
})()";

        /// <summary>Kjøres når e-posten er ferdig lastet i visningen (se SikreVisningAsync).</summary>
        private async Task RyddInvitasjonAsync()
        {
            if (!_ryddInvitasjon)
            {
                return;
            }
            int versjon = _versjon;
            try
            {
                string svar = await Visning.CoreWebView2.ExecuteScriptAsync(RyddInvitasjonJs);
                if (versjon == _versjon && int.TryParse(svar, out int fjernet) && fjernet > 0 && _ryddetLinje != null)
                {
                    _ryddetLinje.Visibility = Visibility.Visible;
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Rydde Googles invitasjonstekst", feil); // E-posten vises da som den er
            }
        }

        // ---- Møter Claude finner i teksten ----

        private async Task SeEtterMoterAsync(EpostRad rad, string tekst, string nokkel, int versjon)
        {
            // Grønn ring mens KI-en leser (Views/Animasjon.cs)
            UIElement venter = Animasjon.Venter("Ser etter møter i e-posten", new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0xC7, 0x59)));
            Tillegg.Children.Add(venter);
            Moteforslag? funnet = null;
            bool svarte = false;
            try
            {
                var inn = new JsonObject
                {
                    ["sendt"] = rad.Epost.Date.ToLocalTime().ToString("dddd d. MMMM yyyy 'kl.' HH:mm '('yyyy-MM-dd')'", CultureInfo.GetCultureInfo("nb-NO")),
                    ["fra"] = rad.Epost.FromDisplay + " <" + rad.Epost.FromAddress + ">",
                    ["emne"] = rad.Epost.Subject,
                    ["tekst"] = tekst,
                    ["vedlegg"] = "",
                    ["kalender"] = new JsonArray(),
                };
                string svar = await Kontohenting.Synk.FunksjonAsync("brev-hendelse", inn);
                svarte = true;
                funnet = LesMoteforslag(svar, rad.Epost.Subject);
            }
            catch (Exception feil)
            {
                // Stille (som iPhone/Mac): e-posten leses like godt uten forslaget. Står i loggen og app_feil.
                Logg.Feil("Se etter møter i e-posten", feil);
                Feillogg.Send("Møteforslag", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
            }
            if (svarte)
            {
                Moteforslagene[nokkel] = funnet;
            }
            Tillegg.Children.Remove(venter);
            if (funnet != null && versjon == _versjon)
            {
                Tillegg.Children.Add(Moteforslagkort(funnet));
            }
        }

        private static Moteforslag? LesMoteforslag(string svar, string emne)
        {
            using JsonDocument json = JsonDocument.Parse(svar);
            JsonElement rot = json.RootElement;
            if (rot.ValueKind != JsonValueKind.Object || !rot.TryGetProperty("found", out JsonElement funnet) || funnet.ValueKind != JsonValueKind.True)
            {
                return null;
            }
            static string? Tekst(JsonElement e, string navn) =>
                e.TryGetProperty(navn, out JsonElement v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
            if (!DateTime.TryParseExact((Tekst(rot, "date") ?? "").Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateTime dag))
            {
                return null;
            }
            bool heldag = true;
            DateTime start = dag;
            int[] deler = (Tekst(rot, "time") ?? "").Replace('.', ':').Split(':')
                .Select(d => int.TryParse(d.Trim(), out int n) ? n : -1).Where(n => n >= 0).ToArray();
            if (deler.Length > 0 && deler[0] < 24)
            {
                start = dag.AddHours(deler[0]).AddMinutes(deler.Length > 1 ? Math.Clamp(deler[1], 0, 59) : 0);
                heldag = false;
            }
            int minutter = rot.TryGetProperty("duration_minutes", out JsonElement m) && m.ValueKind == JsonValueKind.Number && m.TryGetInt32(out int verdi)
                && verdi >= 15 && verdi <= 12 * 60 ? verdi : 60;
            DateTime slutt = heldag ? start.AddDays(1) : start.AddMinutes(minutter);
            if (slutt <= DateTime.Now)
            {
                return null; // Møtet har vært
            }
            var startTid = new DateTimeOffset(start, TimeZoneInfo.Local.GetUtcOffset(start));
            var sluttTid = new DateTimeOffset(slutt, TimeZoneInfo.Local.GetUtcOffset(slutt));
            string tittel = (Tekst(rot, "title") ?? "").Trim();
            return new Moteforslag(tittel.Length == 0 ? emne : tittel, startTid, sluttTid, heldag, Tekst(rot, "location"));
        }

        private UIElement Moteforslagkort(Moteforslag mote)
        {
            var rad = new Grid { ColumnSpacing = 10 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(new FontIcon { Glyph = "\uE787", FontSize = 18, Foreground = new SolidColorBrush(Farger.Blaa), VerticalAlignment = VerticalAlignment.Center });
            var tekster = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
            tekster.Children.Add(new TextBlock { Text = mote.Tittel, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap });
            CultureInfo norsk = CultureInfo.GetCultureInfo("nb-NO");
            string naar = mote.Start.LocalDateTime.ToString(mote.Heldag ? "dddd d. MMMM yyyy" : "dddd d. MMMM yyyy 'kl.' HH:mm", norsk)
                + (string.IsNullOrWhiteSpace(mote.Sted) ? "" : " · " + mote.Sted!.Trim());
            tekster.Children.Add(new TextBlock { Text = naar, TextWrapping = TextWrapping.Wrap, Opacity = 0.8 });
            Grid.SetColumn(tekster, 1);
            rad.Children.Add(tekster);
            Button kalender = Kortknapp("\uE8D1", "Legg i kalender", "Åpner møtet i kalenderprogrammet på PC-en, så du kan lagre det der", blaa: true);
            kalender.VerticalAlignment = VerticalAlignment.Center;
            kalender.Click += (_, _) => AapneKalenderfil(Kalendersvar.Hendelse(mote.Tittel, mote.Start, mote.Slutt, mote.Heldag, mote.Sted), mote.Tittel);
            Grid.SetColumn(kalender, 2);
            rad.Children.Add(kalender);
            return Tilleggskort(rad);
        }
    }
}
