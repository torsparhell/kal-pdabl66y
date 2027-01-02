using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Brev.Win.Services;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;
using Velopack;

namespace Brev.Win
{
    /// <summary>
    /// Appens inngang. Rekkefølgen er viktig:
    ///  1. Velopack (installasjon, oppdatering ved oppstart) – før noe annet.
    ///  2. Bare én utgave av Brev om gangen: starter du Brev på nytt, kommer vinduet som alt er åpent fram.
    ///  3. WinUI.
    /// </summary>
    public static class Program
    {
        private const string InstansNokkel = "no.sparhell.brev.windows";
        private const string MutexNavn = "Local\\no.sparhell.brev.windows.kjorer";

        // Holdes i live så lenge appen kjører, så neste oppstart ser at Brev alt er åpen.
        private static Mutex? _kjorer;

        [STAThread]
        private static int Main(string[] args)
        {
            bool altApen = StartVelopack();
            // Lastet ned, men ikke lagt inn: legg den inn nå, før noe vises, og start på nytt
            if (!altApen && Felles.App.Startoppdatering.LeggInn(UpdateService.Kilde,
                    System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "oppdatering-provd.txt"),
                    args, Logg.Info, Logg.Feil))
            {
                return 0;
            }

            WinRT.ComWrappersSupport.InitializeComWrappers();

            // Visningen av e-post (WebView2) skal ikke legge bufferen sin i programmappa – den byttes ut ved
            // hver oppdatering. %LOCALAPPDATA%\Brev\visning er Brevs egen mappe og ryddes ved avinstallering.
            try
            {
                Environment.SetEnvironmentVariable("WEBVIEW2_USER_DATA_FOLDER", Brev.Win.Services.Appmapper.Buffer);
            }
            catch
            {
                // Da bruker WebView2 standardmappa.
            }

            if (SendVidereTilApenUtgave())
            {
                return 0;
            }

            Application.Start(p =>
            {
                var kontekst = new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread());
                SynchronizationContext.SetSynchronizationContext(kontekst);
                _ = new App();
            });
            return 0;
        }

        /// <summary>
        /// Velopack må kjøre aller først. Den tar seg av installasjon og avinstallasjon. En ferdig nedlastet
        /// oppdatering legges ikke inn her av Velopack (det ga et synlig vindu), men stille av
        /// <see cref="Felles.App.Startoppdatering"/>. Sann når Brev alt er åpen.
        /// </summary>
        private static bool StartVelopack()
        {
            // Er Brev alt åpen, skal en ny oppstart ikke legge inn oppdateringen (det ville lukket
            // vinduet som er åpent). Da venter oppdateringen til knappen brukes eller Brev lukkes.
            bool altApen = false;
            try
            {
                if (Mutex.TryOpenExisting(MutexNavn, out Mutex? finnes))
                {
                    altApen = true;
                    finnes.Dispose();
                }
            }
            catch
            {
                // Får vi ikke sjekket, gjør vi som vanlig.
            }

            try
            {
                // Aldri Velopacks egen innlegging ved oppstart (Tor 16.12.2026): den viste et vindu med lyd og hvit
                // fremdriftslinje. Alt som legges inn, legges inn stille.
                VelopackApp.Build()
                    .SetAutoApplyOnStartup(false)
                    .Run();
            }
            catch (Exception feil)
            {
                Logg.Feil("Velopack ved oppstart", feil);
            }

            if (!altApen)
            {
                try
                {
                    _kjorer = new Mutex(false, MutexNavn);
                }
                catch
                {
                    // Ikke avgjørende.
                }
            }
            return altApen;
        }

        /// <summary>Sann når en annen utgave av Brev alt er åpen. Da er den hentet fram, og denne avslutter.</summary>
        private static bool SendVidereTilApenUtgave()
        {
            try
            {
                AppActivationArguments aktivering = AppInstance.GetCurrent().GetActivatedEventArgs();
                AppInstance hoved = AppInstance.FindOrRegisterForKey(InstansNokkel);
                if (hoved.IsCurrent)
                {
                    hoved.Activated += (_, _) => App.HentFramVinduet();
                    return false;
                }

                SendVidere(aktivering, hoved);
                return true;
            }
            catch (Exception feil)
            {
                // Heller to vinduer enn ingen.
                Logg.Feil("Sjekk av om Brev alt er åpen", feil);
                return false;
            }
        }

        // Omdirigeringen gjøres på en annen tråd, og vi venter uten å blokkere STA-tråden
        // (oppskriften fra Microsoft for Windows App SDK).
        private static void SendVidere(AppActivationArguments aktivering, AppInstance hoved)
        {
            IntPtr ferdig = CreateEvent(IntPtr.Zero, true, false, null);
            Task.Run(() =>
            {
                try
                {
                    hoved.RedirectActivationToAsync(aktivering).AsTask().Wait();
                }
                catch
                {
                    // Vinduet hentes uansett fram under.
                }
                finally
                {
                    SetEvent(ferdig);
                }
            });

            const uint CWMO_DEFAULT = 0;
            const uint TiSekunder = 10000;
            _ = CoWaitForMultipleObjects(CWMO_DEFAULT, TiSekunder, 1, new[] { ferdig }, out _);

            try
            {
                using Process prosess = Process.GetProcessById((int)hoved.ProcessId);
                IntPtr vindu = prosess.MainWindowHandle;
                if (vindu != IntPtr.Zero)
                {
                    if (IsIconic(vindu))
                    {
                        ShowWindow(vindu, SW_RESTORE);
                    }
                    SetForegroundWindow(vindu);
                }
            }
            catch
            {
                // Den åpne utgaven henter seg fram selv også (App.HentFramVinduet).
            }
        }

        internal const int SW_RESTORE = 9;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr CreateEvent(IntPtr lpEventAttributes, bool bManualReset, bool bInitialState, string? lpName);

        [DllImport("kernel32.dll")]
        private static extern bool SetEvent(IntPtr hEvent);

        [DllImport("ole32.dll")]
        private static extern uint CoWaitForMultipleObjects(uint dwFlags, uint dwMilliseconds, uint nHandles, IntPtr[] pHandles, out uint dwIndex);

        [DllImport("user32.dll")]
        internal static extern bool SetForegroundWindow(IntPtr hWnd);

        [DllImport("user32.dll")]
        internal static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

        [DllImport("user32.dll")]
        internal static extern bool IsIconic(IntPtr hWnd);
    }
}
