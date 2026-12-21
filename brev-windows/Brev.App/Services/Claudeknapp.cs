using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Views;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;

namespace Brev.Win.Services
{
    /// <summary>
    /// Claude-knappen (Tor 16.12.2026, skisse godkjent): Tor snakker OM appen – feil, ønsker, design, integrasjoner,
    /// felles kode, synk. Brev tar bilde av vinduet, lytter (samme mikrofon og innstillinger som stemmeknappen),
    /// noterer hvor musa er mens han snakker og hva som ligger under den når han sier «her»/«dette», og lar Claude
    /// gjøre det om til en oppgave. Den lagres i app_tilbakemelding og bygges først når Tor sier
    /// «bygg tilbakemeldingene» i en chat. Ingenting bygges eller sendes av seg selv.
    /// </summary>
    public static class Claudeknapp
    {
        public const string App = "brev";
        public const string Plattform = "windows";

        private static readonly Regex PekeOrd = new Regex(@"^(her|dette|denne|der|disse|den)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        private static CancellationTokenSource? _lytter;

        /// <summary>Sendes når køen kan ha endret seg (lagret eller tatt ut).</summary>
        public static event EventHandler? Endret;

        internal static void MeldEndret() => Endret?.Invoke(null, EventArgs.Empty);

        /// <summary>Lytter Claude-knappen nå? Trykk igjen = avbryt.</summary>
        public static bool Lytter => _lytter != null;

        /// <summary>
        /// Starter fra <paramref name="kilde"/> (vinduet Tor ser på). <paramref name="status"/> får korte tekster
        /// («Lytter · pek og snakk», «Tolker») og null når den er ferdig.
        /// </summary>
        public static async Task StartAsync(Window kilde, string skjerm, Action<string?> status)
        {
            if (_lytter != null)
            {
                _lytter.Cancel();
                return;
            }
            if (!Kontohenting.ErInnlogget)
            {
                // Samme innlogging som «Logg inn og hent kontoene» nederst til venstre – åpnes med en gang,
                // så Tor slipper å lete (gjennomgang 21.12.2026)
                status("Logg inn først, så kan Claude ta imot");
                Views.InnstillingerVindu.Vis(Views.InnstillingerDel.Kontoer);
                return;
            }

            using var avbryt = new CancellationTokenSource();
            _lytter = avbryt;
            var spor = new List<(TimeSpan Tid, int X, int Y)>();
            DispatcherQueueTimer? klokke = null;
            try
            {
                // Bildet tas først – før noe annet åpner seg over det Tor ser på
                Skjermfangst.Bilde? bilde = await Skjermfangst.TaAsync(kilde);
                (int X, int Y)? musNaa = Skjermfangst.Mus(kilde);
                string elementer = musNaa.HasValue ? Skjermfangst.Under(kilde, musNaa.Value.X, musNaa.Value.Y) : "";

                if (!Stemme.ModellFinnes)
                {
                    status("Laster ned norsk tale (ca. 0,5 GB)");
                    await Stemme.LastNedModellAsync(p => kilde.DispatcherQueue.TryEnqueue(() => status("Laster ned norsk tale: " + p + " %")), avbryt.Token);
                }

                // Musesporet: hvor musa er, ti ganger i sekundet, mens Tor snakker
                DateTime start = DateTime.UtcNow;
                klokke = kilde.DispatcherQueue.CreateTimer();
                klokke.Interval = TimeSpan.FromMilliseconds(100);
                klokke.Tick += (_, _) =>
                {
                    (int X, int Y)? m = Skjermfangst.Mus(kilde);
                    if (m.HasValue)
                    {
                        spor.Add((DateTime.UtcNow - start, m.Value.X, m.Value.Y));
                    }
                };
                klokke.Start();

                status("Lytter · pek og snakk");
                // Lengre pause enn stemmeknappen: Tor tenker seg om mens han forklarer
                byte[] lyd = await Stemme.TaOppAsync(avbryt.Token, null, TimeSpan.FromSeconds(3));
                klokke.Stop();
                if (lyd.Length == 0)
                {
                    status("Hørte ingenting");
                    return;
                }

                status("Tolker");
                List<(TimeSpan Start, TimeSpan Slutt, string Tekst)> deler = await Stemme.GjenkjennDelerAsync(lyd, avbryt.Token);
                string tale = string.Join(" ", deler.Select(d => d.Tekst)).Trim();
                if (tale.Length == 0)
                {
                    status("Fikk ikke tak i hva du sa");
                    return;
                }

                // Lyden starter da opptaket startet; musesporet startet litt før – juster
                TimeSpan forskyvning = Stemme.OpptakStart - start;
                List<Pek> pek = FinnPek(deler, spor, forskyvning, kilde, bilde);

                var inn = new System.Text.Json.Nodes.JsonObject
                {
                    ["app"] = App,
                    ["plattform"] = Plattform,
                    ["skjerm"] = skjerm,
                    ["tale"] = tale,
                    ["elementer"] = elementer,
                    ["pek"] = PekJson(pek),
                };
                Kontosynk.AppTolkning tolkning = await Kontohenting.Synk.AppTolkAsync(inn, avbryt.Token);
                status(null);
                ClaudeVindu.Vis(new ClaudeUtkast(bilde, tale, tolkning.Type, tolkning.Tittel, tolkning.Tekst, skjerm, elementer, pek));
            }
            catch (OperationCanceledException)
            {
                status(null);
            }
            catch (Exception feil)
            {
                status(null);
                Feilbanner.Vis("Claude", Feilbanner.Kode(feil), "Claude-knappen feilet: " + Feiltekst.Norsk(feil), () => StartAsync(kilde, skjerm, status), feil);
            }
            finally
            {
                klokke?.Stop();
                _lytter = null;
            }
        }

        /// <summary>Et sted Tor pekte på: ordet han sa, punktet i bildet og knappen/feltet som lå der.</summary>
        public sealed record Pek(string Ord, int X, int Y, string Element);

        private static List<Pek> FinnPek(List<(TimeSpan Start, TimeSpan Slutt, string Tekst)> deler, List<(TimeSpan Tid, int X, int Y)> spor,
            TimeSpan forskyvning, Window kilde, Skjermfangst.Bilde? bilde)
        {
            var pek = new List<Pek>();
            if (spor.Count == 0)
            {
                return pek;
            }
            foreach ((TimeSpan s, TimeSpan e, string tekst) in deler)
            {
                string[] ord = tekst.Split(' ', StringSplitOptions.RemoveEmptyEntries);
                for (int i = 0; i < ord.Length; i++)
                {
                    string rent = ord[i].Trim('.', ',', '!', '?', '«', '»', '"', ':', ';');
                    if (!PekeOrd.IsMatch(rent))
                    {
                        continue;
                    }
                    // Whisper gir tid per del, ikke per ord: anslå ordet ut fra plassen i delen
                    TimeSpan naar = s + TimeSpan.FromTicks((long)((e - s).Ticks * ((i + 0.5) / ord.Length))) + forskyvning;
                    (TimeSpan _, int x, int y) = spor.OrderBy(p => Math.Abs((p.Tid - naar).Ticks)).First();
                    double skala = bilde?.Skala ?? 1;
                    pek.Add(new Pek(rent.ToLowerInvariant(), (int)(x * skala), (int)(y * skala), Skjermfangst.Under(kilde, x, y)));
                    if (pek.Count >= 12)
                    {
                        return pek;
                    }
                }
            }
            return pek;
        }

        internal static System.Text.Json.Nodes.JsonArray PekJson(IEnumerable<Pek> pek) =>
            new System.Text.Json.Nodes.JsonArray(pek.Select(p => (System.Text.Json.Nodes.JsonNode?)new System.Text.Json.Nodes.JsonObject
            {
                ["ord"] = p.Ord,
                ["x"] = p.X,
                ["y"] = p.Y,
                ["element"] = p.Element,
            }).ToArray());
    }

    /// <summary>Det Claude-vinduet viser før Tor trykker Lagre.</summary>
    public sealed record ClaudeUtkast(Skjermfangst.Bilde? Bilde, string Tale, string Type, string Tittel, string Tekst,
        string Skjerm, string Elementer, List<Claudeknapp.Pek> Pek);
}
