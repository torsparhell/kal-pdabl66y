using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>Ett valg i «Utsett»-menyen.</summary>
    public sealed record UtsettValg(string Tittel, string Ikon, DateTimeOffset Tid)
    {
        /// <summary>«Senere i dag (i dag 15:30)», som på iPhone og Mac.</summary>
        public string Tekst => Tittel + " (" + Utsatt.Beskriv(Tid) + ")";
    }

    /// <summary>
    /// Utsatt e-post (som Brev på iPhone og Mac): e-posten blir liggende i innboksen på serveren, men skjules i
    /// Brev til tidspunktet du valgte, og står så lenge i postkassen «Utsatt». Lista ligger på PC-en
    /// (innstillinger.json), som på iPhone og Mac der den også ligger på enheten. Nøkkelen er Message-ID, så
    /// utsettelsen følger alle kopiene av e-posten. Brukes bare fra vindustråden.
    /// </summary>
    public static class Utsatt
    {
        private static readonly CultureInfo Norsk = CultureInfo.GetCultureInfo("nb-NO");

        /// <summary>Sendes når noe er utsatt, eller en utsettelse er tatt bort.</summary>
        public static event EventHandler? Endret;

        private static Dictionary<string, DateTimeOffset> Alle =>
            Innstillinger.Felles.UtsattEpost ??= new Dictionary<string, DateTimeOffset>();

        private static Dictionary<string, MessageSummary> Rader =>
            Innstillinger.Felles.UtsattRader ??= new Dictionary<string, MessageSummary>();

        /// <summary>Nøkkelen e-posten har i utsatt-lista (Message-ID, ellers id-en i Brev).</summary>
        public static string Nokkel(MessageSummary epost) =>
            string.IsNullOrWhiteSpace(epost.MessageId) ? epost.Id : epost.MessageId!.Trim();

        /// <summary>Når e-posten kommer tilbake, eller null når den ikke er utsatt (lenger).</summary>
        public static DateTimeOffset? Til(MessageSummary epost) =>
            Alle.TryGetValue(Nokkel(epost), out DateTimeOffset tid) && tid > DateTimeOffset.Now ? tid : null;

        public static bool Er(MessageSummary epost) => Til(epost) != null;

        /// <summary>Hvor mange av e-postene som er utsatt nå.</summary>
        public static int Antall(IEnumerable<MessageSummary> eposter) =>
            Alle.Count == 0 ? 0 : eposter.Where(Er).Select(Nokkel).Distinct(StringComparer.Ordinal).Count();

        public static void Sett(MessageSummary epost, DateTimeOffset tid)
        {
            Alle[Nokkel(epost)] = tid;
            Rader[Nokkel(epost)] = epost;
            Lagre();
        }

        /// <summary>Finnes det utsatt e-post som Brev må holde rede på selv (til VisListe, så den slipper å lete hver gang)?</summary>
        public static bool HarRader => Innstillinger.Felles.UtsattRader is { Count: > 0 };

        /// <summary>
        /// Utsatt e-post som ikke er blant e-postene innboksen har hentet (<paramref name="iInnboksen"/> = nøklene til
        /// dem som er hentet). <paramref name="vaakne"/>: de som har våknet og skal tilbake i innboksen – de får
        /// tidspunktet de våknet som dato, så de står øverst. Ellers de som fortsatt sover (til postkassen «Utsatt»).
        /// </summary>
        public static List<MessageSummary> Utenfor(ICollection<string> iInnboksen, bool vaakne)
        {
            var ut = new List<MessageSummary>();
            DateTimeOffset naa = DateTimeOffset.Now;
            foreach (KeyValuePair<string, MessageSummary> par in Rader)
            {
                if (iInnboksen.Contains(par.Key) || !Alle.TryGetValue(par.Key, out DateTimeOffset tid))
                {
                    continue;
                }
                if (vaakne && tid <= naa)
                {
                    ut.Add(par.Value with { Date = tid });
                }
                else if (!vaakne && tid > naa)
                {
                    ut.Add(par.Value);
                }
            }
            return ut;
        }

        /// <summary>
        /// E-posten er arkivert, slettet eller flyttet (eller finnes ikke lenger på serveren): Brev slutter å holde
        /// rede på den. Gir tidspunktet den var utsatt til (til Angre), eller null.
        /// </summary>
        public static DateTimeOffset? Glem(MessageSummary epost)
        {
            string nokkel = Nokkel(epost);
            bool hadde = Alle.TryGetValue(nokkel, out DateTimeOffset tid);
            bool rad = Rader.Remove(nokkel);
            if (!hadde && !rad)
            {
                return null;
            }
            Alle.Remove(nokkel);
            Lagre();
            return hadde ? tid : null;
        }

        /// <summary>Tar bort utsettelsen. Gir tidspunktet den hadde (til Angre), eller null.</summary>
        public static DateTimeOffset? Fjern(MessageSummary epost)
        {
            string nokkel = Nokkel(epost);
            if (!Alle.TryGetValue(nokkel, out DateTimeOffset tid))
            {
                return null;
            }
            Alle.Remove(nokkel);
            Rader.Remove(nokkel);
            Lagre();
            return tid;
        }

        private static void Lagre()
        {
            // Det som våknet for over 60 dager siden, ryddes bort (til da holder Brev e-posten synlig i innboksen)
            DateTimeOffset grense = DateTimeOffset.Now.AddDays(-60);
            foreach (string gammel in Alle.Where(p => p.Value < grense).Select(p => p.Key).ToList())
            {
                Alle.Remove(gammel);
                Rader.Remove(gammel);
            }
            foreach (string lost in Rader.Keys.Where(k => !Alle.ContainsKey(k)).ToList())
            {
                Rader.Remove(lost);
            }
            Innstillinger.Felles.Lagre();
            Endret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>De vage tidsvalgene, de samme som på iPhone og Mac (SnoozeOption.swift).</summary>
        public static IReadOnlyList<UtsettValg> Valg(DateTimeOffset? naaTid = null)
        {
            DateTimeOffset naa = naaTid ?? DateTimeOffset.Now;
            DateTimeOffset Klokka(int time, int dagerFram = 0) =>
                new DateTimeOffset(naa.Date.AddDays(dagerFram).AddHours(time), naa.Offset);

            var liste = new List<UtsettValg>();
            if (naa.Hour < 20)
            {
                liste.Add(new UtsettValg("Senere i dag", "\uE823", naa.AddHours(3)));
            }
            if (naa.Hour < 17)
            {
                liste.Add(new UtsettValg("I kveld", "\uE708", Klokka(18)));
            }
            liste.Add(new UtsettValg("I morgen", "\uE706", Klokka(8, 1)));
            int ukedag = (int)naa.DayOfWeek; // søndag = 0 … lørdag = 6
            if (ukedag != 6 && ukedag != 0)
            {
                liste.Add(new UtsettValg("Denne helgen", "\uE80F", Klokka(9, 6 - ukedag)));
            }
            int tilMandag = ((1 - ukedag) + 7) % 7;
            liste.Add(new UtsettValg("Neste uke", "\uE787", Klokka(8, tilMandag == 0 ? 7 : tilMandag)));
            return liste;
        }

        /// <summary>«i dag 15:30», «i morgen 08:00» eller «lør. 26. des. 09:00».</summary>
        public static string Beskriv(DateTimeOffset tid)
        {
            DateTime lokal = tid.LocalDateTime;
            string klokke = lokal.ToString("HH:mm", Norsk);
            if (lokal.Date == DateTime.Today)
            {
                return "i dag " + klokke;
            }
            if (lokal.Date == DateTime.Today.AddDays(1))
            {
                return "i morgen " + klokke;
            }
            return lokal.ToString("ddd d. MMM", Norsk) + " " + klokke;
        }
    }
}
