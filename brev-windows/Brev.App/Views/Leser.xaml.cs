using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.Web.WebView2.Core;
using Windows.Storage;
using Windows.Storage.Pickers;

namespace Brev.Win.Views
{
    /// <summary>Det leseren ber verten (hovedsiden eller eget vindu) om å gjøre.</summary>
    public enum LeserHandling
    {
        Arkiver,
        Slett,
        Fest,
        Lest,
        Svar,
        SvarAlle,
        Videresend,
        Flytt,
        Lukk,
        EgetVindu,
        FortsettKladd,
        SendKladdNaa,
        ForkastKladd,
        /// <summary>Stemmeknappen (16.12.2026): si hva svaret skal være, eller en kort kommando.</summary>
        Stemme,
        /// <summary>✦ Lag gjøremål i Gjøreliste fra e-posten.</summary>
        LagGjoremal,
        /// <summary>«Ikke spam» i leseren når e-posten ligger i Søppelpost (som iPhone/Mac 21.12.2026).</summary>
        IkkeSpam,
        /// <summary>Utsett e-posten til <see cref="LeserHandlingArgs.Tid"/> (null = ta bort utsettelsen).</summary>
        Utsett,
    }

    public sealed class LeserHandlingArgs : EventArgs
    {
        public LeserHandlingArgs(LeserHandling handling, EpostRad rad, FolderInfo? mappe = null)
        {
            Handling = handling;
            Rad = rad;
            Mappe = mappe;
        }

        public LeserHandling Handling { get; }

        public EpostRad Rad { get; }

        /// <summary>Mappa ved «Flytt til mappe».</summary>
        public FolderInfo? Mappe { get; }

        /// <summary>Tidspunktet ved «Utsett» (null = ta bort utsettelsen).</summary>
        public DateTimeOffset? Tid { get; init; }
    }

    /// <summary>
    /// Leseren (se Leser.xaml): viser én e-post, eventuelt med resten av samtalen som kort, eller en kladd.
    /// Selve handlingene (arkiver, svar …) gjør verten – leseren sier bare fra med <see cref="Handling"/>.
    /// </summary>
    public sealed partial class Leser : UserControl
    {
        /// <summary>Hvor mange mottakere som vises før «og N til».</summary>
        private const int MaksBobler = 8;

        private EpostRad? _apen;
        private Kladd? _kladd;
        private bool _serverKladd;
        private IReadOnlyList<MessageSummary> _samtale = Array.Empty<MessageSummary>();
        private int _versjon;
        private bool _visningKlar;
        private string? _tillattAdresse;
        private string? _innholdId;
        private MessageBody? _innhold;

        private readonly FontFamily _emneSkrift;
        private bool _magasin;

        private static SolidColorBrush LysGronn => new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0xC7, 0x59));

        public Leser()
        {
            InitializeComponent();
            _emneSkrift = LeserEmne.FontFamily;
            // Utkast-kortene i samtalen følger kladdene (lagret, sendt, forkastet) så lenge leseren står på skjermen
            Loaded += (_, _) =>
            {
                KladdLager.Endret -= KladderEndret;
                KladdLager.Endret += KladderEndret;
                BilagEndret -= VisBilagstatus;
                BilagEndret += VisBilagstatus;
                Tema.Endret -= TemaEndret;
                Tema.Endret += TemaEndret;
            };
            Unloaded += (_, _) =>
            {
                KladdLager.Endret -= KladderEndret;
                BilagEndret -= VisBilagstatus;
                Tema.Endret -= TemaEndret;
            };
            foreach (Button knapp in new[] { SvarAllePil, UtsettKnapp, GjoremalKnapp, FlereKnapp, MikrofonKnapp })
            {
                Tema.FolgMeny(knapp.Flyout);
            }
        }

        /// <summary>
        /// Magasin (Tor 20.12.2026): mørkeblå knapperad, emnet i serif og mer luft.
        /// Knappene og logikken er de samme som i Klassisk.
        /// </summary>
        public bool Magasin
        {
            get => _magasin;
            set
            {
                _magasin = value;
                Knapperad.RequestedTheme = value ? ElementTheme.Dark : ElementTheme.Default; // lyse knapper på blått i begge modusene
                Knapperad.Background = value ? new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x04, 0x2C, 0x53)) : null;
                IkkeSpamIkon.Foreground = IkkeSpamTekst.Foreground = value ? LysGronn : Tema.Gronn;
                OppdaterGjoremalKnapp();
                Knapperad.Padding = value ? new Thickness(16, 10, 16, 10) : new Thickness(12, 8, 12, 8);
                LeserEmne.FontFamily = value ? new FontFamily("Georgia") : _emneSkrift;
                LeserEmne.FontSize = value ? 24 : 20;
                LeserEmne.FontWeight = value ? Microsoft.UI.Text.FontWeights.Normal : Microsoft.UI.Text.FontWeights.SemiBold;
                LeserEmne.Margin = value ? new Thickness(24, 14, 24, 8) : new Thickness(24, 4, 24, 8);
            }
        }

        /// <summary>Knapperaden i en smal leser: Arkiver, Videresend og Slett blir bare symboler, så ingen knapp havner utenfor.</summary>
        private void Knapperad_SizeChanged(object sender, SizeChangedEventArgs e)
        {
            Visibility tekst = e.NewSize.Width < 740 ? Visibility.Collapsed : Visibility.Visible;
            ArkiverTekst.Visibility = tekst;
            VideresendTekst.Visibility = tekst;
            SlettTekst.Visibility = tekst;
        }

        /// <summary>Leseren ber verten gjøre noe med e-posten.</summary>
        public event EventHandler<LeserHandlingArgs>? Handling;

        /// <summary>En annen e-post vises nå (et annet kort i samtalen ble foldet ut).</summary>
        public event EventHandler<EpostRad>? EpostVist;

        /// <summary>En e-post (ikke kladd) er vist: HovedSide setter Claude-kortet for den (svar den har fra før, eller knappen).</summary>
        public event EventHandler<EpostRad>? ClaudeForEpost;

        /// <summary>Claude-kortet under e-posten. Vises bare der noen tar imot det (hovedvinduet).</summary>
        public ClaudeKort ClaudeKort => Claude;

        /// <summary>Slå på Claude-kortet (hovedvinduet, ikke eget lesevindu).</summary>
        public bool ClaudeAktiv { get; set; }

        /// <summary>Noe som skal stå i bobla (vedlegg lagret, feil …).</summary>
        public event EventHandler<Varsel>? Melding;

        /// <summary>Raden for en e-post i samtalen (verten gir raden fra lista når den finnes der).</summary>
        public Func<MessageSummary, EpostRad>? FinnRad { get; set; }

        /// <summary>E-posten som vises (det utfoldede kortet), eller null.</summary>
        public EpostRad? Apen => _apen;

        /// <summary>Kladden som vises, eller null.</summary>
        public Kladd? ApenKladd => _kladd;

        /// <summary>X-knappen øverst til høyre (lukk e-posten / vinduet).</summary>
        public bool VisLukk
        {
            get => LukkKnapp.Visibility == Visibility.Visible;
            set => LukkKnapp.Visibility = value ? Visibility.Visible : Visibility.Collapsed;
        }

        /// <summary>Innholdet i e-posten med denne ID-en, hvis det alt er hentet (så Svar slipper å hente igjen).</summary>
        public MessageBody? Innhold(string id) => _innholdId == id ? _innhold : null;

        /// <summary>Den nyeste e-posten i samtalen som vises (eller den som vises når det bare er én).</summary>
        public MessageSummary? Nyeste => _samtale.Count > 0 ? _samtale[_samtale.Count - 1] : _apen?.Epost;

        // =====================================================================
        // Vise
        // =====================================================================

        public void VisIngen()
        {
            _apen = null;
            _kladd = null;
            _versjon++;
            _samtale = Array.Empty<MessageSummary>();
            LukkBilde();
            LeserTom.Visibility = Visibility.Visible;
            LeserInnhold.Visibility = Visibility.Collapsed;
            Claude.Visibility = Visibility.Collapsed;
            OppdaterVerktoy();
        }

        /// <summary>
        /// Viser e-posten. <paramref name="samtale"/> er alle e-postene i samme samtale som er hentet
        /// (med denne); har den flere enn én, vises de andre som kort.
        /// </summary>
        public async Task VisAsync(EpostRad rad, IReadOnlyList<MessageSummary>? samtale = null, bool serverKladd = false)
        {
            _apen = rad;
            _kladd = null;
            _serverKladd = serverKladd;
            int versjon = ++_versjon;

            List<MessageSummary> alle = (samtale ?? Array.Empty<MessageSummary>())
                .GroupBy(m => string.IsNullOrEmpty(m.MessageId) ? m.Id : m.MessageId!)
                .Select(g => g.FirstOrDefault(m => m.Id == rad.Id) ?? g.First())
                .OrderBy(m => m.Date)
                .ToList();
            if (!alle.Any(m => m.Id == rad.Id))
            {
                alle = new List<MessageSummary> { rad.Epost };
            }
            _samtale = alle;
            _ = HentGjoremalAsync(rad, versjon);

            LeserTom.Visibility = Visibility.Collapsed;
            LeserInnhold.Visibility = Visibility.Visible;
            LeserFeil.Visibility = Visibility.Collapsed;
            LeserEmne.Text = rad.Emne;
            LeserDato.Text = Datotekst.Lang(rad.Epost.Date);
            LeserAvatar.Background = rad.AvatarPensel;
            LeserInitialer.Text = rad.Initialer;
            // Eget svar-ikon og «…» på kortet bare i samtaler (ellers står de samme knappene rett over)
            Visibility kortknapper = alle.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
            KortSvarKnapp.Visibility = kortknapper;
            KortFlereKnapp.Visibility = kortknapper;
            ByggBobler(rad.Epost, alle: false);
            ByggKort();
            ByggUtkastkort();
            LukkBilde();
            Tillegg.Children.Clear();
            // «Vis original» på invitasjonskortet gjelder bare e-posten den ble trykket på
            if (_urortFor != rad.Id)
            {
                _visInvitasjonUrort = false;
            }
            _urortFor = rad.Id;
            _ryddInvitasjon = false;
            _ryddetLinje = null;
            Claude.Visibility = ClaudeAktiv && !serverKladd ? Visibility.Visible : Visibility.Collapsed;
            if (ClaudeAktiv && !serverKladd)
            {
                ClaudeForEpost?.Invoke(this, rad);
            }
            Vedlegg.Children.Clear();
            AvmeldRad.Visibility = Visibility.Collapsed;
            _avmeld = null;
            Visning.Visibility = Visibility.Visible;
            Visning.Opacity = 0;
            LasterRing.IsActive = true;
            OppdaterVerktoy();

            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null)
            {
                // Kontoen er fjernet: ellers står lasteringen og går, og leseren er tom
                LasterRing.IsActive = false;
                Visning.Visibility = Visibility.Collapsed;
                LeserFeilTekst.Text = "Kontoen denne e-posten kom til, finnes ikke lenger i Brev, så innholdet kan ikke hentes.";
                LeserFeil.Visibility = Visibility.Visible;
                return;
            }
            _ = Mappebuffer.HentAsync(konto);

            try
            {
                MessageBody innhold;
                if (_innholdId == rad.Id && _innhold != null)
                {
                    innhold = _innhold;
                }
                else
                {
                    try
                    {
                        // E-posten du nettopp åpnet, går foran alt annet som venter hos kontoen
                        using (MailService.Med(MailPrioritet.Forst))
                        {
                            innhold = await Epost.Tjeneste.FetchBodyAsync(konto, rad.Epost);
                        }
                        Soklager.LeggTekst(rad.Epost, innhold);
                    }
                    catch (Exception) when (Soklager.Innhold(rad.Epost) is MessageBody lagret)
                    {
                        // Serveren svarer ikke, eller e-posten er flyttet siden søket fant den: vis det som ligger på PC-en
                        // (tekst uten bilder og vedlegg)
                        innhold = lagret;
                    }
                }
                if (versjon != _versjon)
                {
                    return;
                }
                _innholdId = rad.Id;
                _innhold = innhold;
                ByggVedlegg(rad, konto, innhold);
                if (!serverKladd)
                {
                    ByggTillegg(rad, konto, innhold, versjon);
                }
                await VisHtmlAsync(EpostHtml.Lag(innhold, rad.Epost.FromDisplay), versjon);
                if (!serverKladd && versjon == _versjon)
                {
                    _ = HentAvmeldingAsync(rad, konto, versjon);
                }
            }
            catch (Exception feil)
            {
                if (versjon != _versjon)
                {
                    return;
                }
                LasterRing.IsActive = false;
                Visning.Visibility = Visibility.Collapsed;
                // Norsk tekst med feilkode, og lagret i app_feil så Claude finner den (gjennomgang 21.12.2026)
                string kode = Feilbanner.Kode(feil);
                Logg.Feil("Hente innholdet i e-posten", feil);
                Feillogg.Send("Lese e-post", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["kode"] = kode, ["feil"] = feil.ToString() });
                LeserFeilTekst.Text = Feiltekst.Norsk(feil) + "\nFeilkode: " + kode;
                LeserFeil.Visibility = Visibility.Visible;
            }
        }

        /// <summary>Viser en kladd på PC-en (Kladd eller Utboks): mottakerne, vedleggene og teksten.</summary>
        public async Task VisKladdAsync(Kladd kladd, EpostRad rad)
        {
            _apen = rad;
            _kladd = kladd;
            _serverKladd = false;
            int versjon = ++_versjon;
            _samtale = Array.Empty<MessageSummary>();

            LeserTom.Visibility = Visibility.Collapsed;
            LeserInnhold.Visibility = Visibility.Visible;
            LeserFeil.Visibility = Visibility.Collapsed;
            LeserEmne.Text = string.IsNullOrWhiteSpace(kladd.Emne) ? "(uten emne)" : kladd.Emne;
            LeserDato.Text = (kladd.Status == KladdStatus.Planlagt
                    ? "Sendes " + (kladd.SendSenere is DateTimeOffset naar ? Utsatt.Beskriv(naar) : "senere") + " · "
                    : kladd.Status == KladdStatus.Utboks ? "I Utboks · " : "Kladd · ") + Datotekst.Lang(kladd.Endret);
            Account? konto = Epost.Finn(kladd.KontoId);
            LeserAvatar.Background = new SolidColorBrush(Farger.Konto(konto?.ColorIndex ?? 0));
            LeserInitialer.Text = Farger.Initialer(konto == null ? "?" : Epost.Navn(konto));
            KortSvarKnapp.Visibility = Visibility.Collapsed;
            KortFlereKnapp.Visibility = Visibility.Collapsed;
            Claude.Visibility = Visibility.Collapsed;
            ForKort.Children.Clear();
            EtterKort.Children.Clear();
            Utkast.Children.Clear();
            Tillegg.Children.Clear();
            LukkBilde();
            SvarRad.Visibility = Visibility.Collapsed;

            Bobler.Children.Clear();
            Bobler.Children.Add(new TextBlock { Text = "Til", Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
            foreach (EmailAddress a in kladd.Til.Concat(kladd.Kopi).Concat(kladd.Blindkopi))
            {
                Bobler.Children.Add(NavneBoble(a.Name, a.Address, avsender: false));
            }
            if (kladd.Til.Count + kladd.Kopi.Count + kladd.Blindkopi.Count == 0)
            {
                Bobler.Children.Add(new TextBlock { Text = "ingen ennå", Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
            }

            AvmeldRad.Visibility = Visibility.Collapsed;
            _avmeld = null;
            Vedlegg.Children.Clear();
            foreach (KladdVedlegg v in kladd.Vedlegg.Where(v => v.InniTeksten == null))
            {
                Vedlegg.Children.Add(KladdVedleggskort(kladd, v));
            }

            OppdaterVerktoy();
            Visning.Visibility = Visibility.Visible;
            Visning.Opacity = 0;
            LasterRing.IsActive = true;

            string html = string.IsNullOrWhiteSpace(kladd.Html) ? MessageComposer.TextToHtml(kladd.Tekst ?? "") : kladd.Html;
            if (kladd.Status == KladdStatus.Utboks && !string.IsNullOrWhiteSpace(kladd.SendFeil))
            {
                html = "<div style=\"opacity:.7; margin-bottom: 12px\">" + MessageComposer.TextToHtml(
                    (Utsending.VenterPaaDeg(kladd)
                        ? "Sendingen brøt mens e-posten ble levert, så den kan være kommet fram. Den sendes ikke på nytt av seg selv – trykk «Send nå» for å sende den igjen. Sist: "
                        : kladd.Usikker
                        ? "Sendingen brøt mens e-posten ble levert. Brev sjekker Sendt før nytt forsøk, så den ikke sendes to ganger. Sist: "
                        : "Venter i Utboks og prøves hvert minutt. Sist: ") + kladd.SendFeil) + "</div>" + html;
            }
            if (kladd.Original != null && !kladd.SitatFjernet)
            {
                html += "<br><div style=\"opacity:.6\">" + MessageComposer.TextToHtml(
                    (kladd.Type == KladdType.Videresend ? "Videresender e-post fra " : "Svar på e-post fra ")
                    + kladd.Original.FromDisplay + " (" + Datotekst.Lang(kladd.Original.Date) + ")") + "</div>";
            }
            // Bildene som står inni teksten, vises der de står
            var bilder = new Dictionary<string, InlineImage>(StringComparer.Ordinal);
            foreach (KladdVedlegg v in kladd.Vedlegg.Where(v => v.InniTeksten != null && html.Contains("cid:" + v.InniTeksten, StringComparison.Ordinal)))
            {
                try
                {
                    bilder[v.InniTeksten!] = new InlineImage(v.InniTeksten!, v.Type, await File.ReadAllBytesAsync(KladdLager.VedleggsSti(kladd, v)));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lese bilde i kladden", feil);
                }
            }
            if (versjon != _versjon)
            {
                return;
            }
            await VisHtmlAsync(EpostHtml.Lag(new MessageBody { Html = "<div style=\"font-family:'Segoe UI',sans-serif\">" + html + "</div>", InlineImages = bilder }), versjon);
        }

        /// <summary>Lest/ulest og festet på knappene, og hvilke knapper som vises (e-post eller kladd).</summary>
        public void OppdaterVerktoy()
        {
            EpostRad? rad = _apen;
            bool har = rad != null;
            bool kladd = _kladd != null || _serverKladd;

            Handlinger.Visibility = kladd ? Visibility.Collapsed : Visibility.Visible;
            KladdHandlinger.Visibility = kladd ? Visibility.Visible : Visibility.Collapsed;
            SendNaaKnapp.Visibility = _kladd?.Status is KladdStatus.Utboks or KladdStatus.Planlagt ? Visibility.Visible : Visibility.Collapsed;
            FortsettKnapp.IsEnabled = har && (_kladd == null || !Utsending.SendesNaa(_kladd));
            ForkastKnapp.IsEnabled = har;

            ArkiverKnapp.IsEnabled = har;
            // Åpnet fra Søppelpost: «Ikke spam» står der Arkiver ellers står (som iPhone/Mac 21.12.2026)
            bool spam = rad != null && SpecialFolders.IsSpamName(rad.Epost.Folder);
            ArkiverKnapp.Visibility = spam ? Visibility.Collapsed : Visibility.Visible;
            IkkeSpamKnapp.Visibility = spam ? Visibility.Visible : Visibility.Collapsed;
            IkkeSpamKnapp.IsEnabled = har;
            SlettKnapp.IsEnabled = har;
            FestKnapp.IsEnabled = har;
            LestKnapp.IsEnabled = har;
            UtsettKnapp.IsEnabled = har;
            FlereKnapp.IsEnabled = har;
            SvarKnapp.IsEnabled = har;
            VideresendKnapp.IsEnabled = har;
            SvarAllePil.Visibility = rad != null && FlereMottakere(rad.Epost) ? Visibility.Visible : Visibility.Collapsed;

            bool festet = rad?.ErFestet == true;
            FestIkon.Glyph = festet ? "" : "";
            string festTekst = festet ? "Løsne" : "Fest";
            ToolTipService.SetToolTip(FestKnapp, festTekst + " (S)");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(FestKnapp, festTekst);

            bool lest = rad?.ErLest != false;
            LestIkon.Glyph = lest ? "" : "";
            string lestTekst = lest ? "Merk som ulest" : "Merk som lest";
            ToolTipService.SetToolTip(LestKnapp, lestTekst + " (U)");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(LestKnapp, lestTekst);
        }

        /// <summary>«Svar alle» gir mening: flere enn én å svare til (utenom deg selv).</summary>
        public static bool FlereMottakere(MessageSummary epost)
        {
            var egne = new HashSet<string>(Epost.Alle.Select(k => k.Email), StringComparer.OrdinalIgnoreCase);
            int andre = epost.To.Concat(epost.Cc)
                .Select(a => a.Address)
                .Where(a => !string.IsNullOrWhiteSpace(a) && !egne.Contains(a) && !string.Equals(a, epost.FromAddress, StringComparison.OrdinalIgnoreCase))
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .Count();
            return andre > 0;
        }

        // =====================================================================
        // Samtalen som kort
        // =====================================================================

        private void ByggKort()
        {
            ForKort.Children.Clear();
            EtterKort.Children.Clear();
            if (_apen == null || _samtale.Count <= 1)
            {
                SvarRad.Visibility = Visibility.Collapsed;
                return;
            }
            bool etter = false;
            foreach (MessageSummary m in _samtale)
            {
                if (m.Id == _apen.Id)
                {
                    etter = true;
                    continue;
                }
                (etter ? EtterKort : ForKort).Children.Add(SammenfoldetKort(m));
            }
            SvarRad.Visibility = Visibility.Visible;
            MessageSummary? nyeste = Nyeste;
            SvarAlleNyeste.Visibility = nyeste != null && FlereMottakere(nyeste) ? Visibility.Visible : Visibility.Collapsed;
        }

        /// <summary>Ett kort foldet sammen til én linje: navn · første linje · dato. Klikk folder det ut.</summary>
        private UIElement SammenfoldetKort(MessageSummary epost)
        {
            string navn = string.IsNullOrWhiteSpace(epost.FromDisplay) ? "(ukjent avsender)" : epost.FromDisplay;
            var innhold = new Grid { ColumnSpacing = 10 };
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            string nokkel = string.IsNullOrWhiteSpace(epost.FromAddress) ? navn : epost.FromAddress;
            var avatar = new Border
            {
                Width = 22,
                Height = 22,
                CornerRadius = new CornerRadius(11),
                Background = new SolidColorBrush(Farger.Avatar(nokkel)),
                Child = new TextBlock
                {
                    Text = Farger.Initialer(navn),
                    FontSize = 9,
                    Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center,
                },
            };
            innhold.Children.Add(avatar);

            var navnTekst = new TextBlock
            {
                Text = navn,
                FontWeight = epost.IsRead ? Microsoft.UI.Text.FontWeights.Normal : Microsoft.UI.Text.FontWeights.SemiBold,
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap,
                MaxWidth = 220,
            };
            Grid.SetColumn(navnTekst, 1);
            innhold.Children.Add(navnTekst);

            // Forhåndsvisningen kan kuttes, som i lista
            var forste = new TextBlock
            {
                Text = (epost.Preview ?? "").Replace("\r", " ").Replace("\n", " ").Trim(),
                Opacity = 0.6,
                MaxLines = 1,
                TextWrapping = TextWrapping.NoWrap,
                TextTrimming = TextTrimming.CharacterEllipsis, // kutt-ok: forhåndsvisning av e-posten, som i Mail
                VerticalAlignment = VerticalAlignment.Center,
            };
            Grid.SetColumn(forste, 2);
            innhold.Children.Add(forste);

            var dato = new TextBlock
            {
                Text = Datotekst.Liste(epost.Date),
                FontSize = 12,
                Opacity = 0.6,
                VerticalAlignment = VerticalAlignment.Center,
            };
            Grid.SetColumn(dato, 3);
            innhold.Children.Add(dato);

            var kort = new Button
            {
                Content = innhold,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(10, 6, 12, 6),
                CornerRadius = new CornerRadius(8),
                Background = Tema.Pensel("TemaKort"),
            };
            ToolTipService.SetToolTip(kort, "Vis e-posten fra " + navn);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(kort, "E-post fra " + navn + ", " + Datotekst.Lang(epost.Date));
            kort.Click += (_, _) => FoldUt(epost);
            return kort;
        }

        private void FoldUt(MessageSummary epost)
        {
            EpostRad rad = FinnRad?.Invoke(epost) ?? new EpostRad(epost, Epost.Finn(epost.AccountId));
            IReadOnlyList<MessageSummary> samtale = _samtale;
            _ = VisAsync(rad, samtale);
            EpostVist?.Invoke(this, rad);
        }

        private EpostRad? NyesteRad()
        {
            MessageSummary? nyeste = Nyeste;
            if (nyeste == null)
            {
                return null;
            }
            if (_apen != null && _apen.Id == nyeste.Id)
            {
                return _apen;
            }
            return FinnRad?.Invoke(nyeste) ?? new EpostRad(nyeste, Epost.Finn(nyeste.AccountId));
        }

        // =====================================================================
        // Navnebobler
        // =====================================================================

        /// <summary>Navnebobler: fra → til (og kopi). Mange mottakere: de første, så «og N til», som viser resten.</summary>
        private void ByggBobler(MessageSummary epost, bool alle)
        {
            Bobler.Children.Clear();
            Bobler.Children.Add(NavneBoble(epost.FromDisplay, epost.FromAddress, avsender: true));

            var mottakere = epost.To.Select(a => (Navn: a.Display, Adresse: a.Address, Kopi: false))
                .Concat(epost.Cc.Select(a => (Navn: a.Display, Adresse: a.Address, Kopi: true)))
                .ToList();
            if (mottakere.Count == 0)
            {
                return;
            }

            Bobler.Children.Add(new TextBlock { Text = "→", Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
            int vis = alle ? mottakere.Count : Math.Min(MaksBobler, mottakere.Count);
            bool kopiStartet = false;
            for (int i = 0; i < vis; i++)
            {
                var m = mottakere[i];
                if (m.Kopi && !kopiStartet)
                {
                    kopiStartet = true;
                    Bobler.Children.Add(new TextBlock { Text = "Kopi:", Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
                }
                Bobler.Children.Add(NavneBoble(m.Navn, m.Adresse, avsender: false));
            }
            if (vis < mottakere.Count)
            {
                var flere = new HyperlinkButton { Content = "og " + (mottakere.Count - vis) + " til", Padding = new Thickness(4, 2, 4, 2) };
                flere.Click += (_, _) => ByggBobler(epost, alle: true);
                Bobler.Children.Add(flere);
            }
        }

        private static UIElement NavneBoble(string navn, string adresse, bool avsender)
        {
            var boble = new Border
            {
                CornerRadius = new CornerRadius(11),
                Padding = new Thickness(9, 3, 9, 3),
                Background = Tema.Pensel(avsender ? "TemaNavn" : "TemaBoble"),
                Child = new TextBlock
                {
                    Text = string.IsNullOrWhiteSpace(navn) ? adresse : navn,
                    FontSize = 13,
                    TextWrapping = TextWrapping.Wrap,
                    IsTextSelectionEnabled = true,
                },
            };
            if (!string.IsNullOrWhiteSpace(adresse))
            {
                ToolTipService.SetToolTip(boble, adresse);
            }
            return boble;
        }

        // =====================================================================
        // Vedlegg
        // =====================================================================

        private void ByggVedlegg(EpostRad rad, Account konto, MessageBody innhold)
        {
            Vedlegg.Children.Clear();
            var kort = new List<(AttachmentInfo Vedlegg, Button Kort)>();
            foreach (AttachmentInfo vedlegg in innhold.Attachments)
            {
                UIElement element = Vedleggskort(rad, konto, vedlegg);
                Vedlegg.Children.Add(element);
                if (element is Button knapp)
                {
                    kort.Add((vedlegg, knapp));
                }
            }
            if (kort.Count > 0)
            {
                _ = HentVedleggslinjerAsync(rad, konto, kort, _versjon);
            }
        }

        // Vedleggslinjene (som iPhone/Mac 18.12.2026): sha256 → linje (tom = spurt, ingenting å vise), og
        // e-post + del → sha256, så fila bare hentes og regnes én gang mens Brev er åpen.
        private static readonly Dictionary<string, string> Vedleggslinjer = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private static readonly Dictionary<string, string> VedleggSha = new Dictionary<string, string>(StringComparer.Ordinal);

        /// <summary>Bare dokumenter som kan være lest av serveren (PDF, bilde, EHF/XML) og som ikke er for store.</summary>
        private static bool KanHaLinje(AttachmentInfo vedlegg)
        {
            if (vedlegg.Size <= 200 || vedlegg.Size > 8_000_000)
            {
                return false;
            }
            string type = (vedlegg.ContentType ?? "").ToLowerInvariant();
            string endelse = Path.GetExtension(vedlegg.Name ?? "").ToLowerInvariant();
            return type.Contains("pdf") || type.StartsWith("image/", StringComparison.Ordinal) || type.Contains("xml")
                || endelse is ".pdf" or ".xml" or ".jpg" or ".jpeg" or ".png" or ".heic";
        }

        /// <summary>
        /// Liten grå linje under filnavnet: hva som er lest i vedlegget og Fiken-status («Faktura LO Media ·
        /// 18 818,75 kr · forfall 30.10 · Ført i Fiken»). Ingen linje når serveren ikke har noe. Stille ved feil.
        /// </summary>
        private async Task HentVedleggslinjerAsync(EpostRad rad, Account konto, List<(AttachmentInfo Vedlegg, Button Kort)> kort, int versjon)
        {
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            try
            {
                var funnet = new List<(string Sha, Button Kort)>();
                foreach ((AttachmentInfo vedlegg, Button knapp) in kort)
                {
                    if (!KanHaLinje(vedlegg))
                    {
                        continue;
                    }
                    string nokkel = rad.Id + "|" + vedlegg.PartId;
                    if (!VedleggSha.TryGetValue(nokkel, out string? sha))
                    {
                        byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                        sha = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(data)).ToLowerInvariant();
                        VedleggSha[nokkel] = sha;
                    }
                    if (versjon != _versjon)
                    {
                        return; // En annen e-post vises nå
                    }
                    funnet.Add((sha, knapp));
                }
                List<string> nye = funnet.Select(f => f.Sha).Distinct().Where(s => !Vedleggslinjer.ContainsKey(s)).ToList();
                if (nye.Count > 0)
                {
                    Dictionary<string, string> svar = await Kontohenting.Synk.VedleggInfoAsync(nye);
                    foreach (string s in nye)
                    {
                        Vedleggslinjer[s] = svar.TryGetValue(s, out string? linje) ? linje : "";
                    }
                }
                if (versjon != _versjon)
                {
                    return;
                }
                foreach ((string sha, Button knapp) in funnet)
                {
                    if (Vedleggslinjer.TryGetValue(sha, out string? linje) && linje.Length > 0 && knapp.Tag is StackPanel tekster)
                    {
                        tekster.Children.Add(new TextBlock { Text = linje, FontSize = 12, Opacity = 0.6, TextWrapping = TextWrapping.Wrap, MaxWidth = 260 });
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente linjene under vedleggene", feil);
            }
        }

        internal static string Ikon(string? type)
        {
            string t = (type ?? "").ToLowerInvariant();
            return t.StartsWith("image/", StringComparison.Ordinal) ? ""
                : t.Contains("pdf") ? ""
                : t.Contains("calendar") ? ""
                : "";
        }

        /// <summary>Et vedleggskort: ikon, navn og størrelse. Navnet kuttes aldri – det brytes.</summary>
        public static Button LagVedleggskort(string navn, long storrelse, string? type)
        {
            bool program = Vedleggsvern.ErFarlig(navn);
            var innhold = new Grid { ColumnSpacing = 10 };
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.Children.Add(new FontIcon { Glyph = Ikon(type), FontSize = 20, VerticalAlignment = VerticalAlignment.Center });
            var tekster = new StackPanel { Spacing = 1 };
            Grid.SetColumn(tekster, 1);
            tekster.Children.Add(new TextBlock { Text = navn, TextWrapping = TextWrapping.Wrap, MaxWidth = 260 });
            tekster.Children.Add(new TextBlock { Text = Datotekst.Storrelse(storrelse), FontSize = 12, Opacity = 0.6 });
            if (program)
            {
                // Skisse 4 A (Tor 21.12.2026): programfiler åpnes aldri, bare «Vis i mappe»
                tekster.Children.Add(new TextBlock
                {
                    Text = "Programfil · åpnes ikke, vises i mappa",
                    FontSize = 12,
                    TextWrapping = TextWrapping.Wrap,
                    Foreground = Tema.Oransje,
                });
            }
            innhold.Children.Add(tekster);

            var kort = new Button
            {
                Content = innhold,
                Padding = new Thickness(10, 8, 12, 8),
                HorizontalContentAlignment = HorizontalAlignment.Left,
                Tag = tekster, // linja om hva som er lest i fila legges her (HentVedleggslinjerAsync)
            };
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(kort, "Vedlegg " + navn);
            return kort;
        }

        private UIElement Vedleggskort(EpostRad rad, Account konto, AttachmentInfo vedlegg)
        {
            string navn = string.IsNullOrWhiteSpace(vedlegg.Name) ? "Vedlegg" : vedlegg.Name;
            Button kort = LagVedleggskort(navn, vedlegg.Size, vedlegg.ContentType);
            bool program = Vedleggsvern.ErFarlig(navn);
            ToolTipService.SetToolTip(kort, program
                ? "Programfil: lagres i Nedlastinger og vises i mappa, men åpnes ikke. Høyreklikk for Lagre som."
                : PdfVindu.ErPdf(navn, vedlegg.ContentType) ? "Åpne " + navn + ". Høyreklikk for Lagre som."
                : "Åpne " + navn + " (lagres i Nedlastinger). Høyreklikk for Lagre som.");
            // Bilder vises i hele leseren med Lagre og Kopier (som iPhone/Mac); alt annet åpnes i programmet Windows bruker
            kort.Click += (_, _) => _ = ErBilde(vedlegg) ? VisBildeAsync(rad, konto, vedlegg) : AapneVedleggAsync(kort, rad, konto, vedlegg, navn);

            var meny = new MenuFlyout();
            var aapne = new MenuFlyoutItem { Text = program ? "Vis i mappe" : "Åpne", Icon = new FontIcon { Glyph = "" } };
            aapne.Click += (_, _) => _ = AapneVedleggAsync(kort, rad, konto, vedlegg, navn);
            var lagreSom = new MenuFlyoutItem { Text = "Lagre som", Icon = new FontIcon { Glyph = "" } };
            lagreSom.Click += (_, _) => _ = LagreVedleggSomAsync(kort, rad, konto, vedlegg, navn);
            meny.Items.Add(aapne);
            meny.Items.Add(lagreSom);
            kort.ContextFlyout = meny;
            return kort;
        }

        private UIElement KladdVedleggskort(Kladd kladd, KladdVedlegg vedlegg)
        {
            Button kort = LagVedleggskort(vedlegg.Navn, vedlegg.Storrelse, vedlegg.Type);
            ToolTipService.SetToolTip(kort, "Åpne " + vedlegg.Navn);
            kort.Click += (_, _) => AapneFil(KladdLager.VedleggsSti(kladd, vedlegg));
            return kort;
        }

        private void AapneFil(string sti)
        {
            try
            {
                Vedleggsvern.AapneTrygt(sti);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Åpne vedlegg", feil);
            }
        }

        /// <summary>PDF: i Brevs eget vindu. Ellers lagres vedlegget i Nedlastinger og åpnes med programmet Windows bruker for filtypen.</summary>
        private async Task AapneVedleggAsync(Button kort, EpostRad rad, Account konto, AttachmentInfo vedlegg, string navn)
        {
            kort.IsEnabled = false;
            try
            {
                byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                // PDF-er åpnes i Brevs eget vindu (Lagre står der), aldri i nettleseren (Tor 26.12.2026)
                if (!Vedleggsvern.ErFarlig(navn) && PdfVindu.ErPdf(navn, vedlegg.ContentType, data))
                {
                    PdfVindu.Aapne(navn, data);
                    return;
                }
                string sti = LedigFilnavn(Appmapper.Nedlastinger, KladdLager.TryggtFilnavn(navn));
                await File.WriteAllBytesAsync(sti, data);
                Vedleggsvern.MerkFraInternett(sti);
                bool baresVist = Vedleggsvern.AapneTrygt(sti);
                Melding?.Invoke(this, new Varsel(baresVist
                    ? "Programfil – åpnes ikke fra Brev. Lagret i Nedlastinger som «" + Path.GetFileName(sti) + "»"
                    : "Lagret i Nedlastinger som «" + Path.GetFileName(sti) + "»"));
            }
            catch (Exception feil)
            {
                VisVedleggsfeil(feil);
            }
            finally
            {
                kort.IsEnabled = true;
            }
        }

        private async Task LagreVedleggSomAsync(Button kort, EpostRad rad, Account konto, AttachmentInfo vedlegg, string navn)
        {
            try
            {
                string filnavn = KladdLager.TryggtFilnavn(navn);
                string endelse = Path.GetExtension(filnavn);
                if (string.IsNullOrEmpty(endelse))
                {
                    endelse = ".bin";
                }
                var velger = new FileSavePicker
                {
                    SuggestedStartLocation = PickerLocationId.Downloads,
                    SuggestedFileName = Path.GetFileNameWithoutExtension(filnavn),
                };
                velger.FileTypeChoices.Add("Vedlegg", new List<string> { endelse });
                WinRT.Interop.InitializeWithWindow.Initialize(velger, App.Vindushandtak);

                StorageFile? fil = await velger.PickSaveFileAsync();
                if (fil == null)
                {
                    return;
                }
                kort.IsEnabled = false;
                byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                await FileIO.WriteBytesAsync(fil, data);
                Vedleggsvern.MerkFraInternett(fil.Path);
                Melding?.Invoke(this, new Varsel("Lagret som «" + fil.Name + "»"));
            }
            catch (Exception feil)
            {
                VisVedleggsfeil(feil);
            }
            finally
            {
                kort.IsEnabled = true;
            }
        }

        /// <summary>Feil med vedlegg: i feilbanneret (Tor 13.12.2026), ikke som boble.</summary>
        private static void VisVedleggsfeil(Exception feil) => Feilbanner.Vis("Vedlegg", feil);

        private static string LedigFilnavn(string mappe, string filnavn)
        {
            Directory.CreateDirectory(mappe);
            string sti = Path.Combine(mappe, filnavn);
            string start = Path.GetFileNameWithoutExtension(filnavn);
            string endelse = Path.GetExtension(filnavn);
            for (int n = 2; File.Exists(sti); n++)
            {
                sti = Path.Combine(mappe, start + " (" + n + ")" + endelse);
            }
            return sti;
        }

        // =====================================================================
        // Meld av (List-Unsubscribe), som Brev på iPhone og Mac
        // =====================================================================

        private sealed record AvmeldStatus(string Tekst, Uri? Side);

        private static readonly Dictionary<string, AvmeldLenker> Avmeldinger = new Dictionary<string, AvmeldLenker>(StringComparer.Ordinal);
        private static readonly Dictionary<string, AvmeldStatus> AvmeldStatuser = new Dictionary<string, AvmeldStatus>(StringComparer.Ordinal);
        private static readonly System.Net.Http.HttpClient AvmeldKlient = new System.Net.Http.HttpClient { Timeout = TimeSpan.FromSeconds(20) };
        private AvmeldLenker? _avmeld;

        /// <summary>Henter avmeldingslenkene i hodet på e-posten og viser «Meld av» når de finnes. Stille ved feil.</summary>
        private async Task HentAvmeldingAsync(EpostRad rad, Account konto, int versjon)
        {
            try
            {
                if (!Avmeldinger.TryGetValue(rad.Id, out AvmeldLenker? lenker))
                {
                    lenker = await Epost.Tjeneste.FetchUnsubscribeAsync(konto, rad.Epost);
                    Avmeldinger[rad.Id] = lenker;
                }
                if (versjon != _versjon || !lenker.Finnes)
                {
                    return;
                }
                _avmeld = lenker;
                AvmeldRad.Visibility = Visibility.Visible;
                VisAvmelding(rad.Id);
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente avmeldingslenkene", feil);
            }
        }

        /// <summary>Knappen «Meld av», eller hvordan det gikk når den alt er trykket for denne e-posten.</summary>
        private void VisAvmelding(string id)
        {
            AvmeldStatuser.TryGetValue(id, out AvmeldStatus? status);
            AvmeldRing.IsActive = false;
            AvmeldRing.Visibility = Visibility.Collapsed;
            AvmeldKnapp.Visibility = status == null ? Visibility.Visible : Visibility.Collapsed;
            AvmeldTekst.Text = status?.Tekst ?? "";
            AvmeldTekst.Visibility = status == null ? Visibility.Collapsed : Visibility.Visible;
            AvmeldSide.Visibility = status?.Side != null ? Visibility.Visible : Visibility.Collapsed;
        }

        private void Avmeld_Click(object sender, RoutedEventArgs e) => _ = MeldAvAsync();

        private void AvmeldSide_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null && AvmeldStatuser.TryGetValue(_apen.Id, out AvmeldStatus? status) && status.Side != null)
            {
                _ = Epost.AapneINettleserAsync(status.Side);
            }
        }

        /// <summary>
        /// «Meld av»: tar avsenderen imot avmelding med ett trykk (RFC 8058), gjøres det i bakgrunnen. Ellers må
        /// avmeldingen bekreftes på avsenderens side («Åpne siden»), eller den står klar som e-post i skrivevinduet
        /// – Brev på Windows sender aldri noe av seg selv.
        /// </summary>
        private async Task MeldAvAsync()
        {
            EpostRad? rad = _apen;
            AvmeldLenker? lenker = _avmeld;
            if (rad == null || lenker == null)
            {
                return;
            }
            string id = rad.Id;
            AvmeldKnapp.Visibility = Visibility.Collapsed;
            AvmeldRing.Visibility = Visibility.Visible;
            AvmeldRing.IsActive = true;
            AvmeldTekst.Text = "Melder deg av";
            AvmeldTekst.Visibility = Visibility.Visible;

            AvmeldStatus status;
            try
            {
                Uri? side = lenker.Https.FirstOrDefault();
                if (lenker.EttTrykk && side != null && side.Scheme == Uri.UriSchemeHttps && await EttTrykkAsync(side))
                {
                    status = new AvmeldStatus("Du er meldt av " + rad.Avsender, null);
                }
                else if (side != null)
                {
                    status = new AvmeldStatus("Avmeldingen må bekreftes på siden til avsenderen", side);
                }
                else if (lenker.Mailto.FirstOrDefault() is Uri post && Avmelding.Mottaker(post) is string til)
                {
                    Skrivevindu.Aapne(new Kladd
                    {
                        KontoId = rad.Epost.AccountId,
                        Type = KladdType.Ny,
                        Til = new List<EmailAddress> { new EmailAddress("", til) },
                        Emne = Avmelding.Emne(post),
                    });
                    status = new AvmeldStatus("Avmeldingen står klar i skrivevinduet. Du sender selv.", null);
                }
                else
                {
                    status = new AvmeldStatus("Fant ingen måte å melde av på.", null);
                }
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Meld av", feil, MeldAvAsync);
                if (_apen?.Id == id)
                {
                    VisAvmelding(id);
                }
                return;
            }
            AvmeldStatuser[id] = status;
            if (_apen?.Id == id)
            {
                VisAvmelding(id);
            }
        }

        /// <summary>Ett-trykks avmelding: POST «List-Unsubscribe=One-Click» til adressen i hodet. Sann når avsenderen svarte OK.</summary>
        private static async Task<bool> EttTrykkAsync(Uri adresse)
        {
            try
            {
                using var innhold = new System.Net.Http.FormUrlEncodedContent(new[] { new KeyValuePair<string, string>("List-Unsubscribe", "One-Click") });
                using System.Net.Http.HttpResponseMessage svar = await AvmeldKlient.PostAsync(adresse, innhold);
                return svar.IsSuccessStatusCode;
            }
            catch (Exception feil) when (feil is System.Net.Http.HttpRequestException or TaskCanceledException)
            {
                return false; // Da må siden bekreftes for hånd
            }
        }

        // =====================================================================
        // Visningen (WebView2)
        // =====================================================================

        private async Task<bool> SikreVisningAsync()
        {
            if (_visningKlar)
            {
                return true;
            }
            try
            {
                await Visning.EnsureCoreWebView2Async();
                CoreWebView2 kjerne = Visning.CoreWebView2;
                CoreWebView2Settings valg = kjerne.Settings;
                valg.IsScriptEnabled = false;
                valg.AreDefaultScriptDialogsEnabled = false;
                valg.IsWebMessageEnabled = false;
                valg.AreDevToolsEnabled = false;
                valg.AreBrowserAcceleratorKeysEnabled = false;
                valg.IsStatusBarEnabled = true;
                valg.IsZoomControlEnabled = true;
                valg.IsGeneralAutofillEnabled = false;
                valg.IsPasswordAutosaveEnabled = false;
                try
                {
                    // Lys, selv om Brev er mørk: e-posten skal bruke de lyse fargene sine, og så snus de (EpostHtml). Ellers
                    // slo e-poster med egne mørke farger dem på, og ble snudd til lyse.
                    kjerne.Profile.PreferredColorScheme = CoreWebView2PreferredColorScheme.Light;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Mørk visning", feil);
                }
                kjerne.NavigationStarting += Visning_NavigationStarting;
                kjerne.NewWindowRequested += Visning_NewWindowRequested;
                // Teksten vises så snart den er klar, ikke først når alle bildene er hentet (en treg nettside kunne holde den
                // igjen). NavigationCompleted er reserven.
                kjerne.DOMContentLoaded += (_, e) => VisSiden(e.NavigationId);
                Visning.NavigationCompleted += (_, e) => VisSiden(e.NavigationId);
                _visningKlar = true;
                return true;
            }
            catch (Exception feil)
            {
                Logg.Feil("Starte visningen av e-post (WebView2)", feil);
                return false;
            }
        }

        /// <summary>Versjonen (<see cref="_versjon"/>) siden i visningen er laget for, og siden som lastes nå (0 = ingen).</summary>
        private int _sideVersjon = -1;
        private ulong _side;

        /// <summary>
        /// Viser siden når den er klar – bare når den hører til e-posten som er åpen. Blar du raskt, kommer beskjeden om den
        /// forrige etter at du har gått videre, og da stod gammel tekst under nytt navn og emne.
        /// </summary>
        private async void VisSiden(ulong side)
        {
            if (side == 0 || side != _side || _sideVersjon != _versjon)
            {
                return;
            }
            _side = 0; // én gang per side
            int versjon = _versjon;
            try
            {
                // Er e-posten selv mørk? Avgjøres før den vises, så den ikke blinker. Høyst et halvt sekund.
                await Task.WhenAny(SjekkEgenMorkAsync(), Task.Delay(500));
            }
            catch (Exception feil)
            {
                Logg.Feil("Sjekke fargene i e-posten", feil);
            }
            if (versjon != _versjon)
            {
                return;
            }
            LasterRing.IsActive = false;
            Visning.Opacity = 1;
            _ = RyddInvitasjonAsync(); // Googles gjentatte invitasjonstekst (bare når invitasjonskortet står over)
        }

        private async Task SjekkEgenMorkAsync() =>
            await Visning.CoreWebView2.ExecuteScriptAsync(EpostHtml.EgenMorkJs + ";" + EpostHtml.TemaJs(Tema.Lys));

        /// <summary>Lys eller mørk modus er byttet: e-posten som vises, følger med uten å lastes på nytt.</summary>
        private async void TemaEndret(object? sender, EventArgs e)
        {
            if (!_visningKlar)
            {
                return;
            }
            try
            {
                await Visning.CoreWebView2.ExecuteScriptAsync(EpostHtml.TemaJs(Tema.Lys));
            }
            catch (Exception feil)
            {
                Logg.Feil("Bytte modus i e-posten", feil);
            }
        }

        private async Task VisHtmlAsync(string html, int versjon)
        {
            if (!await SikreVisningAsync())
            {
                if (versjon == _versjon)
                {
                    LasterRing.IsActive = false;
                    Visning.Visibility = Visibility.Collapsed;
                    LeserFeilTekst.Text = "E-posten kan ikke vises fordi Microsoft Edge WebView2 mangler eller ikke startet. Installer «Microsoft Edge WebView2 Runtime» fra Microsoft og start Brev på nytt.";
                    LeserFeil.Visibility = Visibility.Visible;
                }
                return;
            }
            if (versjon != _versjon)
            {
                return;
            }

            // NavigateToString tar høyst 2 MB (byte, ikke tegn – æøå og bilder teller mer). Større e-post vises fra en fil.
            if (html.Length > 500_000 && System.Text.Encoding.UTF8.GetByteCount(html) > 1_500_000)
            {
                try
                {
                    string mappe = Path.Combine(Appmapper.Buffer, "sider");
                    Directory.CreateDirectory(mappe);
                    string sti = Path.Combine(mappe, "epost-" + Guid.NewGuid().ToString("N") + ".html");
                    foreach (string gammel in Directory.GetFiles(mappe, "epost*.html"))
                    {
                        try
                        {
                            File.Delete(gammel);
                        }
                        catch (IOException)
                        {
                            // Vises kanskje i et annet vindu akkurat nå
                        }
                    }
                    await File.WriteAllTextAsync(sti, html);
                    _tillattAdresse = new Uri(sti).AbsoluteUri;
                    _sideVersjon = versjon;
                    Visning.CoreWebView2.Navigate(_tillattAdresse);
                    return;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Vise stor e-post fra fil", feil);
                }
            }
            _tillattAdresse = null;
            _sideVersjon = versjon;
            Visning.NavigateToString(html);
        }

        /// <summary>Bare selve e-posten vises i Brev. Lenker åpnes i standardnettleseren.</summary>
        private void Visning_NavigationStarting(CoreWebView2 sender, CoreWebView2NavigationStartingEventArgs args)
        {
            string adresse = args.Uri ?? "";
            if (adresse.StartsWith("data:", StringComparison.OrdinalIgnoreCase)
                || adresse.StartsWith("about:", StringComparison.OrdinalIgnoreCase)
                || (_tillattAdresse != null && adresse.StartsWith(_tillattAdresse, StringComparison.OrdinalIgnoreCase)))
            {
                _side = args.NavigationId;
                return;
            }
            args.Cancel = true;
            // Bare lenker du klikker på åpnes i nettleseren. En e-post med <meta http-equiv="refresh"> skal
            // ikke kunne åpne nettleseren av seg selv bare fordi den vises.
            if (args.IsUserInitiated)
            {
                AapneUtenfor(adresse);
            }
        }

        private void Visning_NewWindowRequested(CoreWebView2 sender, CoreWebView2NewWindowRequestedEventArgs args)
        {
            args.Handled = true;
            if (args.IsUserInitiated)
            {
                AapneUtenfor(args.Uri ?? "");
            }
        }

        private static void AapneUtenfor(string adresse)
        {
            if (Uri.TryCreate(adresse, UriKind.Absolute, out Uri? uri)
                && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps || uri.Scheme == Uri.UriSchemeMailto))
            {
                _ = Epost.AapneINettleserAsync(uri);
            }
        }

        // =====================================================================
        // Knappene
        // =====================================================================

        private void Be(LeserHandling handling, EpostRad? rad = null, FolderInfo? mappe = null)
        {
            EpostRad? r = rad ?? _apen;
            if (r != null)
            {
                Handling?.Invoke(this, new LeserHandlingArgs(handling, r, mappe));
            }
        }

        private void Arkiver_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Arkiver);

        private void IkkeSpam_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.IkkeSpam);

        private void Slett_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Slett);

        private void Fest_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Fest);

        private void Lest_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Lest);

        private void Svar_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Svar);

        private void SvarAlle_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.SvarAlle);

        private void Videresend_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Videresend);

        private void SvarNyeste_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Svar, NyesteRad());

        private void SvarAlleNyeste_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.SvarAlle, NyesteRad());

        private void VideresendNyeste_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Videresend, NyesteRad());

        private void Lukk_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Lukk);

        /// <summary>Snurrende ring i mikrofonknappen mens talen gjøres om og svaret skrives.</summary>
        internal void StemmeArbeider(bool jobber) => Stemmemeny.Arbeider(StemmeKnapp, jobber);

        private void StemmeMeny_Opening(object sender, object e) => Stemmemeny.Fyll((MenuFlyout)sender);

        private void Stemme_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.Stemme);

        private void Fortsett_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.FortsettKladd);

        private void SendNaa_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.SendKladdNaa);

        private void Forkast_Click(object sender, RoutedEventArgs e) => Be(LeserHandling.ForkastKladd);

        private void ProvIgjen_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _innholdId = null;
                _ = VisAsync(_apen, _samtale, _serverKladd);
            }
        }

        // =====================================================================
        // ✦ Gjøremål (som Brev iPhone/Mac 18.12.2026)
        // =====================================================================

        private IReadOnlyList<EpostGjoremal> _gjoremal = Array.Empty<EpostGjoremal>();

        private IEnumerable<string> SamtaleIder() =>
            (_samtale.Count > 0 ? _samtale : _apen != null ? new[] { _apen.Epost } : Array.Empty<MessageSummary>())
                .Select(m => m.MessageId ?? "").Where(m => m.Length > 0);

        /// <summary>Henter gjøremålene for samtalen, og farger knappen grønn når noe ligger i Gjøreliste.</summary>
        public async Task HentGjoremalAsync(EpostRad rad, int versjon)
        {
            _gjoremal = Array.Empty<EpostGjoremal>();
            _forslag = null;
            OppdaterGjoremalKnapp();
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            try
            {
                IReadOnlyList<EpostGjoremal> liste = await Kontohenting.Synk.GjoremalForEpostAsync(SamtaleIder());
                if (versjon == _versjon && ReferenceEquals(rad, _apen))
                {
                    _gjoremal = liste;
                    OppdaterGjoremalKnapp();
                    // Ingen gjøremål ennå: har Claude et forslag? Da blir ✦ blå (som iPhone/Mac)
                    if (liste.Count == 0)
                    {
                        await HentForslagAsync(rad, versjon);
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente gjøremål for e-posten", feil); // Stille: knappen virker uten
            }
        }

        /// <summary>Etter at et gjøremål er laget: hent på nytt, så knappen blir grønn.</summary>
        public void OppdaterGjoremal()
        {
            if (_apen != null)
            {
                _ = HentGjoremalAsync(_apen, _versjon);
            }
        }

        private void OppdaterGjoremalKnapp()
        {
            bool finnes = _gjoremal.Count > 0;
            bool forslag = !finnes && _forslag != null;
            // På den mørkeblå raden i Magasin er fargene lyse i begge modusene
            GjoremalIkon.Foreground = finnes ? (_magasin ? LysGronn : Tema.Gronn)
                : forslag ? new SolidColorBrush(_magasin ? Microsoft.UI.ColorHelper.FromArgb(255, 0x7F, 0xB0, 0xFF) : Farger.Blaa)
                : _magasin ? new SolidColorBrush(Microsoft.UI.Colors.White) : Tema.Tekst;
            string hjelp = finnes ? "Ligger i Gjøreliste" : forslag ? "Claude har forslag" : "Lag gjøremål";
            ToolTipService.SetToolTip(GjoremalKnapp, hjelp);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(GjoremalKnapp, hjelp);
        }

        private void GjoremalMeny_Opening(object sender, object e)
        {
            GjoremalMeny.Items.Clear();
            if (_apen == null)
            {
                return;
            }
            EpostRad rad = _apen;
            if (_gjoremal.Count == 0)
            {
                if (_forslag is Gjoremalforslag forslag)
                {
                    FyllForslagMeny(rad, forslag);
                    return;
                }
                GjoremalMeny.Items.Add(Menypunkt("Lag gjøremål", "\uE73E", "", () => Be(LeserHandling.LagGjoremal, rad)));
                return;
            }
            foreach (EpostGjoremal g in _gjoremal)
            {
                string tilstand = g.Ferdig ? "Gjort" : g.Stroket ? "Strøket" : "Ligger i Gjøreliste";
                string poeng = g.Poeng is int p ? (g.Apent ? " · +" + p : " · ✓ " + p) : "";
                GjoremalMeny.Items.Add(new MenuFlyoutItem
                {
                    Text = tilstand + ": " + g.Tittel + poeng,
                    IsEnabled = false,
                    Icon = new FontIcon { Glyph = g.Apent ? "\uE73E" : "\uE930" },
                });
                if (!string.IsNullOrWhiteSpace(g.Notat))
                {
                    GjoremalMeny.Items.Add(new MenuFlyoutItem { Text = g.Notat!.Trim(), IsEnabled = false });
                }
            }
            GjoremalMeny.Items.Add(new MenuFlyoutSeparator());
            if (_gjoremal.Any(g => g.Apent))
            {
                GjoremalMeny.Items.Add(Menypunkt("Huk av og arkiver", "\uE930", "", () => Be(LeserHandling.Arkiver, rad)));
                GjoremalMeny.Items.Add(Menypunkt("Arkiver, behold gjøremålet", "\uE7B8", "", () => _ = ArkiverBeholdAsync(rad)));
            }
            GjoremalMeny.Items.Add(Menypunkt("Åpne i Gjøreliste", "\uE8A7", "", () =>
                _ = Windows.System.Launcher.LaunchUriAsync(new Uri("https://torsparhell.github.io/kal-pdabl66y/gjoreliste/"))));
        }

        /// <summary>«Arkiver, behold gjøremålet»: databasen får beskjed først, så huker arkiveringen ikke av gjøremålet.</summary>
        private async Task ArkiverBeholdAsync(EpostRad rad)
        {
            try
            {
                await Kontohenting.Synk.BeholdGjoremalAsync(SamtaleIder());
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Arkiver, behold gjøremålet", feil, () => ArkiverBeholdAsync(rad));
                return; // Arkiverer ikke: da ville gjøremålet blitt huket av
            }
            Be(LeserHandling.Arkiver, rad);
        }

        private void FlereMeny_Opening(object sender, object e)
        {
            FlereMeny.Items.Clear();
            if (_apen == null)
            {
                return;
            }
            EpostRad rad = _apen;
            FlereMeny.Items.Add(Menypunkt("Svar alle", "", "A", () => Be(LeserHandling.SvarAlle, rad)));
            FlereMeny.Items.Add(Menypunkt("Åpne i eget vindu", "", "", () => Be(LeserHandling.EgetVindu, rad)));
            FlereMeny.Items.Add(new MenuFlyoutSeparator());
            FlereMeny.Items.Add(FlyttMeny(rad));
            // Skriv ut og Lagre som PDF, som i Brev Mac (Fil-menyen der)
            FlereMeny.Items.Add(new MenuFlyoutSeparator());
            FlereMeny.Items.Add(Menypunkt("Skriv ut", "\uE749", "Ctrl+P", () => _ = SkrivUtAsync()));
            FlereMeny.Items.Add(Menypunkt("Lagre som PDF", "\uEA90", "", () => _ = LagreSomPdfAsync(rad)));
            if (!KladdLager.ErLokal(rad.Epost))
            {
                // «Lag regel» (som Brev Mac): ny regel for avsenderen i Innstillinger → Regler, med «Spør Claude»
                FlereMeny.Items.Add(Menypunkt("Lag regel for " + rad.Epost.FromDisplay, "\uE71C", "", () =>
                {
                    ReglerSide.NyFraEpost(rad.Epost);
                    InnstillingerVindu.Vis(InnstillingerDel.Regler);
                }));
                FlereMeny.Items.Add(Menypunkt("Vis original", "\uE943", "", () => _ = VisOriginalAsync(rad)));
            }
        }

        /// <summary>
        /// «Vis original» (som Brev Mac): hele kilden til e-posten, med alle hoder, åpnet som tekstfil i Notisblokk
        /// (eller det Windows bruker for .txt).
        /// </summary>
        private async Task VisOriginalAsync(EpostRad rad)
        {
            try
            {
                Account konto = Epost.Finn(rad.Epost.AccountId)
                    ?? throw new InvalidOperationException("Kontoen e-posten kom til, finnes ikke lenger i Brev.");
                string kilde = await Epost.Tjeneste.FetchRawAsync(konto, rad.Epost);
                string mappe = Path.Combine(Path.GetTempPath(), "Brev", "original");
                Directory.CreateDirectory(mappe);
                string emne = rad.Epost.Subject.Length > 0 ? rad.Epost.Subject : "E-post";
                string fil = Path.Combine(mappe, Path.GetFileNameWithoutExtension(KladdLager.TryggtFilnavn(emne + ".txt")) + " (original).txt");
                await File.WriteAllTextAsync(fil, kilde);
                Process.Start(new ProcessStartInfo(fil) { UseShellExecute = true });
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Vis original", feil, () => VisOriginalAsync(rad));
            }
        }

        /// <summary>Windows' egen utskriftsdialog for e-posten som vises.</summary>
        public async Task SkrivUtAsync()
        {
            try
            {
                await Visning.EnsureCoreWebView2Async();
                Visning.CoreWebView2.ShowPrintUI(CoreWebView2PrintDialogKind.System);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Skriv ut", feil, SkrivUtAsync);
            }
        }

        private async Task LagreSomPdfAsync(EpostRad rad)
        {
            try
            {
                string emne = rad.Epost.Subject.Length > 0 ? rad.Epost.Subject : "E-post";
                var velger = new FileSavePicker
                {
                    SuggestedStartLocation = PickerLocationId.Downloads,
                    SuggestedFileName = Path.GetFileNameWithoutExtension(KladdLager.TryggtFilnavn(emne + ".pdf")),
                };
                velger.FileTypeChoices.Add("PDF", new List<string> { ".pdf" });
                WinRT.Interop.InitializeWithWindow.Initialize(velger, App.Vindushandtak);
                StorageFile? fil = await velger.PickSaveFileAsync();
                if (fil == null)
                {
                    return;
                }
                await Visning.EnsureCoreWebView2Async();
                bool ok = await Visning.CoreWebView2.PrintToPdfAsync(fil.Path, null);
                if (!ok)
                {
                    throw new InvalidOperationException("WebView2 laget ikke PDF-en");
                }
                Melding?.Invoke(this, new Varsel("Lagret som «" + fil.Name + "»"));
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Lagre som PDF", feil, () => LagreSomPdfAsync(rad));
            }
        }

        private void KortMeny_Opening(object sender, object e)
        {
            KortMeny.Items.Clear();
            if (_apen == null)
            {
                return;
            }
            EpostRad rad = _apen;
            KortMeny.Items.Add(Menypunkt("Svar", "", "R", () => Be(LeserHandling.Svar, rad)));
            KortMeny.Items.Add(Menypunkt("Svar alle", "", "A", () => Be(LeserHandling.SvarAlle, rad)));
            KortMeny.Items.Add(Menypunkt("Videresend", "", "F", () => Be(LeserHandling.Videresend, rad)));
            KortMeny.Items.Add(new MenuFlyoutSeparator());
            KortMeny.Items.Add(Menypunkt("Åpne i eget vindu", "", "", () => Be(LeserHandling.EgetVindu, rad)));
        }

        /// <summary>«Flytt til mappe» med mappene hos kontoen til e-posten.</summary>
        public MenuFlyoutSubItem FlyttMeny(EpostRad rad)
        {
            var meny = new MenuFlyoutSubItem { Text = "Flytt til mappe", Icon = new FontIcon { Glyph = "" } };
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            IReadOnlyList<FolderInfo>? mapper = konto == null ? null : Mappebuffer.Finn(konto.Id);
            if (mapper != null)
            {
                // Innboks står øverst (som iPhone/Mac 21.12.2026), så en arkivert e-post er ett klikk fra innboksen
                foreach (FolderInfo mappe in mapper.OrderBy(m => ErInnboks(m) ? 0 : 1))
                {
                    if (string.Equals(mappe.FullName, rad.Epost.Folder, StringComparison.Ordinal) || !mappe.Selectable)
                    {
                        continue;
                    }
                    var punkt = new MenuFlyoutItem { Text = ErInnboks(mappe) ? "Innboks" : mappe.FullName };
                    FolderInfo valgt = mappe;
                    punkt.Click += (_, _) => Be(LeserHandling.Flytt, rad, valgt);
                    meny.Items.Add(punkt);
                }
            }
            if (meny.Items.Count == 0)
            {
                meny.Items.Add(new MenuFlyoutItem { Text = "Henter mappene – åpne menyen igjen om litt", IsEnabled = false });
                if (konto != null)
                {
                    _ = Mappebuffer.HentAsync(konto);
                }
            }
            return meny;
        }

        /// <summary>Er mappa innboksen til kontoen?</summary>
        public static bool ErInnboks(FolderInfo mappe) =>
            mappe.SpecialUse == MailFolderKind.Inbox || string.Equals(mappe.FullName, "INBOX", StringComparison.OrdinalIgnoreCase);

        // ---- Utsett (som Brev iPhone/Mac): de vage tidsvalgene, eller «Avbryt utsettelsen» når den alt er utsatt ----

        private void UtsettMeny_Opening(object sender, object e)
        {
            UtsettMeny.Items.Clear();
            if (_apen == null)
            {
                return;
            }
            EpostRad rad = _apen;
            FyllUtsettMeny(UtsettMeny.Items, rad.Epost, tid =>
                Handling?.Invoke(this, new LeserHandlingArgs(LeserHandling.Utsett, rad) { Tid = tid }));
        }

        /// <summary>Valgene i «Utsett», de samme i leseren, på raden og i høyreklikkmenyen.</summary>
        public static void FyllUtsettMeny(IList<MenuFlyoutItemBase> punkter, MessageSummary epost, Action<DateTimeOffset?> valgt)
        {
            if (Utsatt.Til(epost) is DateTimeOffset tilbake)
            {
                punkter.Add(new MenuFlyoutItem { Text = "Utsatt til " + Utsatt.Beskriv(tilbake), IsEnabled = false });
                punkter.Add(Menypunkt("Avbryt utsettelsen", "\uE711", "", () => valgt(null)));
                punkter.Add(new MenuFlyoutSeparator());
            }
            foreach (UtsettValg valg in Utsatt.Valg())
            {
                DateTimeOffset tid = valg.Tid;
                punkter.Add(Menypunkt(valg.Tekst, valg.Ikon, "", () => valgt(tid)));
            }
        }

        public static MenuFlyoutItem Menypunkt(string tekst, string ikon, string tast, Action handling)
        {
            var punkt = new MenuFlyoutItem
            {
                Text = tekst,
                Icon = new FontIcon { Glyph = ikon },
            };
            if (tast.Length > 0)
            {
                punkt.KeyboardAcceleratorTextOverride = tast;
            }
            punkt.Click += (_, _) => handling();
            return punkt;
        }
    }
}
