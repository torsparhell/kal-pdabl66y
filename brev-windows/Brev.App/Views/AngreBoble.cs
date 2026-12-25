using System;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Bobla nederst i vinduet, som Mail: hva som skjedde, og «Angre» når det kan angres (også Ctrl+Z).
    /// Brukes i hovedvinduet og i e-post åpnet i eget vindu. Aldri en boks som må lukkes.
    /// </summary>
    public sealed class AngreBoble : UserControl
    {
        private readonly TextBlock _tekst;
        private readonly Button _angreKnapp;
        private readonly TextBlock _angreTekst;
        private readonly DispatcherQueueTimer _klokke;
        private Action? _angre;
        private readonly Button _folgOppKnapp;
        private Action<int>? _folgOpp;

        /// <summary>Når bobla sist ble vist (Ctrl+Z angrer den nyeste).</summary>
        public DateTime Vist { get; private set; }

        /// <summary>Knappen i bobla er «Angre» (ikke «Forkast», «Logg inn» o.l., som Ctrl+Z aldri skal trykke på).</summary>
        private bool _erAngre;

        /// <summary>Det finnes noe å angre i bobla.</summary>
        public bool KanAngre => _angre != null && _erAngre;

        /// <summary>Bobla er borte (tiden er ute, skjult eller angret).</summary>
        public event EventHandler? Borte;

        public AngreBoble()
        {
            Visibility = Visibility.Collapsed;
            MaxWidth = 640;

            _tekst = new TextBlock { VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap };

            _angreTekst = new TextBlock { Text = "Angre" };
            var angreInnhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            angreInnhold.Children.Add(new FontIcon { Glyph = "", FontSize = 13 });
            angreInnhold.Children.Add(_angreTekst);
            _angreKnapp = new Button { Content = angreInnhold };
            ToolTipService.SetToolTip(_angreKnapp, "Angre (Ctrl+Z)");
            _angreKnapp.Click += (_, _) => Angre();
            Grid.SetColumn(_angreKnapp, 2);

            // «Følg opp» etter Send (som Brev iPhone/Mac 15.12.2026): påminn meg hvis ingen svarer
            var folgOppInnhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            folgOppInnhold.Children.Add(new FontIcon { Glyph = "\uEA8F", FontSize = 13 });
            folgOppInnhold.Children.Add(new TextBlock { Text = "Følg opp" });
            var folgOppMeny = new MenuFlyout { Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.Top };
            foreach ((string navn, int dager) in new[] { ("Om 1 dag", 1), ("Om 3 dager", 3), ("Om 1 uke", 7) })
            {
                var punkt = new MenuFlyoutItem { Text = navn };
                int d = dager;
                punkt.Click += (_, _) =>
                {
                    Action<int>? valgt = _folgOpp;
                    _folgOpp = null;
                    _folgOppKnapp!.Visibility = Visibility.Collapsed;
                    valgt?.Invoke(d);
                };
                folgOppMeny.Items.Add(punkt);
            }
            _folgOppKnapp = new Button { Content = folgOppInnhold, Flyout = folgOppMeny, Visibility = Visibility.Collapsed };
            ToolTipService.SetToolTip(_folgOppKnapp, "Påminn meg hvis ingen svarer");
            Grid.SetColumn(_folgOppKnapp, 1);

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
            Grid.SetColumn(skjul, 3);

            var rad = new Grid { ColumnSpacing = 10 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(_tekst);
            rad.Children.Add(_folgOppKnapp);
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
            _klokke.Tick += (_, _) =>
            {
                _klokke.Stop();
                Visibility = Visibility.Collapsed;
                _angre = null; // Ctrl+Z angrer ikke lenger når bobla er borte (gjennomgang 21.12.2026)
                Borte?.Invoke(this, EventArgs.Empty);
            };
        }

        /// <summary>Viser bobla. Med <paramref name="angre"/> får den en knapp (standard «Angre»), som også Ctrl+Z bruker.</summary>
        public void Vis(string tekst, Action? angre = null, int sekunder = 6, string? knapp = null, Action<int>? folgOpp = null)
        {
            _tekst.Text = tekst;
            Vist = DateTime.UtcNow;
            _folgOpp = folgOpp;
            _folgOppKnapp.Visibility = folgOpp != null ? Visibility.Visible : Visibility.Collapsed;
            // En ny boble uten Angre tar bort den gamle angringen (ellers kunne Ctrl+Z angre noe gammelt)
            _angre = angre;
            _erAngre = knapp is null or "Angre";
            _angreTekst.Text = knapp ?? "Angre";
            _angreKnapp.Visibility = angre != null ? Visibility.Visible : Visibility.Collapsed;
            Visibility = Visibility.Visible;
            _klokke.Stop();
            _klokke.Interval = TimeSpan.FromSeconds(Math.Max(2, sekunder));
            _klokke.Start();
        }

        public void Skjul()
        {
            _klokke.Stop();
            Visibility = Visibility.Collapsed;
            _angre = null;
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
            _angre = null;
            Skjul();
            angre();
            return true;
        }
    }
}
