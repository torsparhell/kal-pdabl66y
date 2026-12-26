using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using CoreVirtualKeyStates = Windows.UI.Core.CoreVirtualKeyStates;
using Point = Windows.Foundation.Point;
using Rect = Windows.Foundation.Rect;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// Hovedsiden: postkassene til venstre, lista i midten og leseren til høyre (se HovedSide.xaml og DESIGN.md).
    /// Alt her kjører på vindustråden; kall mot serveren går i bakgrunnen og fortsetter her etterpå.
    /// </summary>
    public sealed partial class HovedSide : Page
    {
        /// <summary>Hvor ofte innboksen hentes mens Brev er åpen.</summary>
        private static readonly TimeSpan HenteMellomrom = TimeSpan.FromMinutes(2);
        /// <summary>Så gammel får innboksen bli før klokka henter den når innboksvakta er tilkoblet.</summary>
        private static readonly TimeSpan HenteReserve = TimeSpan.FromMinutes(5);

        /// <summary>Hvor mange av de nyeste e-postene som hentes per konto og mappe.</summary>
        private const int AntallPerKonto = 60;

        private readonly EpostListe _liste = new EpostListe();
        private readonly Dictionary<string, DateTime?> _skjult = new Dictionary<string, DateTime?>();

        /// <summary>
        /// Lest/festet endret her, med tidspunktet. En henting som startet før endringen, har serverens gamle svar –
        /// da vinner det som ble endret her (som iPhone/Mac 0.182, feiljakt 2026-12-12-gk-brev-26).
        /// </summary>
        private readonly Dictionary<string, (bool? Lest, bool? Festet, DateTime Tid)> _endretHer = new();
        private readonly Dictionary<Guid, NavigationViewItem> _kontoInnbokser = new Dictionary<Guid, NavigationViewItem>();
        private readonly DispatcherQueueTimer _hentKlokke;
        private readonly DispatcherQueueTimer _signalKlokke;
        private DateTime _sistHentet = DateTime.MinValue;
        /// <summary>Sist alle kontoene svarte. Feilet én, prøver klokka igjen etter 2 minutter selv om innboksvakta er tilkoblet.</summary>
        private DateTime _sistVellykket = DateTime.MinValue;
        private bool _endretMensSkjult;
        private bool _hentIgjen;
        private readonly DispatcherQueueTimer _lesKlokke;

        private Postkasse _postkasse = Postkasse.SamletInnboks;
        private List<MessageSummary> _innboks = new List<MessageSummary>();
        /// <summary>
        /// Kopier som ikke vises i den samlede innboksen (Tor 18.12.2026, som iPhone/Mac): samme e-post ligger i en
        /// annen innboks, og kontoen skjuler dubletter. Kopiene arkiveres, slettes, merkes lest og festes sammen med raden.
        /// </summary>
        private HashSet<string> _kopier = new HashSet<string>();
        private IReadOnlyList<AccountFailure> _innboksFeil = Array.Empty<AccountFailure>();
        private List<MessageSummary> _eposter = new List<MessageSummary>();
        private List<MessageSummary> _sendt = new List<MessageSummary>();
        private IReadOnlyList<AccountFailure> _postkasseFeil = Array.Empty<AccountFailure>();
        private string? _generellFeil;

        private bool _startet;
        private bool _henter;
        private bool _henterSendt;
        private bool _forsteHentingFerdig;
        private bool _postkasseHenter;
        private int _postkasseVersjon;
        private bool _harFokusert;
        private bool _byggerMeny;
        private NavigationViewItem? _innboksPunkt;
        private NavigationViewItem? _utboksPunkt;
        private NavigationViewItem? _fraClaudePunkt;
        /// <summary>Utkastene Claude har laget (brev_claude_utkast), hentet sammen med innboksen.</summary>
        private IReadOnlyList<ClaudeUtkastRad> _claudeUtkast = Array.Empty<ClaudeUtkastRad>();

        private bool _leserApen = true;
        private EpostRad? _apen;
        private string? _lesId;

        private Angring? _angring;
        private bool _lastet;

        /// <summary>Hovedsiden (det finnes bare én). E-post i eget vindu gjør handlingene sine her.</summary>
        internal static HovedSide? Aktiv { get; private set; }

        public HovedSide()
        {
            InitializeComponent();
            // Claude-knappen får vite hvor i Brev Tor er (postkasse, og om en e-post er åpen ved siden av lista)
            ClaudeKnappen.Skjerm = () => "Hovedvinduet, postkasse " + _postkasse
                + (_apen != null && _leserApen ? ", e-post åpen i leseren" : ", ingen e-post åpen");

            DispatcherQueue traad = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();
            _hentKlokke = traad.CreateTimer();
            _hentKlokke.Interval = HenteMellomrom;
            _hentKlokke.IsRepeating = true;
            _hentKlokke.Tick += (_, _) =>
            {
                // Skjult i kurven: hent bare hvert 10. minutt (gjennomgang 21.12.2026 – serveren har alt push,
                // og ingen ser lista). Vises vinduet igjen, hentes det med en gang (VinduetVises).
                if (!VinduetSynlig() && ++_skjulteTikk % 5 != 0)
                {
                    return;
                }
                _ = Kontohenting.HentAsync();   // kontosynk: høyst hvert kvarter
                // Innboksvakta sier fra med en gang noe kommer eller flyttes. Klokka er da bare reserven,
                // og tar det vakta ikke ser: lest og festet på en annen enhet
                // (kontoer lagt til for hånd her på PC-en kjenner den ikke, så med dem går klokka som før)
                if (Kontohenting.Vakt.Tilkoblet && DateTime.UtcNow - _sistVellykket < HenteReserve && Epost.Alle.All(k => k.FraServer))
                {
                    return;
                }
                _ = HentAsync();
            };

            _signalKlokke = traad.CreateTimer();
            _signalKlokke.IsRepeating = false;
            _signalKlokke.Tick += (_, _) => _ = HentAsync();
            Kontohenting.Vakt.Endret += () => DispatcherQueue.TryEnqueue(InnboksenEndret);

            _lesKlokke = traad.CreateTimer();
            _lesKlokke.Interval = TimeSpan.FromSeconds(2);
            _lesKlokke.IsRepeating = false;
            _lesKlokke.Tick += (_, _) => LesKlokkeGikk();

            Aktiv = this;
            Epost.LastInn();
            KladdLager.LastInn();
            Kontohenting.KobleTilGoogle();
            Kontohenting.Hentet += (_, varsel) => DispatcherQueue.TryEnqueue(() => VisVarsel(varsel));
            // Filtrene står i menyen: bygg den på nytt når de endres
            Filterverk.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                ByggMeny();
                if (_postkasse.Type == PostkasseType.Filter)
                {
                    VisListe();
                }
            });
            // Merket «Til Lillebu» / «Til Granholtet» på radene
            Hyttemerker.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                foreach (EpostRad rad in _liste.Rader.ToList())
                {
                    rad.HytteEndret();
                }
            });
            // VIP-lista er endret på iPhone eller Mac
            VipListe.Endret += (_, _) => DispatcherQueue.TryEnqueue(VipEndret);
            // Egen rekkefølge på postkassene (Innstillinger → Generelt): menyen bygges på nytt med en gang
            Menyrekkefolgen.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                if (Epost.Alle.Count > 0)
                {
                    ByggMeny();
                }
            });
            Kontohenting.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                // «Logg inn og hent kontoene» nederst i menyen kommer og går med innloggingen
                if (Epost.Alle.Count > 0)
                {
                    ByggMeny();
                }
            });

            // Brevs egne flater i kontrollene (følger mørk og lys modus, se Services/Tema)
            Meny.Resources["NavigationViewDefaultPaneBackground"] = Tema.Pensel("TemaVindu");
            Meny.Resources["NavigationViewExpandedPaneBackground"] = Tema.Pensel("TemaVindu");
            Liste.Resources["ListViewItemBackgroundSelected"] = Tema.Pensel("TemaValgt");
            Liste.Resources["ListViewItemBackgroundSelectedPointerOver"] = Tema.Pensel("TemaValgtOver");
            Liste.Resources["ListViewItemBackgroundSelectedPressed"] = Tema.Pensel("TemaValgtOver");
            Tema.FolgMeny(MagasinMeny);

            GruppeKilde.Source = _liste.Grupper;
            Liste.ItemsSource = GruppeKilde.View;

            SveipFlate.ArkiverBestilt += (_, rad) => _ = FlyttAsync(rad, MoveKind.Archive);
            Epost.KontoerEndret += (_, _) => DispatcherQueue.TryEnqueue(KontoerEndret);

            Leseren.Handling += Leseren_Handling;
            Leseren.EpostVist += Leseren_EpostVist;
            Leseren.Melding += Leseren_Melding;
            Leseren.FinnRad = RadFor;
            Leseren.FinnMotesvar = epost => _svarGrupper.TryGetValue(epost.Id, out List<MessageSummary>? andre) ? (IReadOnlyList<MessageSummary>)andre : Array.Empty<MessageSummary>();
            KobleClaude();

            Utsending.Varsle += VisVarsel;
            Utsending.AapneKladd += FortsettKladd;
            Utsending.SendingFeilet += SendingFeilet;
            Utsending.LagtTilSending += ClaudeUtkastSendes;
            Utsending.SendingAngret += ClaudeUtkastAngret;
            Utsending.Levert += ClaudeUtkastLevert;
            Utsending.LagtTilSending += SendOgArkiverStartet;
            Utsending.SendingAngret += SendOgArkiverAngret;
            Utsending.SendingFeilet += (kladd, _) => SendOgArkiverAngret(kladd);
            Utsending.Levert += SendOgArkiverLevert;
            // Sendingen feilet og kladden er åpnet igjen: utkastet skal tilbake i «Fra Claude»
            Utsending.SendingFeilet += (kladd, _) => ClaudeUtkastAngret(kladd);
            KladdLager.Endret += (_, _) => KladderEndret();

            AddHandler(KeyDownEvent, new KeyEventHandler(Side_KeyDown), false);
            CharacterReceived += Side_CharacterReceived;
            SettOppRulling();

            Loaded += (_, _) =>
            {
                if (_lastet)
                {
                    return;
                }
                _lastet = true;
                Meny.IsPaneOpen = !Innstillinger.Felles.SmalVenstrekolonne;
                KobleMagasin();
                OppdaterVerktoy();
                GjenopprettPostkasse();
                VisRiktigVisning();
                _hentKlokke.Start();
                Kontohenting.Vakt.Start();
                Utsending.Start(DispatcherQueue);
                _ = Kontohenting.HentAsync(tving: true);
            };
        }

        // =====================================================================
        // Kontoer og venstre kolonne
        // =====================================================================

        /// <summary>Uten kontoer: «Legg til e-postkonto» midt i vinduet. Ellers hovedvisningen.</summary>
        private void VisRiktigVisning()
        {
            bool ingen = Epost.Alle.Count == 0;
            Velkommen.Visibility = ingen ? Visibility.Visible : Visibility.Collapsed;
            Meny.Visibility = ingen ? Visibility.Collapsed : Visibility.Visible;

            string? advarsel = Epost.Kontoer.LoadWarning;
            KontofilAdvarsel.Text = advarsel ?? "";
            KontofilAdvarsel.Visibility = string.IsNullOrEmpty(advarsel) ? Visibility.Collapsed : Visibility.Visible;

            if (ingen)
            {
                ForsteKonto.Nullstill();
                KontoInnlogging.Oppdater();
                return;
            }

            ByggMeny();
            if (!_startet)
            {
                _startet = true;
                VisListe();
                _ = HentAsync();
            }
        }

        /// <summary>Hvor mange e-poster i innboksen regelen passer for nå (til «Arkiver 42 e-poster nå»).</summary>
        internal static int TellRegel(Regel regel)
        {
            HovedSide? side = Aktiv;
            return side == null ? 0 : side._innboks.Count(regel.GjelderFor);
        }

        /// <summary>
        /// «Kjør nå» i Innstillinger → Regler: kjører regelen på e-posten i innboksen og tar det som er flyttet,
        /// ut av lista. Gir hvor mange e-poster regelen gjorde noe med, og det som trengs for Angre.
        /// </summary>
        internal static async Task<(int Antall, List<(Account Konto, MoveResult Flytt)> Flyttet)> KjorRegelAsync(Regel regel)
        {
            HovedSide? side = Aktiv;
            if (side == null)
            {
                return (0, new List<(Account Konto, MoveResult Flytt)>());
            }
            (HashSet<string> tattUt, int antall, List<(Account Konto, MoveResult Flytt)> flyttet) = await Regelverk.KjorAsync(side._innboks.ToList(), regel);
            if (tattUt.Count > 0)
            {
                side.DispatcherQueue.TryEnqueue(() =>
                {
                    side._innboks.RemoveAll(m => tattUt.Contains(m.Id));
                    if (side._postkasse.ErFraInnboksen)
                    {
                        side.VisListe();
                    }
                });
            }
            return (antall, flyttet);
        }

        /// <summary>Angre på «Kjør nå»: legger e-postene tilbake og henter innboksen på nytt.</summary>
        internal static async Task AngreRegelAsync(IReadOnlyList<(Account Konto, MoveResult Flytt)> flyttet)
        {
            await Regelverk.AngreAsync(flyttet);
            if (Aktiv is HovedSide side)
            {
                side.DispatcherQueue.TryEnqueue(() => _ = side.HentAsync());
            }
        }

        /// <summary>«Legg til konto for hånd» under «Hent kontoene dine» ved første oppstart.</summary>
        /// <summary>Arkiver-knappen på raden i lista (Tor 18.12.2026).</summary>
        private void RadArkiver_Click(object sender, RoutedEventArgs e)
        {
            if (sender is FrameworkElement f && f.DataContext is EpostRad rad)
            {
                _ = FlyttAsync(rad, MoveKind.Archive);
            }
        }

        /// <summary>«Ikke spam»-knappen på en rad i Søppelpost.</summary>
        private void RadIkkeSpam_Click(object sender, RoutedEventArgs e)
        {
            if (sender is FrameworkElement f && f.DataContext is EpostRad rad)
            {
                _ = IkkeSpamAsync(rad);
            }
        }

        /// <summary>
        /// «Ikke spam» (som iPhone/Mac): e-posten flyttes til innboksen, og avsenderen (eller det offentlige domenet)
        /// lagres i brev_ikke_spam, så serveren lar e-post derfra være i fred og henter den tilbake fra Søppelpost.
        /// Angre flytter e-posten tilbake og tar adressen av lista.
        /// </summary>
        internal async Task IkkeSpamAsync(EpostRad rad)
        {
            string adresse = rad.Epost.FromAddress.Trim().ToLowerInvariant();
            bool harAdresse = adresse.Contains('@');
            string tekst = harAdresse
                ? "Ikke spam · alltid fra " + IkkeSpam.Regel(adresse).Nokkel
                : "Ikke spam · flyttes til innboksen";
            Task? lagring = null;
            if (harAdresse)
            {
                lagring = LagreIkkeSpamAsync(adresse, rad.Avsender);
            }
            await FlyttAsync(rad, MoveKind.Move, "INBOX", "Innboks", boble: tekst, etterAngre: harAdresse
                ? async () =>
                {
                    try
                    {
                        if (lagring != null) await lagring;
                        await Kontohenting.Synk.IkkeSpamFjernAsync(adresse);
                    }
                    catch (Exception feil)
                    {
                        Feilbanner.Vis("Ikke spam: angre", feil);
                    }
                }
                : null);
        }

        private static async Task LagreIkkeSpamAsync(string adresse, string navn)
        {
            try
            {
                await Kontohenting.Synk.IkkeSpamLagreAsync(adresse, navn);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Ikke spam", feil, () => LagreIkkeSpamAsync(adresse, navn));
            }
        }

        private void ForHand_Click(object sender, RoutedEventArgs e)
        {
            ForHandKnapp.Visibility = Visibility.Collapsed;
            ForsteKonto.Visibility = Visibility.Visible;
        }

        private void KontoerEndret()
        {
            var finnes = new HashSet<Guid>(Epost.Alle.Select(k => k.Id));
            _innboks.RemoveAll(m => !finnes.Contains(m.AccountId));
            OppdaterKopier();
            _eposter.RemoveAll(m => !finnes.Contains(m.AccountId));
            _festetArkiv.RemoveAll(m => !finnes.Contains(m.AccountId));
            _sendt.RemoveAll(m => !finnes.Contains(m.AccountId));
            foreach (List<MessageSummary> husket in _postkasseLager.Values)
            {
                husket.RemoveAll(m => !finnes.Contains(m.AccountId));
            }
            Mappebuffer.Rydd(finnes);
            if (_postkasse.KontoId is Guid valgt && !finnes.Contains(valgt))
            {
                _postkasse = Postkasse.SamletInnboks;
                PostkasseTittel.Text = _postkasse.Tittel;
            }
            if (_apen != null && !finnes.Contains(_apen.Epost.AccountId))
            {
                VisIngenEpost();
            }

            VisRiktigVisning();
            if (Epost.Alle.Count > 0)
            {
                if (_henter)
                {
                    _hentIgjen = true; // hentingen som pågår, kjenner ikke den nye kontoen: hent én gang til etterpå
                }
                VisListe();
                _ = HentAsync();
            }
        }

        private void ByggMeny()
        {
            _byggerMeny = true;
            try
            {
                Meny.MenuItems.Clear();
                Meny.FooterMenuItems.Clear();
                _kontoInnbokser.Clear();
                IReadOnlyList<Account> kontoer = Epost.Alle;

                Meny.MenuItems.Add(NyEpostPunkt());

                NavigationViewItem hent = Punkt("Hent ny e-post", "", "hent", velges: false);
                ToolTipService.SetToolTip(hent, "Hent ny e-post (F5)");
                Meny.MenuItems.Add(hent);
                Meny.MenuItems.Add(new NavigationViewItemSeparator());

                _innboksPunkt = Punkt("Innboks", "", Postkasse.SamletInnboks);
                if (kontoer.Count > 1)
                {
                    foreach (Account konto in kontoer)
                    {
                        string navn = Epost.Navn(konto);
                        var punkt = new NavigationViewItem
                        {
                            Content = navn,
                            Icon = Strek(konto.ColorIndex),
                            Tag = new Postkasse(PostkasseType.KontoInnboks, "Innboks – " + navn, konto.Id),
                        };
                        ToolTipService.SetToolTip(punkt, konto.Email);
                        _innboksPunkt.MenuItems.Add(punkt);
                        _kontoInnbokser[konto.Id] = punkt;
                    }
                    _innboksPunkt.IsExpanded = Innstillinger.Felles.InnboksUtfoldet;
                }
                // Postkassene samles først og legges inn i Tors egen rekkefølge (Innstillinger → Generelt), se Menyrekkefolgen
                var postkasser = new List<NavigationViewItem> { _innboksPunkt };
                postkasser.Add(Punkt("Festet", "\uE718", new Postkasse(PostkasseType.Festet, "Festet")));
                // Utsatt (som iPhone/Mac): alltid med antallet, også 0
                _utsattPunkt = Punkt("Utsatt", "\uE823", new Postkasse(PostkasseType.Utsatt, "Utsatt"));
                ToolTipService.SetToolTip(_utsattPunkt, "E-post du har utsatt – kommer tilbake i innboksen av seg selv");
                postkasser.Add(_utsattPunkt);
                // VIP (som iPhone/Mac 20.12.2026): står bare når du har valgt VIP-avsendere
                if (VipListe.Antall > 0 || _postkasse.Type == PostkasseType.Vip)
                {
                    postkasser.Add(Punkt("VIP", "\uE735", new Postkasse(PostkasseType.Vip, "VIP")));
                }
                postkasser.Add(Punkt("Sendt", "\uE724", new Postkasse(PostkasseType.Sendt, "Sendt")));
                _utboksPunkt = Punkt("Utboks", "\uE724", new Postkasse(PostkasseType.Utboks, "Utboks"));
                ToolTipService.SetToolTip(_utboksPunkt, "E-post som venter på å bli sendt");
                postkasser.Add(Punkt("Kladd", "\uE70F", new Postkasse(PostkasseType.Kladd, "Kladd")));
                // «Fra Claude» (som iPhone/Mac 15.12.2026): bare når Claude har laget utkast som venter
                _fraClaudePunkt = Punkt("Fra Claude", "\uE734", new Postkasse(PostkasseType.FraClaude, "Fra Claude"));
                ToolTipService.SetToolTip(_fraClaudePunkt, "Utkast Claude har laget til deg – du sender selv");
                postkasser.Add(_fraClaudePunkt);
                OppdaterFraClaudePunkt();
                postkasser.Add(_utboksPunkt);
                postkasser.Add(Punkt("Arkiv", "\uE7B8", new Postkasse(PostkasseType.Arkiv, "Arkiv")));
                foreach (NavigationViewItem punkt in postkasser.OrderBy(p => Menyrekkefolgen.Plass(((Postkasse)p.Tag).Type)))
                {
                    Meny.MenuItems.Add(punkt);
                }
                // Smarte filtre under postkassene (Tors valg 20.12.2026: i Magasin i menyen «Innboks ⌄»), som iPhone/Mac
                IReadOnlyList<Regel> filtre = Filterverk.Filtre;
                if (filtre.Count > 0)
                {
                    Meny.MenuItems.Add(new NavigationViewItemHeader { Content = "Filtre" });
                    foreach (Regel filter in filtre)
                    {
                        string navn = string.IsNullOrWhiteSpace(filter.Navn) ? "Uten navn" : filter.Navn;
                        Meny.MenuItems.Add(Punkt(navn, "\uE71C", new Postkasse(PostkasseType.Filter, navn, MappeSti: filter.Id)));
                    }
                }

                Meny.MenuItems.Add(new NavigationViewItemHeader { Content = "Kontoer" });
                foreach (Account konto in kontoer)
                {
                    var punkt = new NavigationViewItem
                    {
                        Content = Epost.Navn(konto),
                        Icon = Strek(konto.ColorIndex),
                        Tag = konto.Id,
                        SelectsOnInvoked = false,
                        HasUnrealizedChildren = true,
                    };
                    ToolTipService.SetToolTip(punkt, konto.Email + " – fold ut for mappene");
                    Meny.MenuItems.Add(punkt);
                }

                // Kontosynk: ikke logget inn = fast linje nederst, aldri bare i Innstillinger (CLAUDE.md «Innlogging skal synes»)
                if (!Kontohenting.ErInnlogget)
                {
                    NavigationViewItem hentKontoer = Punkt("Logg inn og hent kontoene", "\uE895", "hentkontoer", velges: false);
                    ToolTipService.SetToolTip(hentKontoer, "Hent kontoene du har i Brev på iPhone");
                    Meny.FooterMenuItems.Add(hentKontoer);
                }
                Meny.FooterMenuItems.Add(Punkt("Legg til konto", "", "leggtil", velges: false));
                // Versjonen står grått til høyre for Innstillinger (Tor 16.12.2026), så han ser om oppdateringen er inne
                NavigationViewItem innstillinger = Punkt("Innstillinger", "", "innstillinger", velges: false);
                innstillinger.Content = InnstillingerMedVersjon();
                Meny.FooterMenuItems.Add(innstillinger);

                // Står du i en mappe under en konto, finnes den ikke i menyen før kontoen foldes ut: da er ingenting valgt.
                // Sto det «Innboks» her, gjorde et klikk på Innboks ingenting.
                Meny.SelectedItem = FinnPunkt(_postkasse) ?? (_postkasse.Type == PostkasseType.Innboks ? _innboksPunkt : null);
            }
            finally
            {
                _byggerMeny = false;
            }
            OppdaterTellere();
            OppdaterUtboksPunkt();
        }

        /// <summary>Den blå «Ny e-post» øverst i venstre kolonne (C eller Ctrl+N). Blå også når kolonnen er smal.</summary>
        private static NavigationViewItem NyEpostPunkt()
        {
            var blaa = new SolidColorBrush(Farger.Blaa);
            var blaaLys = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x3A, 0x84, 0xF5));
            var blaaMork = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x1A, 0x5F, 0xCC));
            var hvit = new SolidColorBrush(Microsoft.UI.Colors.White);
            var punkt = new NavigationViewItem
            {
                Content = new TextBlock { Text = "Ny e-post", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = hvit },
                Icon = new FontIcon { Glyph = "\uE70F", Foreground = hvit },
                Tag = "ny",
                SelectsOnInvoked = false,
                Margin = new Thickness(0, 4, 0, 4),
            };
            punkt.Resources["NavigationViewItemBackground"] = blaa;
            punkt.Resources["NavigationViewItemBackgroundPointerOver"] = blaaLys;
            punkt.Resources["NavigationViewItemBackgroundPressed"] = blaaMork;
            punkt.Resources["NavigationViewItemForeground"] = hvit;
            punkt.Resources["NavigationViewItemForegroundPointerOver"] = hvit;
            punkt.Resources["NavigationViewItemForegroundPressed"] = hvit;
            ToolTipService.SetToolTip(punkt, "Ny e-post (C eller Ctrl+N)");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(punkt, "Ny e-post");
            return punkt;
        }

        /// <summary>Rader som står for flere møtesvar: raden som vises → de andre svarene den står for.</summary>
        private readonly Dictionary<string, List<MessageSummary>> _svarGrupper = new Dictionary<string, List<MessageSummary>>();

        /// <summary>
        /// Svar på møteinvitasjoner fra samme person samme dag blir én rad (som iPhone/Mac 16.12.2026):
        /// «Kanskje på 6 møter», og møtene i linja under. Arkiver og Slett på raden tar alle svarene.
        /// </summary>
        private IEnumerable<MessageSummary> SlaSammenMotesvar(IEnumerable<MessageSummary> kilde)
        {
            List<MessageSummary> alle = kilde.ToList();
            var grupper = alle.Where(Motesvarrad.ErSvar)
                .GroupBy(m => (m.FromAddress.ToLowerInvariant(), m.Date.ToLocalTime().Date))
                .Where(g => g.Count() > 1)
                .ToList();
            if (grupper.Count == 0)
            {
                return alle;
            }
            var bort = new HashSet<string>();
            var erstatt = new Dictionary<string, MessageSummary>();
            foreach (var g in grupper)
            {
                List<MessageSummary> svar = g.OrderByDescending(m => m.Date).ToList();
                if (Motesvarrad.Oppsummering(svar) is not (string tittel, string linje))
                {
                    continue;
                }
                MessageSummary hode = svar[0];
                erstatt[hode.Id] = hode with { Subject = tittel, Preview = linje, IsRead = svar.All(m => m.IsRead) };
                _svarGrupper[hode.Id] = svar.Skip(1).ToList();
                foreach (MessageSummary m in svar.Skip(1))
                {
                    bort.Add(m.Id);
                }
            }
            return alle.Where(m => !bort.Contains(m.Id)).Select(m => erstatt.TryGetValue(m.Id, out MessageSummary? ny) ? ny : m);
        }

        /// <summary>«Fra Claude (n)» står bare når Claude har utkast som venter (eller mappen er åpen).</summary>
        private void OppdaterFraClaudePunkt()
        {
            if (_fraClaudePunkt == null)
            {
                return;
            }
            int antall = _claudeUtkast.Count;
            _fraClaudePunkt.Visibility = antall > 0 || _postkasse.Type == PostkasseType.FraClaude ? Visibility.Visible : Visibility.Collapsed;
            SettTeller(_fraClaudePunkt, antall);
        }

        /// <summary>Henter lista over Claudes utkast (stille ved feil – mappen er bare en hjelp).</summary>
        private async Task HentClaudeUtkastAsync()
        {
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            try
            {
                IReadOnlyList<ClaudeUtkastRad> hentet = await Kontohenting.Synk.ClaudeUtkastAsync();
                // Utkast som er på vei ut herfra, skal ikke tilbake i lista før de er angret
                var paaVeiUt = new HashSet<Guid>(_claudeSendes.Values.Select(v => v.Utkast.Id));
                _claudeUtkast = hentet.Where(u => !paaVeiUt.Contains(u.Id)).ToList();
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente utkast fra Claude", feil);
                return;
            }
            OppdaterFraClaudePunkt();
            if (_postkasse.Type == PostkasseType.FraClaude)
            {
                VisListe();
            }
        }

        /// <summary>Kladdene som er Claudes utkast, med Claudes grunn som forhåndsvisning.</summary>
        private IEnumerable<MessageSummary> FraClaudeListe()
        {
            foreach (MessageSummary m in _eposter)
            {
                string konto = Epost.Finn(m.AccountId)?.Email ?? "";
                ClaudeUtkastRad? utkast = _claudeUtkast.FirstOrDefault(u => u.Passer(konto, m));
                if (utkast != null)
                {
                    yield return string.IsNullOrWhiteSpace(utkast.Grunn) ? m : m with { Preview = utkast.Grunn.Trim() };
                }
            }
        }

        /// <summary>«Utboks» står i venstre kolonne bare når noe venter på å bli sendt.</summary>
        private void OppdaterUtboksPunkt()
        {
            if (_utboksPunkt == null)
            {
                return;
            }
            int antall = KladdLager.Utboks.Count;
            _utboksPunkt.Visibility = antall > 0 || _postkasse.Type == PostkasseType.Utboks ? Visibility.Visible : Visibility.Collapsed;
            SettTeller(_utboksPunkt, antall);
        }

        /// <summary>En kladd er lagret, sendt eller forkastet: Kladd, Utboks og telleren oppdateres.</summary>
        private void KladderEndret()
        {
            OppdaterUtboksPunkt();
            RyddSendingsbannere();
            if (_postkasse.Type is PostkasseType.Kladd or PostkasseType.Utboks)
            {
                VisListe();
                if (_apen != null && KladdLager.FraRad(_apen.Epost) is Kladd kladd && _liste.Finn(_apen.Id) is EpostRad rad)
                {
                    rad.Oppdater(KladdLager.SomRad(kladd));
                    _ = Leseren.VisKladdAsync(kladd, rad);
                }
            }
        }

        private NavigationViewItem? FinnPunkt(Postkasse postkasse)
        {
            foreach (object element in Meny.MenuItems)
            {
                if (element is NavigationViewItem punkt)
                {
                    if (punkt.Tag is Postkasse p && p == postkasse)
                    {
                        return punkt;
                    }
                    foreach (object barn in punkt.MenuItems)
                    {
                        if (barn is NavigationViewItem underpunkt && underpunkt.Tag is Postkasse up && up == postkasse)
                        {
                            return underpunkt;
                        }
                    }
                }
            }
            return null;
        }

        private static Grid InnstillingerMedVersjon()
        {
            var rad = new Grid();
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(new TextBlock { Text = "Innstillinger", VerticalAlignment = VerticalAlignment.Center });
            string versjon;
            try
            {
                versjon = UpdateService.Felles.DenneVersjonen;
            }
            catch
            {
                versjon = "";
            }
            var tall = new TextBlock
            {
                Text = versjon,
                Margin = new Thickness(8, 0, 12, 0),
                VerticalAlignment = VerticalAlignment.Center,
                Foreground = Tema.Graa,
            };
            Grid.SetColumn(tall, 1);
            rad.Children.Add(tall);
            return rad;
        }

        private static NavigationViewItem Punkt(string tekst, string ikon, object tag, bool velges = true) =>
            new NavigationViewItem
            {
                Content = tekst,
                Icon = new FontIcon { Glyph = ikon },
                Tag = tag,
                SelectsOnInvoked = velges,
            };

        /// <summary>Kontofargen som en smal strek (samme som foran avsenderen i lista).</summary>
        private static IconElement Strek(int fargeIndeks) =>
            new PathIcon
            {
                Data = new RectangleGeometry { Rect = new Rect(6, 0, 4, 16) },
                Foreground = new SolidColorBrush(Farger.Konto(fargeIndeks)),
            };

        private void Meny_ItemInvoked(NavigationView sender, NavigationViewItemInvokedEventArgs args)
        {
            object? tag = args.InvokedItemContainer?.Tag;
            switch (tag)
            {
                case "hent":
                    _ = HentAsync();
                    break;
                case "ny":
                    NyEpost();
                    break;
                case "hentkontoer":
                    InnstillingerVindu.Vis(InnstillingerDel.Kontoer);
                    break;
                case "leggtil":
                    InnstillingerVindu.Vis(InnstillingerDel.Kontoer, leggTil: true);
                    break;
                case "innstillinger":
                    InnstillingerVindu.Vis(InnstillingerDel.Generelt);
                    break;
                case Guid:
                    if (args.InvokedItemContainer is NavigationViewItem konto)
                    {
                        konto.IsExpanded = !konto.IsExpanded;
                    }
                    break;
            }
        }

        private void Meny_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
        {
            if (!_byggerMeny && args.SelectedItemContainer?.Tag is Postkasse postkasse)
            {
                VelgPostkasse(postkasse);
            }
        }

        private void Meny_Expanding(NavigationView sender, NavigationViewItemExpandingEventArgs args)
        {
            if (args.ExpandingItemContainer is not NavigationViewItem punkt)
            {
                return;
            }
            if (ReferenceEquals(punkt, _innboksPunkt))
            {
                LagreInnboksUtfoldet(true);
            }
            else if (punkt.Tag is Guid id && punkt.MenuItems.Count == 0)
            {
                _ = FyllMapperIMenyenAsync(punkt, id);
            }
        }

        private void Meny_Collapsed(NavigationView sender, NavigationViewItemCollapsedEventArgs args)
        {
            if (ReferenceEquals(args.CollapsedItemContainer, _innboksPunkt))
            {
                LagreInnboksUtfoldet(false);
            }
        }

        private static void LagreInnboksUtfoldet(bool utfoldet)
        {
            if (Innstillinger.Felles.InnboksUtfoldet != utfoldet)
            {
                Innstillinger.Felles.InnboksUtfoldet = utfoldet;
                Innstillinger.Felles.Lagre();
            }
        }

        private void Meny_PaneOpened(NavigationView sender, object args) => LagreSmal(false);

        private void Meny_PaneClosed(NavigationView sender, object args) => LagreSmal(true);

        private void LagreSmal(bool smal)
        {
            if (_magasin)
            {
                return; // Magasin skjuler menyen – det er ikke Tor som har gjort den smal
            }
            if (Innstillinger.Felles.SmalVenstrekolonne != smal)
            {
                Innstillinger.Felles.SmalVenstrekolonne = smal;
                Innstillinger.Felles.Lagre();
            }
        }

        /// <summary>Mappene til en konto under «Kontoer», hentet første gang kontoen foldes ut.</summary>
        private async Task FyllMapperIMenyenAsync(NavigationViewItem punkt, Guid kontoId)
        {
            Account? konto = Epost.Finn(kontoId);
            if (konto == null)
            {
                return;
            }
            var venter = new NavigationViewItem { Content = "Henter mappene", SelectsOnInvoked = false, IsEnabled = false };
            punkt.MenuItems.Add(venter);

            IReadOnlyList<FolderInfo>? mapper = await Mappebuffer.HentAsync(konto);
            punkt.MenuItems.Clear();
            if (mapper == null)
            {
                var feil = new NavigationViewItem
                {
                    Content = "Fikk ikke hentet mappene – fold sammen og ut for å prøve igjen",
                    SelectsOnInvoked = false,
                    IsEnabled = false,
                };
                punkt.MenuItems.Add(feil);
                return;
            }

            foreach (FolderInfo mappe in mapper)
            {
                if (mappe.SpecialUse == MailFolderKind.Inbox
                    || string.Equals(mappe.FullName, "INBOX", StringComparison.OrdinalIgnoreCase))
                {
                    continue; // Innboksen står øverst
                }
                var mappepunkt = new NavigationViewItem
                {
                    Content = mappe.Name,
                    Icon = new FontIcon { Glyph = "" },
                    Tag = new Postkasse(PostkasseType.Mappe, mappe.Name + " – " + Epost.Navn(konto), konto.Id, mappe.FullName),
                };
                ToolTipService.SetToolTip(mappepunkt, mappe.FullName);
                punkt.MenuItems.Add(mappepunkt);
            }
            if (punkt.MenuItems.Count == 0)
            {
                punkt.MenuItems.Add(new NavigationViewItem { Content = "Ingen andre mapper", SelectsOnInvoked = false, IsEnabled = false });
            }
        }

        /// <summary>Antall uleste ved Innboks (og ved hver konto under den).</summary>
        private void OppdaterTellere()
        {
            if (_innboksPunkt == null)
            {
                return;
            }
            SettTeller(_innboksPunkt, _innboks.Count(m => !m.IsRead && !_skjult.ContainsKey(m.Id) && !_kopier.Contains(m.Id) && !Utsatt.Er(m)));
            OppdaterUtsattPunkt();
            foreach (KeyValuePair<Guid, NavigationViewItem> par in _kontoInnbokser)
            {
                SettTeller(par.Value, _innboks.Count(m => m.AccountId == par.Key && !m.IsRead && !_skjult.ContainsKey(m.Id)));
            }
        }

        private static void SettTeller(NavigationViewItem punkt, int antall)
        {
            if (antall <= 0)
            {
                punkt.InfoBadge = null;
            }
            else if (punkt.InfoBadge is InfoBadge merke)
            {
                merke.Value = antall;
            }
            else
            {
                punkt.InfoBadge = new InfoBadge { Value = antall };
            }
        }

        // =====================================================================
        // Lista
        // =====================================================================

        private void VelgPostkasse(Postkasse postkasse)
        {
            if (postkasse == _postkasse)
            {
                return;
            }
            HuskTopp();
            _postkasse = postkasse;
            PostkasseByttet();
            _postkasseVersjon++;
            _postkasseHenter = false;
            PostkasseTittel.Text = postkasse.Tittel;
            TomSok(stille: true);
            // Det som sto i køen for postkassen du forlot, skal ikke hentes (mappekøen dropper det)
            _postkasseAvbryt?.Cancel();
            _postkasseAvbryt = null;
            // Var postkassen åpnet før, står den der med en gang – og oppdateres stille bak
            bool kjent = _postkasseLager.TryGetValue(postkasse, out List<MessageSummary>? husket);
            // (det som er flyttet eller slettet imens, er tatt ut)
            _eposter = kjent
                ? husket!.Where(m => !Epost.Tjeneste.ErBorte(m, ogsaKopier: postkasse.Type == PostkasseType.Arkiv)).ToList()
                : new List<MessageSummary>();
            if (kjent)
            {
                _postkasseLager[postkasse] = _eposter;
            }
            _postkasseFeil = Array.Empty<AccountFailure>();

            OppdaterUtboksPunkt();
            if (postkasse.Type == PostkasseType.Festet)
            {
                _ = HentFestetArkivAsync();
            }
            if (postkasse.ErFraInnboksen || postkasse.Type == PostkasseType.Utboks)
            {
                VisListe();
            }
            else
            {
                if (!kjent)
                {
                    _liste.Tom();
                }
                _postkasseHenter = true;
                VisListe();
                _ = HentPostkasseAsync(trykket: true);
            }
        }

        /// <summary>Det som sist ble hentet i hver postkasse (Sendt, Kladd, Arkiv, mapper), så den står der med en gang neste gang.</summary>
        private readonly Dictionary<Postkasse, List<MessageSummary>> _postkasseLager = new Dictionary<Postkasse, List<MessageSummary>>();

        /// <summary>Avbryter hentingen av postkassen som vises (når du velger en annen).</summary>
        private System.Threading.CancellationTokenSource? _postkasseAvbryt;
        private DateTime _sistStille = DateTime.MinValue;

        /// <summary>Viser e-postene i valgt postkasse (filtrert på søket) og oppdaterer det rundt lista.</summary>
        private void VisListe()
        {
            IEnumerable<MessageSummary> kilde = _postkasse.Type switch
            {
                PostkasseType.Innboks => _innboks.Where(m => !_kopier.Contains(m.Id)),
                PostkasseType.KontoInnboks => _innboks.Where(m => m.AccountId == _postkasse.KontoId),
                PostkasseType.Festet => FestetListe(),
                PostkasseType.Vip => _innboks.Where(m => !_kopier.Contains(m.Id) && VipListe.Er(m.FromAddress)),
                PostkasseType.Utsatt => _innboks.Where(m => !_kopier.Contains(m.Id) && Utsatt.Er(m)),
                PostkasseType.Kladd => KladdListe(),
                PostkasseType.FraClaude => FraClaudeListe(),
                PostkasseType.Filter => Filterverk.Finn(_postkasse.MappeSti ?? "") is Regel filter
                    ? _innboks.Where(m => !_kopier.Contains(m.Id) && Filtre.Passer(filter, m))
                    : Enumerable.Empty<MessageSummary>(),
                PostkasseType.Utboks => KladdLager.Utboks.Select(KladdLager.SomRad),
                _ => _eposter,
            };
            // Mens du søker, viser lista treffene (lageret, det som er hentet og serveren) – ikke postkassen
            bool soker = SokAktivt && SokLinje.Visibility == Visibility.Visible;
            if (soker)
            {
                kilde = _sokTreff;
            }
            // Utsatt e-post som ikke lenger er blant de nyeste i innboksen: Brev har tatt vare på den selv, så den
            // alltid kommer tilbake når den våkner (og står i «Utsatt» til da)
            if (!soker && _postkasse.Type is PostkasseType.Innboks or PostkasseType.KontoInnboks or PostkasseType.Utsatt && Utsatt.HarRader)
            {
                kilde = kilde.Concat(UtsattUtenforInnboksen());
            }
            kilde = kilde.Where(m => !_skjult.ContainsKey(m.Id) && Epost.Finn(m.AccountId) != null);
            // Utsatt e-post står bare i «Utsatt» til den våkner (som iPhone/Mac)
            if (!soker && _postkasse.ErFraInnboksen && _postkasse.Type != PostkasseType.Utsatt)
            {
                kilde = kilde.Where(m => !Utsatt.Er(m));
            }
            // «Send og arkiver»: samtalen er ute av lista med en gang Send trykkes (arkiveres når svaret er levert)
            if (!soker && _sendOgArkiver.Count > 0 && _postkasse.ErFraInnboksen)
            {
                kilde = kilde.Where(m => !SkjultAvSendOgArkiver(m));
            }
            _svarGrupper.Clear();
            _samtaler.Clear();
            if (_postkasse.ErFraInnboksen && !soker)
            {
                kilde = SlaSammenMotesvar(kilde);
            }
            if (SamlerSamtaler && !soker)
            {
                kilde = SamleSamtaler(kilde);
            }

            _liste.Sett(kilde.ToList(), Epost.Finn);
            foreach (EpostRad rad in _liste.Rader)
            {
                rad.Antall = AntallIRaden(rad.Id);
            }

            // Var den åpne e-posten borte fra lista (flyttet et annet sted), står leseren tom. Står den i en samtale
            // som har fått et nytt svar, blir den stående – raden vises som ulest til du åpner den.
            if (_apen != null && ApenRad() == null && !soker)
            {
                VisIngenEpost();
            }

            OppdaterTomTilstand();
            VisFeillinjer();
            OppdaterTellere();
            RullTilHusketTopp();
        }

        /// <summary>Festet e-post i arkivet hos kontoene (hentes når Festet vises).</summary>
        private List<MessageSummary> _festetArkiv = new List<MessageSummary>();
        private bool _henterFestet;

        /// <summary>
        /// Festet: festet e-post i innboksene, og arkivert e-post du har festet (som iPhone/Mac 17.12.2026).
        /// Det som ligger i innboksen, står bare én gang (Gmails arkiv har alt).
        /// </summary>
        private IEnumerable<MessageSummary> FestetListe()
        {
            List<MessageSummary> festet = _innboks.Where(m => m.IsFlagged && !_kopier.Contains(m.Id)).ToList();
            var iInnboks = new HashSet<string>(_innboks.Select(m => m.MessageId ?? m.Id), StringComparer.OrdinalIgnoreCase);
            var sett = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            festet.AddRange(_festetArkiv.Where(m => m.IsFlagged && !iInnboks.Contains(m.MessageId ?? m.Id) && sett.Add(m.MessageId ?? m.Id)));
            return festet.OrderByDescending(m => m.Date).ToList();
        }

        /// <summary>Henter festet e-post i arkivet hos alle kontoene. Stille ved feil (innboksen viser kontofeil alt).</summary>
        private async Task HentFestetArkivAsync()
        {
            if (_henterFestet || Epost.Alle.Count == 0)
            {
                return;
            }
            _henterFestet = true;
            using IDisposable prioritet = MailService.Med(_postkasse.Type == PostkasseType.Festet ? MailPrioritet.Forst : MailPrioritet.Bakgrunn);
            try
            {
                var oppgaver = Epost.Alle.Select(async konto =>
                {
                    try
                    {
                        return await Epost.Tjeneste.FetchFlaggedAsync(konto, MailFolderKind.Archive, 50);
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Hente festet e-post i arkivet", feil);
                        return (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>();
                    }
                }).ToList();
                IReadOnlyList<MessageSummary>[] lister = await Task.WhenAll(oppgaver);
                _festetArkiv = lister.SelectMany(l => l).ToList();
                if (_postkasse.Type == PostkasseType.Festet)
                {
                    VisListe();
                }
            }
            finally
            {
                _henterFestet = false;
            }
        }

        /// <summary>
        /// Kladd: kladdene på PC-en og dem i Kladd-mappa på serveren. En kladd fra serveren som er åpnet og
        /// endret her, står bare én gang (utgaven på PC-en).
        /// </summary>
        private IEnumerable<MessageSummary> KladdListe()
        {
            List<Kladd> lokale = KladdLager.Alle.Where(k => k.Status == KladdStatus.Skriver).ToList();
            var fraServer = new HashSet<string>(lokale.Where(k => k.ServerKladd != null).Select(k => k.ServerKladd!.Id));
            return _eposter.Where(m => !fraServer.Contains(m.Id)).Concat(lokale.Select(KladdLager.SomRad));
        }

        private void OppdaterTomTilstand()
        {
            bool tom = _liste.Antall == 0;
            bool sokVises = SokAktivt && SokLinje.Visibility == Visibility.Visible;
            bool laster = sokVises ? _sokSoker
                : _postkasse.ErFraInnboksen ? !_forsteHentingFerdig
                : _postkasse.Type != PostkasseType.Utboks && _postkasseHenter;

            ForsteHenting.Visibility = tom && laster ? Visibility.Visible : Visibility.Collapsed;
            ForsteRing.IsActive = tom && laster;
            Liste.Visibility = tom ? Visibility.Collapsed : Visibility.Visible;
            TomTekst.Visibility = tom && !laster ? Visibility.Visible : Visibility.Collapsed;
            TomTekst.Text = sokVises
                ? "Ingen treff."
                : _postkasse.Type switch
                {
                    PostkasseType.Innboks or PostkasseType.KontoInnboks when _innboksFeil.Count > 0
                        && (_postkasse.KontoId is Guid kontoId ? _innboksFeil.Any(f => f.AccountId == kontoId) : _innboksFeil.Count >= Epost.Alle.Count)
                        => "Fikk ikke hentet innboksen. Brev prøver igjen av seg selv.",
                    PostkasseType.Innboks or PostkasseType.KontoInnboks => "Innboksen er tom.",
                    PostkasseType.Festet => "Ingen festede e-poster. Fest en e-post med festeknappen over e-posten (eller S).",
                    PostkasseType.Kladd => "Ingen kladder. Det du skriver lagres her av seg selv til det er sendt.",
                    PostkasseType.Utboks => "Utboks er tom – alt er sendt.",
                    PostkasseType.Filter => "Ingen e-post i innboksen passer filteret.",
                    PostkasseType.Vip => "Ingen e-post fra VIP-avsendere i innboksen.",
                    PostkasseType.FraClaude => "Ingen forslag nå. Utkast Claude lager til deg, dukker opp her.",
                    _ => "Ingen e-post her.",
                };
            Henter.Visibility = !tom && !sokVises && (_henter || _postkasseHenter) ? Visibility.Visible : Visibility.Collapsed;
        }

        // Kontoer og generell feil som alt står i feilbanneret – så samme feil ikke lagres i app_feil hvert 2. minutt
        private readonly Dictionary<Guid, MailErrorKind> _bannerKonto = new Dictionary<Guid, MailErrorKind>();
        private string? _bannerGenerell;

        /// <summary>
        /// Kontoer som ikke kunne hentes, vises i feilbanneret øverst (Tor 13.12.2026: tjeneste, feilkode,
        /// «Prøv igjen», lagret i app_feil) – aldri en boks. Raden tas bort når kontoen virker igjen.
        /// </summary>
        private void VisFeillinjer()
        {
            Feillinjer.Children.Clear();
            VisManglendeInnlogging();

            Func<Task> provIgjen = () => _postkasse.ErFraInnboksen ? HentAsync() : HentPostkasseAsync();
            if (_generellFeil != _bannerGenerell)
            {
                if (_generellFeil != null)
                {
                    Feilbanner.Vis("Henting av e-post", "Henting", _generellFeil, provIgjen);
                }
                else
                {
                    Feilbanner.Skjul("Henting av e-post");
                }
                _bannerGenerell = _generellFeil;
            }

            var naa = new Dictionary<Guid, AccountFailure>();
            foreach (AccountFailure f in _innboksFeil.Concat(_postkasseFeil))
            {
                naa[f.AccountId] = f;
            }
            foreach (AccountFailure f in naa.Values)
            {
                Account? konto = Epost.Finn(f.AccountId);
                if (konto == null || (_bannerKonto.TryGetValue(f.AccountId, out MailErrorKind type) && type == f.Error.Kind))
                {
                    continue;
                }
                _bannerKonto[f.AccountId] = f.Error.Kind;
                Feilbanner.Vis("Henting fra " + Epost.Navn(konto), f.Error, provIgjen);
            }
            foreach (Guid id in _bannerKonto.Keys.Where(id => !naa.ContainsKey(id)).ToList())
            {
                _bannerKonto.Remove(id);
                Account? konto = Epost.Finn(id);
                if (konto != null)
                {
                    Feilbanner.Skjul("Henting fra " + Epost.Navn(konto));
                }
            }
            VisUtbokslinje();
            VisOppfolgingslinjer();
        }

        /// <summary>
        /// Nederst i venstre kolonne: én knapp per konto som mangler innlogging eller passord, til det er ordnet.
        /// </summary>
        private void VisManglendeInnlogging()
        {
            InnloggingMangler.Children.Clear();
            foreach (AccountFailure f in _innboksFeil)
            {
                MailErrorKind type = f.Error.Kind;
                if (type != MailErrorKind.NeedsGoogleSignIn && type != MailErrorKind.MissingPassword && type != MailErrorKind.Authentication)
                {
                    continue;
                }
                Account? konto = Epost.Finn(f.AccountId);
                if (konto == null)
                {
                    continue;
                }
                var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                innhold.Children.Add(new FontIcon { Glyph = "\uE8D7", FontSize = 14 });
                innhold.Children.Add(new TextBlock { Text = "Logg inn: " + Epost.Navn(konto), TextWrapping = TextWrapping.Wrap });
                var knapp = new Button { Content = innhold, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Left };
                ToolTipService.SetToolTip(knapp, f.Error.Message);
                if (type == MailErrorKind.NeedsGoogleSignIn && Epost.Google.IsConfigured && !konto.FraServer)
                {
                    knapp.Click += (_, _) => _ = LoggInnPaaNyttAsync(konto);
                }
                else
                {
                    knapp.Click += (_, _) => InnstillingerVindu.Vis(InnstillingerDel.Kontoer);
                }
                InnloggingMangler.Children.Add(knapp);
            }
        }

        private async Task LoggInnPaaNyttAsync(Account konto)
        {
            VisBoble("Fullfør innloggingen i nettleseren som åpnet seg", angre: false, lenge: true);
            string? feil = await Epost.LoggInnPaaNyttAsync(konto);
            if (feil == null || feil.Length == 0)
            {
                Boble.Skjul(); // Kontoene er endret – innboksen hentes på nytt av seg selv
            }
            else
            {
                VisBoble(feil, angre: false, lenge: true);
            }
        }

        // =====================================================================
        // Henting
        // =====================================================================

        /// <summary>
        /// Innboksvakta: e-post er kommet eller borte. Hentes med en gang, men høyst hvert 5. sekund når mye skjer
        /// på rad. Pågår en henting alt, kan den ha sett innboksen før endringen – da hentes det én gang til etterpå.
        /// </summary>
        private void InnboksenEndret()
        {
            // Skjult i kurven ser ingen lista: vent til vinduet vises igjen (klokka henter uansett hvert 10. minutt)
            if (!VinduetSynlig())
            {
                _endretMensSkjult = true;
                return;
            }
            if (_henter)
            {
                _hentIgjen = true;
                return;
            }
            if (_signalKlokke.IsRunning)
            {
                return;
            }
            TimeSpan vent = TimeSpan.FromSeconds(5) - (DateTime.UtcNow - _sistHentet);
            _signalKlokke.Interval = vent > TimeSpan.FromMilliseconds(100) ? vent : TimeSpan.FromMilliseconds(100);
            _signalKlokke.Start();
        }

        /// <summary>Henter innboksen hos alle kontoene (ved oppstart, når innboksvakta sier fra, med F5, og av klokka som reserve).</summary>
        private async Task HentAsync()
        {
            IReadOnlyList<Account> kontoer = Epost.Alle;
            if (_henter || kontoer.Count == 0)
            {
                return;
            }
            _henter = true;
            DateTime startet = DateTime.UtcNow;
            _sistHentet = startet;
            _endretMensSkjult = false;
            OppdaterTomTilstand();

            try
            {
                UnifiedInbox svar = await Epost.Tjeneste.FetchUnifiedInboxAsync(kontoer, AntallPerKonto);
                // Kontoer som ikke svarte, beholder e-postene de hadde – ellers ble innboksen tom når nettet falt ut
                _innboks = svar.MedGamle(_innboks, m => Epost.Tjeneste.ErBorte(m)).ToList();
                _innboksFeil = svar.Failures;
                if (svar.Failures.Count == 0)
                {
                    _sistVellykket = startet;
                }

                // Regler som trenger teksten i e-posten (serveren kjører de andre selv) – som på iPhone
                await Regelverk.HentHvisGammelAsync();
                _ = Filterverk.HentHvisGammelAsync();
                (HashSet<string> tattUt, _, _) = await Regelverk.KjorAsync(svar.Messages); // ikke _innboks, som kan endres mens reglene venter på serveren
                if (tattUt.Count > 0)
                {
                    _innboks.RemoveAll(m => tattUt.Contains(m.Id));
                }
                Adressebok.Legg(_innboks);
                Soklager.Legg(_innboks);       // hodene i det lokale lageret, så ny e-post er søkbar med en gang
                Soklager.FyllIBakgrunnen();    // de 1000 nyeste per konto med tekst (høyst hvert 20. minutt)
                OppdaterKopier();
                _generellFeil = null;
                foreach (MailException feil in svar.Failures.Select(f => f.Error))
                {
                    Logg.Info("Henting av innboks feilet: " + feil.Kind);
                }

                // Lest/festet endret mens hentingen pågikk: det som ble gjort her, vinner over serverens gamle svar
                foreach (string id in _endretHer.Where(p => p.Value.Tid < startet).Select(p => p.Key).ToList())
                {
                    _endretHer.Remove(id);
                }
                if (_endretHer.Count > 0)
                {
                    for (int i = 0; i < _innboks.Count; i++)
                    {
                        if (_endretHer.TryGetValue(_innboks[i].Id, out var her))
                        {
                            _innboks[i] = _innboks[i] with
                            {
                                IsRead = her.Lest ?? _innboks[i].IsRead,
                                IsFlagged = her.Festet ?? _innboks[i].IsFlagged,
                            };
                        }
                    }
                }

                // Det som ble flyttet før denne hentingen startet, er borte fra serveren nå
                foreach (string id in _skjult.Where(p => p.Value is DateTime t && t < startet).Select(p => p.Key).ToList())
                {
                    _skjult.Remove(id);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente innboksen", feil);
                _generellFeil = Feiltekst.Norsk(feil);
            }
            finally
            {
                _henter = false;
                _forsteHentingFerdig = true;
                if (_hentIgjen)
                {
                    _hentIgjen = false;
                    InnboksenEndret();
                }
            }

            if (_postkasse.ErFraInnboksen)
            {
                VisListe();
                if (_postkasse.Type == PostkasseType.Festet)
                {
                    _ = HentFestetArkivAsync();
                }
            }
            else
            {
                OppdaterTellere();
                OppdaterTomTilstand();
                await HentPostkasseAsync();
            }

            // Sendt og Claude-utkast trengs bare når noen ser på Brev
            if (VinduetSynlig())
            {
                _ = HentSendtAsync();
                _ = HentClaudeUtkastAsync();
                _ = Hyttemerker.HentAsync();
                _ = VipListe.SynkAsync();
                _ = HentOppfolgingAsync();
            }

            if (!_harFokusert && _liste.Antall > 0)
            {
                _harFokusert = true;
                Liste.Focus(FocusState.Programmatic);
            }
        }

        /// <summary>
        /// Henter de nyeste i Sendt hos alle kontoene i bakgrunnen, så svarene dine står som kort i samtalen
        /// og adressene du skriver til, blir foreslått. Feil her er stille (innboksen viser dem alt).
        /// </summary>
        private int _skjulteTikk;
        private DateTime _sistVist = DateTime.MinValue;

        /// <summary>
        /// Hovedvinduet ble aktivt: kom det fram fra kurven og er det lenge siden sist, hentes det med en gang
        /// (skjult hentes det bare hvert 10. minutt).
        /// </summary>
        internal static void VinduetVises()
        {
            if (Aktiv is HovedSide side && (KomFramFraKurven(side) | side._endretMensSkjult))
            {
                _ = side.HentAsync();
            }
        }

        private static bool KomFramFraKurven(HovedSide side)
        {
            bool lengeSiden = DateTime.UtcNow - side._sistVist > TimeSpan.FromMinutes(2) && side._skjulteTikk > 0;
            side._sistVist = DateTime.UtcNow;
            side._skjulteTikk = 0;
            return lengeSiden;
        }

        /// <summary>Står hovedvinduet framme (ikke skjult i kurven)?</summary>
        private bool VinduetSynlig()
        {
            try
            {
                return XamlRoot == null
                    || Microsoft.UI.Windowing.AppWindow.GetFromWindowId(XamlRoot.ContentIslandEnvironment.AppWindowId).IsVisible;
            }
            catch
            {
                return true;
            }
        }

        private async Task HentSendtAsync()
        {
            if (_henterSendt || Epost.Alle.Count == 0)
            {
                return;
            }
            _henterSendt = true;
            using IDisposable prioritet = MailService.Med(MailPrioritet.Bakgrunn); // slipper til når ingenting annet venter
            try
            {
                var oppgaver = Epost.Alle.Select(async konto =>
                {
                    try
                    {
                        return await Epost.Tjeneste.FetchSummariesAsync(konto, MailFolderKind.Sent, 40);
                    }
                    catch (Exception)
                    {
                        return (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>();
                    }
                }).ToList();
                IReadOnlyList<MessageSummary>[] lister = await Task.WhenAll(oppgaver);
                var kjente = new HashSet<string>(_sendt.Select(m => m.Id));
                _sendt = lister.SelectMany(l => l).ToList();
                if (SamlerSamtaler && _sendt.Any(m => !kjente.Contains(m.Id)))
                {
                    VisListe(); // Dine egne svar kan binde sammen e-poster som sto på hver sin rad
                }
                Adressebok.Legg(_sendt);
                Soklager.Legg(_sendt);
                _ = OppdaterPostkasserStilleAsync();
                // Mottakerne i Sendt (500 siste per konto), høyst én gang i døgnet – de du har skrevet til, foreslås først
                _ = Adressebok.HentFraSendtAsync();
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente Sendt", feil);
            }
            finally
            {
                _henterSendt = false;
            }
        }

        /// <summary>
        /// Sendt, Kladd og Arkiv oppdateres stille i bakgrunnen (høyst hvert 5. minutt), så de står der med en gang
        /// du åpner dem (som iPhone/Mac 21.12.2026). Går bakerst i køen hos hver konto.
        /// </summary>
        private async Task OppdaterPostkasserStilleAsync()
        {
            if (DateTime.UtcNow - _sistStille < TimeSpan.FromMinutes(5) || Epost.Alle.Count == 0)
            {
                return;
            }
            _sistStille = DateTime.UtcNow;
            using IDisposable prioritet = MailService.Med(MailPrioritet.Bakgrunn);
            foreach (Postkasse postkasse in new[]
            {
                new Postkasse(PostkasseType.Sendt, "Sendt"),
                new Postkasse(PostkasseType.Kladd, "Kladd"),
                new Postkasse(PostkasseType.Arkiv, "Arkiv"),
            })
            {
                if (postkasse == _postkasse || postkasse.Spesialmappe is not MailFolderKind type)
                {
                    continue; // den som vises, oppdateres av den vanlige hentingen
                }
                try
                {
                    var feilet = new HashSet<Guid>();
                    var oppgaver = Epost.Alle.Select(async konto =>
                    {
                        try
                        {
                            return await Epost.Tjeneste.FetchSummariesAsync(konto, type, AntallPerKonto);
                        }
                        catch (MailException)
                        {
                            feilet.Add(konto.Id); // én konto som ikke svarer, skal ikke stoppe de andre
                            return (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>();
                        }
                    }).ToList();
                    IReadOnlyList<MessageSummary>[] lister = await Task.WhenAll(oppgaver);
                    if (postkasse != _postkasse)
                    {
                        _postkasseLager[postkasse] = MedHuskede(postkasse, lister, feilet);
                    }
                }
                catch (Exception feil)
                {
                    Logg.Info("Stille oppdatering av " + postkasse.Tittel + ": " + feil.Message); // en konto svarte ikke – tas neste runde
                }
            }
        }

        /// <summary>De ferske radene, og de vi husker fra før for kontoene som ikke svarte nå.</summary>
        private List<MessageSummary> MedHuskede(Postkasse postkasse, IEnumerable<IReadOnlyList<MessageSummary>> ferske, HashSet<Guid> feilet)
        {
            var lister = ferske.ToList();
            if (feilet.Count > 0 && _postkasseLager.TryGetValue(postkasse, out List<MessageSummary>? husket))
            {
                lister.Add(husket.Where(m => feilet.Contains(m.AccountId) && !Epost.Tjeneste.ErBorte(m)).ToList());
            }
            return MailService.Merge(lister).ToList();
        }

        /// <summary>Henter Sendt, Kladd, Arkiv (fra alle kontoene) eller en mappe hos én konto.</summary>
        /// <param name="trykket">Du valgte postkassen nå: hentingen går foran alt som står i kø hos kontoene.</param>
        private async Task HentPostkasseAsync(bool trykket = false)
        {
            if (_postkasse.ErFraInnboksen || (!trykket && _postkasseAvbryt != null))
            {
                return; // Den samme postkassen hentes alt: ikke avbryt den du nettopp åpnet for å begynne på nytt bakerst
            }
            _postkasseAvbryt?.Cancel();
            var avbryter = new System.Threading.CancellationTokenSource();
            _postkasseAvbryt = avbryter;
            try
            {
                using IDisposable prioritet = MailService.Med(trykket ? MailPrioritet.Forst : MailPrioritet.Vanlig, avbryter.Token);
                await HentPostkasseNaaAsync(avbryter.Token);
            }
            finally
            {
                if (ReferenceEquals(_postkasseAvbryt, avbryter))
                {
                    _postkasseAvbryt = null;
                }
            }
        }

        private async Task HentPostkasseNaaAsync(System.Threading.CancellationToken avbryt)
        {
            Postkasse postkasse = _postkasse;
            int versjon = _postkasseVersjon;
            if (postkasse.Type == PostkasseType.Utboks)
            {
                _postkasseHenter = false;
                VisListe();
                return;
            }
            _postkasseHenter = true;
            OppdaterTomTilstand();

            var lister = new List<IReadOnlyList<MessageSummary>>();
            var feil = new List<AccountFailure>();
            string? generell = null;
            try
            {
                if (postkasse.Type == PostkasseType.Mappe && postkasse.KontoId is Guid id && postkasse.MappeSti != null)
                {
                    Account? konto = Epost.Finn(id);
                    if (konto != null)
                    {
                        try
                        {
                            lister.Add(await Epost.Tjeneste.FetchSummariesAsync(konto, postkasse.MappeSti, AntallPerKonto));
                        }
                        catch (MailException ex)
                        {
                            feil.Add(new AccountFailure(konto.Id, ex));
                        }
                    }
                }
                else if (postkasse.Spesialmappe is MailFolderKind type)
                {
                    var oppgaver = Epost.Alle.Select(async konto =>
                    {
                        try
                        {
                            IReadOnlyList<MessageSummary> liste = await Epost.Tjeneste.FetchSummariesAsync(konto, type, AntallPerKonto);
                            return (Liste: liste, Feil: (AccountFailure?)null);
                        }
                        catch (OperationCanceledException)
                        {
                            return (Liste: (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>(), Feil: (AccountFailure?)null);
                        }
                        catch (MailException ex)
                        {
                            return (Liste: (IReadOnlyList<MessageSummary>)Array.Empty<MessageSummary>(), Feil: (AccountFailure?)new AccountFailure(konto.Id, ex));
                        }
                    }).ToList();
                    foreach ((IReadOnlyList<MessageSummary> liste, AccountFailure? f) in await Task.WhenAll(oppgaver))
                    {
                        lister.Add(liste);
                        if (f != null)
                        {
                            feil.Add(f);
                        }
                    }
                }
            }
            catch (OperationCanceledException)
            {
                return; // Du valgte en annen postkasse imens
            }
            catch (Exception ex)
            {
                Logg.Feil("Hente postkassen", ex);
                generell = Feiltekst.Norsk(ex);
            }

            if (versjon != _postkasseVersjon || avbryt.IsCancellationRequested)
            {
                return; // Brukeren har valgt en annen postkasse imens
            }
            HashSet<Guid> feilet = generell == null
                ? feil.Select(f => f.AccountId).ToHashSet()
                : Epost.Alle.Select(k => k.Id).ToHashSet();
            _eposter = MedHuskede(postkasse, lister, feilet);
            _postkasseLager[postkasse] = _eposter;
            Adressebok.Legg(_eposter);
            if (postkasse.Type is PostkasseType.Sendt or PostkasseType.Arkiv)
            {
                Soklager.Legg(_eposter);
            }
            _postkasseFeil = feil;
            if (generell != null)
            {
                _generellFeil = generell;
            }
            _postkasseHenter = false;
            VisListe();
        }

        // =====================================================================
        // Valg og leseren
        // =====================================================================

        /// <summary>E-posten tastene og knappene virker på.</summary>
        private EpostRad? Valgt => Liste.SelectedItem as EpostRad ?? _apen;

        private void Liste_ItemClick(object sender, ItemClickEventArgs e)
        {
            if (e.ClickedItem is EpostRad rad && !_leserApen)
            {
                AapneLeser(rad);
            }
        }

        private void Liste_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_leserApen && Liste.SelectedItem is EpostRad rad && !ReferenceEquals(rad, _apen))
            {
                _ = VisEpostAsync(rad);
            }
        }

        /// <summary>Dobbeltklikk: e-posten i eget vindu (Spark-punkt 5). En kladd åpnes i skrivevinduet.</summary>
        private void Liste_DoubleTapped(object sender, DoubleTappedRoutedEventArgs e)
        {
            EpostRad? rad = (e.OriginalSource as FrameworkElement)?.DataContext as EpostRad ?? Liste.SelectedItem as EpostRad;
            if (rad == null)
            {
                return;
            }
            e.Handled = true;
            AapneIEgetVindu(rad);
        }

        private void AapneIEgetVindu(EpostRad rad)
        {
            Kladd? kladd = KladdLager.FraRad(rad.Epost);
            if (kladd != null)
            {
                FortsettKladd(kladd);
            }
            else if (_postkasse.Type is PostkasseType.Kladd or PostkasseType.FraClaude)
            {
                _ = FortsettServerkladdAsync(rad);
            }
            else
            {
                Lesevindu.Aapne(rad, Samtale(rad.Epost));
            }
        }

        private void AapneLeser(EpostRad rad)
        {
            _leserApen = true;
            VisListeOgLeser();
            Liste.SelectedItem = rad;
            if (!ReferenceEquals(rad, _apen))
            {
                _ = VisEpostAsync(rad);
            }
            else
            {
                StartLesKlokke(rad);
            }
        }

        /// <summary>
        /// X eller Esc. Magasin: e-posten lukkes, og høyre side er tom – lista står alltid til venstre (Tor 26.12.2026).
        /// Klassisk: lista fyller hele bredden, én linje per e-post.
        /// </summary>
        private void LukkLeser()
        {
            if (_magasin)
            {
                Liste.SelectedItem = null;
                VisIngenEpost();
                Liste.Focus(FocusState.Programmatic);
                return;
            }
            _leserApen = false;
            _lesKlokke.Stop();
            Leseren.Visibility = Visibility.Collapsed;
            LeserKolonne.Width = new GridLength(0);
            ListeKolonne.Width = new GridLength(1, GridUnitType.Star);
            ListeFlate.BorderThickness = new Thickness(0);
            Liste.ItemTemplate = (DataTemplate)Resources["BredRadMal"];
            Liste.Focus(FocusState.Programmatic);
        }

        private void VisIngenEpost()
        {
            _apen = null;
            _lesKlokke.Stop();
            Leseren.VisIngen();
        }

        private async Task VisEpostAsync(EpostRad rad)
        {
            _apen = rad;
            _apnetFra = rad.Id;
            Kladd? kladd = KladdLager.FraRad(rad.Epost);
            if (kladd != null)
            {
                _lesKlokke.Stop();
                await Leseren.VisKladdAsync(kladd, rad);
                return;
            }
            StartLesKlokke(rad);
            await Leseren.VisAsync(rad, Samtale(rad.Epost), serverKladd: _postkasse.Type is PostkasseType.Kladd or PostkasseType.FraClaude);
        }

        /// <summary>Raden i lista for e-posten, eller en ny rad når den ikke står der (f.eks. et kort fra Sendt).</summary>
        private EpostRad RadFor(MessageSummary epost) =>
            _liste.Finn(epost.Id) ?? new EpostRad(epost, Epost.Finn(epost.AccountId));

        private void OppdaterVerktoy() => Leseren.OppdaterVerktoy();

        // ---- Merk som lest ----

        private void StartLesKlokke(EpostRad rad)
        {
            _lesKlokke.Stop();
            if (rad.ErLest)
            {
                return;
            }
            switch (Innstillinger.Felles.MerkSomLest)
            {
                case MerkSomLestValg.MedEnGang:
                    _ = SettLestAsync(rad, true);
                    break;
                case MerkSomLestValg.EtterToSekunder:
                    _lesId = rad.Id;
                    _lesKlokke.Start();
                    break;
            }
        }

        private void LesKlokkeGikk()
        {
            _lesKlokke.Stop();
            EpostRad? rad = _apen;
            if (_leserApen && rad != null && rad.Id == _lesId && !rad.ErLest)
            {
                _ = SettLestAsync(rad, true);
            }
        }

        // =====================================================================
        // Handlinger
        // =====================================================================

        /// <summary>Knappene i leseren (hovedvinduet og e-post i eget vindu).</summary>
        private void Leseren_Handling(object? sender, LeserHandlingArgs e) =>
            Utfor(e.Handling, e.Handling is LeserHandling.Arkiver or LeserHandling.Slett or LeserHandling.Flytt or LeserHandling.IkkeSpam or LeserHandling.Utsett
                && ApenRad() is EpostRad hele ? hele : e.Rad, e.Mappe, e.Tid); // gjelder hele samtalen, uansett hvilket kort som er åpent

        /// <summary>Gjør handlingen på e-posten. Brukes av leseren her, e-post i eget vindu og Ctrl+K.</summary>
        internal void Utfor(LeserHandling handling, EpostRad rad, FolderInfo? mappe = null, DateTimeOffset? tid = null)
        {
            switch (handling)
            {
                case LeserHandling.Arkiver:
                    _ = FlyttAsync(rad, MoveKind.Archive);
                    break;
                case LeserHandling.Slett:
                    _ = FlyttAsync(rad, MoveKind.Delete);
                    break;
                case LeserHandling.Flytt:
                    if (mappe != null)
                    {
                        _ = FlyttAsync(rad, MoveKind.Move, mappe.FullName, Leser.ErInnboks(mappe) ? "Innboks" : mappe.Name);
                    }
                    break;
                case LeserHandling.IkkeSpam:
                    _ = IkkeSpamAsync(rad);
                    break;
                case LeserHandling.Utsett:
                    Utsett(rad, tid);
                    break;
                case LeserHandling.Fest:
                    _ = SettFestetAsync(rad, !rad.ErFestet);
                    break;
                case LeserHandling.Lest:
                    if (ReferenceEquals(rad, _apen))
                    {
                        _lesKlokke.Stop(); // Han har bestemt selv
                    }
                    _ = SettLestAsync(rad, !rad.ErLest);
                    break;
                case LeserHandling.Svar:
                    _ = SkrivSvarAsync(rad, KladdType.Svar);
                    break;
                case LeserHandling.SvarAlle:
                    _ = SkrivSvarAsync(rad, KladdType.SvarAlle);
                    break;
                case LeserHandling.Videresend:
                    _ = SkrivSvarAsync(rad, KladdType.Videresend);
                    break;
                case LeserHandling.Lukk:
                    LukkLeser();
                    break;
                case LeserHandling.Stemme:
                    _ = StemmeAsync(rad);
                    break;
                case LeserHandling.LagGjoremal:
                    _ = LagGjoremalFraLeserAsync(rad);
                    break;
                case LeserHandling.EgetVindu:
                    Lesevindu.Aapne(rad, Samtale(rad.Epost));
                    break;
                case LeserHandling.FortsettKladd:
                    if (KladdLager.FraRad(rad.Epost) is Kladd kladd)
                    {
                        FortsettKladd(kladd);
                    }
                    else
                    {
                        _ = FortsettServerkladdAsync(rad);
                    }
                    break;
                case LeserHandling.SendKladdNaa:
                    if (KladdLager.FraRad(rad.Epost) is Kladd ut)
                    {
                        // Planlagt («Send senere»): tas tilbake fra serveren først, og sendes med «Sender · Angre» som vanlig
                        _ = ut.Status == KladdStatus.Planlagt ? Utsending.SendPlanlagtNaaAsync(ut) : Utsending.SendNaaAsync(ut);
                    }
                    break;
                case LeserHandling.ForkastKladd:
                    if (KladdLager.FraRad(rad.Epost) is Kladd lokal)
                    {
                        ForkastKladd(lokal);
                    }
                    else
                    {
                        _ = FlyttAsync(rad, MoveKind.Delete);
                    }
                    break;
            }
        }

        /// <summary>Den åpne e-posten i leseren byttet (et annet kort i samtalen).</summary>
        private void Leseren_EpostVist(object? sender, EpostRad rad)
        {
            _apen = rad;
            StartLesKlokke(rad);
        }

        private void Leseren_Melding(object? sender, Varsel varsel) => VisVarsel(varsel);

        private void Liste_ContextRequested(UIElement sender, ContextRequestedEventArgs args)
        {
            EpostRad? rad = (args.OriginalSource as FrameworkElement)?.DataContext as EpostRad ?? Liste.SelectedItem as EpostRad;
            if (rad == null)
            {
                return;
            }
            args.Handled = true;

            var meny = new MenuFlyout();
            Kladd? kladd = KladdLager.FraRad(rad.Epost);
            if (kladd != null)
            {
                meny.Items.Add(Leser.Menypunkt("Fortsett å skrive", "", "Enter", () => FortsettKladd(kladd)));
                if (kladd.Status == KladdStatus.Utboks)
                {
                    meny.Items.Add(Leser.Menypunkt("Send nå", "", "", () => _ = Utsending.SendNaaAsync(kladd)));
                }
                else if (kladd.Status == KladdStatus.Planlagt)
                {
                    meny.Items.Add(Leser.Menypunkt("Send nå", "\uE724", "", () => _ = Utsending.SendPlanlagtNaaAsync(kladd)));
                }
                meny.Items.Add(Leser.Menypunkt("Forkast", "", "Delete", () => ForkastKladd(kladd)));
            }
            else
            {
                Account? konto = Epost.Finn(rad.Epost.AccountId);
                if (konto != null)
                {
                    _ = Mappebuffer.HentAsync(konto);
                }
                meny.Items.Add(Leser.Menypunkt("Svar", "", "R", () => Utfor(LeserHandling.Svar, rad)));
                if (Leser.FlereMottakere(rad.Epost))
                {
                    meny.Items.Add(Leser.Menypunkt("Svar alle", "", "A", () => Utfor(LeserHandling.SvarAlle, rad)));
                }
                meny.Items.Add(Leser.Menypunkt("Videresend", "", "F", () => Utfor(LeserHandling.Videresend, rad)));
                meny.Items.Add(Leser.Menypunkt("Åpne i eget vindu", "", "", () => AapneIEgetVindu(rad)));
                meny.Items.Add(new MenuFlyoutSeparator());
                if (SpecialFolders.IsSpamName(rad.Epost.Folder))
                {
                    meny.Items.Add(Leser.Menypunkt("Ikke spam", "\uE73E", "", () => _ = IkkeSpamAsync(rad)));
                }
                meny.Items.Add(Leser.Menypunkt("Arkiver", "", "E", () => _ = FlyttAsync(rad, MoveKind.Archive)));
                meny.Items.Add(Leser.Menypunkt("Slett", "", "Delete", () => _ = FlyttAsync(rad, MoveKind.Delete)));
                meny.Items.Add(Leser.Menypunkt(rad.ErLest ? "Merk som ulest" : "Merk som lest", rad.ErLest ? "" : "", "U",
                    () => _ = SettLestAsync(rad, !rad.ErLest)));
                meny.Items.Add(Leser.Menypunkt(rad.ErFestet ? "Løsne" : "Fest", rad.ErFestet ? "" : "", "S",
                    () => _ = SettFestetAsync(rad, !rad.ErFestet)));
                if (rad.Epost.FromAddress.Contains('@'))
                {
                    meny.Items.Add(Leser.Menypunkt(VipListe.Er(rad.Epost.FromAddress) ? "Fjern " + rad.Avsender + " fra VIP" : "Legg " + rad.Avsender + " til VIP",
                        "\uE735", "", () => ByttVip(rad)));
                }
                var utsett = new MenuFlyoutSubItem { Text = "Utsett", Icon = new FontIcon { Glyph = "\uE823" } };
                Leser.FyllUtsettMeny(utsett.Items, rad.Epost, tid => Utsett(rad, tid));
                meny.Items.Add(utsett);
                meny.Items.Add(new MenuFlyoutSeparator());
                meny.Items.Add(Leseren.FlyttMeny(rad));
            }

            if (args.TryGetPosition(Liste, out Point punkt))
            {
                meny.ShowAt(Liste, punkt);
            }
            else if (Liste.ContainerFromItem(rad) is FrameworkElement rute)
            {
                meny.ShowAt(rute);
            }
            else
            {
                meny.ShowAt(Liste);
            }
        }

        /// <summary>
        /// Legger avsenderen til VIP eller tar den bort (høyreklikk på en e-post): stjerna på radene og postkassen
        /// «VIP» oppdateres med en gang, og bobla har Angre.
        /// </summary>
        private void ByttVip(EpostRad rad, bool boble = true)
        {
            bool erVip = VipListe.Bytt(rad.Epost.FromAddress);
            VipEndret();
            if (boble)
            {
                Boble.Vis(erVip ? rad.Avsender + " er lagt til VIP" : rad.Avsender + " er fjernet fra VIP", () => ByttVip(rad, boble: false), 6);
            }
        }

        private void VipEndret()
        {
            foreach (EpostRad r in _liste.Rader.ToList())
            {
                r.VipEndret();
            }
            if (Epost.Alle.Count > 0)
            {
                ByggMeny();
            }
            if (_postkasse.Type == PostkasseType.Vip)
            {
                VisListe();
            }
        }

        /// <summary>
        /// Arkiver, slett eller flytt: raden glir ut med en gang og neste e-post velges, serveren gjør jobben
        /// i bakgrunnen, og angre-bobla vises. Gjelder det e-posten som er åpen, blir leseren tom – neste e-post åpnes ikke. Går det galt, kommer raden tilbake og feilen står i bobla.
        /// </summary>
        private async Task FlyttAsync(EpostRad rad, MoveKind type, string? mappe = null, string? mappeNavn = null,
            string? boble = null, Func<Task>? etterAngre = null)
        {
            if (KladdLager.FraRad(rad.Epost) is Kladd lokal)
            {
                ForkastKladd(lokal);
                return;
            }
            rad = RadMed(rad.Id) ?? rad; // Et kort i en samtale: hele samtalen, som på iPhone og Mac
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || _skjult.ContainsKey(rad.Id))
            {
                return;
            }
            // Festet e-post som alt ligger i arkivet, kan ikke arkiveres en gang til
            bool festetIArkiv = _festetArkiv.Any(m => m.Id == rad.Id);
            if (type == MoveKind.Archive && festetIArkiv)
            {
                VisBoble("Ligger alt i arkivet. Løsne den for å ta den ut av Festet.", angre: false);
                return;
            }

            if (type == MoveKind.Archive && LiggerIArkivet(rad.Epost, konto))
            {
                VisBoble("Ligger alt i arkivet", angre: false);
                return;
            }

            bool varValgt = ReferenceEquals(_apen, rad) || ReferenceEquals(Liste.SelectedItem, rad) || ReferenceEquals(ApenRad(), rad);
            EpostRad? neste = _liste.Nabo(rad);
            _skjult[rad.Id] = null;

            Task<MoveResult> oppgave = type switch
            {
                MoveKind.Archive => Epost.Tjeneste.ArchiveAsync(konto, rad.Epost),
                MoveKind.Delete => Epost.Tjeneste.DeleteAsync(konto, rad.Epost),
                _ => Epost.Tjeneste.MoveAsync(konto, rad.Epost, mappe ?? ""),
            };
            var angring = new Angring(rad, konto, oppgave, _postkasse.ErFraInnboksen && !festetIArkiv)
            {
                Epost = Raa(rad.Epost),
                EtterAngre = etterAngre,
                SokVersjon = _sokTreff.Any(m => m.Id == rad.Id) ? _sokVersjon : null,
            };
            // Kopiene i de andre innboksene følger bare med når raden selv ligger i innboksen. Fra Sendt, Arkiv
            // eller en mappe skal ikke en annen kontos innboks røres.
            if (type is (MoveKind.Archive or MoveKind.Delete) && angring.FraInnboks)
            {
                angring.Kopier.AddRange(FlyttKopier(rad.Epost, type));
            }
            // Raden står for flere e-poster: resten av samtalen (eller møtesvarene) følger med, og kommer tilbake med Angre
            FlyttResten(angring, type, mappe);
            int antall = angring.Medlemmer.Count + 1;
            _angring = angring;

            try
            {
                if (Liste.ContainerFromItem(rad) is ListViewItem rute && rute.ContentTemplateRoot is SveipFlate flate)
                {
                    await flate.GliUtAsync();
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Animasjon ved flytting", feil);
            }

            _liste.Fjern(rad);
            if (varValgt)
            {
                if (_leserApen)
                {
                    // Arkiver, Slett og Flytt på en åpen e-post: tilbake til lista, ingen ny e-post åpnes (Tor 26.12.2026)
                    Liste.SelectedItem = null;
                    VisIngenEpost();
                }
                else if (neste != null && _liste.Finn(neste.Id) != null)
                {
                    Liste.SelectedItem = neste;
                    _apen = neste;
                }
                else
                {
                    Liste.SelectedItem = null;
                    VisIngenEpost();
                }
            }
            OppdaterTellere();
            OppdaterTomTilstand();

            VisBoble(boble ?? type switch
            {
                MoveKind.Archive => antall > 1 ? "Arkivert (" + antall + ")" : "Arkivert",
                MoveKind.Delete => antall > 1 ? "Slettet (" + antall + ")" : "Slettet",
                _ => "Flyttet til «" + (mappeNavn ?? mappe) + "»",
            }, angre: true);

            try
            {
                await oppgave;
                _skjult[rad.Id] = DateTime.UtcNow;
                FjernFraKilde(rad.Id, angring.FraInnboks);
                // Flyttet ut: Brev slutter å holde rede på den som utsatt (Angre setter utsettelsen tilbake)
                angring.UtsattTil = Utsatt.Glem(rad.Epost);
            }
            catch (Exception feil)
            {
                _skjult.Remove(rad.Id);
                if (ReferenceEquals(_angring, angring))
                {
                    _angring = null;
                }
                // Raden kom tilbake: da skal kopiene i de andre kontoene tilbake også (er Angre alt trykket,
                // er de på vei tilbake)
                if (!angring.Brukt)
                {
                    angring.Brukt = true;
                    foreach ((Account kKonto, string kId, Task<MoveResult> kOppgave) in angring.Kopier)
                    {
                        _ = AngreKopiAsync(kKonto, kId, kOppgave);
                    }
                    foreach (Medlem medlem in angring.Medlemmer)
                    {
                        _ = AngreMedlemAsync(medlem);
                    }
                }
                VisListe();
                // Feilbanneret (Tor 13.12.2026): tjeneste, feilkode og norsk tekst, lagret i app_feil
                Feilbanner.Vis("Flytting av e-post", feil);
            }
        }

        /// <summary>Angre siste arkivering, sletting eller flytting (knappen i bobla eller Ctrl+Z).</summary>
        private async Task AngreAsync()
        {
            Angring? angring = _angring;
            if (angring == null || angring.Brukt)
            {
                return;
            }
            angring.Brukt = true;
            _angring = null;
            Boble.Skjul();
            if (angring.EtterAngre != null)
            {
                _ = angring.EtterAngre();
            }

            // Kopiene i de andre kontoene tilbake også (stille). Før ventingen under, så de kommer tilbake også
            // når flyttingen av raden selv feiler.
            foreach ((Account kKonto, string kId, Task<MoveResult> kOppgave) in angring.Kopier)
            {
                _ = AngreKopiAsync(kKonto, kId, kOppgave);
            }
            foreach (Medlem medlem in angring.Medlemmer)
            {
                _ = AngreMedlemAsync(medlem);
            }

            MoveResult resultat;
            try
            {
                resultat = await angring.Oppgave;
            }
            catch (Exception)
            {
                return; // Flyttingen gikk ikke – raden er alt tilbake
            }

            // Tilbake i lista med en gang; serveren følger etter
            MessageSummary epost = angring.Epost;
            _skjult.Remove(epost.Id);
            LeggTilKilde(epost, angring.FraInnboks);
            LeggTilbakeISoket(epost, angring);
            VisListe();
            VelgId(epost.Id);

            try
            {
                uint? nyUid = await Epost.Tjeneste.UndoMoveAsync(angring.Konto, resultat);
                if (nyUid is uint uid)
                {
                    MessageSummary ny = epost with { Uid = uid, Folder = resultat.SourceFolder };
                    if (angring.UtsattTil is DateTimeOffset utsattTil)
                    {
                        Utsatt.Sett(ny, utsattTil);
                    }
                    bool varValgt = ReferenceEquals(Liste.SelectedItem, _liste.Finn(epost.Id));
                    FjernFraKilde(epost.Id, angring.FraInnboks);
                    LeggTilKilde(ny, angring.FraInnboks);
                    LeggTilbakeISoket(ny, angring);
                    VisListe();
                    if (varValgt)
                    {
                        VelgId(ny.Id);
                    }
                }
                else
                {
                    await HentAsync();
                }
            }
            catch (Exception feil)
            {
                FjernFraKilde(epost.Id, angring.FraInnboks);
                VisListe();
                Feilbanner.Vis("Angre flytting", feil);
            }
        }

        private void VelgId(string id)
        {
            EpostRad? rad = _liste.Finn(id);
            if (rad != null)
            {
                Liste.SelectedItem = rad;
                Liste.ScrollIntoView(rad);
            }
        }

        private async Task SettLestAsync(EpostRad rad, bool lest)
        {
            if (KladdLager.ErLokal(rad.Epost))
            {
                return;
            }
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || rad.ErLest == lest)
            {
                return;
            }
            MessageSummary foer = rad.Epost;
            HuskEndret(rad.Id, lest: lest);
            rad.SettLest(lest);
            ErstattIKilde(rad.Id, lest: lest);
            OppdaterTellere();
            if (ReferenceEquals(rad, _apen))
            {
                OppdaterVerktoy();
            }
            SammeForKopiene(foer, (k, m) => Epost.Tjeneste.SetReadAsync(k, m, lest));
            // Raden står for flere e-poster (samtale eller møtesvar): alle merkes, ellers ble tallet på uleste stående
            foreach (MessageSummary m in AndreIRaden(rad.Id).ToList())
            {
                MessageSummary naa = Raa(m);
                if (naa.IsRead != lest)
                {
                    _ = SettSvarLestAsync(naa, lest);
                }
            }
            if (_liste.Finn(rad.Id) == null && RadMed(rad.Id) != null)
            {
                VisListe(); // Et kort i en samtale: raden er lest når alle er det
            }
            try
            {
                await Epost.Tjeneste.SetReadAsync(konto, foer, lest);
            }
            catch (Exception feil)
            {
                HuskEndret(rad.Id, lest: !lest);
                rad.SettLest(!lest);
                ErstattIKilde(rad.Id, lest: !lest);
                OppdaterTellere();
                if (ReferenceEquals(rad, _apen))
                {
                    OppdaterVerktoy();
                }
                VisHandlingsfeil("Merke som " + (lest ? "lest" : "ulest"), feil);
            }
        }

        /// <summary>En av de andre e-postene bak raden (samtale eller møtesvar) merkes sammen med den.</summary>
        private async Task SettSvarLestAsync(MessageSummary svar, bool lest)
        {
            if (Epost.Finn(svar.AccountId) is not Account konto)
            {
                return;
            }
            HuskEndret(svar.Id, lest: lest);
            ErstattIKilde(svar.Id, lest: lest);
            OppdaterTellere();
            SammeForKopiene(svar, (k, m) => Epost.Tjeneste.SetReadAsync(k, m, lest));
            try
            {
                await Epost.Tjeneste.SetReadAsync(konto, svar, lest);
            }
            catch (Exception feil)
            {
                HuskEndret(svar.Id, lest: !lest);
                ErstattIKilde(svar.Id, lest: !lest);
                OppdaterTellere();
                VisHandlingsfeil("Merke som " + (lest ? "lest" : "ulest"), feil);
            }
        }

        private void HuskEndret(string id, bool? lest = null, bool? festet = null)
        {
            _endretHer.TryGetValue(id, out var for_);
            _endretHer[id] = (lest ?? for_.Lest, festet ?? for_.Festet, DateTime.UtcNow);
        }

        private async Task SettFestetAsync(EpostRad rad, bool festet)
        {
            if (KladdLager.ErLokal(rad.Epost))
            {
                return;
            }
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || rad.ErFestet == festet)
            {
                return;
            }
            MessageSummary foer = rad.Epost;
            HuskEndret(rad.Id, festet: festet);
            rad.SettFestet(festet);
            ErstattIKilde(rad.Id, festet: festet);
            if (ReferenceEquals(rad, _apen))
            {
                OppdaterVerktoy();
            }
            // Raden er festet når noe i samtalen er det: da løsnes alt som er festet
            if (!festet)
            {
                foreach (MessageSummary m in AndreIRaden(rad.Id).Select(Raa).Where(m => m.IsFlagged).ToList())
                {
                    _ = LosneMedlemAsync(m);
                }
            }
            SammeForKopiene(foer, (k, m) => Epost.Tjeneste.SetFlaggedAsync(k, m, festet));
            try
            {
                await Epost.Tjeneste.SetFlaggedAsync(konto, foer, festet);
            }
            catch (Exception feil)
            {
                HuskEndret(rad.Id, festet: !festet);
                rad.SettFestet(!festet);
                ErstattIKilde(rad.Id, festet: !festet);
                if (ReferenceEquals(rad, _apen))
                {
                    OppdaterVerktoy();
                }
                VisHandlingsfeil(festet ? "Feste" : "Løsne", feil);
            }
        }

        /// <summary>En av de andre e-postene i samtalen løsnes sammen med raden.</summary>
        private async Task LosneMedlemAsync(MessageSummary epost)
        {
            if (Epost.Finn(epost.AccountId) is not Account konto)
            {
                return;
            }
            HuskEndret(epost.Id, festet: false);
            ErstattIKilde(epost.Id, festet: false);
            SammeForKopiene(epost, (k, m) => Epost.Tjeneste.SetFlaggedAsync(k, m, false));
            try
            {
                await Epost.Tjeneste.SetFlaggedAsync(konto, epost, false);
            }
            catch (Exception feil)
            {
                HuskEndret(epost.Id, festet: true);
                ErstattIKilde(epost.Id, festet: true);
                VisListe();
                VisHandlingsfeil("Løsne", feil);
            }
        }

        /// <summary>Feil i en handling på en e-post: i feilbanneret, ikke som boble (Tor 13.12.2026).</summary>
        private void VisHandlingsfeil(string hva, Exception feil) => Feilbanner.Vis(hva, feil);

        // ---- Kildelistene (det som er hentet fra serveren) ----

        /// <summary>
        /// Lest eller festet inn i listene. Bare det som ble endret: raden kan stå for flere e-poster, og er da ulest eller
        /// festet uten at den øverste e-posten er det.
        /// </summary>
        private void ErstattIKilde(string id, bool? lest = null, bool? festet = null)
        {
            foreach (List<MessageSummary> liste in new[] { _innboks, _eposter, _festetArkiv })
            {
                for (int i = 0; i < liste.Count; i++)
                {
                    if (liste[i].Id == id)
                    {
                        liste[i] = liste[i] with { IsRead = lest ?? liste[i].IsRead, IsFlagged = festet ?? liste[i].IsFlagged };
                    }
                }
            }
        }

        private void FjernFraKilde(string id, bool innboks)
        {
            if (innboks)
            {
                _innboks.RemoveAll(m => m.Id == id);
            }
            else
            {
                _eposter.RemoveAll(m => m.Id == id);
            }
            _festetArkiv.RemoveAll(m => m.Id == id);
            _sokTreff.RemoveAll(m => m.Id == id); // ellers kom et slettet treff tilbake i lista ved neste henting
        }

        /// <summary>Ligger e-posten i mappa kontoen arkiverer til?</summary>
        private static bool LiggerIArkivet(MessageSummary epost, Account konto) =>
            Mappebuffer.Finn(konto.Id) is IReadOnlyList<FolderInfo> mapper
            && SpecialFolders.Resolve(MailFolderKind.Archive, mapper, konto.Kind == AccountKind.Gmail)?.FullName == epost.Folder;

        private void LeggTilKilde(MessageSummary epost, bool innboks)
        {
            // Festet viser også arkivert e-post: den hører hjemme i sin egen liste, ikke i innboksen
            List<MessageSummary> liste = innboks ? _innboks : _postkasse.Type == PostkasseType.Festet ? _festetArkiv : _eposter;
            if (!liste.Any(m => m.Id == epost.Id))
            {
                liste.Add(epost);
            }
        }

        /// <summary>Angre på et søketreff: raden tilbake i trefflista, så lenge det samme søket står der.</summary>
        private void LeggTilbakeISoket(MessageSummary epost, Angring angring)
        {
            if (angring.SokVersjon == _sokVersjon && !_sokTreff.Any(m => m.Id == epost.Id))
            {
                _sokTreff = _sokTreff.Append(epost).OrderByDescending(m => m.Date).ToList();
            }
        }

        // ---- Angre-bobla ----

        private void VisBoble(string tekst, bool angre, bool lenge = false) =>
            Boble.Vis(tekst, angre ? () => _ = AngreAsync() : null, lenge ? 12 : 6);

        private void VisVarsel(Varsel varsel)
        {
            if (!varsel.Sending)
            {
                Boble.Vis(varsel.Tekst, varsel.Angre, varsel.Sekunder, varsel.Knapp, varsel.FolgOpp);
                return;
            }
            // Hver sending har sin egen boble til angrefristen er ute: arkiverer du e-posten rett etterpå, kan begge angres
            var sender = new AngreBoble { HorizontalAlignment = HorizontalAlignment.Center };
            sender.Borte += (_, _) => Bobler.Children.Remove(sender);
            Bobler.Children.Insert(0, sender);
            sender.Vis(varsel.Tekst, varsel.Angre, varsel.Sekunder, varsel.Knapp, varsel.FolgOpp);
        }

        /// <summary>Ctrl+Z: angrer det nyeste som står i en boble, ellers den siste flyttingen (i 30 sekunder).</summary>
        private void AngreSiste()
        {
            AngreBoble? nyeste = Bobler.Children.OfType<AngreBoble>().Where(b => b.KanAngre).OrderByDescending(b => b.Vist).FirstOrDefault();
            bool flyttingErNyere = _angring != null && nyeste != null && !ReferenceEquals(nyeste, Boble) && _angring.Tid > nyeste.Vist;
            if ((nyeste == null || flyttingErNyere) && _angring != null && DateTime.UtcNow - _angring.Tid < TimeSpan.FromSeconds(30))
            {
                _ = AngreAsync();
                return;
            }
            nyeste?.Angre();
        }

        private sealed class Angring
        {
            public Angring(EpostRad rad, Account konto, Task<MoveResult> oppgave, bool fraInnboks)
            {
                Rad = rad;
                Epost = rad.Epost;
                Konto = konto;
                Oppgave = oppgave;
                FraInnboks = fraInnboks;
            }

            /// <summary>Når flyttingen ble gjort – Ctrl+Z angrer den bare en kort stund etterpå.</summary>
            public DateTime Tid { get; } = DateTime.UtcNow;

            public EpostRad Rad { get; }
            /// <summary>E-posten slik den ble hentet (raden kan vise emnet og flaggene for flere).</summary>
            public MessageSummary Epost { get; init; }
            /// <summary>Resten av samtalen, flyttet sammen med raden.</summary>
            public List<Medlem> Medlemmer { get; } = new List<Medlem>();
            public Account Konto { get; }
            public Task<MoveResult> Oppgave { get; }
            public bool FraInnboks { get; }
            public bool Brukt { get; set; }
            /// <summary>Søket raden var et treff i (null når den ikke var det). Angre legger den tilbake i trefflista.</summary>
            public int? SokVersjon { get; init; }
            /// <summary>E-posten var utsatt til dette tidspunktet da den ble flyttet (settes tilbake ved Angre).</summary>
            public DateTimeOffset? UtsattTil { get; set; }
            /// <summary>Gjøres i tillegg når Angre trykkes (f.eks. «Ikke spam»: adressen tas av lista igjen).</summary>
            public Func<Task>? EtterAngre { get; init; }
            /// <summary>Kopiene i andre kontoer som ble flyttet sammen med raden.</summary>
            public List<(Account Konto, string Id, Task<MoveResult> Oppgave)> Kopier { get; } = new List<(Account, string, Task<MoveResult>)>();
        }

        /// <summary>Hvilke rader som er kopier i en konto som skjuler dubletter.</summary>
        private void OppdaterKopier()
        {
            var skjuler = new HashSet<Guid>(Epost.Alle.Where(k => k.SkjulerDubletter).Select(k => k.Id));
            _kopier = Dubletter.Kopier(_innboks, skjuler);
        }

        /// <summary>Arkiverer eller sletter de andre kopiene av samme e-post (samme Message-ID) i de andre kontoene.</summary>
        private List<(Account, string, Task<MoveResult>)> FlyttKopier(MessageSummary epost, MoveKind type)
        {
            var ut = new List<(Account, string, Task<MoveResult>)>();
            foreach (MessageSummary kopi in Dubletter.AndreKopier(_innboks, epost))
            {
                if (Epost.Finn(kopi.AccountId) is not Account kKonto || _skjult.ContainsKey(kopi.Id))
                {
                    continue;
                }
                _skjult[kopi.Id] = null;
                Task<MoveResult> oppgave = type == MoveKind.Delete
                    ? Epost.Tjeneste.DeleteAsync(kKonto, kopi)
                    : Epost.Tjeneste.ArchiveAsync(kKonto, kopi);
                ut.Add((kKonto, kopi.Id, oppgave));
                _ = FulgteKopienAsync(kopi.Id, oppgave);
            }
            return ut;
        }

        private async Task FulgteKopienAsync(string id, Task<MoveResult> oppgave)
        {
            try
            {
                await oppgave;
                _skjult[id] = DateTime.UtcNow;
            }
            catch (Exception feil)
            {
                // Kopien er bare skjult; den vises ikke uansett. Logg det, så Claude ser det.
                _skjult.Remove(id);
                Logg.Feil("Flytte kopien i den andre kontoen", feil);
            }
        }

        private async Task AngreKopiAsync(Account konto, string id, Task<MoveResult> oppgave)
        {
            try
            {
                MoveResult r = await oppgave;
                uint? nyUid = await Epost.Tjeneste.UndoMoveAsync(konto, r);
                // Kopien er tilbake i innboksen sin: den skal ikke stå som skjult til neste henting
                int plass = _innboks.FindIndex(m => m.Id == id);
                if (nyUid is uint uid && plass >= 0)
                {
                    _innboks[plass] = _innboks[plass] with { Uid = uid, Folder = r.SourceFolder };
                    _skjult.Remove(id);
                    OppdaterKopier();
                    if (_postkasse.ErFraInnboksen)
                    {
                        VisListe();
                    }
                    else
                    {
                        OppdaterTellere();
                    }
                }
                else
                {
                    // Serveren sa ikke hvilken UID kopien fikk: hent innboksen, så står den riktig
                    await HentAsync();
                }
            }
            catch (Exception feil)
            {
                // Ble kopien aldri flyttet, er den alt tatt ut av de skjulte (FulgteKopienAsync)
                Logg.Feil("Angre flytting av kopien", feil);
            }
        }

        /// <summary>Lest og festet gjøres på kopiene i de andre kontoene også (stille).</summary>
        private void SammeForKopiene(MessageSummary epost, Func<Account, MessageSummary, Task> gjor)
        {
            foreach (MessageSummary kopi in Dubletter.AndreKopier(_innboks, epost))
            {
                if (Epost.Finn(kopi.AccountId) is Account kKonto)
                {
                    _ = Stille(gjor(kKonto, kopi));
                }
            }

            static async Task Stille(Task t)
            {
                try
                {
                    await t;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Endre kopien i den andre kontoen", feil);
                }
            }
        }

        // =====================================================================
        // Tastatur
        // =====================================================================

        private bool SkriverITekst()
        {
            if (XamlRoot == null)
            {
                return false;
            }
            object? fokus = FocusManager.GetFocusedElement(XamlRoot);
            return fokus is TextBox or PasswordBox or AutoSuggestBox or RichEditBox;
        }

        private static bool Holdes(VirtualKey tast) =>
            (InputKeyboardSource.GetKeyStateForCurrentThread(tast) & CoreVirtualKeyStates.Down) == CoreVirtualKeyStates.Down;

        private void Side_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (Meny.Visibility != Visibility.Visible)
            {
                return;
            }
            if (Kommandoflate.Visibility == Visibility.Visible)
            {
                return; // Kommandosenteret tar tastene selv
            }
            bool ctrl = Holdes(VirtualKey.Control);
            bool skift = Holdes(VirtualKey.Shift);

            // Ctrl-tastene virker også mens du skriver i søkefeltet
            if (ctrl)
            {
                switch (e.Key)
                {
                    case VirtualKey.K:
                        VisKommandosenter();
                        e.Handled = true;
                        return;
                    case VirtualKey.N:
                        NyEpost();
                        e.Handled = true;
                        return;
                    case VirtualKey.M:
                        if (Valgt is EpostRad snakk && !KladdLager.ErLokal(snakk.Epost))
                        {
                            _ = StemmeAsync(snakk);
                            e.Handled = true;
                        }
                        return;
                    case VirtualKey.R:
                        if (Valgt is EpostRad svar && !KladdLager.ErLokal(svar.Epost))
                        {
                            Utfor(skift ? LeserHandling.SvarAlle : LeserHandling.Svar, svar);
                            e.Handled = true;
                        }
                        return;
                    case VirtualKey.F when skift:
                        if (Valgt is EpostRad vidrsend && !KladdLager.ErLokal(vidrsend.Epost))
                        {
                            Utfor(LeserHandling.Videresend, vidrsend);
                            e.Handled = true;
                        }
                        return;
                }
            }

            if (e.Key == VirtualKey.F5)
            {
                _ = HentAsync();
                e.Handled = true;
                return;
            }
            if (SkriverITekst())
            {
                if (e.Key == VirtualKey.Escape && SokAktivt)
                {
                    TomSok();
                    Liste.Focus(FocusState.Programmatic);
                    e.Handled = true;
                }
                return;
            }

            switch (e.Key)
            {
                case VirtualKey.P when ctrl && _leserApen && _apen != null:
                    _ = Leseren.SkrivUtAsync();
                    e.Handled = true;
                    break;
                case VirtualKey.Z when ctrl:
                    AngreSiste();
                    e.Handled = true;
                    break;
                case VirtualKey.Escape:
                    if (Leseren.LukkBilde())
                    {
                        e.Handled = true; // Bildevisningen lukkes først, e-posten blir stående
                    }
                    else if (_leserApen)
                    {
                        LukkLeser();
                        e.Handled = true;
                    }
                    break;
                case VirtualKey.Enter:
                    if (Valgt is EpostRad aapne && KladdLager.FraRad(aapne.Epost) is Kladd kladd)
                    {
                        FortsettKladd(kladd);
                        e.Handled = true;
                    }
                    break;
                case VirtualKey.Delete:
                    if (Valgt is EpostRad rad)
                    {
                        _ = FlyttAsync(rad, MoveKind.Delete);
                        e.Handled = true;
                    }
                    break;
            }
        }

        /// <summary>Enkelttastene som i Spark og Brev Mac: E, U, S, R, A, F, C, # og /.</summary>
        private void Side_CharacterReceived(UIElement sender, CharacterReceivedRoutedEventArgs e)
        {
            if (Meny.Visibility != Visibility.Visible || Kommandoflate.Visibility == Visibility.Visible || SkriverITekst()
                || Holdes(VirtualKey.Control) || Holdes(VirtualKey.Menu))
            {
                return;
            }
            EpostRad? rad = Valgt;
            bool epost = rad != null && !KladdLager.ErLokal(rad.Epost);
            switch (char.ToLowerInvariant(e.Character))
            {
                case '/':
                    if (!_magasin)
                    {
                        Meny.IsPaneOpen = !Meny.IsPaneOpen;
                    }
                    break;
                case 'c':
                    NyEpost();
                    break;
                case 'r':
                    if (epost)
                    {
                        Utfor(LeserHandling.Svar, rad!);
                    }
                    break;
                case 'a':
                    if (epost)
                    {
                        Utfor(LeserHandling.SvarAlle, rad!);
                    }
                    break;
                case 'f':
                    if (epost)
                    {
                        Utfor(LeserHandling.Videresend, rad!);
                    }
                    break;
                case 'e':
                    if (rad != null)
                    {
                        _ = FlyttAsync(rad, MoveKind.Archive);
                    }
                    break;
                case '#':
                    if (rad != null)
                    {
                        _ = FlyttAsync(rad, MoveKind.Delete);
                    }
                    break;
                case 'u':
                    if (rad != null)
                    {
                        if (ReferenceEquals(rad, _apen))
                        {
                            _lesKlokke.Stop();
                        }
                        _ = SettLestAsync(rad, !rad.ErLest);
                    }
                    break;
                case 's':
                    if (rad != null)
                    {
                        _ = SettFestetAsync(rad, !rad.ErFestet);
                    }
                    break;
                default:
                    return;
            }
            e.Handled = true;
        }
    }
}
