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
            _klokke.Tick += (_, _) =>
            {
                _klokke.Stop();
                Visibility = Visibility.Collapsed;
            };
        }

        /// <summary>Viser bobla. Med <paramref name="angre"/> får den en knapp (standard «Angre»), som også Ctrl+Z bruker.</summary>
        public void Vis(string tekst, Action? angre = null, int sekunder = 6, string? knapp = null)
        {
            _tekst.Text = tekst;
            if (angre != null)
            {
                _angre = angre;
            }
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
