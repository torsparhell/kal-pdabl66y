using System.IO;
using System.Net.NetworkInformation;
using Microsoft.UI.Dispatching;

namespace Budsjett.Win
{
    /// <summary>Husker hvilke varsler om banksamtykke som er vist.</summary>
    public sealed class Varselminne
    {
        public List<string> Vist { get; set; } = new List<string>();
    }

    /// <summary>
    /// Binder motoren til Windows: lager <see cref="Lager"/>, og sier fra til den når vinduet kommer fram, nettet er tilbake,
    /// banken sender Tor tilbake og appen avslutter.
    /// </summary>
    internal static class Vert
    {
        private static readonly CancellationTokenSource Slutt = new CancellationTokenSource();
        private static DispatcherQueueTimer? _varselklokke;
        private static Hovedside? _side;
        private static Lager? _lager;

        /// <summary>Oppdiktede data og ingen kall på nettet.</summary>
        public static bool Prove { get; set; }

        /// <summary>Bankkoblingen som venter på BankID i nettleseren.</summary>
        public static KobleBank? Venter { get; set; }

        public static void Aapne() => Appvert.AapneVindu(LagSide);

        private static UIElement LagSide()
        {
            Appmapper mapper = AppOppsett.Felles.Mapper;
            string mappe = mapper.Data;
            if (Prove)
            {
                // Hver prøve starter likt. Mappa er prøvens egen
                mappe = Path.Combine(mapper.Data, "prove-" + Environment.ProcessId);
            }
            Directory.CreateDirectory(mappe);
            var innstillinger = new Innstillingsfil<Innstillinger>(Path.Combine(mappe, "innstillinger.json"), Logg.Info);
            ISupabase supabase = Appvert.Supabase;
            // Tallene ligger på PC-en: budsjettkallene går dit, innloggingen og resten til Supabase som før
            PcKlient? pc = Prove ? null : new PcKlient(new Innstillingsfil<PcValg>(Path.Combine(mappe, "pc.json"), Logg.Info),
                vern: new Dpapi(), oktfil: Path.Combine(mappe, "pc.okt"));
            var lager = new Lager(pc == null ? supabase : new PcSupabase(supabase, pc), mappe, innstillinger, new Dpapi(), Prove ? new Win.Prove.Proveklokke() : null);
            if (pc != null)
            {
                PcSupabase.Koble(lager, pc);
            }
            _lager = lager;
            var side = new Hovedside(lager, pc);
            _side = side;
            // Endringer fra iPhone og Mac legges ikke inn mens han står i et felt eller har et skjema han ikke har lagret
            lager.Opptatt = () => side.XamlRoot != null
                && (Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(side.XamlRoot) is Microsoft.UI.Xaml.Controls.TextBox or Microsoft.UI.Xaml.Controls.PasswordBox
                    || side.Oeverst.HarKladd);

            Appvert.VinduetVises += (_, _) => lager.Kjor(FramkomstAsync);
            if (Prove)
            {
                Slutt.Token.Register(() => { try { Directory.Delete(mappe, true); } catch { /* ryddes ikke */ } });
                side.DispatcherQueue.TryEnqueue(() => Win.Prove.Bilder.Start(side));
            }
            else
            {
                Protokoll.Registrer();
                Appvert.StartetIgjen += linje =>
                {
                    if (Protokoll.ErRetur(linje) && Venter is KobleBank k)
                    {
                        lager.Kjor(k.ReturAsync);
                    }
                };
                NetworkChange.NetworkAvailabilityChanged += (_, e) =>
                {
                    if (e.IsAvailable)
                    {
                        Appvert.PaaVinduet("Nettet er tilbake", () => lager.Kjor(lager.NettetErTilbakeAsync));
                    }
                };
                var live = new BudsjettLive(((SupabaseKlient)supabase).TilgangEllerNullAsync);
                lager.Kjor(() => lager.FolgMedAsync(() => Appvert.Vindu?.AppWindow.IsVisible == true, live, Slutt.Token));
                StartVarsler(lager, Path.Combine(mappe, "varsler.json"));
            }
            lager.Kjor(side.StartAsync);
            return side;
        }

        private static async Task FramkomstAsync()
        {
            if (Venter is KobleBank k)
            {
                // Reserven når nettleseren ikke får åpne appen
                await k.VinduFikkFokusAsync();
            }
            if (_side is { Pc: { IBruk: true } pc } side)
            {
                // Låst: ingenting å hente før Tor har skannet
                await side.SporPcAsync();
                if (!pc.Apen)
                {
                    return;
                }
            }
            if (_lager is Lager l)
            {
                await l.FramkomstAsync();
            }
        }

        // ---- Varsler om banksamtykke ----

        private static void StartVarsler(Lager lager, string fil)
        {
            var minne = new Innstillingsfil<Varselminne>(fil, Logg.Info);
            _varselklokke = DispatcherQueue.GetForCurrentThread().CreateTimer();
            _varselklokke.Interval = TimeSpan.FromMinutes(5);
            _varselklokke.Tick += (_, _) => Appvert.Vern("Varsel om banksamtykke", () =>
            {
                if (lager.Oversikt is not Oversikt o)
                {
                    return;
                }
                // Var PC-en av klokka 10, kommer varselet når den er på igjen samme døgn
                foreach (Samtykkevarsel v in Samtykkevarsler.Lag(o.Koblinger, lager.Naa.AddDays(-1)).Where(v => v.Tid <= lager.Naa))
                {
                    string nokkel = v.Id + "|" + v.Tid.ToString("yyyy-MM-dd");
                    if (minne.Verdi.Vist.Contains(nokkel))
                    {
                        continue;
                    }
                    Appvert.Varsle(v.Tittel, v.Tekst);
                    minne.Verdi.Vist.Add(nokkel);
                    minne.Verdi.Vist.RemoveRange(0, Math.Max(0, minne.Verdi.Vist.Count - 60));
                    minne.Lagre();
                }
            });
            _varselklokke.Start();
        }

        // ---- Avslutning ----

        /// <summary>Noe er på vei til serveren, eller Tor er midt i et skjema: ikke oppgrader nå.</summary>
        public static bool ErOpptatt() => _lager is Lager l && (l.Ko.Count > 0 || l.Sender || l.Synker || l.Fordeler || l.AngreTilbud != null || Venter != null || _side?.HarKladd == true);

        private static readonly TimeSpan LengstForSending = TimeSpan.FromSeconds(4);

        /// <summary>
        /// Legger det som er skrevet i åpne felt og skjemaer, og det som venter på svar, i køen på disken, og gir det så noen
        /// sekunder til å bli sendt.
        /// </summary>
        public static async Task ForAvslutningAsync()
        {
            // Først på disken: da er ingenting borte om serveren er treg eller Windows ikke venter
            LagreNaa();
            if (_lager is Lager l)
            {
                await l.SendFerdigAsync(LengstForSending);
            }
            LagreNaa();
            Slutt.Cancel();
        }

        /// <summary>Legger det som er skrevet, i køen på disken. Det sendes neste gang appen starter.</summary>
        public static void LagreNaa() => _lager?.Avslutt();
    }
}
