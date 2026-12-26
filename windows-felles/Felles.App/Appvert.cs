using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Felles.Core;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;

namespace Felles.App
{
    /// <summary>
    /// Det som i Brev ligger i App.xaml.cs: ufangede feil, hovedvinduet, å hente det fram og å avslutte.
    /// Appen kaller <see cref="Koble"/> i konstruktøren til App og <see cref="AapneVindu"/> i OnLaunched.
    /// </summary>
    public static class Appvert
    {
        private static readonly TimeSpan LengstForAvslutning = TimeSpan.FromSeconds(30);
        private static readonly List<Window> Andre = new List<Window>();
        /// <summary>Det som kom til <see cref="PaaVinduet"/> før vinduet var laget.</summary>
        private static readonly List<(string Sted, Action Gjor)> Venter = new List<(string Sted, Action Gjor)>();
        private static readonly Lazy<ISupabase> Klient = new Lazy<ISupabase>(LagKlient);
        private static Hovedvindu? _vindu;
        private static bool _avslutter;

        /// <summary>Innloggingen og alle kall til serveren. Én for hele appen.</summary>
        public static ISupabase Supabase => Klient.Value;

        public static Window? Vindu => _vindu;

        /// <summary>Vindushåndtaket til hovedvinduet (til filvelgere). IntPtr.Zero før vinduet finnes.</summary>
        public static IntPtr Vindushandtak => _vindu == null ? IntPtr.Zero : WinRT.Interop.WindowNative.GetWindowHandle(_vindu);

        /// <summary>
        /// Vinduet ble hentet fram eller fikk fokus igjen. Bruk den til å hente nytt og til <see cref="Sanntid.Vekk"/>.
        /// Kommer på vindustråden, også ved hvert klikk tilbake i vinduet: hent høyst så ofte som det trengs.
        /// </summary>
        public static event EventHandler? VinduetVises;

        /// <summary>
        /// Appen ble startet en gang til mens den alt kjørte. Verdien er kommandolinja den nye oppstarten fikk. Den kan komme
        /// fra en nettside (egen adressetype), så sjekk innholdet strengt. Kommer på vindustråden.
        /// </summary>
        public static event Action<string>? StartetIgjen;

        internal static void MeldStartetIgjen(string kommandolinje) =>
            PaaVinduet("Startet igjen", () => StartetIgjen?.Invoke(kommandolinje));

        /// <summary>Et varsel fra Windows med appens ikon. Trykk på det henter fram vinduet. Bare fra vindustråden.</summary>
        public static void Varsle(string tittel, string tekst) => Systemkurv.Varsle(tittel, tekst);

        /// <summary>Kalles i konstruktøren til App, rett etter InitializeComponent.</summary>
        public static void Koble(Application app)
        {
            app.RequestedTheme = ApplicationTheme.Dark; // som Brev: alltid mørkt, også menyer og hjelpetekster

            app.UnhandledException += (_, e) =>
            {
                // Hele feilen i loggen og Supabase, og et banner – ingen boks. Appen fortsetter.
                Exception feil = e.Exception ?? new Exception(e.Message);
                Logg.Uventet("Uventet feil", feil);
                e.Handled = true;
                string navn = AppOppsett.Felles.Navn;
                Feilbanner.Vis(navn, Feilbanner.Kode(feil), navn + " fikk en feil den ikke ventet: " + Feiltekst.Norsk(feil)
                    + " Appen kan brukes videre.", null, feil);
            };
            TaskScheduler.UnobservedTaskException += (_, e) =>
            {
                // Feil i bakgrunnen som ingen ventet på, har ikke stoppet noe Tor holder på med: ikke i banneret
                Logg.Uventet("Uobservert feil i bakgrunnen", e.Exception);
                Meld("Bakgrunnen", e.Exception.GetBaseException().Message, e.Exception);
                e.SetObserved();
            };
            AppDomain.CurrentDomain.UnhandledException += (_, e) =>
            {
                if (e.ExceptionObject is Exception feil)
                {
                    Logg.Uventet("Appen stoppet", feil);
                    Meld("Appen stoppet", feil.Message, feil);
                }
            };
            // Feil som ikke kom fram sist
            _ = Feillogg.SendLagredeAsync();
        }

        /// <summary>Åpner hovedvinduet med siden i. Kalles i OnLaunched.</summary>
        public static void AapneVindu(Func<UIElement> lagSide)
        {
            try
            {
                // Her, ikke i Koble: ressursene kan ikke endres før WinUI er ferdig startet (0x8000FFFF)
                Tema.Bruk(Application.Current, AppOppsett.Felles.Aksent);
                var vindu = new Hovedvindu(lagSide);
                (string Sted, Action Gjor)[] venter;
                lock (Venter)
                {
                    _vindu = vindu;
                    venter = Venter.ToArray();
                    Venter.Clear();
                }
                foreach (var (sted, gjor) in venter)
                {
                    PaaVinduet(sted, gjor);
                }
                // Startet på nytt etter en oppdatering mens appen lå i kurven: bli liggende der
                bool iKurven = Environment.GetCommandLineArgs().Contains(UpdateService.IKurvenArgument);
                if (!iKurven || !Systemkurv.KanSkjule)
                {
                    vindu.Activate();
                }
            }
            catch (Exception feil)
            {
                // Uten vindu finnes det ikke noe banner. Feilen skrives ned og sendes, og appen stopper.
                Logg.Uventet("Hovedvinduet kunne ikke åpnes", feil);
                Meld("Oppstart", "Hovedvinduet kunne ikke åpnes: " + feil.Message, feil);
                try { Feillogg.SendLagredeAsync().Wait(TimeSpan.FromSeconds(4)); }
                catch { /* sendes neste gang */ }
                throw;
            }
        }

        /// <summary>
        /// Gjør et ekstra vindu (innstillinger, detaljer) klart: ikon, tittellinje, størrelse som huskes under <paramref name="navn"/>,
        /// og foran hovedvinduet. Så lenge det står åpent, oppgraderer ikke appen seg selv i kurven.
        /// </summary>
        public static void VisVindu(Window vindu, string navn, int bredde, int hoyde)
        {
            if (!Andre.Contains(vindu))
            {
                Andre.Add(vindu);
                vindu.Closed += (_, _) => Andre.Remove(vindu);
                Pynt(vindu);
                Vindusplass.Bruk(vindu, navn, bredde, hoyde);
            }
            Vindusplass.HentFram(vindu);
        }

        /// <summary>
        /// Gjør noe på vindustråden, fra hvilken som helst tråd. Bruk denne i stedet for DispatcherQueue.TryEnqueue: en feil som
        /// slipper ut av TryEnqueue, stopper hele appen uten banner (sett i prøveappen). Her havner den i feilbanneret.
        /// Er vinduet ikke laget ennå, gjøres det når det er klart.
        /// </summary>
        public static void PaaVinduet(string sted, Action gjor)
        {
            lock (Venter)
            {
                // Et trykk på et varsel kan starte appen, og kommer da før vinduet er klart
                if (_vindu == null && !_avslutter)
                {
                    Venter.Add((sted, gjor));
                    return;
                }
            }
            if (_vindu?.DispatcherQueue.TryEnqueue(() => Vern(sted, gjor)) != true)
            {
                Logg.Info(sted + ": vinduet finnes ikke.");
            }
        }

        /// <summary>Kjører noe med en gang, og viser feilen i banneret hvis det går galt. Bruk den i klokker (Tick).</summary>
        public static void Vern(string sted, Action gjor)
        {
            try
            {
                gjor();
            }
            catch (Exception feil)
            {
                Feilbanner.Vis(sted, feil);
            }
        }

        /// <summary>Appen ligger skjult i kurven, ingen andre vinduer er åpne, og ingenting er på vei. Bare fra vindustråden.</summary>
        internal static bool LiggerIKurven =>
            _vindu != null && !_vindu.AppWindow.IsVisible && Andre.Count == 0 && !_avslutter && AppOppsett.Felles.ErOpptatt?.Invoke() != true;

        /// <summary>Henter fram hovedvinduet, også fra kurven. Kan kalles fra alle tråder.</summary>
        public static void HentFram()
        {
            Hovedvindu? vindu = _vindu;
            vindu?.DispatcherQueue.TryEnqueue(() =>
            {
                try
                {
                    IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                    if (!vindu.AppWindow.IsVisible)
                    {
                        vindu.AppWindow.Show();
                    }
                    if (Oppstart.IsIconic(hwnd))
                    {
                        Oppstart.ShowWindow(hwnd, Oppstart.SW_RESTORE);
                    }
                    Oppstart.SetForegroundWindow(hwnd);
                    vindu.Activate();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Hente fram vinduet", feil);
                }
            });
        }

        /// <summary>Avslutter helt, etter at <see cref="AppOppsett.ForAvslutning"/> er ferdig. Kan kalles fra alle tråder.</summary>
        public static void Avslutt()
        {
            Systemkurv.Avslutter = true;
            Hovedvindu? vindu = _vindu;
            if (vindu == null)
            {
                Application.Current?.Exit();
                return;
            }
            vindu.DispatcherQueue.TryEnqueue(async () =>
            {
                if (_avslutter)
                {
                    return;
                }
                _avslutter = true;
                try
                {
                    if (AppOppsett.Felles.ForAvslutning is Func<Task> gjorFerdig)
                    {
                        await gjorFerdig().WaitAsync(LengstForAvslutning);
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Gjøre ferdig før avslutning", feil);
                }
                try
                {
                    vindu.Close();
                    // Andre vinduer som står åpne, holder appen i live
                    if (!vindu.DispatcherQueue.TryEnqueue(DispatcherQueuePriority.Low, () => Application.Current?.Exit()))
                    {
                        Application.Current?.Exit();
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lukke hovedvinduet", feil);
                    Application.Current?.Exit();
                }
            });
        }

        internal static void MeldVist() => VinduetVises?.Invoke(null, EventArgs.Empty);

        /// <summary>Ikon og lyse vindusknapper på mørk tittellinje.</summary>
        internal static void Pynt(Window vindu)
        {
            try
            {
                if (File.Exists(AppOppsett.Felles.Ikonfil))
                {
                    vindu.AppWindow.SetIcon(AppOppsett.Felles.Ikonfil);
                }
                AppWindowTitleBar linje = vindu.AppWindow.TitleBar;
                linje.ButtonBackgroundColor = Colors.Transparent;
                linje.ButtonInactiveBackgroundColor = Colors.Transparent;
                linje.ButtonForegroundColor = Colors.White;
                linje.ButtonInactiveForegroundColor = Colors.Gray;
            }
            catch (Exception feil)
            {
                // Utseendet på vinduet er ikke verdt å stoppe for
                Logg.Feil("Oppsett av vinduet", feil);
            }
        }

        private static ISupabase LagKlient()
        {
            AppOppsett oppsett = AppOppsett.Felles;
            ISupabase klient = oppsett.LagSupabase?.Invoke()
                ?? new SupabaseKlient(new WindowsHemmeligheter(oppsett.Id, Logg.Info), logg: Logg.Info);
            // Feil fra før innloggingen kan ha ventet
            klient.InnloggingEndret += (_, _) => _ = Feillogg.SendLagredeAsync();
            return klient;
        }

        private static void Meld(string sted, string melding, Exception feil) =>
            Feillogg.Send(sted, melding, new Dictionary<string, string> { ["kode"] = Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
    }
}
