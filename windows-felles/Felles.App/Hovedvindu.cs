using System;
using Felles.Core;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Felles.App
{
    /// <summary>
    /// Hovedvinduet, som MainWindow i Brev: tittellinja i toppfargen (så den henger sammen med <see cref="MagasinTopp"/>),
    /// feilbanneret under, og siden til appen nederst. X skjuler vinduet i systemkurven.
    /// Lages med <see cref="Appvert.AapneVindu"/>.
    /// </summary>
    public sealed partial class Hovedvindu : Window
    {
        internal Hovedvindu(Func<UIElement> lagSide)
        {
            AppOppsett oppsett = AppOppsett.Felles;
            Title = oppsett.Navn;
            SystemBackdrop = new MicaBackdrop();

            var tittellinje = new Grid { Background = new SolidColorBrush(oppsett.Toppfarge) };
            tittellinje.Children.Add(new TextBlock
            {
                Text = oppsett.Navn,
                Margin = new Thickness(16, 8, 0, 0),
                HorizontalAlignment = HorizontalAlignment.Left,
                VerticalAlignment = VerticalAlignment.Top,
                FontSize = 12,
                IsHitTestVisible = false,
                Foreground = new SolidColorBrush(oppsett.Topptekst),
            });

            var rot = new Grid { RequestedTheme = ElementTheme.Dark, Background = new SolidColorBrush(ColorHelper.FromArgb(255, 0x1A, 0x1A, 0x1B)) };
            rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(32) });
            rot.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            rot.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            var banner = new Feilbanner();
            Grid.SetRow(banner, 1);
            rot.Children.Add(tittellinje);
            rot.Children.Add(banner);
            Content = rot;

            ExtendsContentIntoTitleBar = true;
            SetTitleBar(tittellinje);
            Appvert.Pynt(this);
            Vindusplass.Bruk(this, "hoved", oppsett.Bredde, oppsett.Hoyde);

            // Før siden lages, så feil fra oppstarten havner i banneret, og siden kan vise riktig versjon
            Feilbanner.Koble(banner);
            UpdateService.Felles.Start(DispatcherQueue);

            try
            {
                UIElement side = lagSide();
                Grid.SetRow((FrameworkElement)side, 2);
                rot.Children.Add(side);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Hovedsiden", Feilbanner.Kode(feil),
                    "Hovedsiden kunne ikke åpnes: " + Feiltekst.Norsk(feil) + " Kopier feilteksten og send den til Claude.", null, feil);
            }

            Activated += (_, e) =>
            {
                if (e.WindowActivationState != WindowActivationState.Deactivated)
                {
                    UpdateService.Felles.VinduetBleAktivt();
                    Appvert.MeldVist();
                }
            };
            AppWindow.Closing += (vindu, e) =>
            {
                // Uten ikon i kurven må X avslutte, ellers kommer Tor ikke tilbake til vinduet
                if (Systemkurv.Avslutter)
                {
                    return;
                }
                e.Cancel = true;
                if (Systemkurv.KanSkjule)
                {
                    vindu.Hide();
                    // Ligger en ny versjon klar, legges den inn nå og appen starter igjen i kurven.
                    UpdateService.Felles.OppgraderHvisIKurven();
                }
                else
                {
                    Appvert.Avslutt();
                }
            };
            Systemkurv.Start(WinRT.Interop.WindowNative.GetWindowHandle(this), Appvert.HentFram, Appvert.Avslutt);

            Closed += (_, _) =>
            {
                Systemkurv.Stopp();
                UpdateService.Felles.AppenLukkes();
            };
        }
    }
}
