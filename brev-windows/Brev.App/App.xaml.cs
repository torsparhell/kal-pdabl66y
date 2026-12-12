using System;
using System.Threading.Tasks;
using Brev.Win.Services;
using Brev.Win.Views;
using Microsoft.UI.Xaml;

namespace Brev.Win
{
    /// <summary>Appen. Lager hovedvinduet; alt annet ligger i vinduet, sidene og tjenestene.</summary>
    public partial class App : Application
    {
        private static MainWindow? _vindu;

        public App()
        {
            InitializeComponent();
            UnhandledException += UventetFeil;
            TaskScheduler.UnobservedTaskException += (_, e) =>
            {
                Logg.Uventet("Uobservert feil i bakgrunnen", e.Exception);
                e.SetObserved();
            };
        }

        /// <summary>Vindushåndtaket til hovedvinduet (til filvelgere o.l.). IntPtr.Zero før vinduet finnes.</summary>
        public static IntPtr Vindushandtak =>
            _vindu == null ? IntPtr.Zero : WinRT.Interop.WindowNative.GetWindowHandle(_vindu);

        /// <summary>
        /// En feil ingen fanget: skrives i loggen med hele teksten, og vises i den ene tillatte boksen med
        /// «Kopier feilteksten», så den kan sendes til Claude. Brev fortsetter.
        /// </summary>
        private void UventetFeil(object sender, Microsoft.UI.Xaml.UnhandledExceptionEventArgs e)
        {
            Logg.Uventet("Uventet feil", e.Exception);
            e.Handled = true;
            MainWindow? vindu = _vindu;
            if (vindu?.Content is FrameworkElement innhold)
            {
                Exception feil = e.Exception;
                vindu.DispatcherQueue.TryEnqueue(() => _ = Feilvisning.VisAsync(innhold.XamlRoot, feil));
            }
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args)
        {
            _vindu = new MainWindow();
            _vindu.Activate();
        }

        /// <summary>
        /// Brev ble startet en gang til: hent fram vinduet som alt er åpent.
        /// Kan kalles fra en hvilken som helst tråd.
        /// </summary>
        public static void HentFramVinduet()
        {
            MainWindow? vindu = _vindu;
            if (vindu == null)
            {
                return;
            }

            vindu.DispatcherQueue.TryEnqueue(() =>
            {
                try
                {
                    IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                    if (Program.IsIconic(hwnd))
                    {
                        Program.ShowWindow(hwnd, Program.SW_RESTORE);
                    }
                    Program.SetForegroundWindow(hwnd);
                    vindu.Activate();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Hente fram vinduet", feil);
                }
            });
        }
    }
}
