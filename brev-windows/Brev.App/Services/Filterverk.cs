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

        public static async Task HentAsync()
        {
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            _sistHentet = DateTimeOffset.UtcNow;
            try
            {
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
        }

        /// <summary>Lagrer ett filter (nytt eller endret). Feil står i banneret med «Prøv igjen».</summary>
        public static async Task LagreAsync(Regel filter)
        {
            Regel kopi = Regelverk.Kopi(filter);
            int i = _filtre.FindIndex(f => f.Id == kopi.Id);
            if (i >= 0)
            {
                _filtre[i] = kopi;
            }
            else
            {
                _filtre.Add(kopi);
            }
            Endret?.Invoke(null, EventArgs.Empty);
            await SendAsync();
        }

        /// <summary>Sletter filteret og gir plassen det hadde (til Angre).</summary>
        public static async Task<int> SlettAsync(Regel filter)
        {
            int i = _filtre.FindIndex(f => f.Id == filter.Id);
            if (i < 0)
            {
                return -1;
            }
            _filtre.RemoveAt(i);
            Endret?.Invoke(null, EventArgs.Empty);
            await SendAsync();
            return i;
        }

        public static async Task GjenopprettAsync(Regel filter, int plass)
        {
            _filtre.Insert(Math.Clamp(plass, 0, _filtre.Count), Regelverk.Kopi(filter));
            Endret?.Invoke(null, EventArgs.Empty);
            await SendAsync();
        }

        private static async Task SendAsync()
        {
            try
            {
                await Kontohenting.Synk.LagreFiltreAsync(_filtre);
            }
            catch (Exception feil)
            {
                Views.Feilbanner.Vis("Lagre filtrene", feil, SendAsync);
            }
        }
    }
}
