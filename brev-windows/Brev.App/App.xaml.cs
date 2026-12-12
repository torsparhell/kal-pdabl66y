using System;
using Brev.Win.Services;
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
            UnhandledException += (_, e) => Logg.Feil("Uventet feil", e.Exception);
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
