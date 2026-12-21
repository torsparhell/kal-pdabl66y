using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Win.ViewModels;

namespace Brev.Win.Services
{
    /// <summary>
    /// Postkassene i menyen i egen rekkefølge (som Brev Mac 17.12.2026, der radene dras): på Windows flyttes de med
    /// «Flytt opp» og «Flytt ned» i Innstillinger → Generelt. Gjelder både venstremenyen i Klassisk og menyen
    /// «Innboks ⌄» i Magasin. Lagres i innstillinger.json. Brukes bare fra vindustråden.
    /// </summary>
    public static class Menyrekkefolgen
    {
        /// <summary>Den vanlige rekkefølgen, med navnene som står i menyen.</summary>
        public static readonly IReadOnlyList<(PostkasseType Type, string Navn)> Standard = new List<(PostkasseType, string)>
        {
            (PostkasseType.Innboks, "Innboks"),
            (PostkasseType.Festet, "Festet"),
            (PostkasseType.Utsatt, "Utsatt"),
            (PostkasseType.Vip, "VIP"),
            (PostkasseType.Sendt, "Sendt"),
            (PostkasseType.Kladd, "Kladd"),
            (PostkasseType.FraClaude, "Fra Claude"),
            (PostkasseType.Utboks, "Utboks"),
            (PostkasseType.Arkiv, "Arkiv"),
        };

        /// <summary>Sendes når rekkefølgen er endret (menyen bygges på nytt).</summary>
        public static event EventHandler? Endret;

        public static bool ErEndret => Innstillinger.Felles.Menyrekkefolge is { Count: > 0 };

        /// <summary>Postkassene i rekkefølgen som gjelder nå.</summary>
        public static List<(PostkasseType Type, string Navn)> Gjeldende()
        {
            List<string> lagret = Innstillinger.Felles.Menyrekkefolge ?? new List<string>();
            return Standard
                .Select((p, i) => (Punkt: p, Standardplass: i))
                .OrderBy(x => Plass(lagret, x.Punkt.Type, x.Standardplass))
                .Select(x => x.Punkt)
                .ToList();
        }

        /// <summary>Plassen postkassen skal ha i menyen (lavest øverst).</summary>
        public static int Plass(PostkasseType type)
        {
            int standard = 0;
            for (int i = 0; i < Standard.Count; i++)
            {
                if (Standard[i].Type == type)
                {
                    standard = i;
                }
            }
            return Plass(Innstillinger.Felles.Menyrekkefolge ?? new List<string>(), type, standard);
        }

        private static int Plass(List<string> lagret, PostkasseType type, int standardplass)
        {
            int funnet = lagret.IndexOf(type.ToString());
            return funnet >= 0 ? funnet : 1000 + standardplass;
        }

        /// <summary>Flytter postkassen ett hakk opp (-1) eller ned (+1).</summary>
        public static void Flytt(PostkasseType type, int retning)
        {
            List<(PostkasseType Type, string Navn)> liste = Gjeldende();
            int fra = liste.FindIndex(p => p.Type == type);
            int til = fra + retning;
            if (fra < 0 || til < 0 || til >= liste.Count)
            {
                return;
            }
            (liste[fra], liste[til]) = (liste[til], liste[fra]);
            Innstillinger.Felles.Menyrekkefolge = liste.Select(p => p.Type.ToString()).ToList();
            Innstillinger.Felles.Lagre();
            Endret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>Tilbake til den vanlige rekkefølgen. Gir den gamle (til Angre).</summary>
        public static List<string> Nullstill()
        {
            List<string> gammel = (Innstillinger.Felles.Menyrekkefolge ?? new List<string>()).ToList();
            Sett(new List<string>());
            return gammel;
        }

        public static void Sett(List<string> rekkefolge)
        {
            Innstillinger.Felles.Menyrekkefolge = rekkefolge;
            Innstillinger.Felles.Lagre();
            Endret?.Invoke(null, EventArgs.Empty);
        }
    }
}
