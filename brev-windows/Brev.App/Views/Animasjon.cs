using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;

namespace Brev.Win.Views
{
    /// <summary>
    /// Små overganger (gjennomgang 21.12.2026): ting som dukker opp, tones inn i stedet for å hoppe, og KI-svar
    /// som er klare får en liten sprett – Tor: KI-venting skal være gøy. Følger Windows-innstillingen
    /// «Animasjonseffekter»: er den av, skjer alt med en gang som før.
    /// </summary>
    public static class Animasjon
    {
        private static readonly Windows.UI.ViewManagement.UISettings Systemet = new Windows.UI.ViewManagement.UISettings();

        /// <summary>Er animasjoner slått på i Windows?</summary>
        public static bool Paa
        {
            get
            {
                try
                {
                    return Systemet.AnimationsEnabled;
                }
                catch
                {
                    return true;
                }
            }
        }

        /// <summary>Toner inn og glir litt opp (220 ms).</summary>
        public static void TonInn(UIElement element, double fraY = 8, int ms = 220)
        {
            if (!Paa)
            {
                element.Opacity = 1;
                return;
            }
            var flytt = new TranslateTransform { Y = fraY };
            element.RenderTransform = flytt;
            element.Opacity = 0;
            var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
            var tid = new Duration(TimeSpan.FromMilliseconds(ms));
            var lys = new DoubleAnimation { From = 0, To = 1, Duration = tid, EasingFunction = ease };
            Storyboard.SetTarget(lys, element);
            Storyboard.SetTargetProperty(lys, "Opacity");
            var opp = new DoubleAnimation { From = fraY, To = 0, Duration = tid, EasingFunction = ease };
            Storyboard.SetTarget(opp, flytt);
            Storyboard.SetTargetProperty(opp, "Y");
            var bord = new Storyboard();
            bord.Children.Add(lys);
            bord.Children.Add(opp);
            bord.Begin();
        }

        /// <summary>Viser eller skjuler med en kort toning i stedet for å hoppe.</summary>
        public static void Synlig(UIElement element, bool vis)
        {
            bool foer = element.Visibility == Visibility.Visible;
            element.Visibility = vis ? Visibility.Visible : Visibility.Collapsed;
            if (vis && !foer)
            {
                TonInn(element, 4, 160);
            }
        }

        /// <summary>En liten sprett (belønning når noe er klart): 0,85 → 1,0 med overslag.</summary>
        public static void Sprett(FrameworkElement element)
        {
            if (!Paa)
            {
                return;
            }
            var skala = new ScaleTransform { ScaleX = 0.85, ScaleY = 0.85 };
            element.RenderTransformOrigin = new Windows.Foundation.Point(0.5, 0.5);
            element.RenderTransform = skala;
            var ease = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.6 };
            var tid = new Duration(TimeSpan.FromMilliseconds(320));
            var x = new DoubleAnimation { From = 0.85, To = 1, Duration = tid, EasingFunction = ease };
            Storyboard.SetTarget(x, skala);
            Storyboard.SetTargetProperty(x, "ScaleX");
            var y = new DoubleAnimation { From = 0.85, To = 1, Duration = tid, EasingFunction = ease };
            Storyboard.SetTarget(y, skala);
            Storyboard.SetTargetProperty(y, "ScaleY");
            var bord = new Storyboard();
            bord.Children.Add(x);
            bord.Children.Add(y);
            bord.Begin();
        }

        /// <summary>Snurrende ring i Brevs blå med en tekst ved siden av – til KI-venting.</summary>
        public static UIElement Venter(string tekst, Brush blaa)
        {
            var rad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
            rad.Children.Add(new ProgressRing { IsActive = true, Width = 26, Height = 26, Foreground = blaa });
            rad.Children.Add(new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, FontSize = 13, VerticalAlignment = VerticalAlignment.Center, MaxWidth = 420 });
            return rad;
        }
    }
}
