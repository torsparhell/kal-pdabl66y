using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Mappene hos hver konto, hentet én gang og husket (til «Flytt til mappe» og kontoene i venstre kolonne).
    /// Brukes bare fra vindustråden.
    /// </summary>
    public static class Mappebuffer
    {
        private static readonly Dictionary<Guid, IReadOnlyList<FolderInfo>> Mapper = new Dictionary<Guid, IReadOnlyList<FolderInfo>>();
        private static readonly HashSet<Guid> Hentes = new HashSet<Guid>();

        /// <summary>Mappene som alt er hentet, eller null.</summary>
        public static IReadOnlyList<FolderInfo>? Finn(Guid kontoId) =>
            Mapper.TryGetValue(kontoId, out IReadOnlyList<FolderInfo>? m) ? m : null;

        /// <summary>Henter mappene (eller gir dem som er husket). Null når det ikke gikk, eller de hentes alt.</summary>
        public static async Task<IReadOnlyList<FolderInfo>?> HentAsync(Account konto)
        {
            if (Mapper.TryGetValue(konto.Id, out IReadOnlyList<FolderInfo>? finnes))
            {
                return finnes;
            }
            if (!Hentes.Add(konto.Id))
            {
                return null;
            }
            try
            {
                IReadOnlyList<FolderInfo> mapper = await Epost.Tjeneste.ListFoldersAsync(konto);
                Mapper[konto.Id] = mapper;
                return mapper;
            }
            catch (MailException feil)
            {
                Logg.Info("Hente mappene: " + feil.Kind);
                return null;
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente mappene", feil);
                return null;
            }
            finally
            {
                Hentes.Remove(konto.Id);
            }
        }

        /// <summary>Glemmer kontoer som ikke finnes lenger.</summary>
        public static void Rydd(ISet<Guid> finnes)
        {
            foreach (Guid id in new List<Guid>(Mapper.Keys))
            {
                if (!finnes.Contains(id))
                {
                    Mapper.Remove(id);
                }
            }
        }
    }
}
