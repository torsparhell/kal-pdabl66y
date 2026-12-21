using System;
using System.Collections.Generic;
using System.Linq;

namespace Brev.Win.Services
{
    /// <summary>
    /// VIP-avsendere (som Brev på iPhone og Mac 20.12.2026): avsendere du velger. De får en gul stjerne foran navnet
    /// i lista og en egen postkasse «VIP». Lagret på PC-en (innstillinger.json), som på iPhone og Mac der lista
    /// også ligger på enheten. Brukes bare fra vindustråden.
    /// </summary>
    public static class VipListe
    {
        private static HashSet<string>? _sett;

        private static HashSet<string> Sett =>
            _sett ??= new HashSet<string>(Innstillinger.Felles.Vip ?? new List<string>(), StringComparer.OrdinalIgnoreCase);

        public static int Antall => Sett.Count;

        public static bool Er(string? adresse) => !string.IsNullOrWhiteSpace(adresse) && Sett.Contains(adresse.Trim());

        /// <summary>Legger avsenderen til eller tar den bort. Gir true når den er VIP etterpå.</summary>
        public static bool Bytt(string adresse)
        {
            string a = adresse.Trim().ToLowerInvariant();
            if (a.Length == 0)
            {
                return false;
            }
            bool naa = !Sett.Remove(a);
            if (naa)
            {
                Sett.Add(a);
            }
            Innstillinger.Felles.Vip = Sett.OrderBy(x => x, StringComparer.Ordinal).ToList();
            Innstillinger.Felles.Lagre();
            return naa;
        }
    }
}
