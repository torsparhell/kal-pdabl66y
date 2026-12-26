using System;
using System.Globalization;
using System.Linq;
using Microsoft.UI;
using Windows.UI;

namespace Felles.App
{
    /// <summary>
    /// Fargene fra Brev (brev-ios/Brev/Theme.swift), så personer og kategorier har samme farge på iPhone, Mac og Windows.
    /// </summary>
    public static class Farger
    {
        public static readonly Color Blaa = Fra(0.13, 0.45, 0.95);           // Theme.accent (#2172F2)
        public static readonly Color Arkiver = Fra(0.20, 0.70, 0.40);        // Theme.archive
        public static readonly Color Fest = ColorHelper.FromArgb(255, 255, 149, 0); // Theme.flag (systemets oransje)
        public static readonly Color Flytt = Fra(0.60, 0.35, 0.85);

        /// <summary>Theme.accountColors – i samme rekkefølge.</summary>
        public static readonly Color[] Kategorifarger =
        {
            Fra(0.13, 0.45, 0.95),
            Fra(0.90, 0.30, 0.25),
            Fra(0.20, 0.70, 0.40),
            Fra(0.60, 0.35, 0.85),
            Fra(0.95, 0.60, 0.10),
            Fra(0.10, 0.65, 0.75),
        };

        /// <summary>Theme.avatarColors.</summary>
        public static readonly Color[] Avatarfarger =
        {
            Fra(0.36, 0.55, 0.95),
            Fra(0.93, 0.45, 0.40),
            Fra(0.30, 0.72, 0.55),
            Fra(0.68, 0.48, 0.90),
            Fra(0.96, 0.66, 0.25),
            Fra(0.25, 0.70, 0.80),
            Fra(0.85, 0.45, 0.70),
            Fra(0.55, 0.60, 0.68),
        };

        /// <summary>Farge nummer <paramref name="indeks"/>; begynner på nytt når lista er slutt.</summary>
        public static Color Kategori(int indeks)
        {
            int n = Kategorifarger.Length;
            return Kategorifarger[((indeks % n) + n) % n];
        }

        /// <summary>
        /// Samme regnestykke som Theme.avatarColor(for:) i Swift: (sum * 31 + tegn) &amp; 0x7fffffff over
        /// Unicode-tegnene i den små-bokstaverte nøkkelen (adressen).
        /// </summary>
        public static Color Avatar(string nokkel)
        {
            long sum = 0;
            string s = (nokkel ?? "").ToLowerInvariant();
            int i = 0;
            while (i < s.Length)
            {
                int tegn;
                if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    tegn = char.ConvertToUtf32(s[i], s[i + 1]);
                    i += 2;
                }
                else
                {
                    tegn = s[i];
                    i += 1;
                }
                sum = unchecked((sum * 31 + tegn) & 0x7fffffff);
            }
            return Avatarfarger[(int)(sum % Avatarfarger.Length)];
        }

        /// <summary>Forbokstavene i navnet (høyst to), som Avatar i Swift. «?» når det ikke finnes noen.</summary>
        public static string Initialer(string navn)
        {
            string[] ord = (navn ?? "").Replace("\"", "")
                .Split(new[] { ' ', '.', '@' }, StringSplitOptions.RemoveEmptyEntries);
            string bokstaver = string.Concat(ord.Take(2).Select(o => o.Substring(0, char.IsSurrogate(o[0]) && o.Length > 1 ? 2 : 1)));
            return bokstaver.Length == 0 ? "?" : bokstaver.ToUpper(CultureInfo.GetCultureInfo("nb-NO"));
        }

        private static Color Fra(double r, double g, double b) =>
            ColorHelper.FromArgb(255, (byte)Math.Round(r * 255), (byte)Math.Round(g * 255), (byte)Math.Round(b * 255));
    }
}
