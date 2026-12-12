using System;
using System.Globalization;

namespace Brev.Win.Services
{
    /// <summary>Datoer i lista og leseren, som DateText og DateSections i brev-ios/Brev/Theme.swift.</summary>
    public static class Datotekst
    {
        private static readonly CultureInfo Norsk = LagKultur();

        /// <summary>Kort tid i lista: «14:05», «i går», «tir.», «3. nov.».</summary>
        public static string Liste(DateTimeOffset dato, DateTime? naa = null)
        {
            DateTime lokal = dato.LocalDateTime;
            DateTime idag = (naa ?? DateTime.Now).Date;
            if (lokal.Date == idag)
            {
                return lokal.ToString("HH:mm", Norsk);
            }
            if (lokal.Date == idag.AddDays(-1))
            {
                return "i går";
            }
            if (lokal.Date > idag.AddDays(-7) && lokal.Date < idag)
            {
                return lokal.ToString("ddd", Norsk);
            }
            return lokal.ToString("d. MMM", Norsk);
        }

        /// <summary>Lang dato i leseren: «12. desember 2026 kl. 14:05».</summary>
        public static string Lang(DateTimeOffset dato) =>
            dato.LocalDateTime.ToString("d. MMMM yyyy 'kl.' HH:mm", Norsk);

        /// <summary>
        /// Overskriften en e-post hører til i lista: «I dag», «I går», «Denne uken», «Forrige uke», så måned
        /// («November») og eldre år med årstall («November 2025»). Uka starter mandag.
        /// </summary>
        public static string Gruppe(DateTimeOffset dato, DateTime? naa = null)
        {
            DateTime lokal = dato.LocalDateTime.Date;
            DateTime idag = (naa ?? DateTime.Now).Date;
            if (lokal == idag)
            {
                return "I dag";
            }
            if (lokal == idag.AddDays(-1))
            {
                return "I går";
            }

            int fraMandag = ((int)idag.DayOfWeek + 6) % 7;
            DateTime denneUken = idag.AddDays(-fraMandag);
            if (lokal >= denneUken && lokal < denneUken.AddDays(7))
            {
                return "Denne uken";
            }
            if (lokal >= denneUken.AddDays(-7) && lokal < denneUken)
            {
                return "Forrige uke";
            }

            string tekst = lokal.Year == idag.Year
                ? lokal.ToString("MMMM", Norsk)
                : lokal.ToString("MMMM yyyy", Norsk);
            return tekst.Length == 0 ? tekst : char.ToUpper(tekst[0], Norsk) + tekst.Substring(1);
        }

        /// <summary>Størrelse på et vedlegg: «820 byte», «120 kB», «1,2 MB».</summary>
        public static string Storrelse(long bytes)
        {
            if (bytes < 1000)
            {
                return bytes + " byte";
            }
            if (bytes < 1000 * 1000)
            {
                return Math.Round(bytes / 1000.0).ToString("0", Norsk) + " kB";
            }
            return (bytes / 1000.0 / 1000.0).ToString("0.0", Norsk) + " MB";
        }

        private static CultureInfo LagKultur()
        {
            try
            {
                return CultureInfo.GetCultureInfo("nb-NO");
            }
            catch (CultureNotFoundException)
            {
                return CultureInfo.InvariantCulture;
            }
        }
    }
}
