using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Kontosynk i appen (Tor 16.12.2026): henter kontolista fra serveren (den samme som Brev på iPhone har)
    /// ved oppstart og hvert kvarter mens Brev er åpent. Selve arbeidet gjøres av <see cref="Kontosynk"/> i Brev.Core.
    /// </summary>
    public static class Kontohenting
    {
        private static readonly TimeSpan Mellomrom = TimeSpan.FromMinutes(15);
        private static readonly SemaphoreSlim Laas = new SemaphoreSlim(1, 1);
        private static DateTimeOffset _sist = DateTimeOffset.MinValue;

        public static Kontosynk Synk { get; } = new Kontosynk(Epost.Hemmeligheter);

        /// <summary>Sier fra når innboksen er endret (Realtime), så det ikke må hentes hvert 2. minutt.</summary>
        public static Innboksvakt Vakt { get; } = new Innboksvakt(ct => Synk.TilgangEllerNullAsync(ct), Logg.Info);

        /// <summary>Innlogget, utlogget eller kontoer hentet. Kan komme fra en hvilken som helst tråd.</summary>
        public static event EventHandler? Endret;

        /// <summary>Etter en henting som la til eller fjernet kontoer: teksten til angre-boblen og hva Angre gjør.</summary>
        public static event EventHandler<Varsel>? Hentet;

        public static bool ErInnlogget => Synk.ErInnlogget;

        /// <summary>Kobler Gmail-kontoene som er hentet, til de korte Google-nøklene fra serveren.</summary>
        public static void KobleTilGoogle()
        {
            Epost.Google.BrukerServer = id => Epost.Finn(id)?.FraServer == true;
            Epost.Google.ServerTilgang = (id, ct) => Synk.GoogleTilgangAsync(id, ct);
        }

        /// <summary>
        /// Logger inn og henter kontoene. Gir null når det gikk, ellers en norsk tekst som kan vises. Trengs koden fra
        /// kode-appen, er svaret null og <see cref="Kontosynk.VenterPaaKode"/> sant; da er ingenting hentet eller lagret.
        /// </summary>
        public static Task<string?> LoggInnAsync(string epost, string passord) => InnAsync(() => Synk.LoggInnAsync(epost, passord));

        /// <summary>Fullfører innloggingen med koden og henter kontoene. Svar som <see cref="LoggInnAsync"/>.</summary>
        public static Task<string?> BekreftKodeAsync(string kode) => InnAsync(() => Synk.BekreftKodeAsync(kode));

        private static async Task<string?> InnAsync(Func<Task> inn)
        {
            try
            {
                await inn();
            }
            catch (KontosynkException feil) when (feil.Type == KontosynkFeilType.KreverKode)
            {
                return null;
            }
            catch (KontosynkException feil)
            {
                if (feil.Type is not (KontosynkFeilType.FeilPassord or KontosynkFeilType.FeilKode))
                {
                    Feillogg.Send("Kontosynk: logg inn", feil.Message,
                        new Dictionary<string, string> { ["kode"] = feil.Kode.ToString(), ["type"] = feil.Type.ToString() });
                }
                return Feiltekst.Norsk(feil);
            }
            Endret?.Invoke(null, EventArgs.Empty);
            return await HentAsync(tving: true, visFeil: false);
        }

        /// <summary>Logger ut på denne maskinen. Kontoene som er hentet, blir liggende.</summary>
        public static void LoggUt()
        {
            Synk.LoggUt();
            Endret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>
        /// Henter kontolista og slår den sammen med den her. Høyst hvert kvarter, med mindre <paramref name="tving"/>.
        /// Gir null når det gikk (eller ikke trengtes), ellers en norsk tekst. Med <paramref name="visFeil"/> vises feilen i banneret.
        /// </summary>
        public static async Task<string?> HentAsync(bool tving = false, bool visFeil = true)
        {
            if (!Synk.ErInnlogget)
            {
                return null;
            }
            if (!tving && DateTimeOffset.UtcNow - _sist < Mellomrom)
            {
                return null;
            }
            await Laas.WaitAsync();
            try
            {
                IReadOnlyList<ServerKonto> server = await Synk.HentKontoerAsync();
                _sist = DateTimeOffset.UtcNow;
                if (server.Count == 0)
                {
                    // Tom liste: Ekte push er slått av på iPhone (eller ingen kontoer). Fjern ingenting da.
                    Logg.Info("Kontosynk: serveren har ingen kontoer – ingenting endret.");
                    return null;
                }
                SynkResultat r = Kontosynk.SlaSammen(Epost.Alle, server);
                foreach (KeyValuePair<Guid, string> p in r.Passord)
                {
                    if (SecretKeys.TaImotPassord(Epost.Hemmeligheter, p.Key, p.Value))
                    {
                        Epost.PassordForsok.Glem(p.Key);
                        await Epost.Tjeneste.DisconnectAsync(p.Key);
                    }
                }
                bool endret = r.Endret || !r.Kontoer.SequenceEqual(Epost.Alle);
                if (endret)
                {
                    await Epost.ByttUtAlleAsync(r.Kontoer, r.Fjernet);
                }
                if (r.Endret)
                {
                    Hentet?.Invoke(null, Varseltekst(r));
                }
                return null;
            }
            catch (KontosynkException feil)
            {
                Logg.Info("Kontosynk: " + feil.Message);
                if (feil.Type is KontosynkFeilType.MaLoggeInn or KontosynkFeilType.KreverKode)
                {
                    Endret?.Invoke(null, EventArgs.Empty);
                }
                if (visFeil && feil.Type != KontosynkFeilType.Nett)
                {
                    Views.Feilbanner.Vis("Kontosynk", feil.Kode > 0 ? "HTTP " + feil.Kode : feil.Type.ToString(), Feiltekst.Norsk(feil),
                        () => HentAsync(tving: true));
                }
                return Feiltekst.Norsk(feil);
            }
            catch (Exception feil)
            {
                Logg.Feil("Kontosynk", feil);
                if (visFeil)
                {
                    Views.Feilbanner.Vis("Kontosynk", Views.Feilbanner.Kode(feil),
                        "Kontoene kunne ikke hentes: " + Feiltekst.Norsk(feil), () => HentAsync(tving: true), feil);
                }
                return "Kontoene kunne ikke hentes: " + Feiltekst.Norsk(feil);
            }
            finally
            {
                Laas.Release();
            }
        }

        private static Varsel Varseltekst(SynkResultat r)
        {
            var deler = new List<string>();
            if (r.LagtTil.Count > 0)
            {
                deler.Add(r.LagtTil.Count == 1 ? "1 konto hentet" : r.LagtTil.Count + " kontoer hentet");
            }
            if (r.Fjernet.Count > 0)
            {
                deler.Add(r.Fjernet.Count == 1 ? "1 konto fjernet" : r.Fjernet.Count + " kontoer fjernet");
            }
            Action? angre = null;
            if (r.LagtTil.Count > 0 && r.Fjernet.Count == 0)
            {
                // Angre: ta bort kontoene som kom, og logg ut så de ikke kommer igjen ved neste henting
                List<Guid> nye = r.LagtTil.ToList();
                angre = () =>
                {
                    Synk.LoggUt();
                    _ = Task.Run(async () =>
                    {
                        foreach (Guid id in nye)
                        {
                            await Epost.FjernAsync(id);
                        }
                        Endret?.Invoke(null, EventArgs.Empty);
                    });
                };
            }
            return new Varsel(string.Join(" · ", deler), angre, 8);
        }
    }
}
