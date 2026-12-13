using System;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Brev.Win.Services
{
    /// <summary>
    /// Søk i tekst slik Tor skriver: små og store bokstaver er like, og aksenter teller ikke
    /// («é» = «e», «å» = «a», «ø» = «o», «æ» = «ae»). Brukes av adresseforslagene og Ctrl+K.
    /// </summary>
    public static class Tekstsok
    {
        /// <summary>Teksten med små bokstaver og uten aksenter.</summary>
        public static string Normaliser(string? tekst)
        {
            if (string.IsNullOrEmpty(tekst))
            {
                return "";
            }
            string smaa = tekst.ToLowerInvariant()
                .Replace("æ", "ae")
                .Replace("ø", "o")
                .Replace("ß", "ss");
            string delt = smaa.Normalize(NormalizationForm.FormD);
            var ut = new StringBuilder(delt.Length);
            foreach (char c in delt)
            {
                if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
                {
                    ut.Append(c);
                }
            }
            return ut.ToString().Normalize(NormalizationForm.FormC);
        }

        /// <summary>Alle ordene i søket finnes i teksten (begge normalisert med <see cref="Normaliser"/>).</summary>
        public static bool Passer(string normalisertTekst, string normalisertSok)
        {
            string[] ord = normalisertSok.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            return ord.All(o => normalisertTekst.Contains(o, StringComparison.Ordinal));
        }
    }
}
