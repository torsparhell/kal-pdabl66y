using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Brev.Win.Services;
using Brev.Win.Views;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;

namespace Brev.Win
{
    /// <summary>Appen. Lager hovedvinduet; alt annet ligger i vinduet, sidene og tjenestene.</summary>
    public partial class App : Application
    {
        private static MainWindow? _vindu;

        /// <summary>Hovedvinduet (Claude-knappen tar bilde av det).</summary>
        public static Window? Hovedvindu => _vindu;

        public App()
        {
            InitializeComponent();
            UnhandledException += UventetFeil;
            TaskScheduler.UnobservedTaskException += (_, e) =>
            {
                // Feil i bakgrunnen som ingen ventet på: i loggen og Supabase, men ikke i banneret –
                // de har ikke stoppet noe Tor holder på med.
                Logg.Uventet("Uobservert feil i bakgrunnen", e.Exception);
                Feillogg.Send("Bakgrunnen", e.Exception.GetBaseException().Message,
                    new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(e.Exception), ["feil"] = e.Exception.ToString() });
                e.SetObserved();
            };
            AppDomain.CurrentDomain.UnhandledException += (_, e) =>
            {
                // Brev stopper (feil i en annen tråd): skriv det ned, så det sendes neste gang Brev starter
                if (e.ExceptionObject is Exception feil)
                {
                    Logg.Uventet("Brev stoppet", feil);
                    Feillogg.Send("Brev stoppet", feil.Message,
                        new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
                }
            };
            // Feil som ikke kom fram sist (uten nett o.l.)
            _ = Feillogg.SendLagredeAsync();
        }

        /// <summary>Vindushåndtaket til hovedvinduet (til filvelgere o.l.). IntPtr.Zero før vinduet finnes.</summary>
        public static IntPtr Vindushandtak =>
            _vindu == null ? IntPtr.Zero : WinRT.Interop.WindowNative.GetWindowHandle(_vindu);

        /// <summary>
        /// En feil ingen fanget: hele feilen med stakk i loggen og Supabase, og et banner øverst i vinduet
        /// («Brev», typen feil og meldingen) med «Kopier feilteksten» – ingen boks (Tor 13.12.2026). Brev fortsetter.
        /// </summary>
        private void UventetFeil(object sender, Microsoft.UI.Xaml.UnhandledExceptionEventArgs e)
        {
            Exception feil = e.Exception ?? new Exception(e.Message);
            Logg.Uventet("Uventet feil", feil);
            e.Handled = true;
            Feilbanner.Vis("Brev", Feilbanner.Kode(feil),
                "Brev fikk en feil den ikke ventet: " + Feiltekst.Norsk(feil) + " Brev kan brukes videre. Kopier feilteksten og send den til Claude.",
                null, feil);
        }

        protected override void OnLaunched(LaunchActivatedEventArgs args)
        {
            try
            {
                Tema.Start(); // Ikke i konstruktøren: ressursene i App.xaml er ikke klare før nå, og Brev stopper
                MainWindow vindu = new MainWindow();
                _vindu = vindu;
                // Startet på nytt etter en oppdatering mens Brev lå skjult i systemkurven: bli liggende der.
                if (Array.IndexOf(Environment.GetCommandLineArgs(), UpdateService.IKurvenArgument) < 0)
                {
                    vindu.Activate();
                }
                else
                {
                    // Hovedsiden starter Utboks når den vises (Loaded), og det skjer ikke før vinduet hentes fram.
                    // Det som ligger i Utboks, skal ut likevel. Start gjør ingenting andre gang.
                    vindu.DispatcherQueue.TryEnqueue(DispatcherQueuePriority.Low, () =>
                    {
                        try
                        {
                            Utsending.Start(vindu.DispatcherQueue);
                        }
                        catch (Exception feil)
                        {
                            Logg.Feil("Starte Utboks i systemkurven", feil);
                        }
                    });
                }
            }
            catch (Exception feil)
            {
                // Uten vindu finnes det ikke noe banner. Feilen skrives ned og sendes (vent litt på sendingen),
                // og Brev stopper – en boks med bare «OK» hjelper ikke Tor.
                Logg.Uventet("Hovedvinduet kunne ikke åpnes", feil);
                Feillogg.Send("Oppstart", "Hovedvinduet kunne ikke åpnes: " + feil.Message,
                    new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
                try
                {
                    Feillogg.SendLagredeAsync().Wait(TimeSpan.FromSeconds(4));
                }
                catch
                {
                    // Sendes neste gang
                }
                throw;
            }
        }

        /// <summary>Avslutter Brev helt. Brukes av oppgraderingsknappen og «Avslutt Brev» i systemkurven.</summary>
        public static void LukkHovedvinduet()
        {
            // X skjuler bare Brev i systemkurven; her skal Brev avslutte helt.
            Systemkurv.Avslutter = true;
            MainWindow? vindu = _vindu;
            if (vindu == null)
            {
                Current?.Exit();
                return;
            }
            vindu.DispatcherQueue.TryEnqueue(async () =>
            {
                try
                {
                    // E-post med «Sender · Angre» eller midt i sendingen: send ferdig før Brev avslutter
                    // (gjennomgang 21.12.2026 – den ble liggende til neste oppstart uten beskjed)
                    if (Utsending.HarArbeid)
                    {
                        await Utsending.FullforForAvslutningAsync(TimeSpan.FromSeconds(30));
                    }
                    // Arkivering, sletting og merking som er på vei til serveren, gjøres ferdig – ellers lå e-posten der igjen
                    DateTime stopp = DateTime.UtcNow + TimeSpan.FromSeconds(10);
                    while (Epost.Tjeneste.EndringerPaaVei > 0 && DateTime.UtcNow < stopp)
                    {
                        await Task.Delay(100);
                    }
                    vindu.Close();
                    // Står skrivevinduer eller lesevinduer åpne, holder de Brev i live – avslutt helt
                    // (kladdene er alt lagret av seg selv), så oppdateringen kan legges inn
                    vindu.DispatcherQueue.TryEnqueue(DispatcherQueuePriority.Low, () => Current?.Exit());
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lukke hovedvinduet for oppgradering", feil);
                    Current?.Exit();
                }
            });
        }

        /// <summary>
        /// Hent fram hovedvinduet: Brev startet en gang til, eller ikonet i systemkurven ble klikket.
        /// Vinduet kan være skjult (X legger Brev i kurven). Kan kalles fra en hvilken som helst tråd.
        /// </summary>
        /// <summary>
        /// Sann når Tor åpenbart ikke jobber i Brev: hovedvinduet er skjult i systemkurven, og ingen andre
        /// Brev-vinduer (skrive, lese, Claude, Innstillinger) står åpne, og ingen e-post er på vei ut.
        /// Bare fra vindustråden.
        /// </summary>
        public static bool LiggerIKurven =>
            _vindu != null && !_vindu.AppWindow.IsVisible
            && !Skrivevindu.NoeApent && !Lesevindu.NoeApent && !PdfVindu.NoeApent && !ClaudeVindu.ErApent && !InnstillingerVindu.ErApent
            && !Utsending.HarArbeid;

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
                    if (!vindu.AppWindow.IsVisible)
                    {
                        vindu.AppWindow.Show();
                    }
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
