using System;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>Den grønne flata bak raden som sveipes: symbolet og «Arkiver». Delt av de tre radmalene i HovedSide.xaml.</summary>
    public sealed class ArkiverFlate : Grid
    {
        public ArkiverFlate()
        {
            var hvit = new SolidColorBrush(Colors.White);
            var innhold = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 8,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 20, 0),
            };
            innhold.Children.Add(new FontIcon { Glyph = "\uE7B8", FontSize = 16, Foreground = hvit });
            innhold.Children.Add(new TextBlock { Text = "Arkiver", Foreground = hvit, FontWeight = FontWeights.SemiBold });
            Children.Add(innhold);
        }
    }

    /// <summary>
    /// Utsett og Arkiver rett på raden (Tor 18.12. og 21.12.2026: på Windows sveiper han ikke, og musa skal flyttes kort).
    /// Delt av de tre radmalene. Avsenderen i hendelsene er selve knappen, så menyen åpnes der.
    /// </summary>
    public sealed class RadKnapper : StackPanel
    {
        public event RoutedEventHandler? Utsett;
        public event RoutedEventHandler? Arkiver;

        public RadKnapper()
        {
            Orientation = Orientation.Horizontal;
            VerticalAlignment = VerticalAlignment.Center;
            Children.Add(Knapp("\uE823", 32, 14, "Utsett", "Utsett", (s, e) => Utsett?.Invoke(s, e)));
            Children.Add(Knapp("\uE7B8", 36, 15, "Arkiver", "Arkiver (E)", (s, e) => Arkiver?.Invoke(s, e)));
        }

        private static Button Knapp(string symbol, double bredde, double storrelse, string navn, string tips, RoutedEventHandler trykk)
        {
            var knapp = new Button
            {
                Width = bredde,
                Height = 32,
                Padding = new Thickness(0),
                VerticalAlignment = VerticalAlignment.Center,
                Background = new SolidColorBrush(Colors.Transparent),
                BorderThickness = new Thickness(0),
                Content = new FontIcon { Glyph = symbol, FontSize = storrelse },
            };
            AutomationProperties.SetName(knapp, navn);
            ToolTipService.SetToolTip(knapp, tips);
            knapp.Click += trykk;
            return knapp;
        }
    }
}
