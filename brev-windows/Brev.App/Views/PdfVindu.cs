using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;
using Windows.Storage.Pickers;
using CoreVirtualKeyStates = Windows.UI.Core.CoreVirtualKeyStates;
using Point = Windows.Foundation.Point;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// PDF i eget vindu, som Forhåndsvisning på Mac (Tor 26.12.2026, skisse godkjent: «jeg bare hater at det åpner i
    /// nettleser»). Miniatyrer til venstre, «1 av 2», zoom, søk med gul markering, Skriv ut og Lagre. Tekst kan markeres og
    /// kopieres. Alle PDF-er i Brev åpnes her. Sidene tegnes av PDFium (Brev.Core/PdfDokument) når de kommer til syne.
    /// Skript, lenker og innebygde filer i PDF-en brukes aldri.
    /// Taster: Ctrl+F søk, Ctrl+P skriv ut, Ctrl+S lagre, Ctrl+C kopier, Ctrl+hjul og Ctrl+pluss/minus zoom, Esc lukk.
    /// </summary>
    public sealed class PdfVindu : Window
    {
        private static readonly List<PdfVindu> Apne = new List<PdfVindu>();

        /// <summary>Sann når et PDF-vindu står åpent (da oppgraderer ikke Brev av seg selv).</summary>
        public static bool NoeApent => Apne.Count > 0;

        /// <summary>Punkter på skjermen per punkt i PDF-en ved 100 %.</summary>
        private const double Grunnskala = 96.0 / 72.0;
        private const double Miniatyrbredde = 108;
        private const double MinZoom = 0.25;
        private const double MaksZoom = 6;
        private const double Sidemellomrom = 14;

        /// <summary>En side aldri større enn dette i minnet (piksler), uansett zoom.</summary>
        private const double MaksPiksler = 24_000_000;

        /// <summary>Én side: hvit flate med bildet, og et lerret over til markeringene.</summary>
        private sealed class Sideflate : Grid
        {
            public Sideflate(int nr)
            {
                Nr = nr;
                Background = new SolidColorBrush(Colors.White);
                Children.Add(Bilde);
                Children.Add(Merker);
                ProtectedCursor = InputSystemCursor.Create(InputSystemCursorShape.IBeam);
            }

            public int Nr { get; }
            public Image Bilde { get; } = new Image { Stretch = Stretch.Fill };
            public Canvas Merker { get; } = new Canvas { IsHitTestVisible = false };
            /// <summary>Bredden bildet er tegnet for (0 = ikke tegnet).</summary>
            public int TegnetBredde { get; set; }
            public bool Tegnes { get; set; }
        }

        private readonly string _navn;
        private readonly byte[] _data;
        private readonly Grid _rot;
        private readonly Grid _verktoy;
        private readonly StackPanel _sider = new StackPanel { Spacing = Sidemellomrom, Padding = new Thickness(20, 16, 20, 24), HorizontalAlignment = HorizontalAlignment.Center };
        private readonly ScrollViewer _rulle;
        private readonly StackPanel _miniatyrer = new StackPanel { Spacing = 10, Padding = new Thickness(14, 14, 14, 20) };
        private readonly ScrollViewer _miniatyrRulle;
        private readonly TextBlock _sidetekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center };
        private readonly TextBlock _zoomtekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center, FontSize = 12, Opacity = 0.7, MinWidth = 40, TextAlignment = TextAlignment.Center };
        private readonly TextBox _sok = new TextBox { PlaceholderText = "Søk i PDF-en", Width = 200, VerticalAlignment = VerticalAlignment.Center };
        private readonly TextBlock _soktekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center, FontSize = 12, Opacity = 0.75 };
        private readonly Button _forrigeTreff;
        private readonly Button _nesteTreff;
        private readonly Button _skrivUt;
        private readonly Button _lagre;
        private readonly TextBlock _skrivUtTekst = new TextBlock { Text = "Skriv ut" };
        private readonly TextBlock _lagreTekst = new TextBlock { Text = "Lagre" };
        private readonly StackPanel _melding = new StackPanel { Spacing = 12, MaxWidth = 460, Margin = new Thickness(24), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Visibility = Visibility.Collapsed };
        private readonly AngreBoble _boble = new AngreBoble { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 24) };
        private readonly DispatcherQueueTimer _tegneklokke;
        private readonly DispatcherQueueTimer _sokeklokke;
        private readonly SolidColorBrush _gul = new SolidColorBrush(ColorHelper.FromArgb(0x60, 0xFF, 0xE2, 0x4A));
        private readonly SolidColorBrush _gulValgt = new SolidColorBrush(ColorHelper.FromArgb(0xA8, 0xFF, 0xC8, 0x00));
        private readonly SolidColorBrush _markert = new SolidColorBrush(ColorHelper.FromArgb(0x55, 0x21, 0x72, 0xF2));

        private PdfDokument? _pdf;
        private readonly List<Sideflate> _flater = new List<Sideflate>();
        private readonly List<(Border Ramme, Image Bilde)> _mini = new List<(Border Ramme, Image Bilde)>();
        private readonly HashSet<int> _miniTegnet = new HashSet<int>();
        private double _zoom;
        private bool _tilpassBredde = true;
        private int _gjeldende = -1;
        private bool _lukket;
        private bool _skriver;

        private List<PdfTreff> _treff = new List<PdfTreff>();
        private int _treffNr = -1;
        private CancellationTokenSource? _sokAvbryt;

        private (int Side, int Tegn)? _markStart;
        private (int Side, int Tegn)? _markSlutt;
        private bool _drar;

        private PdfVindu(string navn, byte[] data)
        {
            _navn = navn;
            _data = data;
            Title = navn;

            var tittel = new TextBlock { Text = navn, Margin = new Thickness(16, 8, 150, 0), FontSize = 12, TextWrapping = TextWrapping.NoWrap, IsHitTestVisible = false };
            var tittellinje = new Grid { Background = new SolidColorBrush(Colors.Transparent) };
            tittellinje.Children.Add(tittel);

            _forrigeTreff = Symbolknapp("\uE70E", "Forrige treff (Shift+Enter)", () => VisTreff(_treffNr - 1));
            _nesteTreff = Symbolknapp("\uE70D", "Neste treff (Enter)", () => VisTreff(_treffNr + 1));
            _skrivUt = Tekstknapp("\uE749", _skrivUtTekst, "Skriv ut (Ctrl+P)", () => _ = SkrivUtAsync());
            _lagre = Tekstknapp("\uE74E", _lagreTekst, "Lagre PDF-en (Ctrl+S)", () => _ = LagreAsync());
            _verktoy = LagVerktoylinje();

            _rulle = new ScrollViewer
            {
                Content = _sider,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Auto,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollMode = ScrollMode.Auto,
                ZoomMode = ZoomMode.Disabled,
                IsTabStop = true,
            };
            _miniatyrRulle = new ScrollViewer { Content = _miniatyrer, Width = Miniatyrbredde + 40, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };

            var flate = new Grid();
            flate.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            flate.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var miniflate = new Border { Child = _miniatyrRulle, Background = Tema.Pensel("TemaListe"), BorderBrush = Tema.Pensel("TemaSkille"), BorderThickness = new Thickness(0, 0, 1, 0) };
            _miniflate = miniflate;
            flate.Children.Add(miniflate);
            Grid.SetColumn(_rulle, 1);
            flate.Children.Add(_rulle);
            Grid.SetColumnSpan(_melding, 2);
            flate.Children.Add(_melding);

            _rot = new Grid { Background = Tema.Pensel("TemaVindu") };
            _rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(32) });
            _rot.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            _rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            _rot.Children.Add(tittellinje);
            Grid.SetRow(_verktoy, 1);
            _rot.Children.Add(_verktoy);
            Grid.SetRow(flate, 2);
            _rot.Children.Add(flate);
            Grid.SetRow(_boble, 2);
            _rot.Children.Add(_boble);
            Content = _rot;

            ExtendsContentIntoTitleBar = true;
            SetTitleBar(tittellinje);

            _tegneklokke = DispatcherQueue.CreateTimer();
            _tegneklokke.Interval = TimeSpan.FromMilliseconds(60);
            _tegneklokke.IsRepeating = false;
            _tegneklokke.Tick += (_, _) => TegnSynlige();
            _sokeklokke = DispatcherQueue.CreateTimer();
            _sokeklokke.Interval = TimeSpan.FromMilliseconds(250);
            _sokeklokke.IsRepeating = false;
            _sokeklokke.Tick += (_, _) => _ = SokAsync();

            _rulle.ViewChanged += (_, _) =>
            {
                OppdaterSide();
                _tegneklokke.Start();
            };
            _rulle.SizeChanged += (_, _) =>
            {
                if (_tilpassBredde)
                {
                    TilpassBredde();
                }
                _tegneklokke.Start();
            };
            _miniatyrRulle.ViewChanged += (_, _) => _tegneklokke.Start();
            // Hjulet fanges før rulleflata, så Ctrl+hjul zoomer i stedet for å rulle
            _sider.PointerWheelChanged += Hjul;
            _sider.Background = new SolidColorBrush(Colors.Transparent);
            _sider.PointerPressed += Trykk;
            _sider.PointerMoved += Dra;
            _sider.PointerReleased += Slipp;
            _sider.PointerCaptureLost += (_, _) => _drar = false;
            _sider.RightTapped += Hoyreklikk;
            _rot.PreviewKeyDown += Tast;
            _sok.TextChanged += (_, _) =>
            {
                _sokeklokke.Stop();
                _sokeklokke.Start();
            };
            _rot.SizeChanged += (_, e) =>
            {
                Visibility tekst = e.NewSize.Width < 780 ? Visibility.Collapsed : Visibility.Visible;
                _skrivUtTekst.Visibility = tekst;
                _lagreTekst.Visibility = tekst;
                _zoomtekst.Visibility = tekst;
                _sok.Width = e.NewSize.Width < 620 ? 120 : 200;
            };

            SettOppVinduet();
            Closed += (_, _) =>
            {
                _lukket = true;
                _tegneklokke.Stop();
                _sokeklokke.Stop();
                _sokAvbryt?.Cancel();
                Apne.Remove(this);
                // Tegnes en side akkurat nå, holder låsen i PdfDokument på dokumentet til den er ferdig
                PdfDokument? pdf = _pdf;
                _pdf = null;
                if (pdf != null)
                {
                    _ = Task.Run(pdf.Dispose);
                }
            };
        }

        private readonly Border _miniflate;

        /// <summary>Er dette en PDF (filtypen, navnet eller innholdet)?</summary>
        public static bool ErPdf(string? navn, string? type, byte[]? data = null) =>
            (type ?? "").Contains("pdf", StringComparison.OrdinalIgnoreCase)
            || (navn ?? "").Trim().EndsWith(".pdf", StringComparison.OrdinalIgnoreCase)
            || (data != null && PdfDokument.ErPdf(data) && data.AsSpan().TrimStart((byte)' ').StartsWith("%PDF-"u8));

        /// <summary>Åpner PDF-en i et eget vindu. Tittelen er filnavnet.</summary>
        public static void Aapne(string navn, byte[] data)
        {
            var vindu = new PdfVindu(string.IsNullOrWhiteSpace(navn) ? "PDF" : navn.Trim(), data);
            Apne.Add(vindu);
            Vindusplass.HentFram(vindu);
            _ = vindu.LesAsync(null);
        }

        public static void LukkAlle()
        {
            foreach (PdfVindu vindu in Apne.ToList())
            {
                try
                {
                    vindu.Close();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lukke PDF-vinduet", feil);
                }
            }
        }

        private void SettOppVinduet()
        {
            try
            {
                string ikon = System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                if (File.Exists(ikon))
                {
                    AppWindow.SetIcon(ikon);
                }
                Tema.Folg(this, _rot);
                Vindusplass.Bruk(this, "pdf", 980, 900);
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppsett av PDF-vinduet", feil);
            }
        }

        // =====================================================================
        // Verktøylinja
        // =====================================================================

        private Grid LagVerktoylinje()
        {
            var venstre = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            venstre.Children.Add(Symbolknapp("\uE8A0", "Vis eller skjul sidene", () =>
            {
                _miniflate.Visibility = _miniflate.Visibility == Visibility.Visible ? Visibility.Collapsed : Visibility.Visible;
                _tegneklokke.Start();
            }));
            _sidetekst.Margin = new Thickness(6, 0, 10, 0);
            venstre.Children.Add(_sidetekst);
            venstre.Children.Add(Symbolknapp("\uE71F", "Zoom ut (Ctrl og minus)", () => Zoom(_zoom / 1.2)));
            venstre.Children.Add(_zoomtekst);
            venstre.Children.Add(Symbolknapp("\uE8A3", "Zoom inn (Ctrl og pluss)", () => Zoom(_zoom * 1.2)));

            var hoyre = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            hoyre.Children.Add(_soktekst);
            hoyre.Children.Add(_forrigeTreff);
            hoyre.Children.Add(_nesteTreff);
            hoyre.Children.Add(_sok);
            hoyre.Children.Add(_skrivUt);
            hoyre.Children.Add(_lagre);
            _forrigeTreff.Visibility = Visibility.Collapsed;
            _nesteTreff.Visibility = Visibility.Collapsed;
            AutomationProperties.SetName(_sok, "Søk i PDF-en");

            var linje = new Grid { Padding = new Thickness(12, 4, 12, 8), ColumnSpacing = 12, BorderBrush = Tema.Pensel("TemaSkille"), BorderThickness = new Thickness(0, 0, 0, 1) };
            linje.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            linje.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            linje.Children.Add(venstre);
            Grid.SetColumn(hoyre, 1);
            linje.Children.Add(hoyre);
            return linje;
        }

        private static Button Symbolknapp(string glyf, string hjelp, Action handling)
        {
            var knapp = new Button { Width = 34, Height = 32, Padding = new Thickness(0), Content = new FontIcon { Glyph = glyf, FontSize = 14 } };
            ToolTipService.SetToolTip(knapp, hjelp);
            AutomationProperties.SetName(knapp, hjelp);
            knapp.Click += (_, _) => handling();
            return knapp;
        }

        private static Button Tekstknapp(string glyf, TextBlock tekst, string hjelp, Action handling)
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            innhold.Children.Add(new FontIcon { Glyph = glyf, FontSize = 14 });
            innhold.Children.Add(tekst);
            var knapp = new Button { Content = innhold, Height = 32, Padding = new Thickness(10, 0, 10, 0) };
            ToolTipService.SetToolTip(knapp, hjelp);
            AutomationProperties.SetName(knapp, hjelp);
            knapp.Click += (_, _) => handling();
            return knapp;
        }

        // =====================================================================
        // Åpne dokumentet
        // =====================================================================

        private async Task LesAsync(string? passord)
        {
            _verktoy.IsHitTestVisible = false;
            try
            {
                PdfDokument pdf = await Task.Run(() => PdfDokument.Aapne(_data, passord));
                if (_lukket)
                {
                    pdf.Dispose();
                    return;
                }
                _pdf = pdf;
                _melding.Visibility = Visibility.Collapsed;
                _miniflate.Visibility = Visibility.Visible;
                _verktoy.IsHitTestVisible = true;
                ByggSider(pdf);
            }
            catch (PdfUnntak feil) when (feil.Type == PdfFeil.Passord)
            {
                VisPassord(feilet: passord != null);
            }
            catch (PdfUnntak feil)
            {
                Logg.Info("PDF kunne ikke åpnes: " + feil.Type);
                VisMelding(feil.Type == PdfFeil.Sperret
                    ? "PDF-en har en sperre Brev ikke kan åpne. Be avsenderen om en utgave uten sperre."
                    : "PDF-en er ødelagt eller ikke en PDF, så den kan ikke vises. Be avsenderen sende den på nytt.", null);
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne PDF", feil);
                Feillogg.Send("PDF", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
                VisMelding("PDF-en kan ikke vises: " + Feiltekst.Norsk(feil), null);
            }
        }

        private void VisMelding(string tekst, UIElement? mer)
        {
            _melding.Children.Clear();
            _melding.Children.Add(new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, IsTextSelectionEnabled = true });
            if (mer != null)
            {
                _melding.Children.Add(mer);
            }
            // Fila kan lagres selv om den ikke kan vises
            var lagre = Tekstknapp("\uE74E", new TextBlock { Text = "Lagre" }, "Lagre fila slik den er (Ctrl+S)", () => _ = LagreAsync());
            lagre.HorizontalAlignment = HorizontalAlignment.Center;
            _melding.Children.Add(lagre);
            _melding.Visibility = Visibility.Visible;
            _miniflate.Visibility = Visibility.Collapsed;
            _verktoy.Visibility = Visibility.Collapsed;
        }

        private void VisPassord(bool feilet)
        {
            var felt = new PasswordBox { Width = 220, PlaceholderText = "Passordet til PDF-en" };
            var aapne = new Button { Content = "Lås opp", Style = (Style)Application.Current.Resources["AccentButtonStyle"] };
            void Prov()
            {
                if (felt.Password.Length > 0)
                {
                    _verktoy.Visibility = Visibility.Visible;
                    _ = LesAsync(felt.Password);
                }
            }
            aapne.Click += (_, _) => Prov();
            felt.KeyDown += (_, e) =>
            {
                if (e.Key == VirtualKey.Enter)
                {
                    e.Handled = true;
                    Prov();
                }
            };
            var rad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Center };
            rad.Children.Add(felt);
            rad.Children.Add(aapne);
            VisMelding(feilet ? "Passordet passer ikke. Prøv en gang til." : "PDF-en er låst med passord. Avsenderen har det.", rad);
            felt.Loaded += (_, _) => felt.Focus(FocusState.Programmatic);
        }

        private void ByggSider(PdfDokument pdf)
        {
            _sider.Children.Clear();
            _miniatyrer.Children.Clear();
            _flater.Clear();
            _mini.Clear();
            _miniTegnet.Clear();
            for (int i = 0; i < pdf.AntallSider; i++)
            {
                var side = new Sideflate(i);
                AutomationProperties.SetName(side, "Side " + (i + 1));
                _flater.Add(side);
                _sider.Children.Add(side);

                (double b, double h) = pdf.Maal[i];
                double bredde = Math.Min(Miniatyrbredde, 150 * b / h);
                var bilde = new Image { Stretch = Stretch.Fill, Width = bredde, Height = bredde * h / b };
                var ramme = new Border { Child = bilde, Background = new SolidColorBrush(Colors.White), BorderThickness = new Thickness(2), BorderBrush = Tema.Pensel("TemaSkille"), HorizontalAlignment = HorizontalAlignment.Center };
                var ett = new StackPanel { Spacing = 3, Background = new SolidColorBrush(Colors.Transparent) };
                ett.Children.Add(ramme);
                ett.Children.Add(new TextBlock { Text = (i + 1).ToString(), FontSize = 11, Opacity = 0.7, HorizontalAlignment = HorizontalAlignment.Center });
                int nr = i;
                ett.Tapped += (_, _) => GaaTil(nr);
                AutomationProperties.SetName(ett, "Gå til side " + (i + 1));
                _mini.Add((ramme, bilde));
                _miniatyrer.Children.Add(ett);
            }
            _zoom = 1;
            TilpassBredde();
            SettStorrelser();
            OppdaterSide();
            _tegneklokke.Start();
            _rulle.Focus(FocusState.Programmatic);
        }

        // =====================================================================
        // Zoom og rulling
        // =====================================================================

        /// <summary>Den bredeste siden fyller bredden (høyst 160 %), til Tor zoomer selv.</summary>
        private void TilpassBredde()
        {
            if (_pdf == null || _rulle.ActualWidth < 80)
            {
                return;
            }
            double bredest = _pdf.Maal.Max(m => m.Bredde);
            double ny = Math.Clamp((_rulle.ActualWidth - 60) / (bredest * Grunnskala), MinZoom, 1.6);
            if (Math.Abs(ny - _zoom) > 0.001)
            {
                SettZoom(ny, null);
            }
        }

        private void Zoom(double ny, Point? ved = null)
        {
            if (_pdf == null)
            {
                return;
            }
            _tilpassBredde = false;
            SettZoom(Math.Clamp(ny, MinZoom, MaksZoom), ved);
        }

        /// <summary>Bytter zoom og holder stedet du ser på (midten, eller der musa står) i ro.</summary>
        private void SettZoom(double ny, Point? ved)
        {
            double forhold = ny / _zoom;
            double vedX = ved?.X ?? _rulle.ViewportWidth / 2;
            double vedY = ved?.Y ?? _rulle.ViewportHeight / 2;
            double x = (_rulle.HorizontalOffset + vedX) * forhold - vedX;
            double y = (_rulle.VerticalOffset + vedY) * forhold - vedY;
            _zoom = ny;
            SettStorrelser();
            _rulle.UpdateLayout();
            _rulle.ChangeView(Math.Max(0, x), Math.Max(0, y), null, true);
            TegnMerker();
            _tegneklokke.Start();
        }

        private void SettStorrelser()
        {
            if (_pdf == null)
            {
                return;
            }
            foreach (Sideflate side in _flater)
            {
                (double b, double h) = _pdf.Maal[side.Nr];
                side.Width = Math.Round(b * Grunnskala * _zoom);
                side.Height = Math.Round(h * Grunnskala * _zoom);
            }
            _zoomtekst.Text = Math.Round(_zoom * 100) + " %";
        }

        private void GaaTil(int nr, double yISiden = 0)
        {
            if (nr < 0 || nr >= _flater.Count)
            {
                return;
            }
            double y = Topp(nr) + yISiden;
            _rulle.ChangeView(null, Math.Max(0, y - 10), null, true);
        }

        /// <summary>Hvor siden begynner, målt fra toppen av rulleflata.</summary>
        private double Topp(int nr)
        {
            double y = _sider.Padding.Top;
            for (int i = 0; i < nr; i++)
            {
                y += _flater[i].Height + Sidemellomrom;
            }
            return y;
        }

        /// <summary>«1 av 2», og blå ramme på miniatyren til siden som vises.</summary>
        private void OppdaterSide()
        {
            if (_flater.Count == 0)
            {
                return;
            }
            double midt = _rulle.VerticalOffset + _rulle.ViewportHeight / 3;
            int nr = 0;
            double y = _sider.Padding.Top;
            for (int i = 0; i < _flater.Count; i++)
            {
                if (y <= midt)
                {
                    nr = i;
                }
                y += _flater[i].Height + Sidemellomrom;
            }
            if (_rulle.ScrollableHeight > 0 && _rulle.VerticalOffset >= _rulle.ScrollableHeight - 1)
            {
                nr = Math.Max(nr, _flater.Count - 1);
            }
            if (nr == _gjeldende)
            {
                return;
            }
            if (_gjeldende >= 0 && _gjeldende < _mini.Count)
            {
                _mini[_gjeldende].Ramme.BorderBrush = Tema.Pensel("TemaSkille");
            }
            _gjeldende = nr;
            _sidetekst.Text = (nr + 1) + " av " + _flater.Count;
            _mini[nr].Ramme.BorderBrush = Tema.Pensel("BrevBlaa");
            _mini[nr].Ramme.StartBringIntoView(new BringIntoViewOptions { AnimationDesired = false });
        }

        private void Hjul(object sender, PointerRoutedEventArgs e)
        {
            if (!Holdes(VirtualKey.Control))
            {
                return;
            }
            e.Handled = true;
            PointerPoint punkt = e.GetCurrentPoint(_rulle);
            Zoom(_zoom * (punkt.Properties.MouseWheelDelta > 0 ? 1.12 : 1 / 1.12), punkt.Position);
        }

        // =====================================================================
        // Tegne sidene (bare de som synes, og de nærmeste)
        // =====================================================================

        private void TegnSynlige()
        {
            if (_pdf == null || _lukket)
            {
                return;
            }
            double topp = _rulle.VerticalOffset - _rulle.ViewportHeight * 0.5;
            double bunn = _rulle.VerticalOffset + _rulle.ViewportHeight * 1.5;
            double langt = _rulle.ViewportHeight * 3;
            double y = _sider.Padding.Top;
            foreach (Sideflate side in _flater)
            {
                double slutt = y + side.Height;
                if (slutt >= topp && y <= bunn)
                {
                    _ = TegnAsync(side);
                }
                else if (side.TegnetBredde > 0 && (slutt < topp - langt || y > bunn + langt))
                {
                    side.Bilde.Source = null; // Langt unna: minnet frigjøres, siden tegnes igjen når den kommer til syne
                    side.TegnetBredde = 0;
                }
                y = slutt + Sidemellomrom;
            }
            if (_miniflate.Visibility == Visibility.Visible)
            {
                TegnMiniatyrer();
            }
        }

        private double Tetthet => _rot.XamlRoot?.RasterizationScale ?? 1;

        private async Task TegnAsync(Sideflate side)
        {
            PdfDokument? pdf = _pdf;
            if (pdf == null || side.Tegnes)
            {
                return;
            }
            double skala = Tetthet;
            double piksler = side.Width * side.Height * skala * skala;
            if (piksler > MaksPiksler)
            {
                skala *= Math.Sqrt(MaksPiksler / piksler);
            }
            int b = Math.Max(1, (int)Math.Round(side.Width * skala));
            int h = Math.Max(1, (int)Math.Round(side.Height * skala));
            if (side.TegnetBredde == b)
            {
                return;
            }
            side.Tegnes = true;
            try
            {
                byte[]? data = await Task.Run(() => pdf.Tegn(side.Nr, b, h));
                if (_lukket || data == null)
                {
                    return;
                }
                side.Bilde.Source = Bilde(data, b, h);
                side.TegnetBredde = b;
            }
            catch (Exception feil)
            {
                Logg.Feil("Tegne PDF-siden", feil);
                side.TegnetBredde = b; // Ikke prøv i en løkke
            }
            finally
            {
                side.Tegnes = false;
            }
            _tegneklokke.Start(); // Zoomet mens den ble tegnet: tegn den i riktig størrelse
        }

        private static WriteableBitmap Bilde(byte[] data, int b, int h)
        {
            var bilde = new WriteableBitmap(b, h);
            data.CopyTo(0, bilde.PixelBuffer, 0, data.Length);
            bilde.Invalidate();
            return bilde;
        }

        private void TegnMiniatyrer()
        {
            double topp = _miniatyrRulle.VerticalOffset - 200;
            double bunn = _miniatyrRulle.VerticalOffset + _miniatyrRulle.ViewportHeight + 200;
            double y = _miniatyrer.Padding.Top;
            for (int i = 0; i < _mini.Count; i++)
            {
                double hoyde = _mini[i].Bilde.Height + 22 + _miniatyrer.Spacing;
                if (y + hoyde >= topp && y <= bunn && _miniTegnet.Add(i))
                {
                    _ = TegnMiniatyrAsync(i);
                }
                y += hoyde;
            }
        }

        private async Task TegnMiniatyrAsync(int nr)
        {
            PdfDokument? pdf = _pdf;
            Image bilde = _mini[nr].Bilde;
            int b = Math.Max(1, (int)Math.Round(bilde.Width * Tetthet));
            int h = Math.Max(1, (int)Math.Round(bilde.Height * Tetthet));
            try
            {
                byte[]? data = pdf == null ? null : await Task.Run(() => pdf.Tegn(nr, b, h));
                if (data != null && !_lukket)
                {
                    bilde.Source = Bilde(data, b, h);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Tegne miniatyren", feil);
            }
        }

        // =====================================================================
        // Søk
        // =====================================================================

        private async Task SokAsync()
        {
            _sokAvbryt?.Cancel();
            var avbryt = new CancellationTokenSource();
            _sokAvbryt = avbryt;
            PdfDokument? pdf = _pdf;
            string sokt = _sok.Text.Trim();
            if (pdf == null || sokt.Length == 0)
            {
                VisSokeresultat(new List<PdfTreff>(), sokt);
                return;
            }
            try
            {
                CancellationToken stopp = avbryt.Token;
                List<PdfTreff> treff = await Task.Run(() =>
                {
                    var alle = new List<PdfTreff>();
                    for (int i = 0; i < pdf.AntallSider && !stopp.IsCancellationRequested; i++)
                    {
                        alle.AddRange(pdf.Sok(i, sokt));
                    }
                    return alle;
                });
                if (!stopp.IsCancellationRequested && !_lukket)
                {
                    VisSokeresultat(treff, sokt);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Søke i PDF-en", feil);
            }
        }

        private void VisSokeresultat(List<PdfTreff> treff, string sokt)
        {
            _treff = treff;
            _treffNr = -1;
            Visibility piler = treff.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
            _forrigeTreff.Visibility = piler;
            _nesteTreff.Visibility = piler;
            _soktekst.Text = sokt.Length > 0 && treff.Count == 0 ? "Ingen treff" : "";
            if (treff.Count == 0)
            {
                TegnMerker();
                return;
            }
            // Begynn på siden som vises, ikke forfra
            int start = treff.FindIndex(t => t.Side >= _gjeldende);
            VisTreff(start < 0 ? 0 : start);
        }

        private void VisTreff(int nr)
        {
            if (_treff.Count == 0 || _pdf == null)
            {
                return;
            }
            _treffNr = ((nr % _treff.Count) + _treff.Count) % _treff.Count;
            PdfTreff t = _treff[_treffNr];
            _soktekst.Text = (_treffNr + 1) + " av " + _treff.Count;
            TegnMerker();
            PdfFlate flate = _pdf.Flater(t.Side, t.Start, t.Antall).FirstOrDefault();
            double y = Topp(t.Side) + flate.Y * Grunnskala * _zoom;
            // Rull bare når treffet ikke alt står på skjermen
            if (y < _rulle.VerticalOffset + 20 || y > _rulle.VerticalOffset + _rulle.ViewportHeight - 60)
            {
                _rulle.ChangeView(null, Math.Max(0, y - _rulle.ViewportHeight / 3), null, true);
            }
        }

        // =====================================================================
        // Markere og kopiere tekst
        // =====================================================================

        /// <summary>Siden og tegnet under musa. Uten tekst akkurat der: null.</summary>
        private (int Side, int Tegn)? TegnUnder(PointerRoutedEventArgs e, double slingring)
        {
            if (_pdf == null)
            {
                return null;
            }
            Point p = e.GetCurrentPoint(_sider).Position;
            double y = _sider.Padding.Top;
            foreach (Sideflate side in _flater)
            {
                if (p.Y >= y - Sidemellomrom / 2 && p.Y < y + side.Height + Sidemellomrom / 2)
                {
                    Point i = e.GetCurrentPoint(side).Position;
                    double skala = Grunnskala * _zoom;
                    int tegn = _pdf.TegnVed(side.Nr, i.X / skala, i.Y / skala, slingring);
                    return tegn < 0 ? null : (side.Nr, tegn);
                }
                y += side.Height + Sidemellomrom;
            }
            return null;
        }

        private void Trykk(object sender, PointerRoutedEventArgs e)
        {
            _rulle.Focus(FocusState.Pointer);
            if (!e.GetCurrentPoint(_sider).Properties.IsLeftButtonPressed || e.Pointer.PointerDeviceType == PointerDeviceType.Touch)
            {
                return;
            }
            _markSlutt = null;
            _markStart = TegnUnder(e, 12);
            _drar = _sider.CapturePointer(e.Pointer);
            TegnMerker();
        }

        private void Dra(object sender, PointerRoutedEventArgs e)
        {
            if (!_drar || TegnUnder(e, 24) is not (int, int) her)
            {
                return;
            }
            _markStart ??= her;
            if (_markSlutt != her)
            {
                _markSlutt = her;
                TegnMerker();
            }
        }

        private void Slipp(object sender, PointerRoutedEventArgs e)
        {
            _drar = false;
            _sider.ReleasePointerCapture(e.Pointer);
        }

        /// <summary>Det markerte på hver side: første tegn og antall.</summary>
        private IEnumerable<PdfTreff> Markert()
        {
            if (_pdf == null || _markStart is not (int, int) a || _markSlutt is not (int, int) b)
            {
                yield break;
            }
            if (b.CompareTo(a) < 0)
            {
                (a, b) = (b, a);
            }
            for (int side = a.Item1; side <= b.Item1; side++)
            {
                int fra = side == a.Item1 ? a.Item2 : 0;
                int til = side == b.Item1 ? b.Item2 : _pdf.AntallTegn(side) - 1;
                if (til >= fra)
                {
                    yield return new PdfTreff(side, fra, til - fra + 1);
                }
            }
        }

        private void MarkerAlt()
        {
            if (_pdf == null)
            {
                return;
            }
            int siste = _pdf.AntallSider - 1;
            _markStart = (0, 0);
            _markSlutt = (siste, Math.Max(0, _pdf.AntallTegn(siste) - 1));
            TegnMerker();
        }

        private void Kopier()
        {
            if (_pdf == null)
            {
                return;
            }
            var tekst = new StringBuilder();
            foreach (PdfTreff del in Markert())
            {
                if (tekst.Length > 0)
                {
                    tekst.AppendLine();
                }
                tekst.Append(_pdf.Tekst(del.Side, del.Start, del.Antall));
            }
            if (tekst.Length == 0)
            {
                return;
            }
            try
            {
                var pakke = new DataPackage();
                pakke.SetText(tekst.ToString());
                Clipboard.SetContent(pakke);
                Clipboard.Flush();
                _boble.Vis("Teksten er kopiert", null, 3);
            }
            catch (Exception feil)
            {
                Logg.Feil("Kopiere fra PDF-en", feil);
                _boble.Vis("Fikk ikke kopiert teksten. Prøv igjen.", null, 6);
            }
        }

        private void Hoyreklikk(object sender, RightTappedRoutedEventArgs e)
        {
            var meny = new MenuFlyout();
            var kopier = new MenuFlyoutItem { Text = "Kopier", Icon = new FontIcon { Glyph = "\uE8C8" }, IsEnabled = _markSlutt != null, KeyboardAcceleratorTextOverride = "Ctrl+C" };
            kopier.Click += (_, _) => Kopier();
            var alt = new MenuFlyoutItem { Text = "Merk alt", Icon = new FontIcon { Glyph = "\uE8B3" }, KeyboardAcceleratorTextOverride = "Ctrl+A" };
            alt.Click += (_, _) => MarkerAlt();
            meny.Items.Add(kopier);
            meny.Items.Add(alt);
            meny.ShowAt(_sider, e.GetPosition(_sider));
            e.Handled = true;
        }

        /// <summary>Tegner søketreffene (lyst gult, det valgte i sterkere gult) og det markerte (blått) over sidene.</summary>
        private void TegnMerker()
        {
            foreach (Sideflate side in _flater)
            {
                side.Merker.Children.Clear();
            }
            // Mange treff: de rundt det valgte holder, ellers blir zoomen treg
            int fra = Math.Max(0, _treffNr - 300);
            for (int i = fra; i < _treff.Count && i < fra + 600; i++)
            {
                Merk(_treff[i], i == _treffNr ? _gulValgt : _gul);
            }
            foreach (PdfTreff del in Markert())
            {
                Merk(del, _markert);
            }
        }

        private void Merk(PdfTreff del, Brush farge)
        {
            if (_pdf == null || del.Side >= _flater.Count)
            {
                return;
            }
            double skala = Grunnskala * _zoom;
            foreach (PdfFlate f in _pdf.Flater(del.Side, del.Start, del.Antall))
            {
                var merke = new Rectangle { Width = f.Bredde * skala + 2, Height = f.Hoyde * skala + 2, Fill = farge, RadiusX = 2, RadiusY = 2 };
                Canvas.SetLeft(merke, f.X * skala - 1);
                Canvas.SetTop(merke, f.Y * skala - 1);
                _flater[del.Side].Merker.Children.Add(merke);
            }
        }

        // =====================================================================
        // Lagre, skriv ut og taster
        // =====================================================================

        private async Task LagreAsync()
        {
            try
            {
                string navn = KladdLager.TryggtFilnavn(_navn);
                var velger = new FileSavePicker { SuggestedStartLocation = PickerLocationId.Downloads, SuggestedFileName = System.IO.Path.GetFileNameWithoutExtension(navn) };
                velger.FileTypeChoices.Add("PDF", new List<string> { ".pdf" });
                WinRT.Interop.InitializeWithWindow.Initialize(velger, WinRT.Interop.WindowNative.GetWindowHandle(this));
                StorageFile? fil = await velger.PickSaveFileAsync();
                if (fil == null)
                {
                    return;
                }
                await FileIO.WriteBytesAsync(fil, _data);
                Vedleggsvern.MerkFraInternett(fil.Path);
                _boble.Vis("Lagret som «" + fil.Name + "»", null, 5);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Lagre PDF", feil);
                _boble.Vis("PDF-en ble ikke lagret: " + Feiltekst.Norsk(feil), null, 10);
            }
        }

        private async Task SkrivUtAsync()
        {
            if (_pdf == null || _skriver)
            {
                return;
            }
            _skriver = true;
            _skrivUt.IsEnabled = false;
            try
            {
                int? sider = await PdfUtskrift.SkrivUtAsync(_pdf, WinRT.Interop.WindowNative.GetWindowHandle(this), _navn);
                if (sider is int n && !_lukket)
                {
                    _boble.Vis(n == 1 ? "1 side er sendt til skriveren" : n + " sider er sendt til skriveren", null, 5);
                }
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Skriv ut PDF", feil);
                if (!_lukket)
                {
                    _boble.Vis("PDF-en ble ikke skrevet ut: " + Feiltekst.Norsk(feil), null, 10);
                }
            }
            finally
            {
                _skriver = false;
                if (!_lukket)
                {
                    _skrivUt.IsEnabled = true;
                }
            }
        }

        private static bool Holdes(VirtualKey tast) =>
            (InputKeyboardSource.GetKeyStateForCurrentThread(tast) & CoreVirtualKeyStates.Down) == CoreVirtualKeyStates.Down;

        private void Tast(object sender, KeyRoutedEventArgs e)
        {
            bool ctrl = Holdes(VirtualKey.Control);
            object? fokus = _rot.XamlRoot == null ? null : FocusManager.GetFocusedElement(_rot.XamlRoot);
            bool iSok = ReferenceEquals(fokus, _sok);
            bool skriver = fokus is TextBox or PasswordBox;
            e.Handled = true;
            switch (e.Key)
            {
                case VirtualKey.Escape when iSok && _sok.Text.Length > 0:
                    _sok.Text = "";
                    _rulle.Focus(FocusState.Programmatic);
                    break;
                case VirtualKey.Escape:
                    Close();
                    break;
                case VirtualKey.W when ctrl:
                    Close();
                    break;
                case VirtualKey.F when ctrl:
                    _sok.Focus(FocusState.Programmatic);
                    _sok.SelectAll();
                    break;
                case VirtualKey.P when ctrl:
                    _ = SkrivUtAsync();
                    break;
                case VirtualKey.S when ctrl:
                    _ = LagreAsync();
                    break;
                case VirtualKey.C when ctrl && !skriver:
                    Kopier();
                    break;
                case VirtualKey.A when ctrl && !skriver:
                    MarkerAlt();
                    break;
                case VirtualKey.Add when ctrl:
                case (VirtualKey)187 when ctrl:
                    Zoom(_zoom * 1.2);
                    break;
                case VirtualKey.Subtract when ctrl:
                case (VirtualKey)189 when ctrl:
                    Zoom(_zoom / 1.2);
                    break;
                case VirtualKey.Number0 when ctrl:
                    _tilpassBredde = true;
                    TilpassBredde();
                    break;
                case VirtualKey.Enter when iSok:
                    VisTreff(_treffNr + (Holdes(VirtualKey.Shift) ? -1 : 1));
                    break;
                case VirtualKey.Home when !skriver:
                    _rulle.ChangeView(null, 0, null, true);
                    break;
                case VirtualKey.End when !skriver:
                    _rulle.ChangeView(null, _rulle.ScrollableHeight, null, true);
                    break;
                default:
                    e.Handled = false;
                    break;
            }
        }
    }
}
