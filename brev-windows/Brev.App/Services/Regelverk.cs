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
                return feil.Message;
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente reglene", feil);
                return "Reglene kunne ikke hentes: " + feil.Message;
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
                string melding = feil is KontosynkException k ? k.Message : "Regelen kunne ikke lagres: " + feil.Message;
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
        public static async Task<(HashSet<string> TattUt, int Antall)> KjorAsync(IReadOnlyList<MessageSummary> innboks, Regel? bare = null)
        {
            var tattUt = new HashSet<string>();
            int antall = 0;
            List<Regel> regler;
            lock (Behandlet)
            {
                regler = _regler.ToList();
            }
            if (bare == null && regler.Count == 0)
            {
                return (tattUt, 0);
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
                    if (regel == null || !regel.TrengerAppen)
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
                    if (await UtforAsync(konto, e, regel))
                    {
                        tattUt.Add(e.Id);
                    }
                    antall++;
                }
                catch (Exception feil)
                {
                    Logg.Feil("Regelen «" + regel.Visningsnavn + "»", feil);
                    Feillogg.Send("Regler", "Regelen «" + regel.Visningsnavn + "» feilet: " + feil.Message,
                        new Dictionary<string, string> { ["kode"] = Views.Feilbanner.Kode(feil), ["feil"] = feil.ToString() });
                }
            }
            return (tattUt, antall);
        }

        /// <summary>Gjør handlingene. Gir true når e-posten er tatt ut av innboksen.</summary>
        private static async Task<bool> UtforAsync(Account konto, MessageSummary e, Regel regel)
        {
            IReadOnlyList<string> handlinger = regel.Handlinger;
            if (handlinger.Contains(RegelHandling.MerkLest) && !e.IsRead)
            {
                await Epost.Tjeneste.SetReadAsync(konto, e, true);
            }
            if (handlinger.Contains(RegelHandling.Fest) && !e.IsFlagged)
            {
                await Epost.Tjeneste.SetFlaggedAsync(konto, e, true);
            }
            if (handlinger.Contains(RegelHandling.Videresend))
            {
                // Videresending gjør iPhone og Mac (de har skrivevinduet med vedleggene); Windows hopper over
                Logg.Info("Regel med videresending hoppet over på Windows.");
            }
            if (handlinger.Contains(RegelHandling.Slett))
            {
                await Epost.Tjeneste.DeleteAsync(konto, e);
                return true;
            }
            if (handlinger.Contains(RegelHandling.Flytt) && !string.IsNullOrWhiteSpace(regel.Mappe))
            {
                await Epost.Tjeneste.MoveAsync(konto, e, regel.Mappe);
                return true;
            }
            if (handlinger.Contains(RegelHandling.Arkiver))
            {
                await Epost.Tjeneste.ArchiveAsync(konto, e);
                return true;
            }
            return false;
        }
    }
}
