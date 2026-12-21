using System;
using System.Threading.Tasks;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.System;

namespace Brev.Win.Views
{
    /// <summary>
    /// Den store «Claude»-knappen nederst i venstremenyen (Tor 16.12.2026, skisse godkjent). Trykk eller Ctrl+Shift+M:
    /// Brev tar bilde, lytter mens du peker og snakker om appen, og Claude-vinduet åpner med oppgaven.
    /// Undertittelen viser hvor mange som venter på bygging, eller hva den gjør nå.
    /// </summary>
    public sealed class ClaudeKnapp : UserControl
    {
        private readonly Button _knapp = new Button { HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Left, Padding = new Thickness(10, 9, 12, 10), CornerRadius = new CornerRadius(10) };
        private readonly TextBlock _under = new TextBlock { FontSize = 11, Foreground = new SolidColorBrush(ColorHelper.FromArgb(255, 0xDB, 0xE7, 0xFF)), TextWrapping = TextWrapping.Wrap };
        private readonly Border _sirkel = new Border { Width = 34, Height = 34, CornerRadius = new CornerRadius(17), Background = new SolidColorBrush(ColorHelper.FromArgb(0x33, 0xFF, 0xFF, 0xFF)) };
        private int _venter = -1;
        private bool _jobber;
        private bool _kompakt;

        /// <summary>
        /// Magasin (Tor 20.12.2026): knappen står i den blå toppen, én linje høy. Undertittelen vises bare
        /// mens den lytter eller tolker.
        /// </summary>
        public bool Kompakt
        {
            get => _kompakt;
            set
            {
                _kompakt = value;
                _sirkel.Width = _sirkel.Height = value ? 22 : 34;
                _sirkel.CornerRadius = new CornerRadius(value ? 11 : 17);
                _knapp.Padding = value ? new Thickness(6, 5, 12, 5) : new Thickness(10, 9, 12, 10);
                _knapp.CornerRadius = new CornerRadius(value ? 6 : 10);
                VisUnderSynlig();
            }
        }

        private void VisUnderSynlig() =>
            _under.Visibility = _kompakt && !_jobber ? Visibility.Collapsed : Visibility.Visible;

        /// <summary>Hvor i Brev Tor er (postkasse, om en e-post er åpen) – settes av hovedsiden.</summary>
        public Func<string>? Skjerm { get; set; }

        public ClaudeKnapp()
        {
            _knapp.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            _knapp.Resources["AccentButtonBackground"] = new SolidColorBrush(ColorHelper.FromArgb(255, 0x21, 0x72, 0xF2));
            ToolTipService.SetToolTip(_knapp, "Snakk med Claude om Brev: feil, ønsker, design (Ctrl+Shift+M)");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(_knapp, "Claude");

            var rad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
            VisIkon(false);
            rad.Children.Add(_sirkel);
            var tekster = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            tekster.Children.Add(new TextBlock { Text = "✦ Claude", FontWeight = FontWeights.SemiBold, Foreground = new SolidColorBrush(Colors.White) });
            tekster.Children.Add(_under);
            rad.Children.Add(tekster);
            _knapp.Content = rad;
            _knapp.Click += (_, _) => _ = StartAsync();

            var tast = new KeyboardAccelerator { Key = VirtualKey.M, Modifiers = VirtualKeyModifiers.Control | VirtualKeyModifiers.Shift };
            tast.Invoked += (avsender, e) =>
            {
                e.Handled = true;
                _ = StartAsync();
            };
            _knapp.KeyboardAccelerators.Add(tast);
            _knapp.KeyboardAcceleratorPlacementMode = KeyboardAcceleratorPlacementMode.Hidden;

            Content = _knapp;
            Loaded += (_, _) =>
            {
                Claudeknapp.Endret -= KoEndret;
                Claudeknapp.Endret += KoEndret;
                _ = OppdaterAsync();
            };
            Unloaded += (_, _) => Claudeknapp.Endret -= KoEndret;
            VisUnder(null);
        }

        private void KoEndret(object? sender, EventArgs e) => DispatcherQueue.TryEnqueue(() => _ = OppdaterAsync());

        private async Task StartAsync()
        {
            Window? vindu = App.Hovedvindu;
            if (vindu == null)
            {
                return;
            }
            string skjerm;
            try
            {
                skjerm = Skjerm?.Invoke() ?? "Hovedvinduet";
            }
            catch
            {
                skjerm = "Hovedvinduet";
            }
            await Claudeknapp.StartAsync(vindu, skjerm, VisUnder);
        }

        private void VisUnder(string? tekst)
        {
            _jobber = tekst != null;
            bool jobberNaa = tekst != null && (tekst.StartsWith("Tolker", StringComparison.Ordinal) || tekst.StartsWith("Laster", StringComparison.Ordinal));
            bool varFerdig = _ringVises && !jobberNaa;
            VisIkon(jobberNaa);
            _ringVises = jobberNaa;
            string forrige = _under.Text;
            _under.Text = tekst ?? (_venter > 0 ? _venter + " venter på bygging" : "Feil, ønsker og design");
            // Litt liv i ventingen (gjennomgang 21.12.2026: KI skal være gøy): ny status tones inn, og knappen
            // spretter når Claude er ferdig med å tolke
            if (_under.Text != forrige)
            {
                Animasjon.TonInn(_under, 4, 160);
            }
            if (varFerdig)
            {
                Animasjon.Sprett(_sirkel);
            }
            VisUnderSynlig();
            // Sluttbeskjeder («Hørte ingenting») står litt, så tilbake til tallet
            if (tekst != null && !tekst.StartsWith("Lytter", StringComparison.Ordinal) && !tekst.StartsWith("Tolker", StringComparison.Ordinal)
                && !tekst.StartsWith("Laster", StringComparison.Ordinal))
            {
                _ = Task.Delay(5000).ContinueWith(_ => DispatcherQueue.TryEnqueue(() =>
                {
                    if (_under.Text == tekst)
                    {
                        VisUnder(null);
                    }
                }), TaskScheduler.Default);
            }
        }

        private bool _ringVises;

        private void VisIkon(bool jobber)
        {
            _sirkel.Child = jobber
                ? new ProgressRing { IsActive = true, Width = 18, Height = 18, Foreground = new SolidColorBrush(Colors.White) }
                : new FontIcon { Glyph = "\uE720", FontSize = 17, Foreground = new SolidColorBrush(Colors.White), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        }

        private async Task OppdaterAsync()
        {
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            try
            {
                _venter = (await Kontohenting.Synk.AppListeAsync(Claudeknapp.App)).Count;
            }
            catch
            {
                // Tallet er bare en hjelp
            }
            if (!_jobber)
            {
                VisUnder(null);
            }
        }
    }
}
