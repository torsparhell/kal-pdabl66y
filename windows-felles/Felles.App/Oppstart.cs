using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;
using Velopack;

namespace Felles.App
{
    /// <summary>
    /// Appens inngang. Rekkefølgen er viktig:
    ///  1. Velopack (installasjon og avinstallasjon) – før noe annet.
    ///  2. Bare én utgave av appen om gangen: startes den på nytt, kommer vinduet som alt er åpent fram.
    ///  3. WinUI.
    /// Main i appen må ha [STAThread] og ikke gjøre noe annet før den kaller <see cref="Kjor"/>.
    /// </summary>
    public static class Oppstart
    {
        private static string Instans => "no.sparhell." + AppOppsett.Felles.Id.ToLowerInvariant() + ".windows";

        private static string MutexNavn => "Local\\" + Instans + ".kjorer";

        // Holdes i live så lenge appen kjører, så neste oppstart ser at den alt er åpen.
        private static Mutex? _kjorer;

        /// <summary>Starter appen, eller henter fram den som alt kjører. Kommer tilbake når appen er avsluttet.</summary>
        public static int Kjor(AppOppsett oppsett, string[] args, Func<Application> lagApp)
        {
            AppOppsett.Felles = oppsett;
            bool altApen = StartVelopack(args);
            // Lastet ned, men ikke lagt inn: legg den inn nå, før noe vises, og start på nytt
            if (!altApen && Startoppdatering.LeggInn(UpdateService.Kilde, Path.Combine(oppsett.Mapper.Lokalt, "oppdatering-provd.txt"),
                    args, Logg.Info, Logg.Feil))
            {
                return 0;
            }

            WinRT.ComWrappersSupport.InitializeComWrappers();

            // WebView2 (om appen bruker den) skal ikke legge bufferen sin i programmappa – den byttes ut ved hver oppdatering
            try
            {
                Environment.SetEnvironmentVariable("WEBVIEW2_USER_DATA_FOLDER", Path.Combine(oppsett.Mapper.Lokalt, "visning"));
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
                _ = lagApp();
            });
            return 0;
        }

        /// <summary>
        /// Velopack må kjøre aller først. Den tar seg av installasjon og avinstallasjon. Dens egen innlegging ved oppstart
        /// er av (den viste et vindu); <see cref="Startoppdatering"/> gjør det stille. Sann når appen alt er åpen.
        /// </summary>
        private static bool StartVelopack(string[] args)
        {
            // Er appen alt åpen, skal en ny oppstart ikke legge inn oppdateringen (det ville lukket
            // vinduet som er åpent). Da venter oppdateringen til knappen brukes eller appen lukkes.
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
                    .SetArgs(args)
                    .SetAutoApplyOnStartup(false)
                    .OnBeforeUninstallFastCallback(_ => AppOppsett.Felles.VedAvinstallering?.Invoke())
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

        /// <summary>Sann når en annen utgave av appen alt er åpen. Da er den hentet fram, og denne avslutter.</summary>
        private static bool SendVidereTilApenUtgave()
        {
            try
            {
                AppActivationArguments aktivering = AppInstance.GetCurrent().GetActivatedEventArgs();
                AppInstance hoved = AppInstance.FindOrRegisterForKey(Instans);
                if (hoved.IsCurrent)
                {
                    hoved.Activated += (_, e) =>
                    {
                        Appvert.HentFram();
                        // Argumentene den nye oppstarten fikk, for eksempel en adresse appen er registrert for
                        Appvert.MeldStartetIgjen((e.Data as Windows.ApplicationModel.Activation.ILaunchActivatedEventArgs)?.Arguments ?? "");
                    };
                    return false;
                }

                SendVidere(aktivering, hoved);
                return true;
            }
            catch (Exception feil)
            {
                // Heller to vinduer enn ingen.
                Logg.Feil("Sjekk av om appen alt er åpen", feil);
                return false;
            }
        }

        // Omdirigeringen gjøres på en annen tråd, og vi venter uten å blokkere STA-tråden
        // (oppskriften fra Microsoft for Windows App SDK).
        private static void SendVidere(AppActivationArguments aktivering, AppInstance hoved)
        {
            // Windows lar bare programmet Tor nettopp startet, ta fram et vindu. Den retten gis videre til utgaven som er åpen,
            // ellers kan et vindu som ligger skjult i kurven, bare blinke på oppgavelinja.
            _ = AllowSetForegroundWindow(hoved.ProcessId);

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
            // Håndtaket lukkes ikke: svarte ikke den andre i tide, kan tråden over fortsatt bruke det, og prosessen avslutter nå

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
                // Den åpne utgaven henter seg fram selv også (Appvert.HentFram).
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
        private static extern bool AllowSetForegroundWindow(uint dwProcessId);

        [DllImport("user32.dll")]
        internal static extern bool SetForegroundWindow(IntPtr hWnd);

        [DllImport("user32.dll")]
        internal static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

        [DllImport("user32.dll")]
        internal static extern bool IsIconic(IntPtr hWnd);
    }
}
