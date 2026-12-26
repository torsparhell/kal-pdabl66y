using System.IO;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml.Automation;
using Budsjett.Win.Sider;

namespace Budsjett.Win.Prove
{
    /// <summary>
    /// «--bilde &lt;side|alle&gt; &lt;fil|mappe&gt; [1100x800]» åpner siden, tar bilde av vinduet og avslutter. «--selvtest &lt;fil&gt;» prøver
    /// skrivefeltene, talen, angre og navigasjonen uten mus og tastatur. Vinduet vises utenfor skjermen og tar aldri fokus.
    /// </summary>
    internal static class Bilder
    {
        private static bool _startet;

        private static readonly (string Navn, Func<Hovedside, Task> Gjor)[] Sider =
        {
            ("budsjett", h => Task.CompletedTask),
            ("budsjett-bunn", async h => { await Vent(200); h.Oeverst.Rull.ChangeView(null, 420, null, true); }),
            ("budsjett-framtid", h => h.Lager.ByttManed(2)),
            ("kategori", h => Vis(() => h.AapneKategori("k-mat"))),
            ("kategori-boble", async h => { h.AapneKategori("k-mat"); await Vent(700); await h.TaleAsync("flytt 200 fra kafé til dagligvarer"); }),
            ("kategori-flytt", h => Vis(() => h.Aapne(new KategoriSkjerm(h, "k-mat", "flytt")))),
            ("kategori-mal", h => Vis(() => h.Aapne(new KategoriSkjerm(h, "k-ferie", "mal")))),
            ("kategori-buffer", h => Vis(() => h.AapneKategori("k-buffer"))),
            ("undergrupper", h => Vis(() => h.Aapne(new UndergrupperSkjerm(h)))),
            ("tale-valg", h => h.TaleAsync("legg til 200 på k")),
            ("tale-ukjent", h => h.TaleAsync("lag middag til meg")),
            ("gjennomgang", h => h.GaaTilAsync("gjennomgang")),
            ("transaksjoner", h => h.GaaTilAsync("alle")),
            ("konto", h => h.GaaTilAsync("konto:c-regning")),
            ("transaksjon-ny", h => Vis(h.NyTransaksjon)),
            ("transaksjon-delt", async h => { await h.GaaTilAsync("alle"); await Vent(600); h.AapneTransaksjon(Delt(h)); }),
            ("inntekter", h => Vis(h.AapneInntekter)),
            ("framover", h => Vis(h.AapneFramover)),
            ("prognose", h => Vis(() => h.Aapne(new PrognoseSkjerm(h, new DateOnly(2027, 3, 1))))),
            ("plan", async h => { await h.GaaTilAsync("plan"); await Pek(h, 11); }),
            ("plan-fem", async h => { await h.GaaTilAsync("plan"); (h.Oeverst as PlanSkjerm)?.VisFemStorste(true); await Pek(h, 13); }),
            ("plan-netto", async h => { await h.GaaTilAsync("plan"); (h.Oeverst as PlanSkjerm)?.VisFemStorste(false); (h.Oeverst as PlanSkjerm)?.VisNettoformue(); }),
            ("plan-bunn", async h => { await h.GaaTilAsync("plan"); await Vent(500); h.Oeverst.Rull.ChangeView(null, 1000, null, true); }),
            ("nedbetaling", h => Vis(() => h.Aapne(new NedbetalingSkjerm(h, new Gjeld("c-lan", "Billån", "lan", 6.95m, -8640000))))),
            ("inntekt-mot-utgift", async h => { h.Aapne(new InntektMotUtgiftSkjerm(h)); await Pek(h, 14); }),
            ("pengealder", h => Vis(() => h.Aapne(new PengealderSkjerm(h)))),
            ("langtidsmal", h => Vis(() => h.Aapne(new LangtidsmalSkjerm(h, new PlanSide(h.Lager).NyttMal())))),
            ("innstillinger-banker", h => Vis(() => h.AapneInnstillinger("banker"))),
            ("innstillinger-kontoer", h => Vis(() => h.AapneInnstillinger("kontoer"))),
            ("innstillinger-skjulte", h => Vis(() => h.AapneInnstillinger("skjulte"))),
            ("innstillinger-kategorier", h => Vis(() => h.AapneInnstillinger("kategorier"))),
            ("innstillinger-regler", h => Vis(() => h.AapneInnstillinger("regler"))),
            ("innstillinger-planlagte", h => Vis(() => h.AapneInnstillinger("planlagte"))),
            ("innstillinger-innlogging", h => Vis(() => h.AapneInnstillinger("innlogging"))),
            ("innstillinger-stemme", h => Vis(() => h.AapneInnstillinger("stemme"))),
            ("planlagt", h => Vis(() => h.Aapne(new PlanlagtSkjerm(h, null)))),
            ("koble-bank", h => Vis(() => h.Aapne(new KobleBankSkjerm(h, null)))),
            ("koble-bank-venter", h => Vis(() => h.Aapne(new KobleBankSkjerm(h, "Prøvebanken")))),
            ("ny-konto", h => Vis(() => h.Aapne(new NyKontoSkjerm(h)))),
            ("om", h => Vis(() => h.Aapne(new OmSkjerm(h)))),
            ("budsjett-henter", h => { Falsk.Port = _port!.Task; _ = h.Lager.ByttManed(-14); return Task.CompletedTask; }),
            ("budsjett-ikke-hentet", h => { Falsk.UtenNett = true; return h.Lager.ByttManed(-16); }),
            ("kategori-henter", async h => { h.AapneKategori("k-mat"); await Vent(700); Falsk.Port = _port!.Task; _ = h.Lager.ByttManed(6); }),
            ("transaksjoner-ikke-sendt", async h =>
            {
                await h.GaaTilAsync("alle");
                await Vent(600);
                Falsk.UtenNett = true;
                await new TransaksjonsSkjema(h.Lager, null) { BelopTekst = "49", Mottaker = "Kiosken", Valg = "k-kafe" }.LeggTilAsync();
            }),
            ("utlogget", h => Vis(Falsk.Utlop)),
            ("feil", async h => { Falsk.UtenNett = true; await h.Lager.LastAsync(); await h.Lager.SynkAsync(); }),
        };

        private static TaskCompletionSource _port = new TaskCompletionSource();

        /// <summary>Alt virker som vanlig igjen, og det som ventet, blir sendt.</summary>
        private static async Task NullstillAsync(Hovedside h)
        {
            Falsk.Port = null;
            _port.TrySetResult();
            _port = new TaskCompletionSource();
            bool uten = Falsk.UtenNett;
            Falsk.UtenNett = false;
            if (!h.Lager.Innlogget)
            {
                await h.Lager.LoggInnAsync("kari@example.com", "prove");
            }
            if (uten)
            {
                await h.Lager.LastAsync();
            }
            h.Lager.LukkFeil();
        }

        private static FalskSupabase Falsk => (FalskSupabase)Appvert.Supabase;

        private static Task Vis(Action a)
        {
            a();
            return Task.CompletedTask;
        }

        internal static Task Vent(int ms) => Task.Delay(ms);

        private static async Task Pek(Hovedside h, int nr)
        {
            await Vent(700);
            Ui.Finn<Graf>(h.Oeverst)?.Pek(nr);
        }

        private static TransaksjonsSkjema Delt(Hovedside h)
        {
            var s = new TransaksjonsSkjema(h.Lager, null) { BelopTekst = "640", Mottaker = "Varehuset", Delt = true };
            s.Deler[0].Kategori = "k-diverse";
            s.Deler[0].BelopTekst = "390";
            return s;
        }

        /// <summary>Kalles når prøvevinduet er lastet.</summary>
        public static async void Start(Hovedside h)
        {
            if (_startet)
            {
                return;
            }
            _startet = true;
            string[] a = Environment.GetCommandLineArgs();
            int bilde = Array.IndexOf(a, "--bilde"), test = Array.IndexOf(a, "--selvtest");
            if (bilde < 0 && test < 0)
            {
                return;
            }
            int kode = 0;
            try
            {
                await StilTilAsync(a.FirstOrDefault(x => System.Text.RegularExpressions.Regex.IsMatch(x, @"^\d+x\d+$")) ?? "1100x800");
                if (test >= 0)
                {
                    await File.WriteAllTextAsync(a[test + 1], await Selvtest.KjorAsync(h));
                }
                else if (a[bilde + 1] == "alle")
                {
                    Directory.CreateDirectory(a[bilde + 2]);
                    foreach ((string navn, Func<Hovedside, Task> gjor) in Sider)
                    {
                        await NullstillAsync(h);
                        await h.GaaTilAsync("budsjett");
                        await h.Lager.GaTilDenneManed();
                        h.Boble.Skjul();
                        await gjor(h);
                        await LagreAsync(Path.Combine(a[bilde + 2], navn + ".jpg"));
                    }
                }
                else
                {
                    if (Sider.FirstOrDefault(s => s.Navn == a[bilde + 1]).Gjor is Func<Hovedside, Task> gjor)
                    {
                        await gjor(h);
                    }
                    await LagreAsync(a[bilde + 2]);
                }
            }
            catch (Exception e)
            {
                kode = 1;
                await File.WriteAllTextAsync(Path.Combine(AppContext.BaseDirectory, "prove-feil.txt"), e.ToString());
            }
            Environment.ExitCode = kode;
            Appvert.Avslutt();
        }

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
        private static extern nint HentStil(nint vindu, int nr);

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
        private static extern nint SettStil(nint vindu, int nr, nint verdi);

        [System.Runtime.InteropServices.DllImport("user32.dll")]
        private static extern nint GetForegroundWindow();

        /// <summary>
        /// Vinduet ligger utenfor skjermen. Lukker Tor et annet vindu imens, kunne Windows ellers gjort dette til det aktive,
        /// og tastetrykkene hans ville havnet her.
        /// </summary>
        private static void AldriAktivt()
        {
            const int UtvidetStil = -20, AldriAktiver = 0x08000000;
            nint v = WinRT.Interop.WindowNative.GetWindowHandle(Appvert.Vindu);
            SettStil(v, UtvidetStil, HentStil(v, UtvidetStil) | AldriAktiver);
            Appvert.Vindu!.Activated += (_, _) =>
            {
                if (GetForegroundWindow() == v)
                {
                    Logg.Info("Prøvevinduet ble det aktive vinduet");
                }
            };
        }

        private static async Task StilTilAsync(string mal)
        {
            AppWindow v = Appvert.Vindu!.AppWindow;
            string[] m = mal.Split('x');
            v.IsShownInSwitchers = false;
            AldriAktivt();
            v.Move(new Windows.Graphics.PointInt32(-12000, -12000));
            v.Show(false);
            for (int n = 0; n < 50 && Appvert.Vindu.Content?.XamlRoot == null; n++)
            {
                await Vent(100);
            }
            double skala = Appvert.Vindu.Content!.XamlRoot.RasterizationScale;
            v.ResizeClient(new Windows.Graphics.SizeInt32((int)(int.Parse(m[0]) * skala), (int)(int.Parse(m[1]) * skala)));
            await Vent(1500);
        }

        private static async Task LagreAsync(string fil)
        {
            await Vent(1100);
            if (await Skjermfangst.TaAsync(Appvert.Vindu!) is not Skjermfangst.Bilde b)
            {
                throw new InvalidOperationException("Fikk ikke tatt bilde til " + fil);
            }
            await File.WriteAllBytesAsync(fil, b.Jpeg);
        }
    }
}
