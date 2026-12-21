using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;

namespace Brev.Win.Views
{
    /// <summary>
    /// Claude-vinduet (Tor 16.12.2026, skisse godkjent): bildet av det Tor så med ringer der han pekte, det han sa
    /// (som Claude har gjort om til en oppgave – kan rettes), type, Lagre/Avbryt, og køen som venter på bygging.
    /// Lagre legger det i app_tilbakemelding. Avbryt lagrer ingenting. Ingenting bygges herfra.
    /// </summary>
    public sealed class ClaudeVindu : Window
    {
        private static ClaudeVindu? _apent;

        /// <summary>Sann når Claude-vinduet står åpent.</summary>
        public static bool ErApent => _apent != null;

        private static readonly (string Kode, string Navn)[] Typer =
        {
            ("feil", "Feil"),
            ("design", "Design"),
            ("ønske", "Ønske"),
            ("integrasjon", "Integrasjon"),
            ("felles", "Felles kode"),
            ("synk", "Synk"),
            ("annet", "Annet"),
        };

        private readonly ClaudeUtkast _utkast;
        private readonly TextBox _tittel = new TextBox { Header = "Tittel", TextWrapping = TextWrapping.Wrap };
        private readonly TextBox _tekst = new TextBox { Header = "Det Claude skal gjøre", AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, MinHeight = 110 };
        private readonly ComboBox _type = new ComboBox { Header = "Type", MinWidth = 180 };
        private readonly Button _mer = new Button { Width = 40, Height = 40, CornerRadius = new CornerRadius(20), Padding = new Thickness(0) };
        private readonly Button _lagre = new Button { Content = "Lagre" };
        private readonly TextBlock _status = new TextBlock { Opacity = 0.7, TextWrapping = TextWrapping.Wrap, FontSize = 12 };
        private readonly StackPanel _ko = new StackPanel { Spacing = 2 };
        private readonly TextBlock _koTittel = new TextBlock { Text = "Venter på bygging", Opacity = 0.7, Margin = new Thickness(0, 12, 0, 4) };
        private string _tale;
        private System.Threading.CancellationTokenSource? _lytter;

        private ClaudeVindu(ClaudeUtkast utkast)
        {
            _utkast = utkast;
            _tale = utkast.Tale;
            Title = "Claude – Brev";
            ExtendsContentIntoTitleBar = false;
            Vindusplass.Bruk(this, "claude", 640, 780);
            Content = Bygg();
            Closed += (_, _) =>
            {
                _lytter?.Cancel();
                _apent = null;
            };
            _ = LastKoAsync();
        }

        /// <summary>Åpner Claude-vinduet med det Tor nettopp sa. Er et åpent fra før, byttes innholdet.</summary>
        public static void Vis(ClaudeUtkast utkast)
        {
            try
            {
                _apent?.Close();
                _apent = new ClaudeVindu(utkast);
                Vindusplass.HentFram(_apent);
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne Claude-vinduet", feil);
            }
        }

        private UIElement Bygg()
        {
            var side = new StackPanel { Spacing = 10, Padding = new Thickness(20, 16, 20, 20), MaxWidth = 760 };
            side.Children.Add(new TextBlock { Text = "✦ Claude", FontSize = 22, FontWeight = FontWeights.SemiBold });

            UIElement? bilde = Bilde();
            if (bilde != null)
            {
                side.Children.Add(bilde);
                side.Children.Add(new TextBlock
                {
                    Text = _utkast.Pek.Count > 0
                        ? "Bildet av Brev da du trykket. Ringene er der musa var da du sa «" + string.Join("», «", _utkast.Pek.Select(p => p.Ord).Distinct()) + "»."
                        : "Bildet av Brev da du trykket.",
                    Opacity = 0.6,
                    FontSize = 12,
                    TextWrapping = TextWrapping.Wrap,
                });
            }

            // Mikrofon for å si mer + teksten Claude laget
            _mer.Content = new FontIcon { Glyph = "\uE720", FontSize = 16 };
            _mer.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            ToolTipService.SetToolTip(_mer, "Si mer");
            _mer.Click += (_, _) => _ = SiMerAsync();
            var tekstrad = new Grid { ColumnSpacing = 10 };
            tekstrad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            tekstrad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            _mer.VerticalAlignment = VerticalAlignment.Bottom;
            tekstrad.Children.Add(_mer);
            Grid.SetColumn(_tekst, 1);
            tekstrad.Children.Add(_tekst);
            _tekst.Text = _utkast.Tekst;
            side.Children.Add(tekstrad);
            side.Children.Add(_status);

            _tittel.Text = _utkast.Tittel;
            side.Children.Add(_tittel);

            foreach ((string kode, string navn) in Typer)
            {
                _type.Items.Add(new ComboBoxItem { Content = navn, Tag = kode });
            }
            _type.SelectedIndex = Math.Max(0, Array.FindIndex(Typer, t => t.Kode == _utkast.Type));
            var typerad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
            typerad.Children.Add(_type);
            typerad.Children.Add(new TextBlock
            {
                Text = "Brev Windows · " + _utkast.Skjerm,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(0, 0, 0, 6),
                Opacity = 0.7,
                TextWrapping = TextWrapping.Wrap,
            });
            side.Children.Add(typerad);

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Right };
            var avbryt = new Button { Content = "Avbryt" };
            avbryt.Click += (_, _) => Close();
            _lagre.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            _lagre.Click += (_, _) => _ = LagreAsync();
            knapper.Children.Add(avbryt);
            knapper.Children.Add(_lagre);
            side.Children.Add(knapper);

            side.Children.Add(_koTittel);
            side.Children.Add(_ko);

            return new Grid
            {
                RequestedTheme = ElementTheme.Dark,
                Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x20, 0x20, 0x21)),
                Children = { new ScrollViewer { Content = side, VerticalScrollBarVisibility = ScrollBarVisibility.Auto } },
            };
        }

        /// <summary>Skjermbildet med ringer der Tor pekte (ringene tegnes over bildet, i bildets egne piksler).</summary>
        private UIElement? Bilde()
        {
            Skjermfangst.Bilde? b = _utkast.Bilde;
            if (b == null)
            {
                return null;
            }
            var kilde = new BitmapImage();
            // Strømmen lukkes ikke her: bildet kan lese den etter at SetSource har returnert
            var strom = new MemoryStream(b.Jpeg);
            kilde.SetSource(strom.AsRandomAccessStream());
            var flate = new Grid { Width = b.Bredde, Height = b.Hoyde };
            flate.Children.Add(new Image { Source = kilde, Width = b.Bredde, Height = b.Hoyde, Stretch = Stretch.Fill });
            var lerret = new Canvas { Width = b.Bredde, Height = b.Hoyde };
            double r = Math.Max(18, b.Bredde / 45.0);
            foreach (Claudeknapp.Pek p in _utkast.Pek)
            {
                var ring = new Ellipse
                {
                    Width = r * 2,
                    Height = r * 2,
                    Stroke = new SolidColorBrush(ColorHelper.FromArgb(255, 0x5A, 0x9C, 0xF8)),
                    StrokeThickness = Math.Max(3, r / 6),
                };
                Canvas.SetLeft(ring, p.X - r);
                Canvas.SetTop(ring, p.Y - r);
                lerret.Children.Add(ring);
            }
            flate.Children.Add(lerret);
            return new Border
            {
                CornerRadius = new CornerRadius(6),
                BorderThickness = new Thickness(1),
                BorderBrush = new SolidColorBrush(ColorHelper.FromArgb(255, 0x44, 0x44, 0x46)),
                Child = new Viewbox { Child = flate, Stretch = Stretch.Uniform, MaxHeight = 320 },
            };
        }

        private async Task SiMerAsync()
        {
            if (_lytter != null)
            {
                _lytter.Cancel();
                return;
            }
            using var avbryt = new System.Threading.CancellationTokenSource();
            _lytter = avbryt;
            try
            {
                _status.Text = "Lytter";
                byte[] lyd = await Stemme.TaOppAsync(avbryt.Token, null, TimeSpan.FromSeconds(3));
                if (lyd.Length == 0)
                {
                    _status.Text = "Hørte ingenting";
                    return;
                }
                _status.Text = "Tolker";
                _mer.Content = new ProgressRing { IsActive = true, Width = 16, Height = 16, Foreground = new SolidColorBrush(Colors.White) };
                string mer = await Stemme.GjenkjennAsync(lyd, avbryt.Token);
                if (string.IsNullOrWhiteSpace(mer))
                {
                    _status.Text = "Fikk ikke tak i hva du sa";
                    return;
                }
                _tale = (_tale + " " + mer).Trim();
                var inn = new System.Text.Json.Nodes.JsonObject
                {
                    ["app"] = Claudeknapp.App,
                    ["plattform"] = Claudeknapp.Plattform,
                    ["skjerm"] = _utkast.Skjerm,
                    ["tale"] = _tale,
                    ["elementer"] = _utkast.Elementer,
                    ["pek"] = Claudeknapp.PekJson(_utkast.Pek),
                };
                Kontosynk.AppTolkning t = await Kontohenting.Synk.AppTolkAsync(inn, avbryt.Token);
                _tekst.Text = t.Tekst;
                _tittel.Text = t.Tittel;
                _type.SelectedIndex = Math.Max(0, Array.FindIndex(Typer, x => x.Kode == t.Type));
                _status.Text = "";
            }
            catch (OperationCanceledException)
            {
                _status.Text = "";
            }
            catch (Exception feil)
            {
                _status.Text = "Claude: " + Feiltekst.Norsk(feil);
                Feillogg.Send("Claude-knappen: si mer", feil.Message);
            }
            finally
            {
                _mer.Content = new FontIcon { Glyph = "\uE720", FontSize = 16 };
                _lytter = null;
            }
        }

        private async Task LagreAsync()
        {
            _lagre.IsEnabled = false;
            _status.Text = "Lagrer";
            try
            {
                string type = (_type.SelectedItem as ComboBoxItem)?.Tag as string ?? "annet";
                var inn = new System.Text.Json.Nodes.JsonObject
                {
                    ["app"] = Claudeknapp.App,
                    ["plattform"] = Claudeknapp.Plattform,
                    ["type"] = type,
                    ["tittel"] = _tittel.Text.Trim(),
                    ["tekst"] = _tekst.Text.Trim(),
                    ["tale"] = _tale,
                    ["skjerm"] = _utkast.Skjerm,
                    ["elementer"] = _utkast.Elementer,
                    ["pek"] = Claudeknapp.PekJson(_utkast.Pek),
                    ["versjon"] = UpdateService.Felles.DenneVersjonen,
                    ["bilde"] = _utkast.Bilde == null ? null : Convert.ToBase64String(_utkast.Bilde.Jpeg),
                };
                await Kontohenting.Synk.AppLagreAsync(inn);
                Claudeknapp.MeldEndret();
                Close();
            }
            catch (Exception feil)
            {
                _lagre.IsEnabled = true;
                _status.Text = "Fikk ikke lagret: " + Feiltekst.Norsk(feil);
                Feillogg.Send("Claude-knappen: lagre", feil.Message);
            }
        }

        private async Task LastKoAsync()
        {
            try
            {
                IReadOnlyList<Kontosynk.AppTilbakemelding> rader = await Kontohenting.Synk.AppListeAsync(Claudeknapp.App);
                _ko.Children.Clear();
                _koTittel.Text = "Venter på bygging (" + rader.Count + ")";
                foreach (Kontosynk.AppTilbakemelding r in rader)
                {
                    _ko.Children.Add(Rad(r));
                }
                if (rader.Count > 0)
                {
                    _ko.Children.Add(new TextBlock
                    {
                        Text = "Bygges når du sier «bygg tilbakemeldingene» i en chat.",
                        Opacity = 0.6,
                        FontSize = 12,
                        Margin = new Thickness(0, 6, 0, 0),
                        TextWrapping = TextWrapping.Wrap,
                    });
                }
            }
            catch (Exception feil)
            {
                _koTittel.Text = "Venter på bygging (fikk ikke hentet lista: " + Feiltekst.Norsk(feil) + ")";
                Feillogg.Send("Claude-knappen: køen", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["feil"] = feil.ToString() });
            }
        }

        private UIElement Rad(Kontosynk.AppTilbakemelding r)
        {
            var rad = new Grid { ColumnSpacing = 8, Padding = new Thickness(0, 5, 0, 5) };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            string navn = Typer.FirstOrDefault(t => t.Kode == r.Type).Navn ?? r.Type;
            var merke = new Border
            {
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(8, 1, 8, 2),
                Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x3A, 0x3A, 0x3D)),
                VerticalAlignment = VerticalAlignment.Top,
                Child = new TextBlock { Text = navn, FontSize = 11 },
            };
            rad.Children.Add(merke);
            var tittel = new TextBlock { Text = r.Tittel, TextWrapping = TextWrapping.Wrap };
            Grid.SetColumn(tittel, 1);
            rad.Children.Add(tittel);
            var ut = new Button
            {
                Content = new FontIcon { Glyph = "\uE711", FontSize = 10 },
                Padding = new Thickness(6),
                Background = new SolidColorBrush(Colors.Transparent),
                BorderThickness = new Thickness(0),
                VerticalAlignment = VerticalAlignment.Top,
            };
            ToolTipService.SetToolTip(ut, "Ta ut av køen");
            ut.Click += async (_, _) =>
            {
                try
                {
                    await Kontohenting.Synk.AppDroppAsync(r.Id);
                    Claudeknapp.MeldEndret();
                    // Angre på raden selv (gjennomgang 21.12.2026: kryss uten angre), ingen bekreftelsesboks
                    rad.Children.Clear();
                    var tatt = new TextBlock { Text = "Tatt ut: " + r.Tittel, TextWrapping = TextWrapping.Wrap, Opacity = 0.7 };
                    Grid.SetColumnSpan(tatt, 2);
                    rad.Children.Add(tatt);
                    var angre = new HyperlinkButton { Content = "Angre", Padding = new Thickness(6, 2, 6, 2), VerticalAlignment = VerticalAlignment.Top };
                    Grid.SetColumn(angre, 2);
                    angre.Click += async (_, _) =>
                    {
                        try
                        {
                            await Kontohenting.Synk.AppGjenopprettAsync(r.Id);
                            Claudeknapp.MeldEndret();
                            await LastKoAsync();
                        }
                        catch (Exception feil)
                        {
                            Feilbanner.Vis("Claude-køen: angre", feil);
                        }
                    };
                    rad.Children.Add(angre);
                }
                catch (Exception feil)
                {
                    _status.Text = "Fikk ikke tatt den ut: " + Feiltekst.Norsk(feil);
                    Feillogg.Send("Claude-knappen: ta ut av køen", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["feil"] = feil.ToString() });
                }
            };
            Grid.SetColumn(ut, 2);
            rad.Children.Add(ut);
            return rad;
        }
    }
}
