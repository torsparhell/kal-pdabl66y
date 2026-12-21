using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Smarte filtre (som iPhone/Mac): postkasser som henter fra alle innboksene. Hentes fra serveren sammen med
    /// reglene, og står i menyen under postkassene (i Magasin: «Innboks ⌄», Tors valg 20.12.2026).
    /// </summary>
    public static class Filterverk
    {
        private static List<Regel> _filtre = new List<Regel>();
        private static DateTimeOffset _sistHentet = DateTimeOffset.MinValue;

        /// <summary>Lista er hentet eller endret (alltid på vindustråden).</summary>
        public static event EventHandler? Endret;

        public static IReadOnlyList<Regel> Filtre => _filtre.Select(Regelverk.Kopi).ToList();

        public static Regel? Finn(string id) => _filtre.FirstOrDefault(f => f.Id == id) is Regel f ? Regelverk.Kopi(f) : null;

        public static Task HentHvisGammelAsync() =>
            DateTimeOffset.UtcNow - _sistHentet < TimeSpan.FromMinutes(15) ? Task.CompletedTask : HentAsync();

        // Én endring om gangen, og henting venter på den (gjennomgang 21.12.2026: henting kunne skrive over et
        // filter som nettopp ble lagret, og lagring sendte hele den lokale lista – opptil 15 min gammel)
        private static readonly System.Threading.SemaphoreSlim Laas = new System.Threading.SemaphoreSlim(1, 1);

        public static async Task HentAsync()
        {
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            await Laas.WaitAsync();
            try
            {
                _sistHentet = DateTimeOffset.UtcNow;
                List<Regel> nye = await Kontohenting.Synk.HentFiltreAsync();
                bool likt = nye.Count == _filtre.Count && nye.Zip(_filtre).All(p => p.First.Raw.ToJsonString() == p.Second.Raw.ToJsonString());
                _filtre = nye;
                if (!likt)
                {
                    Endret?.Invoke(null, EventArgs.Empty);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente filtrene", feil);
            }
            finally
            {
                Laas.Release();
            }
        }

        /// <summary>Lagrer ett filter (nytt eller endret). Feil står i banneret med «Prøv igjen».</summary>
        public static Task LagreAsync(Regel filter)
        {
            Regel kopi = Regelverk.Kopi(filter);
            void Endring(List<Regel> liste)
            {
                int i = liste.FindIndex(f => f.Id == kopi.Id);
                if (i >= 0)
                {
                    liste[i] = Regelverk.Kopi(kopi);
                }
                else
                {
                    liste.Add(Regelverk.Kopi(kopi));
                }
            }
            return EndreAsync("Lagre filteret", Endring);
        }

        /// <summary>Sletter filteret og gir plassen det hadde (til Angre).</summary>
        public static async Task<int> SlettAsync(Regel filter)
        {
            int plass = _filtre.FindIndex(f => f.Id == filter.Id);
            if (plass < 0)
            {
                return -1;
            }
            await EndreAsync("Slette filteret", liste => liste.RemoveAll(f => f.Id == filter.Id));
            return plass;
        }

        public static Task GjenopprettAsync(Regel filter, int plass)
        {
            Regel kopi = Regelverk.Kopi(filter);
            return EndreAsync("Angre sletting av filteret", liste =>
            {
                if (!liste.Any(f => f.Id == kopi.Id))
                {
                    liste.Insert(Math.Clamp(plass, 0, liste.Count), Regelverk.Kopi(kopi));
                }
            });
        }

        /// <summary>
        /// Endrer lista: gjør endringen her med en gang (så skjermen følger), henter så den nyeste fra serveren,
        /// gjør den samme endringen på den og lagrer – som Regelverk.EndreAsync. Endringer gjort på iPhone står.
        /// </summary>
        private static async Task EndreAsync(string hva, Action<List<Regel>> endring)
        {
            endring(_filtre);
            Endret?.Invoke(null, EventArgs.Empty);
            await Laas.WaitAsync();
            try
            {
                List<Regel> liste = await Kontohenting.Synk.HentFiltreAsync();
                endring(liste);
                await Kontohenting.Synk.LagreFiltreAsync(liste);
                _filtre = liste;
                _sistHentet = DateTimeOffset.UtcNow;
                Endret?.Invoke(null, EventArgs.Empty);
            }
            catch (Exception feil)
            {
                Views.Feilbanner.Vis("Filtre: " + hva, feil, () => EndreAsync(hva, endring));
            }
            finally
            {
                Laas.Release();
            }
        }
    }
}
