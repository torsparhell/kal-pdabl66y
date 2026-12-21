using System;
using System.Threading.Tasks;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;

namespace Brev.Win.Views
{
    /// <summary>
    /// En rad som kan sveipes for å arkivere, som på Mac og iPhone: to fingre på styreflaten (vannrett rulling)
    /// eller en finger på berøringsskjerm. Mens raden flyttes, vises grønn bakgrunn med «Arkiver» bak.
    ///
    /// Bruk i XAML med to barn: først bakgrunnen (det som vises bak), så selve raden.
    /// Når raden er dratt langt nok, glir den ut og <see cref="ArkiverBestilt"/> sendes med raden (DataContext).
    /// Sveip er bare en snarvei – Arkiver har alltid synlig knapp i leseren og i høyreklikkmenyen.
    /// </summary>
    public sealed class SveipFlate : Grid
    {
        /// <summary>Hvor langt (i piksler) raden må dras før den arkiveres.</summary>
        private const double Terskel = 120;

        private readonly TranslateTransform _flytt = new TranslateTransform();

        // Raden er gjennomsiktig (så valgt rad og musepeker vises som vanlig i lista), men må dekke den grønne
        // bakgrunnen mens den flyttes. Samme grå som lista (#202021).
        private readonly SolidColorBrush _dekke = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x20, 0x20, 0x21));
        private readonly SolidColorBrush _gjennomsiktig = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
        private double _avstand;
        private bool _ferdig;
        private DispatcherTimerLite? _slipp;

        /// <summary>En rad er sveipet langt nok. Sendes én gang per sveip.</summary>
        public static event EventHandler<EpostRad>? ArkiverBestilt;

        public SveipFlate()
        {
            Loaded += (_, _) => KobleTil();
            // Lista gjenbruker radene: en rad som gled ut, må tilbake på plass når den viser en annen e-post.
            DataContextChanged += (_, _) => Nullstill();
            // Styreflaten sender vannrett rulling som hjul-hendelser. Ta med dem også når lista har brukt dem.
            AddHandler(PointerWheelChangedEvent, new PointerEventHandler(Hjul), true);
            try
            {
                // «System» beholder loddrett rulling av lista med fingeren.
                ManipulationMode = ManipulationModes.System | ManipulationModes.TranslateX | ManipulationModes.TranslateRailsX;
            }
            catch (Exception feil)
            {
                // Godtas ikke kombinasjonen, er sveip med finger av – rulling er viktigere.
                Logg.Feil("Sveip med finger", feil);
                ManipulationMode = ManipulationModes.System;
            }
            ManipulationDelta += Dra;
            ManipulationCompleted += DraFerdig;
        }

        private UIElement? Forgrunn => Children.Count > 1 ? Children[1] : null;

        private UIElement? Bakgrunn => Children.Count > 1 ? Children[0] : null;

        private void KobleTil()
        {
            UIElement? forgrunn = Forgrunn;
            if (forgrunn != null)
            {
                forgrunn.RenderTransform = _flytt;
            }
            Nullstill();
        }

        private void Hjul(object sender, PointerRoutedEventArgs e)
        {
            try
            {
                PointerPointProperties p = e.GetCurrentPoint(this).Properties;
                if (!p.IsHorizontalMouseWheel || _ferdig)
                {
                    return;
                }
                // To fingre mot venstre gir negativ verdi; raden følger fingrene.
                Flytt(_avstand - p.MouseWheelDelta / 2.0);
                e.Handled = true;

                // Når fingrene slipper, kommer det ingen flere hendelser: vent litt, så avgjør.
                _slipp ??= new DispatcherTimerLite(this, TimeSpan.FromMilliseconds(180), Avgjor);
                _slipp.Start();
            }
            catch (Exception feil)
            {
                Logg.Feil("Sveip med styreflate", feil);
            }
        }

        private void Dra(object sender, ManipulationDeltaRoutedEventArgs e)
        {
            // Bare berøring: musa skal ikke kunne dra rader til arkivet ved et uhell
            if (_ferdig || e.PointerDeviceType != PointerDeviceType.Touch)
            {
                return;
            }
            Flytt(_avstand + e.Delta.Translation.X);
            e.Handled = true;
        }

        private void DraFerdig(object sender, ManipulationCompletedRoutedEventArgs e)
        {
            if (e.PointerDeviceType == PointerDeviceType.Touch)
            {
                Avgjor();
            }
        }

        private void Flytt(double avstand)
        {
            // Bare mot venstre – samme retning som «Arkiver» på Mac
            _avstand = Math.Max(Math.Min(avstand, 0), -ActualWidth);
            _flytt.X = _avstand;
            UIElement? bak = Bakgrunn;
            if (bak != null)
            {
                bak.Opacity = Math.Min(1, Math.Abs(_avstand) / 40.0);
            }
            Dekk(_avstand != 0);
        }

        private void Dekk(bool dekk)
        {
            if (Forgrunn is Panel forgrunn)
            {
                forgrunn.Background = dekk ? _dekke : _gjennomsiktig;
            }
        }

        private void Avgjor()
        {
            if (_ferdig)
            {
                return;
            }
            if (-_avstand >= Terskel && DataContext is EpostRad rad)
            {
                _ferdig = true;
                ArkiverBestilt?.Invoke(this, rad);
            }
            else
            {
                Animer(0, 150, Nullstill);
            }
        }

        /// <summary>Lar raden gli ut mot venstre (ca. 0,25 s). Brukes også av knappene, så det ser likt ut.</summary>
        public Task GliUtAsync()
        {
            var ferdig = new TaskCompletionSource<bool>();
            _ferdig = true;
            UIElement? bak = Bakgrunn;
            if (bak != null)
            {
                bak.Opacity = 1;
            }
            Dekk(true);
            Animer(-Math.Max(ActualWidth, 200), 250, () => ferdig.TrySetResult(true));
            return ferdig.Task;
        }

        /// <summary>Raden er gjenbrukt for en annen e-post, eller arkiveringen ble angret: tilbake på plass.</summary>
        public void Nullstill()
        {
            _ferdig = false;
            _avstand = 0;
            _flytt.X = 0;
            UIElement? bak = Bakgrunn;
            if (bak != null)
            {
                bak.Opacity = 0;
            }
            Dekk(false);
        }

        private static readonly Windows.UI.ViewManagement.UISettings _innstillinger = new();

        private void Animer(double til, int millisekunder, Action ferdig)
        {
            if (!_innstillinger.AnimationsEnabled)
            {
                _flytt.X = til;
                _avstand = til;
                ferdig();
                return;
            }
            var animasjon = new DoubleAnimation
            {
                To = til,
                Duration = new Duration(TimeSpan.FromMilliseconds(millisekunder)),
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
                EnableDependentAnimation = false,
            };
            Storyboard.SetTarget(animasjon, _flytt);
            Storyboard.SetTargetProperty(animasjon, "X");
            var bok = new Storyboard();
            bok.Children.Add(animasjon);
            bok.Completed += (_, _) =>
            {
                bok.Stop();
                _flytt.X = til;
                _avstand = til;
                ferdig();
            };
            bok.Begin();
        }
    }

    /// <summary>En enkel engangsklokke på vindustråden som kan startes på nytt (brukes for å se når sveipet slutter).</summary>
    internal sealed class DispatcherTimerLite
    {
        private readonly Microsoft.UI.Dispatching.DispatcherQueueTimer _klokke;

        public DispatcherTimerLite(FrameworkElement eier, TimeSpan etter, Action handling)
        {
            _klokke = eier.DispatcherQueue.CreateTimer();
            _klokke.Interval = etter;
            _klokke.IsRepeating = false;
            _klokke.Tick += (_, _) => handling();
        }

        public void Start()
        {
            _klokke.Stop();
            _klokke.Start();
        }
    }
}
