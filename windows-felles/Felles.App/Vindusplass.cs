using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using Felles.Core;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;

namespace Felles.App
{
    /// <summary>
    /// Størrelse og plass for vinduene (Tor 16.12.2026: «alle vinduene er alltid veldig små»).
    /// Størrelsene i koden er i vanlige punkter og ganges med skaleringen i Windows (125 %, 150 %, 200 %) –
    /// før ble de satt i skjermpunkter, så vinduene ble halvparten så store på en skjerm med 200 %.
    /// Endrer Tor størrelsen eller flytter et vindu, huskes det til neste gang (%APPDATA%\&lt;App&gt;\vinduer.json).
    /// </summary>
    public static class Vindusplass
    {
        private static readonly string Fil = Path.Combine(AppOppsett.Felles.Mapper.Data, "vinduer.json");
        private static readonly object Laas = new object();
        private static Dictionary<string, int[]>? _lagret;

        [DllImport("user32.dll")]
        private static extern uint GetDpiForWindow(IntPtr hwnd);

        /// <summary>
        /// Aktiverer vinduet og legger det øverst, foran hovedvinduet (Tor 16.12.2026: «ny e-post åpner i bakgrunnen»).
        /// Activate() alene er ikke nok når et nytt vindu åpnes fra et klikk i et annet vindu.
        /// </summary>
        public static void HentFram(Window vindu)
        {
            vindu.Activate();
            try
            {
                vindu.AppWindow.MoveInZOrderAtTop();
                IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                Oppstart.SetForegroundWindow(hwnd);
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente fram vinduet", feil);
            }
            // Ett øyeblikk etter: hovedvinduet kan ta fokus tilbake når klikket det kom fra, er ferdig
            vindu.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () =>
            {
                try
                {
                    vindu.Activate();
                    Oppstart.SetForegroundWindow(WinRT.Interop.WindowNative.GetWindowHandle(vindu));
                }
                catch
                {
                    // Vinduet kan være lukket alt
                }
            });
        }

        /// <summary>Skaleringen i Windows for vinduet (1,0 = 100 %, 2,0 = 200 %).</summary>
        public static double Skala(Window vindu)
        {
            try
            {
                IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
                uint dpi = GetDpiForWindow(hwnd);
                return dpi > 0 ? dpi / 96.0 : 1.0;
            }
            catch
            {
                return 1.0;
            }
        }

        /// <summary>
        /// Setter vinduet til størrelsen og plassen det hadde sist, også maksimert. Første gang: <paramref name="bredde"/> ×
        /// <paramref name="hoyde"/> punkter (ganget med skaleringen), aldri større enn skjermen, midt på. Husker endringene fra nå av.
        /// Plassen huskes for hvert skjermoppsett (oppløsning og skalering): bytter et spill eller strømming oppløsningen,
        /// krymper Windows vinduene, og da skal ikke den krympede størrelsen erstatte Tors egen (Tor 22.12.2026).
        /// </summary>
        public static void Bruk(Window vindu, string navn, int bredde, int hoyde)
        {
            AppWindow app = vindu.AppWindow;
            IntPtr hwnd = WinRT.Interop.WindowNative.GetWindowHandle(vindu);
            string oppsett = Oppsett();
            int[]? sist = Les(navn + "|" + oppsett) ?? Les(navn);
            if (Gyldig(sist))
            {
                Sett(app, sist!);
            }
            else
            {
                var flate = DisplayArea.GetFromWindowId(app.Id, DisplayAreaFallback.Primary).WorkArea;
                double skala = Skala(vindu);
                int b = Math.Min((int)Math.Round(bredde * skala), flate.Width);
                int h = Math.Min((int)Math.Round(hoyde * skala), flate.Height);
                app.MoveAndResize(new global::Windows.Graphics.RectInt32(
                    flate.X + (flate.Width - b) / 2, flate.Y + (flate.Height - h) / 2, b, h));
            }

            // Maksimeres først når vinduet vises: appen kan starte skjult i kurven
            bool maksimer = Maksimert(sist);
            bool venter = false;
            var ro = vindu.DispatcherQueue.CreateTimer();
            ro.Interval = TimeSpan.FromSeconds(1);
            ro.IsRepeating = false;

            // Skjermoppsettet er endret: ikke lagre det Windows gjør med vinduet nå. Når det har roet seg, får vinduet
            // plassen det hadde sist med dette oppsettet (har det ingen, blir det stående slik Windows satte det).
            void NyttOppsett()
            {
                venter = true;
                ro.Stop();
                ro.Start();
            }

            ro.Tick += (_, _) =>
            {
                try
                {
                    venter = false;
                    string naa = Oppsett();
                    if (naa != oppsett)
                    {
                        Logg.Info("Vinduet «" + navn + "»: skjermen er endret fra " + oppsett + " til " + naa);
                        oppsett = naa;
                    }
                    if (!IsZoomed(hwnd) && !IsIconic(hwnd) && Les(navn + "|" + naa) is int[] plass && Gyldig(plass))
                    {
                        Sett(app, plass);
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Vindusplass etter skjermbytte", feil);
                }
            };

            void Husk()
            {
                if (maksimer || venter || !app.IsVisible || IsIconic(hwnd))
                {
                    return;
                }
                if (Oppsett() != oppsett)
                {
                    NyttOppsett();
                    return;
                }
                if (!IsZoomed(hwnd))
                {
                    Skriv(navn, oppsett, new[] { app.Position.X, app.Position.Y, app.Size.Width, app.Size.Height, 0 });
                    return;
                }
                // Maksimert: behold størrelsen vinduet har når det ikke er maksimert
                int[]? vanlig = Les(navn + "|" + oppsett) ?? Les(navn);
                if (!Gyldig(vanlig))
                {
                    var f = DisplayArea.GetFromWindowId(app.Id, DisplayAreaFallback.Primary).WorkArea;
                    vanlig = new[] { f.X + f.Width / 8, f.Y + f.Height / 8, Math.Max(300, f.Width * 3 / 4), Math.Max(250, f.Height * 3 / 4) };
                }
                Skriv(navn, oppsett, new[] { vanlig![0], vanlig[1], vanlig[2], vanlig[3], 1 });
            }

            // Lagres når vinduet har stått stille litt: skifter skjermen, kommer Windows' egen flytting av vinduet
            // gjerne før appen får vite om skjermen, og den skal ikke huskes
            var husk = vindu.DispatcherQueue.CreateTimer();
            husk.Interval = TimeSpan.FromMilliseconds(700);
            husk.IsRepeating = false;
            void HuskTrygt()
            {
                husk.Stop();
                try
                {
                    Husk();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Huske vindusplassen", feil);
                }
            }
            husk.Tick += (_, _) => HuskTrygt();

            app.Changed += (s, e) =>
            {
                if (maksimer && s.IsVisible)
                {
                    maksimer = false;
                    (s.Presenter as OverlappedPresenter)?.Maximize();
                    return;
                }
                if (e.DidSizeChange || e.DidPositionChange || e.DidPresenterChange)
                {
                    husk.Stop();
                    husk.Start();
                }
            };
            app.Closing += (_, _) =>
            {
                HuskTrygt();
                LagreNaa();
            };

            // Oppløsning eller skalering kan endres uten at akkurat dette vinduet flyttes
            SubclassProc proc = (h, melding, w, l, id, data) =>
            {
                if (melding == WM_DISPLAYCHANGE || melding == WM_DPICHANGED)
                {
                    if (melding == WM_DISPLAYCHANGE || Oppsett() != oppsett)
                    {
                        NyttOppsett();
                    }
                }
                return DefSubclassProc(h, melding, w, l);
            };
            Lyttere[hwnd] = proc;
            SetWindowSubclass(hwnd, proc, (UIntPtr)42, UIntPtr.Zero);
            vindu.Closed += (_, _) =>
            {
                ro.Stop();
                husk.Stop();
                RemoveWindowSubclass(hwnd, proc, (UIntPtr)42);
                Lyttere.Remove(hwnd);
                LagreNaa();
            };
        }

        private static readonly Dictionary<IntPtr, SubclassProc> Lyttere = new Dictionary<IntPtr, SubclassProc>(); // holdes i live
        private const uint WM_DISPLAYCHANGE = 0x007E;
        private const uint WM_DPICHANGED = 0x02E0;

        private delegate IntPtr SubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam, UIntPtr uIdSubclass, UIntPtr dwRefData);

        [DllImport("comctl32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass, UIntPtr dwRefData);

        [DllImport("comctl32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool RemoveWindowSubclass(IntPtr hWnd, SubclassProc pfnSubclass, UIntPtr uIdSubclass);

        [DllImport("comctl32.dll")]
        private static extern IntPtr DefSubclassProc(IntPtr hWnd, uint uMsg, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsZoomed(IntPtr hWnd);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsIconic(IntPtr hWnd);

        [DllImport("shcore.dll")]
        private static extern int GetDpiForMonitor(IntPtr hmonitor, int dpiType, out uint dpiX, out uint dpiY);

        private static bool Gyldig(int[]? r) =>
            r != null && r.Length >= 4 && r[2] >= 300 && r[3] >= 250 && SynesPaEnSkjerm(r);

        private static bool Maksimert(int[]? r) => r != null && r.Length >= 5 && r[4] == 1;

        private static void Sett(AppWindow app, int[] r)
        {
            var flate = new global::Windows.Graphics.RectInt32(r[0], r[1], r[2], r[3]);
            app.MoveAndResize(flate);
            // Havner vinduet på en skjerm med annen skalering, endrer Windows størrelsen under flyttingen: sett den én gang til
            if (app.Size.Width != r[2] || app.Size.Height != r[3])
            {
                app.MoveAndResize(flate);
            }
        }

        /// <summary>Skjermene som er på nå, med oppløsning og skalering («0,0,3840x2160@240»).</summary>
        private static string Oppsett()
        {
            try
            {
                var deler = new List<string>();
                var alle = DisplayArea.FindAll();
                for (int i = 0; i < alle.Count; i++)
                {
                    var f = alle[i].OuterBounds;
                    uint dpi = 0;
                    try
                    {
                        _ = GetDpiForMonitor(Microsoft.UI.Win32Interop.GetMonitorFromDisplayId(alle[i].DisplayId), 0, out dpi, out _);
                    }
                    catch
                    {
                    }
                    deler.Add(f.X + "," + f.Y + "," + f.Width + "x" + f.Height + "@" + dpi);
                }
                deler.Sort(StringComparer.Ordinal);
                return string.Join(";", deler);
            }
            catch
            {
                return "";
            }
        }

        /// <summary>Minst 100 × 100 punkter av vinduet ligger på en skjerm som finnes nå (skjermen kan være koblet fra).</summary>
        private static bool SynesPaEnSkjerm(int[] r)
        {
            try
            {
                // Indeks i stedet for foreach: foreach over FindAll() kan kaste i Windows App SDK
                var alle = DisplayArea.FindAll();
                for (int i = 0; i < alle.Count; i++)
                {
                    var f = alle[i].WorkArea;
                    int x = Math.Max(r[0], f.X), y = Math.Max(r[1], f.Y);
                    int x2 = Math.Min(r[0] + r[2], f.X + f.Width), y2 = Math.Min(r[1] + r[3], f.Y + f.Height);
                    if (x2 - x >= 100 && y2 - y >= 100)
                    {
                        return true;
                    }
                }
            }
            catch
            {
            }
            return false;
        }

        private static int[]? Les(string navn)
        {
            lock (Laas)
            {
                if (_lagret == null)
                {
                    try
                    {
                        _lagret = File.Exists(Fil)
                            ? JsonSerializer.Deserialize<Dictionary<string, int[]>>(File.ReadAllText(Fil)) ?? new Dictionary<string, int[]>()
                            : new Dictionary<string, int[]>();
                    }
                    catch
                    {
                        _lagret = new Dictionary<string, int[]>();
                    }
                }
                return _lagret.TryGetValue(navn, out int[]? r) ? r : null;
            }
        }

        // Skrives til disk et halvt sekund etter siste endring, i bakgrunnen – ikke for hvert varsel mens Tor
        // drar i vinduet (gjennomgang 21.12.2026: kunne gi hakking)
        private static System.Threading.Timer? _skriveklokke;

        /// <summary>Lagres både for skjermoppsettet og som den siste, uansett oppsett (brukes når oppsettet er nytt).</summary>
        private static void Skriv(string navn, string oppsett, int[] rect)
        {
            lock (Laas)
            {
                Les(navn);
                _lagret![navn] = rect;
                _lagret[navn + "|" + oppsett] = rect;
                _ulagret = true;
                _skriveklokke ??= new System.Threading.Timer(_ => SkrivTilDisk(), null, System.Threading.Timeout.Infinite, System.Threading.Timeout.Infinite);
                _skriveklokke.Change(500, System.Threading.Timeout.Infinite);
            }
        }

        private static bool _ulagret;

        /// <summary>Appen eller et vindu lukkes: ikke vent på klokka, ellers blir den siste endringen borte.</summary>
        public static void LagreNaa() => SkrivTilDisk();

        private static void SkrivTilDisk()
        {
            lock (Laas)
            {
                if (!_ulagret)
                {
                    return;
                }
                _ulagret = false;
                try
                {
                    // Atomisk, så plassene ikke er borte hvis PC-en slås av midt i
                    Atomisk.Skriv(Fil, JsonSerializer.Serialize(_lagret));
                }
                catch
                {
                    // Ikke viktig nok til å stoppe noe
                }
            }
        }
    }
}
