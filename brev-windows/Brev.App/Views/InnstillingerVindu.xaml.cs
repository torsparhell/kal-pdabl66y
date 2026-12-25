using System;
using System.IO;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>Delene i Innstillinger.</summary>
    public enum InnstillingerDel
    {
        Generelt,
        Kontoer,
        Regler,
        Hurtigtaster,
        Stemme,
    }

    /// <summary>
    /// Innstillinger i eget vindu: Generelt, Kontoer, Regler og Hurtigtaster. Bare ett vindu om gangen –
    /// åpnes det igjen, hentes det fram og viser delen som ble bedt om.
    /// </summary>
    public sealed partial class InnstillingerVindu : Window
    {
        private static InnstillingerVindu? _apent;

        /// <summary>Sann når Innstillinger står åpent.</summary>
        public static bool ErApent => _apent != null;

        private static readonly (InnstillingerDel Del, string Navn, string Ikon, byte R, byte G, byte B)[] Deler =
        {
            (InnstillingerDel.Generelt, "Generelt", "", 0x8E, 0x8E, 0x93),
            (InnstillingerDel.Kontoer, "Kontoer", "", 0x21, 0x72, 0xF2),
            (InnstillingerDel.Regler, "Regler", "\uE71C", 0xAF, 0x52, 0xDE),
            // Stemme i lista, som DESIGN.md sier (gjennomgang 21.12.2026: kunne bare nås fra pila ved mikrofonen)
            (InnstillingerDel.Stemme, "Stemme", "\uE720", 0xFF, 0x95, 0x00),
            (InnstillingerDel.Hurtigtaster, "Hurtigtaster", "", 0x34, 0xB3, 0x66),
        };

        private static readonly (string Tast, string Hva)[] Taster =
        {
            ("C eller Ctrl+N", "Ny e-post"),
            ("R eller Ctrl+R", "Svar"),
            ("A eller Ctrl+Shift+R", "Svar alle"),
            ("F eller Ctrl+Shift+F", "Videresend"),
            ("Ctrl+K", "Kommandosenteret: finn en handling eller postkasse ved å skrive"),
            ("Ctrl+Enter", "Send (i skrivevinduet)"),
            ("Ctrl+Shift+A", "Legg ved filer (i skrivevinduet)"),
            ("Ctrl+B og Ctrl+I", "Fet og kursiv (i skrivevinduet)"),
            ("Dobbeltklikk", "Åpne e-posten i eget vindu"),
            ("E", "Arkiver"),
            ("Delete eller #", "Slett"),
            ("U", "Merk som lest eller ulest"),
            ("S", "Fest eller løsne"),
            ("↑ og ↓", "Forrige eller neste e-post"),
            ("Enter", "Åpne e-posten (når lista fyller hele vinduet)"),
            ("Esc", "Lukk e-posten – lista fyller hele vinduet"),
            ("F5", "Hent ny e-post"),
            ("Ctrl+Z", "Angre arkivering, sletting, flytting, sending eller forkastet kladd"),
            ("/", "Smal eller bred venstrekolonne"),
        };

        private bool _laster;

        private InnstillingerVindu()
        {
            InitializeComponent();
            ExtendsContentIntoTitleBar = true;
            SetTitleBar(Tittellinje);
            SettOppVinduet();

            foreach ((InnstillingerDel del, string navn, string ikon, byte r, byte g, byte b) in Deler)
            {
                Kategorier.Items.Add(Kategori(del, navn, ikon, ColorHelper.FromArgb(255, r, g, b)));
            }

            _laster = true;
            DesignBoks.SelectedIndex = Innstillinger.Felles.Design == BrevDesign.Klassisk ? 1 : 0;
            MerkSomLestBoks.SelectedIndex = Innstillinger.Felles.MerkSomLest switch
            {
                MerkSomLestValg.MedEnGang => 1,
                MerkSomLestValg.Aldri => 2,
                _ => 0,
            };
            int sek = Innstillinger.Felles.AngreSendingSekunder;
            AngreSendingBoks.SelectedIndex = sek <= 6 ? 0 : sek <= 10 ? 1 : sek <= 20 ? 2 : 3;
            _laster = false;
            VersjonTekst.Text = "Brev for Windows, versjon " + UpdateService.Felles.DenneVersjonen;
            ByggRekkefolge();

            ReglerDel.Boble = ReglerBoble;
            ByggTasteliste();
            ByggKontoliste();

            NyKonto.VisOverskrift = false;
            NyKonto.KontoLagtTil += (_, _) =>
            {
                LeggTilRamme.Visibility = Visibility.Collapsed;
                VisLeggTilKnapp.Visibility = Visibility.Visible;
            };
            Epost.KontoerEndret += KontoerEndret;
            Closed += (_, _) =>
            {
                StoppMaler();
                Epost.KontoerEndret -= KontoerEndret;
                _apent = null;
            };
        }

        /// <summary>Åpner (eller henter fram) Innstillinger på den delen som er bedt om.</summary>
        public static void Vis(InnstillingerDel del, bool leggTil = false)
        {
            try
            {
                _apent ??= new InnstillingerVindu();
                _apent.VelgDel(del);
                if (leggTil)
                {
                    _apent.AapneLeggTil();
                }
                Vindusplass.HentFram(_apent);
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne Innstillinger", feil);
            }
        }

        /// <summary>Lukker Innstillinger når hovedvinduet lukkes, så Brev avslutter.</summary>
        public static void LukkHvisApent()
        {
            try
            {
                _apent?.Close();
            }
            catch (Exception feil)
            {
                Logg.Feil("Lukke Innstillinger", feil);
            }
        }

        private void SettOppVinduet()
        {
            try
            {
                AppWindow vindu = AppWindow;
                vindu.Title = "Innstillinger – Brev";
                string ikon = Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                if (File.Exists(ikon))
                {
                    vindu.SetIcon(ikon);
                }
                AppWindowTitleBar linje = vindu.TitleBar;
                linje.ButtonBackgroundColor = Colors.Transparent;
                linje.ButtonInactiveBackgroundColor = Colors.Transparent;
                linje.ButtonForegroundColor = Colors.White;
                linje.ButtonInactiveForegroundColor = Colors.Gray;
                Vindusplass.Bruk(this, "innstillinger", 900, 680);
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppsett av Innstillinger-vinduet", feil);
            }
        }

        private static ListViewItem Kategori(InnstillingerDel del, string navn, string ikon, global::Windows.UI.Color farge)
        {
            var rute = new Border
            {
                Width = 26,
                Height = 26,
                CornerRadius = new CornerRadius(6),
                Background = new SolidColorBrush(farge),
                Child = new FontIcon
                {
                    Glyph = ikon,
                    FontSize = 14,
                    Foreground = new SolidColorBrush(Colors.White),
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center,
                },
            };
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12, Padding = new Thickness(0, 6, 0, 6) };
            innhold.Children.Add(rute);
            innhold.Children.Add(new TextBlock { Text = navn, VerticalAlignment = VerticalAlignment.Center });
            return new ListViewItem { Content = innhold, Tag = del };
        }

        private void VelgDel(InnstillingerDel del)
        {
            foreach (object element in Kategorier.Items)
            {
                if (element is ListViewItem punkt && punkt.Tag is InnstillingerDel d && d == del)
                {
                    Kategorier.SelectedItem = punkt;
                }
            }
            VisDel(del);
        }

        private void Kategorier_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (Kategorier.SelectedItem is ListViewItem punkt && punkt.Tag is InnstillingerDel del)
            {
                VisDel(del);
            }
        }

        private void VisDel(InnstillingerDel del)
        {
            GenereltDel.Visibility = del == InnstillingerDel.Generelt ? Visibility.Visible : Visibility.Collapsed;
            KontoerDel.Visibility = del == InnstillingerDel.Kontoer ? Visibility.Visible : Visibility.Collapsed;
            HurtigtasterDel.Visibility = del == InnstillingerDel.Hurtigtaster ? Visibility.Visible : Visibility.Collapsed;
            ReglerDel.Visibility = del == InnstillingerDel.Regler ? Visibility.Visible : Visibility.Collapsed;
            StemmeDel.Visibility = del == InnstillingerDel.Stemme ? Visibility.Visible : Visibility.Collapsed;
            if (del == InnstillingerDel.Stemme)
            {
                ByggStemme();
            }
            else
            {
                StoppMaler();
            }
            if (del == InnstillingerDel.Regler)
            {
                _ = ReglerDel.OppdaterAsync();
            }
        }

        // ---- Generelt ----

        /// <summary>Magasin eller Klassisk: hovedvinduet bytter med en gang (HovedSide lytter på Innstillinger.Endret).</summary>
        private void Design_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || DesignBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            if (Enum.TryParse(valgt.Tag as string, out BrevDesign verdi) && Innstillinger.Felles.Design != verdi)
            {
                Innstillinger.Felles.Design = verdi;
                Innstillinger.Felles.Lagre();
            }
        }

        private void MerkSomLest_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || MerkSomLestBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            if (Enum.TryParse(valgt.Tag as string, out MerkSomLestValg verdi))
            {
                Innstillinger.Felles.MerkSomLest = verdi;
                Innstillinger.Felles.Lagre();
            }
        }

        private void AngreSending_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || AngreSendingBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            if (int.TryParse(valgt.Tag as string, out int sekunder))
            {
                Innstillinger.Felles.AngreSendingSekunder = sekunder;
                Innstillinger.Felles.Lagre();
            }
        }

        // ---- Stemme ----

        private IDisposable? _maler;
        private double _stoy = -1;
        private DateTime _stoyFra;

        private void ByggStemme()
        {
            _laster = true;
            MikrofonBoks.Items.Clear();
            string? valgt = Innstillinger.Felles.StemmeMikrofon;
            int indeks = 0;
            var standard = new ComboBoxItem { Tag = "" };
            MikrofonBoks.Items.Add(standard);
            string standardNavn = "";
            foreach ((string id, string navn, bool erStandard) in Stemme.Mikrofoner())
            {
                if (erStandard)
                {
                    standardNavn = navn;
                }
                MikrofonBoks.Items.Add(new ComboBoxItem { Content = Linje(navn), Tag = id });
                if (id == valgt)
                {
                    indeks = MikrofonBoks.Items.Count - 1;
                }
            }
            standard.Content = Linje("Windows' standard" + (standardNavn.Length > 0 ? " – " + standardNavn : ""));
            MikrofonBoks.SelectedIndex = indeks;

            int f = Innstillinger.Felles.StemmeFolsomhet;
            AutoFolsomhetBryter.IsOn = f <= 0;
            FolsomhetSkyver.Value = f <= 0 ? 6 : f;
            FolsomhetSkyver.Visibility = f <= 0 ? Visibility.Collapsed : Visibility.Visible;
            double pause = Innstillinger.Felles.StemmePause;
            PauseBoks.SelectedIndex = pause <= 0 ? 0 : pause <= 1 ? 1 : pause <= 2 ? 2 : pause <= 3 ? 3 : 4;
            ForsterkBryter.IsOn = Innstillinger.Felles.StemmeForsterk;
            _laster = false;
            StartMaler();
        }

        /// <summary>Lange mikrofonnavn brytes over flere linjer – de kuttes aldri.</summary>
        private static TextBlock Linje(string tekst) => new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, MaxWidth = 520 };

        private void StartMaler()
        {
            StoppMaler();
            _stoy = -1;
            _stoyFra = DateTime.UtcNow;
            _maler = Stemme.StartMaling(Innstillinger.Felles.StemmeMikrofon, niva =>
                DispatcherQueue.TryEnqueue(() => VisNiva(niva)));
            if (_maler == null)
            {
                MalerTekst.Text = "Fikk ikke åpnet mikrofonen. Velg en annen over.";
            }
        }

        private void StoppMaler()
        {
            _maler?.Dispose();
            _maler = null;
        }

        /// <summary>Måleren går i desibel (−70 til 0), så svak tale også synes.</summary>
        private static double Plass(double rms) => Math.Clamp((20 * Math.Log10(Math.Max(rms, 1e-6)) + 70) / 70, 0, 1);

        private void VisNiva(double niva)
        {
            if (_maler == null)
            {
                return;
            }
            // Støyen måles som det laveste nivået de siste sekundene, slik den automatiske grensen gjør
            if (_stoy < 0 || DateTime.UtcNow - _stoyFra > TimeSpan.FromSeconds(4))
            {
                _stoy = niva;
                _stoyFra = DateTime.UtcNow;
            }
            else
            {
                _stoy = Math.Min(_stoy, niva);
            }
            double bredde = Maler.ActualWidth;
            MalerFyll.Width = bredde * Plass(niva);
            MalerGrense.Margin = new Thickness(bredde * Plass(Stemme.Terskel(_stoy)) - 1, -3, 0, -3);
            MalerFyll.Background = new SolidColorBrush(niva > Stemme.Terskel(_stoy)
                ? ColorHelper.FromArgb(255, 0x5A, 0x9C, 0xF8)
                : ColorHelper.FromArgb(255, 0x6E, 0x6E, 0x73));
        }

        private void Mikrofon_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || MikrofonBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            string id = valgt.Tag as string ?? "";
            Innstillinger.Felles.StemmeMikrofon = id.Length == 0 ? null : id;
            Innstillinger.Felles.Lagre();
            StartMaler();
        }

        private void AutoFolsomhet_Toggled(object sender, RoutedEventArgs e)
        {
            if (_laster)
            {
                return;
            }
            Innstillinger.Felles.StemmeFolsomhet = AutoFolsomhetBryter.IsOn ? 0 : (int)Math.Round(FolsomhetSkyver.Value);
            FolsomhetSkyver.Visibility = AutoFolsomhetBryter.IsOn ? Visibility.Collapsed : Visibility.Visible;
            Innstillinger.Felles.Lagre();
        }

        private void Folsomhet_ValueChanged(object sender, Microsoft.UI.Xaml.Controls.Primitives.RangeBaseValueChangedEventArgs e)
        {
            if (_laster || AutoFolsomhetBryter.IsOn)
            {
                return;
            }
            Innstillinger.Felles.StemmeFolsomhet = (int)Math.Round(FolsomhetSkyver.Value);
            Innstillinger.Felles.Lagre();
        }

        private void Pause_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || PauseBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            if (double.TryParse(valgt.Tag as string, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out double sek))
            {
                Innstillinger.Felles.StemmePause = sek;
                Innstillinger.Felles.Lagre();
            }
        }

        private void Forsterk_Toggled(object sender, RoutedEventArgs e)
        {
            if (_laster)
            {
                return;
            }
            Innstillinger.Felles.StemmeForsterk = ForsterkBryter.IsOn;
            Innstillinger.Felles.Lagre();
        }

        // ---- Hurtigtaster ----

        private void ByggTasteliste()
        {
            Tasteliste.Children.Clear();
            Tasteliste.RowDefinitions.Clear();
            for (int i = 0; i < Taster.Length; i++)
            {
                Tasteliste.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                var tast = new Border
                {
                    Padding = new Thickness(8, 2, 8, 3),
                    CornerRadius = new CornerRadius(4),
                    Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x34, 0x34, 0x37)),
                    HorizontalAlignment = HorizontalAlignment.Left,
                    Child = new TextBlock { Text = Taster[i].Tast, FontFamily = new FontFamily("Consolas") },
                };
                Grid.SetRow(tast, i);
                var hva = new TextBlock { Text = Taster[i].Hva, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
                Grid.SetRow(hva, i);
                Grid.SetColumn(hva, 1);
                Tasteliste.Children.Add(tast);
                Tasteliste.Children.Add(hva);
            }
        }

        // ---- Kontoer ----

        private void KontoerEndret(object? sender, EventArgs e) => DispatcherQueue.TryEnqueue(ByggKontoliste);

        private void VisLeggTil_Click(object sender, RoutedEventArgs e) => AapneLeggTil();

        private void AapneLeggTil()
        {
            NyKonto.Nullstill();
            LeggTilRamme.Visibility = Visibility.Visible;
            VisLeggTilKnapp.Visibility = Visibility.Collapsed;
        }

        private void ByggKontoliste()
        {
            KontoListe.Children.Clear();
            var kontoer = Epost.Alle;
            IngenKontoer.Visibility = kontoer.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            foreach (Account konto in kontoer)
            {
                KontoListe.Children.Add(Kontorad(konto));
            }
        }

        private UIElement Kontorad(Account konto)
        {
            var rad = new Grid
            {
                Padding = new Thickness(14, 10, 10, 10),
                ColumnSpacing = 12,
                CornerRadius = new CornerRadius(8),
                Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x26, 0x26, 0x28)),
            };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            rad.Children.Add(new Border
            {
                Width = 4,
                CornerRadius = new CornerRadius(2),
                Background = new SolidColorBrush(Farger.Konto(konto.ColorIndex)),
            });

            var tekster = new StackPanel { Spacing = 2 };
            Grid.SetColumn(tekster, 1);
            tekster.Children.Add(new TextBlock { Text = Epost.Navn(konto), FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap });
            tekster.Children.Add(new TextBlock
            {
                Text = konto.Email + (konto.Kind == AccountKind.Gmail ? " · Gmail (Google-innlogging)" : " · IMAP " + konto.ImapHost)
                    + (konto.FraServer ? " · fra iPhone" : ""),
                Opacity = 0.7,
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                IsTextSelectionEnabled = true,
            });
            var status = new TextBlock { FontSize = 12, TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };
            tekster.Children.Add(DublettBryter(konto, status));
            tekster.Children.Add(status);
            rad.Children.Add(tekster);

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(knapper, 2);

            if (konto.Kind == AccountKind.Imap)
            {
                knapper.Children.Add(PassordKnapp(konto, status));
            }
            else if (Epost.Google.IsConfigured && !konto.FraServer)
            {
                var logg = new Button { Content = "Logg inn på nytt" };
                ToolTipService.SetToolTip(logg, "Logg inn med Google på nytt for " + konto.Email);
                logg.Click += async (_, _) =>
                {
                    logg.IsEnabled = false;
                    VisStatus(status, "Fullfør innloggingen i nettleseren som åpnet seg.");
                    string? feil = await Epost.LoggInnPaaNyttAsync(konto);
                    logg.IsEnabled = true;
                    VisStatus(status, feil == null ? "Innlogget." : feil);
                };
                knapper.Children.Add(logg);
            }

            knapper.Children.Add(SignaturKnapp(konto));
            knapper.Children.Add(SlettKnapp(konto));
            rad.Children.Add(knapper);
            return rad;
        }

        /// <summary>
        /// Samme e-post i flere kontoer (Tor 18.12.2026, som iPhone/Mac): av = vis bare det som ikke ligger i en annen
        /// innboks. Lagres her og på serveren, så de andre PC-ene får det samme.
        /// </summary>
        private static ToggleSwitch DublettBryter(Account konto, TextBlock status)
        {
            var bryter = new ToggleSwitch
            {
                Header = "Vis alt fra innboksen (av = skjul bare dubletter)",
                IsOn = !konto.SkjulerDubletter,
                OnContent = "Viser alt",
                OffContent = "Skjuler dubletter",
            };
            bryter.Toggled += async (_, _) =>
            {
                Account? naa = Epost.Finn(konto.Id);
                if (naa == null || naa.SkjulerDubletter == !bryter.IsOn)
                {
                    return;
                }
                bool skjul = !bryter.IsOn;
                Epost.Kontoer.Upsert(naa with { HideInbox = skjul ? true : null });
                if (naa.FraServer && Kontohenting.ErInnlogget)
                {
                    try
                    {
                        await Kontohenting.Synk.SettSkjulInnboksAsync(naa.Id, skjul);
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Lagre skjul dubletter på serveren", feil);
                        VisStatus(status, "Lagret her, men ikke på serveren: " + Feiltekst.Norsk(feil));
                    }
                }
            };
            return bryter;
        }

        private static void VisStatus(TextBlock status, string tekst)
        {
            status.Text = tekst;
            status.Visibility = string.IsNullOrEmpty(tekst) ? Visibility.Collapsed : Visibility.Visible;
        }

        private static Button PassordKnapp(Account konto, TextBlock status)
        {
            var knapp = new Button { Content = "Passord" };
            ToolTipService.SetToolTip(knapp, "Skriv inn nytt passord for " + konto.Email);

            var felt = new PasswordBox { Header = "Nytt passord for " + konto.Email, Width = 300 };
            var lagre = new Button { Content = "Lagre passordet" };
            if (Application.Current.Resources.TryGetValue("AccentButtonStyle", out object stil) && stil is Style blaa)
            {
                lagre.Style = blaa;
            }
            var svar = new TextBlock { TextWrapping = TextWrapping.Wrap, MaxWidth = 300, Visibility = Visibility.Collapsed };
            var innhold = new StackPanel { Spacing = 10 };
            innhold.Children.Add(felt);
            innhold.Children.Add(lagre);
            innhold.Children.Add(svar);
            var flyt = new Flyout { Content = innhold };
            knapp.Flyout = flyt;
            flyt.Opened += (_, _) =>
            {
                felt.Password = "";
                svar.Visibility = Visibility.Collapsed;
            };

            lagre.Click += async (_, _) =>
            {
                if (felt.Password.Length == 0)
                {
                    VisStatus(svar, "Skriv inn passordet først.");
                    return;
                }
                lagre.IsEnabled = false;
                VisStatus(svar, "Prøver innloggingen");
                string? feil = await Epost.ByttPassordAsync(konto, felt.Password);
                lagre.IsEnabled = true;
                felt.Password = "";
                if (feil == null)
                {
                    flyt.Hide();
                    VisStatus(status, konto.FraServer
                        ? "Passordet er lagret og virker her. Bytt det i Brev på iPhone også, ellers virker ikke «Send senere»."
                        : "Passordet er lagret og virker.");
                }
                else
                {
                    VisStatus(svar, feil);
                }
            };
            return knapp;
        }

        /// <summary>
        /// Signaturen til kontoen: settes inn under teksten i nye e-poster og svar (over sitatet).
        /// Lagres når feltet lukkes – ingen Lagre-knapp.
        /// </summary>
        private static Button SignaturKnapp(Account konto)
        {
            var knapp = new Button { Content = "Signatur" };
            ToolTipService.SetToolTip(knapp, "Signaturen for " + konto.Email);

            var felt = new TextBox
            {
                Header = "Signatur for " + konto.Email,
                AcceptsReturn = true,
                TextWrapping = TextWrapping.Wrap,
                Width = 340,
                MinHeight = 110,
                PlaceholderText = "For eksempel navnet ditt og telefonnummeret",
            };
            var forklaring = new TextBlock
            {
                Text = "Står under teksten i nye e-poster og svar, over sitatet. Lagres av seg selv.",
                TextWrapping = TextWrapping.Wrap,
                MaxWidth = 340,
                Opacity = 0.7,
                FontSize = 12,
            };
            var innhold = new StackPanel { Spacing = 8 };
            innhold.Children.Add(felt);
            innhold.Children.Add(forklaring);
            var flyt = new Flyout { Content = innhold, Placement = FlyoutPlacementMode.Bottom };
            knapp.Flyout = flyt;
            flyt.Opened += (_, _) => felt.Text = (Epost.Finn(konto.Id) ?? konto).Signature ?? "";
            flyt.Closed += (_, _) =>
            {
                Account? naa = Epost.Finn(konto.Id);
                string ny = felt.Text.Replace("\r\n", "\n").Replace('\r', '\n').Trim();
                if (naa == null || (naa.Signature ?? "").Trim() == ny)
                {
                    return;
                }
                // Rett i kontolista, uten å hente all e-posten på nytt
                Epost.Kontoer.Upsert(naa with { Signature = ny.Length == 0 ? null : ny });
            };
            return knapp;
        }

        /// <summary>Slett spør én gang, med knappen «Slett kontoen fra Brev» (som på iPhone og Mac).</summary>
        private static Button SlettKnapp(Account konto)
        {
            var knapp = new Button { Content = "Slett" };
            ToolTipService.SetToolTip(knapp, "Fjern " + konto.Email + " fra Brev");

            if (konto.FraServer)
            {
                // Hentet fra iPhone: slettes den bare her, kommer den tilbake ved neste henting
                knapp.Flyout = new Flyout
                {
                    Placement = FlyoutPlacementMode.Bottom,
                    Content = new TextBlock
                    {
                        Text = konto.Email + " er hentet fra Brev på iPhone. Fjern den der, så forsvinner den her også.",
                        TextWrapping = TextWrapping.Wrap,
                        MaxWidth = 320,
                    },
                };
                return knapp;
            }

            var tekst = new TextBlock
            {
                Text = konto.Email + " fjernes fra Brev på denne PC-en. E-posten på serveren røres ikke, og du kan legge til kontoen igjen senere.",
                TextWrapping = TextWrapping.Wrap,
                MaxWidth = 320,
            };
            var slett = new Button { Content = "Slett kontoen fra Brev" };
            var innhold = new StackPanel { Spacing = 12 };
            innhold.Children.Add(tekst);
            innhold.Children.Add(slett);
            var flyt = new Flyout { Content = innhold, Placement = FlyoutPlacementMode.Bottom };
            knapp.Flyout = flyt;

            slett.Click += async (_, _) =>
            {
                slett.IsEnabled = false;
                flyt.Hide();
                await Epost.FjernAsync(konto.Id);
                Logg.Info("Konto fjernet fra Brev.");
            };
            return knapp;
        }
    }
}
