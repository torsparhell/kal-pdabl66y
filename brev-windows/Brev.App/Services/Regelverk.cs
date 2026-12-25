using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Reglene i Brev for Windows (Tor 16.12.2026): de samme som på iPhone og Mac, lagret på serveren
    /// (brev_push_oppsett.regler). Serveren kjører selv reglene som ser på avsender, emne og mottaker hvert minutt.
    /// Regler som trenger teksten i e-posten eller vedleggene, kjøres her når innboksen hentes – som på iPhone.
    /// Hver endring henter lista fra serveren først og endrer bare den ene regelen, så en endring fra iPhone
    /// ikke blir skrevet over.
    /// </summary>
    public static class Regelverk
    {
        private static readonly SemaphoreSlim Laas = new SemaphoreSlim(1, 1);
        private static readonly HashSet<string> Behandlet = new HashSet<string>();

        // ---- Hva reglene alt har tatt (huskes også når Brev startes på nytt) ----

        /// <summary>Så mange av de siste huskes.</summary>
        private const int MaksHusket = 5000;
        private static readonly string Huskefil = System.IO.Path.Combine(Appmapper.Data, "regler-behandlet.json");
        private static List<string>? _husket;

        /// <summary>
        /// Regelen og e-posten, kjent igjen på Message-ID: legger du en e-post tilbake i innboksen, får den ny plass (UID)
        /// på serveren, men er den samme – og regelen skal ikke ta den en gang til (25.12.2026).
        /// </summary>
        private static string Huskenokkel(Guid konto, string? messageId, string regelId) =>
            string.IsNullOrWhiteSpace(messageId) ? "" : konto.ToString("N") + "|" + messageId.Trim() + "|" + regelId;

        private static bool ErHusket(string nokkel)
        {
            lock (Behandlet)
            {
                return nokkel.Length > 0 && LesHusket().Contains(nokkel);
            }
        }

        private static void Husk(IEnumerable<string> nokler)
        {
            lock (Behandlet)
            {
                List<string> liste = LesHusket();
                List<string> nye = nokler.Where(n => n.Length > 0 && !liste.Contains(n)).Distinct().ToList();
                if (nye.Count == 0)
                {
                    return;
                }
                liste.AddRange(nye);
                if (liste.Count > MaksHusket)
                {
                    liste.RemoveRange(0, liste.Count - MaksHusket);
                }
                try
                {
                    System.IO.Directory.CreateDirectory(Appmapper.Data);
                    System.IO.File.WriteAllText(Huskefil + ".ny", System.Text.Json.JsonSerializer.Serialize(liste));
                    System.IO.File.Move(Huskefil + ".ny", Huskefil, true);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Huske hva reglene har tatt", feil);
                }
            }
        }

        private static List<string> LesHusket()
        {
            if (_husket == null)
            {
                _husket = new List<string>();
                try
                {
                    if (System.IO.File.Exists(Huskefil))
                    {
                        _husket = System.Text.Json.JsonSerializer.Deserialize<List<string>>(System.IO.File.ReadAllText(Huskefil)) ?? _husket;
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lese hva reglene har tatt", feil);
                }
            }
            return _husket;
        }
        private static List<Regel> _regler = new List<Regel>();

        /// <summary>Lista er hentet eller endret. Kan komme fra en hvilken som helst tråd.</summary>
        public static event EventHandler? Endret;

        /// <summary>Reglene sist de ble hentet (kopier – endringer går via <see cref="EndreAsync"/>).</summary>
        public static IReadOnlyList<Regel> Regler
        {
            get { lock (Behandlet) return _regler.Select(Kopi).ToList(); }
        }

        /// <summary>Lista er hentet minst én gang.</summary>
        public static bool Hentet { get; private set; }

        public static Regel Kopi(Regel r) => new Regel((System.Text.Json.Nodes.JsonObject)r.Raw.DeepClone());

        private static DateTimeOffset _sistHentet = DateTimeOffset.MinValue;

        /// <summary>Henter reglene hvis det er mer enn et kvarter siden sist (brukes av hentingen i hovedvinduet).</summary>
        public static Task HentHvisGammelAsync() =>
            DateTimeOffset.UtcNow - _sistHentet < TimeSpan.FromMinutes(15) ? Task.CompletedTask : HentAsync();

        /// <summary>Henter reglene fra serveren. Gir null når det gikk, ellers en norsk tekst.</summary>
        public static async Task<string?> HentAsync()
        {
            if (!Kontohenting.ErInnlogget)
            {
                return null;
            }
            _sistHentet = DateTimeOffset.UtcNow;
            try
            {
                List<Regel> nye = await Kontohenting.Synk.HentReglerAsync();
                lock (Behandlet)
                {
                    _regler = nye;
                }
                Hentet = true;
                Endret?.Invoke(null, EventArgs.Empty);
                return null;
            }
            catch (KontosynkException feil)
            {
                Logg.Info("Regler: " + feil.Message);
                return Feiltekst.Norsk(feil);
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente reglene", feil);
                return "Reglene kunne ikke hentes: " + Feiltekst.Norsk(feil);
            }
        }

        /// <summary>
        /// Endrer lista: henter den nyeste fra serveren, gjør <paramref name="endring"/> på den og lagrer.
        /// Gir null når det gikk, ellers en norsk tekst (feilen står også i banneret).
        /// </summary>
        public static async Task<string?> EndreAsync(string hva, Action<List<Regel>> endring)
        {
            await Laas.WaitAsync();
            try
            {
                List<Regel> liste = await Kontohenting.Synk.HentReglerAsync();
                endring(liste);
                await Kontohenting.Synk.LagreReglerAsync(liste);
                lock (Behandlet)
                {
                    _regler = liste;
                }
                Hentet = true;
                Endret?.Invoke(null, EventArgs.Empty);
                return null;
            }
            catch (Exception feil)
            {
                string melding = feil is KontosynkException k ? k.Message : "Regelen kunne ikke lagres: " + Feiltekst.Norsk(feil);
                Views.Feilbanner.Vis("Regler: " + hva, feil is KontosynkException ks && ks.Kode > 0 ? "HTTP " + ks.Kode : Views.Feilbanner.Kode(feil),
                    melding, () => EndreAsync(hva, endring), feil);
                return melding;
            }
            finally
            {
                Laas.Release();
            }
        }

        /// <summary>Lagrer én regel (ny eller endret) – resten av lista røres ikke.</summary>
        public static Task<string?> LagreAsync(Regel regel)
        {
            Regel kopi = Kopi(regel);
            return EndreAsync("lagre", liste =>
            {
                int i = liste.FindIndex(r => r.Id == kopi.Id);
                if (i >= 0)
                {
                    liste[i] = kopi;
                }
                else
                {
                    liste.Add(kopi);
                }
            });
        }

        /// <summary>Sletter regelen og gir plassen den hadde (til Angre).</summary>
        public static async Task<int> SlettAsync(Regel regel)
        {
            int plass = -1;
            await EndreAsync("slette", liste =>
            {
                plass = liste.FindIndex(r => r.Id == regel.Id);
                if (plass >= 0)
                {
                    liste.RemoveAt(plass);
                }
            });
            return plass;
        }

        /// <summary>Legger en slettet regel tilbake på plassen sin.</summary>
        public static Task<string?> GjenopprettAsync(Regel regel, int plass)
        {
            Regel kopi = Kopi(regel);
            return EndreAsync("angre sletting", liste =>
            {
                if (liste.Any(r => r.Id == kopi.Id))
                {
                    return;
                }
                liste.Insert(Math.Clamp(plass, 0, liste.Count), kopi);
            });
        }

        // ---- Kjøring ----

        /// <summary>
        /// Kjører reglene på e-posten i innboksen. Uten <paramref name="bare"/>: bare regler serveren ikke kan kjøre
        /// (tekst og vedlegg), og bare når de er den første regelen som passer – som på iPhone og serveren.
        /// Med <paramref name="bare"/> («Kjør nå»): den ene regelen på all e-post den passer.
        /// Gir ID-ene til e-postene som er tatt ut av innboksen.
        /// </summary>
        public static async Task<(HashSet<string> TattUt, int Antall, List<(Account Konto, MoveResult Flytt)> Flyttet)> KjorAsync(
            IReadOnlyList<MessageSummary> innboks, Regel? bare = null)
        {
            var tattUt = new HashSet<string>();
            var flyttet = new List<(Account Konto, MoveResult Flytt)>();
            int antall = 0;
            List<Regel> regler;
            lock (Behandlet)
            {
                regler = _regler.ToList();
            }
            if (bare == null && regler.Count == 0)
            {
                return (tattUt, 0, flyttet);
            }

            foreach (MessageSummary e in innboks)
            {
                Regel? regel;
                if (bare != null)
                {
                    regel = bare.GjelderFor(e) ? bare : null;
                }
                else
                {
                    lock (Behandlet)
                    {
                        if (Behandlet.Contains(e.Id))
                        {
                            continue;
                        }
                    }
                    regel = Regel.Forste(regler, e);
                    if (regel == null || !regel.TrengerAppen || ErHusket(Huskenokkel(e.AccountId, e.MessageId, regel.Id)))
                    {
                        continue;
                    }
                    lock (Behandlet)
                    {
                        Behandlet.Add(e.Id);
                    }
                }
                if (regel == null)
                {
                    continue;
                }
                Account? konto = Epost.Finn(e.AccountId);
                if (konto == null)
                {
                    continue;
                }
                try
                {
                    (MoveResult? flytt, bool gjort) = await UtforAsync(konto, e, regel);
                    if (flytt != null || gjort)
                    {
                        Husk(new[] { Huskenokkel(e.AccountId, e.MessageId, regel.Id) });
                    }
                    if (flytt != null)
                    {
                        tattUt.Add(e.Id);
                        flyttet.Add((konto, flytt));
                    }
                    // Telles bare når regelen faktisk gjorde noe (ikke når Windows hoppet over Videresend)
                    if (gjort)
                    {
                        antall++;
                    }
                    lock (Behandlet)
                    {
                        Forsok.Remove(e.Id);
                    }
                }
                catch (Exception feil)
                {
                    Logg.Feil("Regelen «" + regel.Visningsnavn + "»", feil);
                    // Feilet kjøringen (kort nettbrudd), prøves e-posten igjen ved neste henting – høyst tre ganger,
                    // så står det i banneret (gjennomgang 21.12.2026: før ble den aldri prøvd igjen, og ingen fikk vite)
                    int ganger;
                    lock (Behandlet)
                    {
                        Forsok.TryGetValue(e.Id, out ganger);
                        Forsok[e.Id] = ++ganger;
                        if (bare == null && ganger < 3)
                        {
                            Behandlet.Remove(e.Id);
                        }
                    }
                    if (bare != null || ganger >= 3)
                    {
                        Regel feilRegel = regel;
                        Views.Feilbanner.Vis("Regler: «" + regel.Visningsnavn + "»", feil, async () =>
                        {
                            lock (Behandlet)
                            {
                                Behandlet.Remove(e.Id);
                                Forsok.Remove(e.Id);
                            }
                            await KjorAsync(new[] { e }, bare == null ? null : feilRegel);
                        });
                    }
                }
            }
            return (tattUt, antall, flyttet);
        }

        // Hvor mange ganger en regel har feilet på en e-post (for nye forsøk ved neste henting)
        private static readonly Dictionary<string, int> Forsok = new Dictionary<string, int>();

        // Regler med Videresend det alt er sagt fra om i denne økta
        private static readonly HashSet<string> VideresendMeldt = new HashSet<string>();

        /// <summary>
        /// Gjør handlingene. Gir flyttingen (til Angre) når e-posten er tatt ut av innboksen, og om regelen
        /// gjorde noe i det hele tatt.
        /// </summary>
        private static async Task<(MoveResult? Flytt, bool Gjort)> UtforAsync(Account konto, MessageSummary e, Regel regel)
        {
            IReadOnlyList<string> handlinger = regel.Handlinger;
            bool gjort = false;
            if (handlinger.Contains(RegelHandling.MerkLest) && !e.IsRead)
            {
                await Epost.Tjeneste.SetReadAsync(konto, e, true);
                gjort = true;
            }
            if (handlinger.Contains(RegelHandling.Fest) && !e.IsFlagged)
            {
                await Epost.Tjeneste.SetFlaggedAsync(konto, e, true);
                gjort = true;
            }
            if (handlinger.Contains(RegelHandling.Videresend))
            {
                // Videresending gjør iPhone og Mac (de har skrivevinduet med vedleggene); Windows hopper over –
                // men sier fra én gang per regel, så Tor vet hvorfor e-posten ligger (gjennomgang 21.12.2026)
                Logg.Info("Regel med videresending hoppet over på Windows.");
                bool ny;
                lock (Behandlet)
                {
                    ny = VideresendMeldt.Add(regel.Id);
                }
                if (ny)
                {
                    Views.Feilbanner.Vis("Regler: «" + regel.Visningsnavn + "»", "Videresend på Windows",
                        "Videresending gjøres av Brev på iPhone eller Mac. E-posten blir liggende i innboksen til en av dem har kjørt regelen.");
                }
            }
            if (handlinger.Contains(RegelHandling.Slett))
            {
                return (await Epost.Tjeneste.DeleteAsync(konto, e), true);
            }
            if (handlinger.Contains(RegelHandling.Flytt) && !string.IsNullOrWhiteSpace(regel.Mappe))
            {
                return (await Epost.Tjeneste.MoveAsync(konto, e, regel.Mappe), true);
            }
            if (handlinger.Contains(RegelHandling.Arkiver))
            {
                return (await Epost.Tjeneste.ArchiveAsync(konto, e), true);
            }
            return (null, gjort);
        }

        /// <summary>Angre på «Kjør nå»: e-postene regelen flyttet, legges tilbake der de lå.</summary>
        public static async Task AngreAsync(IReadOnlyList<(Account Konto, MoveResult Flytt)> flyttet)
        {
            foreach ((Account konto, MoveResult flytt) in flyttet)
            {
                try
                {
                    await Epost.Tjeneste.UndoMoveAsync(konto, flytt);
                }
                catch (Exception feil)
                {
                    Views.Feilbanner.Vis("Regler: angre «Kjør nå»", feil);
                }
            }
        }

        /// <summary>Hva «Kjør nå» gjør med e-posten, til knappen («Arkiver 42 e-poster nå»).</summary>
        public static string Handlingsord(Regel regel)
        {
            IReadOnlyList<string> h = regel.Handlinger;
            return h.Contains(RegelHandling.Slett) ? "Slett"
                : h.Contains(RegelHandling.Flytt) && !string.IsNullOrWhiteSpace(regel.Mappe) ? "Flytt"
                : h.Contains(RegelHandling.Arkiver) ? "Arkiver"
                : h.Contains(RegelHandling.Fest) ? "Fest"
                : h.Contains(RegelHandling.MerkLest) ? "Merk som lest:"
                : "Kjør på";
        }
    }
}
