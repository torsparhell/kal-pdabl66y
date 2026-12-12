using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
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
using Microsoft.Web.WebView2.Core;
using Windows.Storage;
using Windows.Storage.Pickers;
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

        /// <summary>Hvor mange av de nyeste e-postene som hentes per konto og mappe.</summary>
        private const int AntallPerKonto = 60;

        /// <summary>Hvor mange mottakere som vises før «og N til».</summary>
        private const int MaksBobler = 8;

        private readonly EpostListe _liste = new EpostListe();
        private readonly Dictionary<string, DateTime?> _skjult = new Dictionary<string, DateTime?>();
        private readonly Dictionary<Guid, IReadOnlyList<FolderInfo>> _mapper = new Dictionary<Guid, IReadOnlyList<FolderInfo>>();
        private readonly HashSet<Guid> _mapperHentes = new HashSet<Guid>();
        private readonly Dictionary<Guid, NavigationViewItem> _kontoInnbokser = new Dictionary<Guid, NavigationViewItem>();
        private readonly DispatcherQueueTimer _hentKlokke;
        private readonly DispatcherQueueTimer _lesKlokke;
        private readonly DispatcherQueueTimer _bobleKlokke;

        private Postkasse _postkasse = Postkasse.SamletInnboks;
        private List<MessageSummary> _innboks = new List<MessageSummary>();
        private IReadOnlyList<AccountFailure> _innboksFeil = Array.Empty<AccountFailure>();
        private List<MessageSummary> _eposter = new List<MessageSummary>();
        private IReadOnlyList<AccountFailure> _postkasseFeil = Array.Empty<AccountFailure>();
        private string? _generellFeil;

        private bool _startet;
        private bool _henter;
        private bool _forsteHentingFerdig;
        private bool _postkasseHenter;
        private int _postkasseVersjon;
        private bool _harFokusert;
        private bool _byggerMeny;
        private NavigationViewItem? _innboksPunkt;

        private bool _leserApen = true;
        private EpostRad? _apen;
        private int _lesVersjon;
        private string? _lesId;
        private bool _visningKlar;
        private string? _tillattAdresse;

        private Angring? _angring;

        public HovedSide()
        {
            InitializeComponent();

            DispatcherQueue traad = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();
            _hentKlokke = traad.CreateTimer();
            _hentKlokke.Interval = HenteMellomrom;
            _hentKlokke.IsRepeating = true;
            _hentKlokke.Tick += (_, _) => _ = HentAsync();

            _lesKlokke = traad.CreateTimer();
            _lesKlokke.Interval = TimeSpan.FromSeconds(2);
            _lesKlokke.IsRepeating = false;
            _lesKlokke.Tick += (_, _) => LesKlokkeGikk();

            _bobleKlokke = traad.CreateTimer();
            _bobleKlokke.IsRepeating = false;
            _bobleKlokke.Tick += (_, _) => Boble.Visibility = Visibility.Collapsed;

            Epost.LastInn();

            GruppeKilde.Source = _liste.Grupper;
            Liste.ItemsSource = GruppeKilde.View;

            SveipFlate.ArkiverBestilt += (_, rad) => _ = FlyttAsync(rad, MoveKind.Archive);
            Epost.KontoerEndret += (_, _) => DispatcherQueue.TryEnqueue(KontoerEndret);

            AddHandler(KeyDownEvent, new KeyEventHandler(Side_KeyDown), false);
            CharacterReceived += Side_CharacterReceived;

            Loaded += (_, _) =>
            {
                Meny.IsPaneOpen = !Innstillinger.Felles.SmalVenstrekolonne;
                OppdaterVerktoy();
                VisRiktigVisning();
                _hentKlokke.Start();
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

        private void KontoerEndret()
        {
            var finnes = new HashSet<Guid>(Epost.Alle.Select(k => k.Id));
            _innboks.RemoveAll(m => !finnes.Contains(m.AccountId));
            _eposter.RemoveAll(m => !finnes.Contains(m.AccountId));
            foreach (Guid id in _mapper.Keys.Where(id => !finnes.Contains(id)).ToList())
            {
                _mapper.Remove(id);
            }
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
                Meny.MenuItems.Add(_innboksPunkt);
                Meny.MenuItems.Add(Punkt("Festet", "", new Postkasse(PostkasseType.Festet, "Festet")));
                Meny.MenuItems.Add(Punkt("Sendt", "", new Postkasse(PostkasseType.Sendt, "Sendt")));
                Meny.MenuItems.Add(Punkt("Kladd", "", new Postkasse(PostkasseType.Kladd, "Kladd")));
                Meny.MenuItems.Add(Punkt("Arkiv", "", new Postkasse(PostkasseType.Arkiv, "Arkiv")));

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

                Meny.FooterMenuItems.Add(Punkt("Legg til konto", "", "leggtil", velges: false));
                Meny.FooterMenuItems.Add(Punkt("Innstillinger", "", "innstillinger", velges: false));

                Meny.SelectedItem = FinnPunkt(_postkasse) ?? _innboksPunkt;
            }
            finally
            {
                _byggerMeny = false;
            }
            OppdaterTellere();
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

        private static void LagreSmal(bool smal)
        {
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

            IReadOnlyList<FolderInfo>? mapper = await HentMapperAsync(konto);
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

        private async Task<IReadOnlyList<FolderInfo>?> HentMapperAsync(Account konto)
        {
            if (_mapper.TryGetValue(konto.Id, out IReadOnlyList<FolderInfo>? finnes))
            {
                return finnes;
            }
            if (!_mapperHentes.Add(konto.Id))
            {
                return null;
            }
            try
            {
                IReadOnlyList<FolderInfo> mapper = await Epost.Tjeneste.ListFoldersAsync(konto);
                _mapper[konto.Id] = mapper;
                return mapper;
            }
            catch (MailException feil)
            {
                Logg.Info("Hente mappene: " + feil.Kind);
                return null;
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente mappene", feil);
                return null;
            }
            finally
            {
                _mapperHentes.Remove(konto.Id);
            }
        }

        /// <summary>Antall uleste ved Innboks (og ved hver konto under den).</summary>
        private void OppdaterTellere()
        {
            if (_innboksPunkt == null)
            {
                return;
            }
            SettTeller(_innboksPunkt, _innboks.Count(m => !m.IsRead && !_skjult.ContainsKey(m.Id)));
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
            _postkasse = postkasse;
            _postkasseVersjon++;
            _postkasseHenter = false;
            PostkasseTittel.Text = postkasse.Tittel;
            Sok.Text = "";
            _eposter = new List<MessageSummary>();
            _postkasseFeil = Array.Empty<AccountFailure>();

            if (postkasse.ErFraInnboksen)
            {
                VisListe();
            }
            else
            {
                _liste.Tom();
                _postkasseHenter = true;
                VisListe();
                _ = HentPostkasseAsync();
            }
        }

        /// <summary>Viser e-postene i valgt postkasse (filtrert på søket) og oppdaterer det rundt lista.</summary>
        private void VisListe()
        {
            IEnumerable<MessageSummary> kilde = _postkasse.Type switch
            {
                PostkasseType.Innboks => _innboks,
                PostkasseType.KontoInnboks => _innboks.Where(m => m.AccountId == _postkasse.KontoId),
                PostkasseType.Festet => _innboks.Where(m => m.IsFlagged),
                _ => _eposter,
            };
            kilde = kilde.Where(m => !_skjult.ContainsKey(m.Id) && Epost.Finn(m.AccountId) != null);

            string sok = Sok.Text.Trim();
            if (sok.Length > 0)
            {
                kilde = kilde.Where(m =>
                    Inneholder(m.FromDisplay, sok) || Inneholder(m.FromAddress, sok)
                    || Inneholder(m.Subject, sok) || Inneholder(m.Preview, sok));
            }

            _liste.Sett(kilde.ToList(), Epost.Finn);

            // Var den åpne e-posten borte fra lista (flyttet et annet sted), står leseren tom
            if (_apen != null && _liste.Finn(_apen.Id) == null && sok.Length == 0)
            {
                VisIngenEpost();
            }

            OppdaterTomTilstand();
            VisFeillinjer();
            OppdaterTellere();
        }

        private static bool Inneholder(string? tekst, string sok) =>
            !string.IsNullOrEmpty(tekst) && tekst.Contains(sok, StringComparison.CurrentCultureIgnoreCase);

        private void OppdaterTomTilstand()
        {
            bool tom = _liste.Antall == 0;
            bool laster = _postkasse.ErFraInnboksen ? !_forsteHentingFerdig : _postkasseHenter;

            ForsteHenting.Visibility = tom && laster ? Visibility.Visible : Visibility.Collapsed;
            ForsteRing.IsActive = tom && laster;
            Liste.Visibility = tom ? Visibility.Collapsed : Visibility.Visible;
            TomTekst.Visibility = tom && !laster ? Visibility.Visible : Visibility.Collapsed;
            TomTekst.Text = Sok.Text.Trim().Length > 0
                ? "Ingen treff i e-posten som er hentet."
                : _postkasse.Type switch
                {
                    PostkasseType.Innboks or PostkasseType.KontoInnboks => "Innboksen er tom.",
                    PostkasseType.Festet => "Ingen festede e-poster i innboksen. Fest en e-post med S eller festeknappen over e-posten.",
                    _ => "Ingen e-post her.",
                };
            Henter.Visibility = !tom && (_henter || _postkasseHenter) ? Visibility.Visible : Visibility.Collapsed;
        }

        /// <summary>Stille linjer øverst i lista for kontoene som ikke kunne hentes – aldri en boks.</summary>
        private void VisFeillinjer()
        {
            Feillinjer.Children.Clear();
            IEnumerable<AccountFailure> feil = _postkasse.ErFraInnboksen ? _innboksFeil : _postkasseFeil;
            if (_postkasse.Type == PostkasseType.KontoInnboks)
            {
                feil = feil.Where(f => f.AccountId == _postkasse.KontoId);
            }

            VisManglendeInnlogging();
            if (!string.IsNullOrEmpty(_generellFeil))
            {
                Feillinjer.Children.Add(Feillinje(_generellFeil!, null, null));
            }
            foreach (AccountFailure f in feil)
            {
                Account? konto = Epost.Finn(f.AccountId);
                if (konto != null)
                {
                    Feillinjer.Children.Add(Feillinje("Fikk ikke hentet fra " + Epost.Navn(konto) + " – " + f.Error.Message, konto, f.Error.Kind));
                }
            }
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
                if (type == MailErrorKind.NeedsGoogleSignIn && Epost.Google.IsConfigured)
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

        private UIElement Feillinje(string tekst, Account? konto, MailErrorKind? type)
        {
            var linje = new Grid
            {
                Padding = new Thickness(16, 6, 12, 6),
                ColumnSpacing = 8,
                Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x29, 0x29, 0x2B)),
            };
            linje.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            linje.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            linje.Children.Add(new TextBlock
            {
                Text = tekst,
                TextWrapping = TextWrapping.Wrap,
                FontSize = 12,
                Opacity = 0.85,
                VerticalAlignment = VerticalAlignment.Center,
                IsTextSelectionEnabled = true,
            });

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(knapper, 1);

            var prov = new HyperlinkButton { Content = "Prøv igjen", Padding = new Thickness(6, 2, 6, 2) };
            prov.Click += (_, _) =>
            {
                if (_postkasse.ErFraInnboksen)
                {
                    _ = HentAsync();
                }
                else
                {
                    _ = HentPostkasseAsync();
                }
            };
            knapper.Children.Add(prov);

            if (konto != null && type == MailErrorKind.NeedsGoogleSignIn && Epost.Google.IsConfigured)
            {
                var logg = new HyperlinkButton { Content = "Logg inn med Google", Padding = new Thickness(6, 2, 6, 2) };
                logg.Click += (_, _) => _ = LoggInnPaaNyttAsync(konto);
                knapper.Children.Add(logg);
            }
            else if (konto != null && (type == MailErrorKind.MissingPassword || type == MailErrorKind.Authentication))
            {
                var aapne = new HyperlinkButton { Content = "Åpne kontoen", Padding = new Thickness(6, 2, 6, 2) };
                aapne.Click += (_, _) => InnstillingerVindu.Vis(InnstillingerDel.Kontoer);
                knapper.Children.Add(aapne);
            }

            linje.Children.Add(knapper);
            return linje;
        }

        private async Task LoggInnPaaNyttAsync(Account konto)
        {
            VisBoble("Fullfør innloggingen i nettleseren som åpnet seg", angre: false, lenge: true);
            string? feil = await Epost.LoggInnPaaNyttAsync(konto);
            if (feil == null || feil.Length == 0)
            {
                Boble.Visibility = Visibility.Collapsed; // Kontoene er endret – innboksen hentes på nytt av seg selv
            }
            else
            {
                VisBoble(feil, angre: false, lenge: true);
            }
        }

        private void Sok_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args) => VisListe();

        // =====================================================================
        // Henting
        // =====================================================================

        /// <summary>Henter innboksen hos alle kontoene (ved oppstart, hvert 2. minutt og med F5).</summary>
        private async Task HentAsync()
        {
            IReadOnlyList<Account> kontoer = Epost.Alle;
            if (_henter || kontoer.Count == 0)
            {
                return;
            }
            _henter = true;
            DateTime startet = DateTime.UtcNow;
            OppdaterTomTilstand();

            try
            {
                UnifiedInbox svar = await Epost.Tjeneste.FetchUnifiedInboxAsync(kontoer, AntallPerKonto);
                _innboks = svar.Messages.ToList();
                _innboksFeil = svar.Failures;
                _generellFeil = null;
                foreach (MailException feil in svar.Failures.Select(f => f.Error))
                {
                    Logg.Info("Henting av innboks feilet: " + feil.Kind);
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
                _generellFeil = "Fikk ikke hentet e-posten – " + feil.Message;
            }
            finally
            {
                _henter = false;
                _forsteHentingFerdig = true;
            }

            if (_postkasse.ErFraInnboksen)
            {
                VisListe();
            }
            else
            {
                OppdaterTellere();
                OppdaterTomTilstand();
                await HentPostkasseAsync();
            }

            if (!_harFokusert && _liste.Antall > 0)
            {
                _harFokusert = true;
                Liste.Focus(FocusState.Programmatic);
            }
        }

        /// <summary>Henter Sendt, Kladd, Arkiv (fra alle kontoene) eller en mappe hos én konto.</summary>
        private async Task HentPostkasseAsync()
        {
            Postkasse postkasse = _postkasse;
            int versjon = _postkasseVersjon;
            if (postkasse.ErFraInnboksen)
            {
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
            catch (Exception ex)
            {
                Logg.Feil("Hente postkassen", ex);
                generell = "Fikk ikke hentet e-posten – " + ex.Message;
            }

            if (versjon != _postkasseVersjon)
            {
                return; // Brukeren har valgt en annen postkasse imens
            }
            _eposter = MailService.Merge(lister).ToList();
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

        private void AapneLeser(EpostRad rad)
        {
            _leserApen = true;
            ListeKolonne.Width = new GridLength(400);
            LeserKolonne.Width = new GridLength(1, GridUnitType.Star);
            Leser.Visibility = Visibility.Visible;
            ListeFlate.BorderThickness = new Thickness(0, 0, 1, 0);
            Liste.ItemTemplate = (DataTemplate)Resources["RadMal"];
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

        /// <summary>X eller Esc: lista fyller hele bredden, én linje per e-post.</summary>
        private void LukkLeser()
        {
            _leserApen = false;
            _lesKlokke.Stop();
            Leser.Visibility = Visibility.Collapsed;
            LeserKolonne.Width = new GridLength(0);
            ListeKolonne.Width = new GridLength(1, GridUnitType.Star);
            ListeFlate.BorderThickness = new Thickness(0);
            Liste.ItemTemplate = (DataTemplate)Resources["BredRadMal"];
            Liste.Focus(FocusState.Programmatic);
        }

        private void Lukk_Click(object sender, RoutedEventArgs e) => LukkLeser();

        private void VisIngenEpost()
        {
            _apen = null;
            _lesVersjon++;
            _lesKlokke.Stop();
            LeserTom.Visibility = Visibility.Visible;
            LeserInnhold.Visibility = Visibility.Collapsed;
            OppdaterVerktoy();
        }

        private async Task VisEpostAsync(EpostRad rad)
        {
            _apen = rad;
            int versjon = ++_lesVersjon;

            LeserTom.Visibility = Visibility.Collapsed;
            LeserInnhold.Visibility = Visibility.Visible;
            LeserFeil.Visibility = Visibility.Collapsed;
            LeserEmne.Text = rad.Emne;
            LeserDato.Text = Datotekst.Lang(rad.Epost.Date);
            LeserAvatar.Background = rad.AvatarPensel;
            LeserInitialer.Text = rad.Initialer;
            ByggBobler(rad.Epost, alle: false);
            Vedlegg.Children.Clear();
            Visning.Visibility = Visibility.Visible;
            Visning.Opacity = 0;
            LasterRing.IsActive = true;
            OppdaterVerktoy();
            StartLesKlokke(rad);

            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null)
            {
                return;
            }
            _ = HentMapperAsync(konto);

            try
            {
                MessageBody innhold = await Epost.Tjeneste.FetchBodyAsync(konto, rad.Epost);
                if (versjon != _lesVersjon)
                {
                    return;
                }
                ByggVedlegg(rad, konto, innhold);
                await VisHtmlAsync(EpostHtml.Lag(innhold), versjon);
            }
            catch (Exception feil)
            {
                if (versjon != _lesVersjon)
                {
                    return;
                }
                LasterRing.IsActive = false;
                Visning.Visibility = Visibility.Collapsed;
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Hente innholdet: " + epostfeil.Kind);
                    LeserFeilTekst.Text = epostfeil.Message;
                }
                else
                {
                    Logg.Feil("Hente innholdet i e-posten", feil);
                    LeserFeilTekst.Text = "Kunne ikke hente e-posten – " + feil.Message;
                }
                LeserFeil.Visibility = Visibility.Visible;
            }
        }

        private void ProvIgjenLeser_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _ = VisEpostAsync(_apen);
            }
        }

        private void OppdaterVerktoy()
        {
            EpostRad? rad = _apen;
            bool har = rad != null;
            ArkiverKnapp.IsEnabled = har;
            SlettKnapp.IsEnabled = har;
            FestKnapp.IsEnabled = har;
            LestKnapp.IsEnabled = har;
            FlereKnapp.IsEnabled = har;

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

        /// <summary>Navnebobler: fra → til (og kopi). Mange mottakere: de første, så «og N til», som viser resten.</summary>
        private void ByggBobler(MessageSummary epost, bool alle)
        {
            Bobler.Children.Clear();
            Bobler.Children.Add(NavneBoble(epost.FromDisplay, epost.FromAddress, avsender: true));

            List<EpostAdresse> til = epost.To.Select(a => new EpostAdresse(a.Display, a.Address, false)).ToList();
            List<EpostAdresse> kopi = epost.Cc.Select(a => new EpostAdresse(a.Display, a.Address, true)).ToList();
            List<EpostAdresse> mottakere = til.Concat(kopi).ToList();
            if (mottakere.Count == 0)
            {
                return;
            }

            Bobler.Children.Add(new TextBlock { Text = "→", Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center });
            int vis = alle ? mottakere.Count : Math.Min(MaksBobler, mottakere.Count);
            bool kopiStartet = false;
            for (int i = 0; i < vis; i++)
            {
                EpostAdresse m = mottakere[i];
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

        private sealed record EpostAdresse(string Navn, string Adresse, bool Kopi);

        private static UIElement NavneBoble(string navn, string adresse, bool avsender)
        {
            var boble = new Border
            {
                CornerRadius = new CornerRadius(11),
                Padding = new Thickness(9, 3, 9, 3),
                Background = new SolidColorBrush(avsender
                    ? Microsoft.UI.ColorHelper.FromArgb(255, 0x1E, 0x3A, 0x6B)
                    : Microsoft.UI.ColorHelper.FromArgb(255, 0x2C, 0x2C, 0x2E)),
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

        // ---- Vedlegg ----

        private void ByggVedlegg(EpostRad rad, Account konto, MessageBody innhold)
        {
            Vedlegg.Children.Clear();
            foreach (AttachmentInfo vedlegg in innhold.Attachments)
            {
                Vedlegg.Children.Add(Vedleggskort(rad, konto, vedlegg));
            }
        }

        private UIElement Vedleggskort(EpostRad rad, Account konto, AttachmentInfo vedlegg)
        {
            string navn = string.IsNullOrWhiteSpace(vedlegg.Name) ? "Vedlegg" : vedlegg.Name;
            string type = (vedlegg.ContentType ?? "").ToLowerInvariant();
            string ikon = type.StartsWith("image/", StringComparison.Ordinal) ? ""
                : type.Contains("pdf") ? ""
                : type.Contains("calendar") ? ""
                : "";

            var innhold = new Grid { ColumnSpacing = 10 };
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.Children.Add(new FontIcon { Glyph = ikon, FontSize = 20, VerticalAlignment = VerticalAlignment.Center });
            var tekster = new StackPanel { Spacing = 1 };
            Grid.SetColumn(tekster, 1);
            tekster.Children.Add(new TextBlock { Text = navn, TextWrapping = TextWrapping.Wrap, MaxWidth = 260 });
            tekster.Children.Add(new TextBlock { Text = Datotekst.Storrelse(vedlegg.Size), FontSize = 12, Opacity = 0.6 });
            innhold.Children.Add(tekster);

            var kort = new Button
            {
                Content = innhold,
                Padding = new Thickness(10, 8, 12, 8),
                HorizontalContentAlignment = HorizontalAlignment.Left,
            };
            ToolTipService.SetToolTip(kort, "Åpne " + navn + " (lagres i Nedlastinger). Høyreklikk for Lagre som.");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(kort, "Vedlegg " + navn);
            kort.Click += (_, _) => _ = AapneVedleggAsync(kort, rad, konto, vedlegg, navn);

            var meny = new MenuFlyout();
            var aapne = new MenuFlyoutItem { Text = "Åpne", Icon = new FontIcon { Glyph = "" } };
            aapne.Click += (_, _) => _ = AapneVedleggAsync(kort, rad, konto, vedlegg, navn);
            var lagreSom = new MenuFlyoutItem { Text = "Lagre som", Icon = new FontIcon { Glyph = "" } };
            lagreSom.Click += (_, _) => _ = LagreVedleggSomAsync(kort, rad, konto, vedlegg, navn);
            meny.Items.Add(aapne);
            meny.Items.Add(lagreSom);
            kort.ContextFlyout = meny;
            return kort;
        }

        /// <summary>Lagrer vedlegget i Nedlastinger og åpner det med programmet Windows bruker for filtypen.</summary>
        private async Task AapneVedleggAsync(Button kort, EpostRad rad, Account konto, AttachmentInfo vedlegg, string navn)
        {
            kort.IsEnabled = false;
            try
            {
                byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                string sti = LedigFilnavn(Appmapper.Nedlastinger, TryggtFilnavn(navn));
                await File.WriteAllBytesAsync(sti, data);
                Process.Start(new ProcessStartInfo(sti) { UseShellExecute = true });
                VisBoble("Lagret i Nedlastinger som «" + Path.GetFileName(sti) + "»", angre: false);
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
                string filnavn = TryggtFilnavn(navn);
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
                VisBoble("Lagret som «" + fil.Name + "»", angre: false);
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

        private void VisVedleggsfeil(Exception feil)
        {
            if (feil is MailException epostfeil)
            {
                VisBoble(epostfeil.Message, angre: false, lenge: true);
            }
            else
            {
                Logg.Feil("Vedlegg", feil);
                VisBoble("Vedlegget kunne ikke lagres eller åpnes – " + feil.Message, angre: false, lenge: true);
            }
        }

        private static string TryggtFilnavn(string navn)
        {
            char[] ugyldige = Path.GetInvalidFileNameChars();
            string rent = new string(navn.Select(c => ugyldige.Contains(c) ? '_' : c).ToArray()).Trim().TrimEnd('.');
            return rent.Length == 0 ? "Vedlegg" : rent;
        }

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

        // ---- Visningen (WebView2) ----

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
                    kjerne.Profile.PreferredColorScheme = CoreWebView2PreferredColorScheme.Dark;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Mørk visning", feil);
                }
                kjerne.NavigationStarting += Visning_NavigationStarting;
                kjerne.NewWindowRequested += Visning_NewWindowRequested;
                Visning.NavigationCompleted += (_, _) =>
                {
                    LasterRing.IsActive = false;
                    Visning.Opacity = 1;
                };
                _visningKlar = true;
                return true;
            }
            catch (Exception feil)
            {
                Logg.Feil("Starte visningen av e-post (WebView2)", feil);
                return false;
            }
        }

        private async Task VisHtmlAsync(string html, int versjon)
        {
            if (!await SikreVisningAsync())
            {
                if (versjon == _lesVersjon)
                {
                    LasterRing.IsActive = false;
                    Visning.Visibility = Visibility.Collapsed;
                    LeserFeilTekst.Text = "E-posten kan ikke vises fordi Microsoft Edge WebView2 mangler eller ikke startet. Installer «Microsoft Edge WebView2 Runtime» fra Microsoft og start Brev på nytt.";
                    LeserFeil.Visibility = Visibility.Visible;
                }
                return;
            }
            if (versjon != _lesVersjon)
            {
                return;
            }

            // NavigateToString tar høyst 2 MB. Større e-post (mange bilder i teksten) vises fra en fil.
            if (html.Length > 1_500_000)
            {
                try
                {
                    string mappe = Path.Combine(Appmapper.Buffer, "sider");
                    Directory.CreateDirectory(mappe);
                    string sti = Path.Combine(mappe, "epost.html");
                    await File.WriteAllTextAsync(sti, html);
                    _tillattAdresse = new Uri(sti).AbsoluteUri;
                    Visning.CoreWebView2.Navigate(_tillattAdresse);
                    return;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Vise stor e-post fra fil", feil);
                }
            }
            _tillattAdresse = null;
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
                return;
            }
            args.Cancel = true;
            AapneUtenfor(adresse);
        }

        private void Visning_NewWindowRequested(CoreWebView2 sender, CoreWebView2NewWindowRequestedEventArgs args)
        {
            args.Handled = true;
            AapneUtenfor(args.Uri ?? "");
        }

        private static void AapneUtenfor(string adresse)
        {
            if (Uri.TryCreate(adresse, UriKind.Absolute, out Uri? uri)
                && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps || uri.Scheme == Uri.UriSchemeMailto))
            {
                _ = Epost.AapneINettleserAsync(uri);
            }
        }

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

        private void Arkiver_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _ = FlyttAsync(_apen, MoveKind.Archive);
            }
        }

        private void Slett_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _ = FlyttAsync(_apen, MoveKind.Delete);
            }
        }

        private void Fest_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _ = SettFestetAsync(_apen, !_apen.ErFestet);
            }
        }

        private void Lest_Click(object sender, RoutedEventArgs e)
        {
            if (_apen != null)
            {
                _lesKlokke.Stop(); // Han har bestemt selv
                _ = SettLestAsync(_apen, !_apen.ErLest);
            }
        }

        private void FlereMeny_Opening(object sender, object e)
        {
            FlereMeny.Items.Clear();
            if (_apen != null)
            {
                FlereMeny.Items.Add(FlyttMeny(_apen));
            }
        }

        /// <summary>«Flytt til mappe» med mappene hos kontoen til e-posten.</summary>
        private MenuFlyoutSubItem FlyttMeny(EpostRad rad)
        {
            var meny = new MenuFlyoutSubItem { Text = "Flytt til mappe", Icon = new FontIcon { Glyph = "" } };
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto != null && _mapper.TryGetValue(konto.Id, out IReadOnlyList<FolderInfo>? mapper))
            {
                foreach (FolderInfo mappe in mapper)
                {
                    if (string.Equals(mappe.FullName, rad.Epost.Folder, StringComparison.Ordinal))
                    {
                        continue;
                    }
                    var punkt = new MenuFlyoutItem { Text = mappe.FullName };
                    FolderInfo valgt = mappe;
                    punkt.Click += (_, _) => _ = FlyttAsync(rad, MoveKind.Move, valgt.FullName, valgt.Name);
                    meny.Items.Add(punkt);
                }
            }
            if (meny.Items.Count == 0)
            {
                meny.Items.Add(new MenuFlyoutItem { Text = "Henter mappene – åpne menyen igjen om litt", IsEnabled = false });
                if (konto != null)
                {
                    _ = HentMapperAsync(konto);
                }
            }
            return meny;
        }

        private void Liste_ContextRequested(UIElement sender, ContextRequestedEventArgs args)
        {
            EpostRad? rad = (args.OriginalSource as FrameworkElement)?.DataContext as EpostRad ?? Liste.SelectedItem as EpostRad;
            if (rad == null)
            {
                return;
            }
            args.Handled = true;

            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto != null)
            {
                _ = HentMapperAsync(konto);
            }

            var meny = new MenuFlyout();
            meny.Items.Add(Menypunkt("Arkiver", "", "E", () => _ = FlyttAsync(rad, MoveKind.Archive)));
            meny.Items.Add(Menypunkt("Slett", "", "Delete", () => _ = FlyttAsync(rad, MoveKind.Delete)));
            meny.Items.Add(Menypunkt(rad.ErLest ? "Merk som ulest" : "Merk som lest", rad.ErLest ? "" : "", "U",
                () => _ = SettLestAsync(rad, !rad.ErLest)));
            meny.Items.Add(Menypunkt(rad.ErFestet ? "Løsne" : "Fest", rad.ErFestet ? "" : "", "S",
                () => _ = SettFestetAsync(rad, !rad.ErFestet)));
            meny.Items.Add(new MenuFlyoutSeparator());
            meny.Items.Add(FlyttMeny(rad));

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

        private static MenuFlyoutItem Menypunkt(string tekst, string ikon, string tast, Action handling)
        {
            var punkt = new MenuFlyoutItem
            {
                Text = tekst,
                Icon = new FontIcon { Glyph = ikon },
                KeyboardAcceleratorTextOverride = tast,
            };
            punkt.Click += (_, _) => handling();
            return punkt;
        }

        /// <summary>
        /// Arkiver, slett eller flytt: raden glir ut med en gang og neste e-post velges, serveren gjør jobben
        /// i bakgrunnen, og angre-bobla vises. Går det galt, kommer raden tilbake og feilen står i bobla.
        /// </summary>
        private async Task FlyttAsync(EpostRad rad, MoveKind type, string? mappe = null, string? mappeNavn = null)
        {
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || _skjult.ContainsKey(rad.Id))
            {
                return;
            }

            bool varValgt = ReferenceEquals(_apen, rad) || ReferenceEquals(Liste.SelectedItem, rad);
            EpostRad? neste = _liste.Nabo(rad);
            _skjult[rad.Id] = null;

            Task<MoveResult> oppgave = type switch
            {
                MoveKind.Archive => Epost.Tjeneste.ArchiveAsync(konto, rad.Epost),
                MoveKind.Delete => Epost.Tjeneste.DeleteAsync(konto, rad.Epost),
                _ => Epost.Tjeneste.MoveAsync(konto, rad.Epost, mappe ?? ""),
            };
            var angring = new Angring(rad, konto, oppgave, _postkasse.ErFraInnboksen);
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
                if (neste != null && _liste.Finn(neste.Id) != null)
                {
                    Liste.SelectedItem = neste;
                    if (!_leserApen)
                    {
                        _apen = neste;
                    }
                }
                else
                {
                    Liste.SelectedItem = null;
                    VisIngenEpost();
                }
            }
            OppdaterTellere();
            OppdaterTomTilstand();

            VisBoble(type switch
            {
                MoveKind.Archive => "Arkivert",
                MoveKind.Delete => "Slettet",
                _ => "Flyttet til «" + (mappeNavn ?? mappe) + "»",
            }, angre: true);

            try
            {
                await oppgave;
                _skjult[rad.Id] = DateTime.UtcNow;
                FjernFraKilde(rad.Id, angring.FraInnboks);
            }
            catch (Exception feil)
            {
                _skjult.Remove(rad.Id);
                if (ReferenceEquals(_angring, angring))
                {
                    _angring = null;
                }
                VisListe();
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Flytting feilet: " + epostfeil.Kind);
                    VisBoble(epostfeil.Message, angre: false, lenge: true);
                }
                else
                {
                    Logg.Feil("Flytte e-post", feil);
                    VisBoble("Det gikk ikke – " + feil.Message, angre: false, lenge: true);
                }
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
            Boble.Visibility = Visibility.Collapsed;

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
            MessageSummary epost = angring.Rad.Epost;
            _skjult.Remove(epost.Id);
            LeggTilKilde(epost, angring.FraInnboks);
            VisListe();
            VelgId(epost.Id);

            try
            {
                uint? nyUid = await Epost.Tjeneste.UndoMoveAsync(angring.Konto, resultat);
                if (nyUid is uint uid)
                {
                    MessageSummary ny = epost with { Uid = uid, Folder = resultat.SourceFolder };
                    bool varValgt = ReferenceEquals(Liste.SelectedItem, _liste.Finn(epost.Id));
                    FjernFraKilde(epost.Id, angring.FraInnboks);
                    LeggTilKilde(ny, angring.FraInnboks);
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
                if (feil is MailException epostfeil)
                {
                    VisBoble(epostfeil.Message, angre: false, lenge: true);
                }
                else
                {
                    Logg.Feil("Angre flytting", feil);
                    VisBoble("Kunne ikke angre – " + feil.Message, angre: false, lenge: true);
                }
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
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || rad.ErLest == lest)
            {
                return;
            }
            MessageSummary foer = rad.Epost;
            rad.SettLest(lest);
            ErstattIKilde(rad.Epost);
            OppdaterTellere();
            if (ReferenceEquals(rad, _apen))
            {
                OppdaterVerktoy();
            }
            try
            {
                await Epost.Tjeneste.SetReadAsync(konto, foer, lest);
            }
            catch (Exception feil)
            {
                rad.SettLest(!lest);
                ErstattIKilde(rad.Epost);
                OppdaterTellere();
                if (ReferenceEquals(rad, _apen))
                {
                    OppdaterVerktoy();
                }
                VisHandlingsfeil("Merke som " + (lest ? "lest" : "ulest"), feil);
            }
        }

        private async Task SettFestetAsync(EpostRad rad, bool festet)
        {
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || rad.ErFestet == festet)
            {
                return;
            }
            MessageSummary foer = rad.Epost;
            rad.SettFestet(festet);
            ErstattIKilde(rad.Epost);
            if (ReferenceEquals(rad, _apen))
            {
                OppdaterVerktoy();
            }
            try
            {
                await Epost.Tjeneste.SetFlaggedAsync(konto, foer, festet);
            }
            catch (Exception feil)
            {
                rad.SettFestet(!festet);
                ErstattIKilde(rad.Epost);
                if (ReferenceEquals(rad, _apen))
                {
                    OppdaterVerktoy();
                }
                VisHandlingsfeil(festet ? "Feste" : "Løsne", feil);
            }
        }

        private void VisHandlingsfeil(string hva, Exception feil)
        {
            if (feil is MailException epostfeil)
            {
                VisBoble(epostfeil.Message, angre: false, lenge: true);
            }
            else
            {
                Logg.Feil(hva, feil);
                VisBoble(hva + " gikk ikke – " + feil.Message, angre: false, lenge: true);
            }
        }

        // ---- Kildelistene (det som er hentet fra serveren) ----

        private void ErstattIKilde(MessageSummary ny)
        {
            for (int i = 0; i < _innboks.Count; i++)
            {
                if (_innboks[i].Id == ny.Id)
                {
                    _innboks[i] = ny;
                }
            }
            for (int i = 0; i < _eposter.Count; i++)
            {
                if (_eposter[i].Id == ny.Id)
                {
                    _eposter[i] = ny;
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
        }

        private void LeggTilKilde(MessageSummary epost, bool innboks)
        {
            List<MessageSummary> liste = innboks ? _innboks : _eposter;
            if (!liste.Any(m => m.Id == epost.Id))
            {
                liste.Add(epost);
            }
        }

        // ---- Angre-bobla ----

        private void VisBoble(string tekst, bool angre, bool lenge = false)
        {
            BobleTekst.Text = tekst;
            AngreKnapp.Visibility = angre ? Visibility.Visible : Visibility.Collapsed;
            Boble.Visibility = Visibility.Visible;
            _bobleKlokke.Stop();
            _bobleKlokke.Interval = TimeSpan.FromSeconds(lenge ? 12 : 6);
            _bobleKlokke.Start();
        }

        private void Angre_Click(object sender, RoutedEventArgs e) => _ = AngreAsync();

        private void LukkBoble_Click(object sender, RoutedEventArgs e) => Boble.Visibility = Visibility.Collapsed;

        private sealed class Angring
        {
            public Angring(EpostRad rad, Account konto, Task<MoveResult> oppgave, bool fraInnboks)
            {
                Rad = rad;
                Konto = konto;
                Oppgave = oppgave;
                FraInnboks = fraInnboks;
            }

            public EpostRad Rad { get; }
            public Account Konto { get; }
            public Task<MoveResult> Oppgave { get; }
            public bool FraInnboks { get; }
            public bool Brukt { get; set; }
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
            if (e.Key == VirtualKey.F5)
            {
                _ = HentAsync();
                e.Handled = true;
                return;
            }
            if (SkriverITekst())
            {
                if (e.Key == VirtualKey.Escape && Sok.Text.Length > 0)
                {
                    Sok.Text = "";
                    Liste.Focus(FocusState.Programmatic);
                    e.Handled = true;
                }
                return;
            }

            switch (e.Key)
            {
                case VirtualKey.Z when Holdes(VirtualKey.Control):
                    _ = AngreAsync();
                    e.Handled = true;
                    break;
                case VirtualKey.Escape:
                    if (_leserApen)
                    {
                        LukkLeser();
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

        /// <summary>Enkelttastene som i Spark og Brev Mac: E, U, S, # og /.</summary>
        private void Side_CharacterReceived(UIElement sender, CharacterReceivedRoutedEventArgs e)
        {
            if (Meny.Visibility != Visibility.Visible || SkriverITekst()
                || Holdes(VirtualKey.Control) || Holdes(VirtualKey.Menu))
            {
                return;
            }
            EpostRad? rad = Valgt;
            switch (char.ToLowerInvariant(e.Character))
            {
                case '/':
                    Meny.IsPaneOpen = !Meny.IsPaneOpen;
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
