using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;

namespace Brev.Win.Services
{
    /// <summary>
    /// Størrelse og plass for vinduene (Tor 16.12.2026: «alle vinduene er alltid veldig små»).
    /// Størrelsene i koden er i vanlige punkter og ganges med skaleringen i Windows (125 %, 150 %, 200 % …) –
    /// før ble de satt i skjermpunkter, så vinduene ble halvparten så store på en skjerm med 200 %.
    /// Endrer Tor størrelsen eller flytter et vindu, huskes det til neste gang (%APPDATA%\Brev\vinduer.json).
    /// </summary>
    public static class Vindusplass
    {
        private static readonly string Fil = Path.Combine(Appmapper.Data, "vinduer.json");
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
                Program.SetForegroundWindow(hwnd);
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
                    Program.SetForegroundWindow(WinRT.Interop.WindowNative.GetWindowHandle(vindu));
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
        /// Setter vinduet til størrelsen og plassen det hadde sist. Første gang: <paramref name="bredde"/> × <paramref name="hoyde"/>
        /// punkter (ganget med skaleringen), aldri større enn skjermen, midt på. Husker endringene fra nå av.
        /// </summary>
        public static void Bruk(Window vindu, string navn, int bredde, int hoyde)
        {
            AppWindow app = vindu.AppWindow;
            DisplayArea skjerm = DisplayArea.GetFromWindowId(app.Id, DisplayAreaFallback.Primary);
            var flate = skjerm.WorkArea;

            int[]? sist = Les(navn);
            if (sist != null && sist.Length == 4 && sist[2] >= 300 && sist[3] >= 250 && SynesPaEnSkjerm(sist))
            {
                app.MoveAndResize(new global::Windows.Graphics.RectInt32(sist[0], sist[1], sist[2], sist[3]));
            }
            else
            {
                double skala = Skala(vindu);
                int b = Math.Min((int)Math.Round(bredde * skala), flate.Width);
                int h = Math.Min((int)Math.Round(hoyde * skala), flate.Height);
                app.MoveAndResize(new global::Windows.Graphics.RectInt32(
                    flate.X + (flate.Width - b) / 2, flate.Y + (flate.Height - h) / 2, b, h));
            }

            app.Changed += (s, e) =>
            {
                if ((e.DidSizeChange || e.DidPositionChange) && s.Presenter is OverlappedPresenter p && p.State == OverlappedPresenterState.Restored)
                {
                    Skriv(navn, new[] { s.Position.X, s.Position.Y, s.Size.Width, s.Size.Height });
                }
            };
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

        private static void Skriv(string navn, int[] rect)
        {
            lock (Laas)
            {
                Les(navn);
                _lagret![navn] = rect;
                _skriveklokke ??= new System.Threading.Timer(_ => SkrivTilDisk(), null, System.Threading.Timeout.Infinite, System.Threading.Timeout.Infinite);
                _skriveklokke.Change(500, System.Threading.Timeout.Infinite);
            }
        }

        private static void SkrivTilDisk()
        {
            lock (Laas)
            {
                try
                {
                    Directory.CreateDirectory(Appmapper.Data);
                    File.WriteAllText(Fil, JsonSerializer.Serialize(_lagret));
                }
                catch
                {
                    // Ikke viktig nok til å stoppe noe
                }
            }
        }
    }
}
