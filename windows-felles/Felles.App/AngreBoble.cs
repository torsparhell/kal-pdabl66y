using System;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Felles.App
{
    /// <summary>
    /// Bobla nederst i vinduet, som Mail: hva som skjedde, og «Angre» når det kan angres (også Ctrl+Z).
    /// Aldri en boks som må lukkes. Ctrl+Z i vinduet skal kalle Angre() bare når KanAngre er sann.
    /// </summary>
    public sealed class AngreBoble : UserControl
    {
        private readonly TextBlock _tekst;
        private readonly Button _angreKnapp;
        private readonly TextBlock _angreTekst;
        private readonly FontIcon _angreIkon;
        private readonly DispatcherQueueTimer _klokke;
        private Action? _angre;
        private Action? _utenAngre;

        /// <summary>Når bobla sist ble vist (Ctrl+Z angrer den nyeste).</summary>
        public DateTime Vist { get; private set; }

        /// <summary>Knappen i bobla er «Angre» (ikke «Forkast», «Logg inn» o.l., som Ctrl+Z aldri skal trykke på).</summary>
        private bool _erAngre;

        /// <summary>Det finnes noe å angre i bobla.</summary>
        public bool KanAngre => _angre != null && _erAngre;

        /// <summary>Hvor lenge bobla står når <see cref="Vis"/> ikke får noe annet.</summary>
        public int StandardSekunder { get; set; } = 6;

        /// <summary>Bobla er borte (tiden er ute, skjult eller angret).</summary>
        public event EventHandler? Borte;

        public AngreBoble()
        {
            Visibility = Visibility.Collapsed;
            MaxWidth = 640;

            _tekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap };

            _angreTekst = new TextBlock { Text = "Angre" };
            var angreInnhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            _angreIkon = new FontIcon { Glyph = "", FontSize = 13 };
            angreInnhold.Children.Add(_angreIkon);
            angreInnhold.Children.Add(_angreTekst);
            _angreKnapp = new Button { Content = angreInnhold };
            _angreKnapp.Click += (_, _) => Angre();
            Grid.SetColumn(_angreKnapp, 1);

            var skjul = new Button
            {
                Width = 30,
                Height = 30,
                Padding = new Thickness(0),
                Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
                BorderThickness = new Thickness(0),
                Content = new FontIcon { Glyph = "", FontSize = 11 },
            };
            ToolTipService.SetToolTip(skjul, "Skjul");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(skjul, "Skjul");
            skjul.Click += (_, _) => Skjul();
            Grid.SetColumn(skjul, 2);

            var rad = new Grid { ColumnSpacing = 10 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(_tekst);
            rad.Children.Add(_angreKnapp);
            rad.Children.Add(skjul);

            Content = new Border
            {
                Padding = new Thickness(16, 6, 6, 6),
                CornerRadius = new CornerRadius(8),
                Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x2C, 0x2C, 0x2E)),
                BorderBrush = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(0x33, 0xFF, 0xFF, 0xFF)),
                BorderThickness = new Thickness(1),
                Child = rad,
            };

            _klokke = DispatcherQueue.GetForCurrentThread().CreateTimer();
            _klokke.IsRepeating = false;
            _klokke.Tick += (_, _) => Skjul();
        }

        /// <summary>
        /// Viser bobla. Med <paramref name="angre"/> får den en knapp (standard «Angre»), som også Ctrl+Z bruker.
        /// </summary>
        /// <param name="sekunder">Hvor lenge den står, minst 2. Null = <see cref="StandardSekunder"/>.</param>
        /// <param name="utenAngre">
        /// Kjøres nøyaktig én gang når det IKKE ble angret: tiden gikk ut, bobla ble skjult, eller en ny boble tok over.
        /// Bruk den når serveren først skal få beskjed etterpå.
        /// </param>
        public void Vis(string tekst, Action? angre = null, int? sekunder = null, string? knapp = null, Action? utenAngre = null)
        {
            Action? forrige = _utenAngre;
            _utenAngre = utenAngre;
            _tekst.Text = tekst;
            Vist = DateTime.UtcNow;
            // En ny boble uten Angre tar bort den gamle angringen (ellers kunne Ctrl+Z angre noe gammelt)
            _angre = angre;
            _erAngre = knapp is null or "Angre";
            _angreTekst.Text = knapp ?? "Angre";
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(_angreKnapp, _angreTekst.Text);
            _angreIkon.Visibility = _erAngre ? Visibility.Visible : Visibility.Collapsed;
            ToolTipService.SetToolTip(_angreKnapp, _erAngre ? "Angre (Ctrl+Z)" : null);
            _angreKnapp.Visibility = angre != null ? Visibility.Visible : Visibility.Collapsed;
            if (Visibility != Visibility.Visible)
            {
                Visibility = Visibility.Visible;
                Animasjon.TonInn(this);
            }
            _klokke.Stop();
            _klokke.Interval = TimeSpan.FromSeconds(Math.Max(2, sekunder ?? StandardSekunder));
            _klokke.Start();
            Fullfor(forrige);
        }

        // Kommer ofte fra klokka, der en feil ellers ville stoppet appen
        private static void Fullfor(Action? gjor)
        {
            if (gjor != null)
            {
                Appvert.Vern("Lagre", gjor);
            }
        }

        /// <summary>Tar bort bobla. Det som var gjort, blir stående (ikke angret).</summary>
        public void Skjul() => Lukk(angret: false);

        private void Lukk(bool angret)
        {
            _klokke.Stop();
            Visibility = Visibility.Collapsed;
            Action? utenAngre = _utenAngre;
            _utenAngre = null;
            _angre = null; // Ctrl+Z angrer ikke lenger når bobla er borte
            if (!angret)
            {
                Fullfor(utenAngre);
            }
            Borte?.Invoke(this, EventArgs.Empty);
        }

        /// <summary>Angrer det siste som kunne angres (knappen eller Ctrl+Z). Gir false når det ikke er noe å angre.</summary>
        public bool Angre()
        {
            Action? angre = _angre;
            if (angre == null)
            {
                return false;
            }
            Lukk(angret: true);
            angre();
            return true;
        }
    }
}
