using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Adresseforslagene i skrivevinduet: avsendere og mottakere i e-posten som er hentet, og kontoene dine.
    /// De du har mest med å gjøre, kommer først. Bare i minnet – bygges opp igjen hver gang Brev henter e-post.
    /// Brukes bare fra vindustråden.
    /// </summary>
    public static class Adressebok
    {
        private sealed class Oppforing
        {
            public string Navn = "";
            public string Adresse = "";
            public int Antall;
            public DateTimeOffset Sist;
            public string Sok = "";
        }

        private static readonly Dictionary<string, Oppforing> Alle = new Dictionary<string, Oppforing>(StringComparer.OrdinalIgnoreCase);
        private static readonly HashSet<string> Sett = new HashSet<string>(StringComparer.Ordinal);

        /// <summary>Tar med avsendere og mottakere fra disse e-postene (hver e-post telles bare én gang).</summary>
        public static void Legg(IEnumerable<MessageSummary> eposter)
        {
            foreach (MessageSummary e in eposter)
            {
                if (!Sett.Add(e.Id))
                {
                    continue;
                }
                Legg(e.FromName, e.FromAddress, e.Date);
                foreach (EmailAddress a in e.To.Concat(e.Cc))
                {
                    Legg(a.Name, a.Address, e.Date);
                }
            }
        }

        /// <summary>Tar med én adresse (f.eks. en du har sendt til).</summary>
        public static void Legg(string? navn, string? adresse, DateTimeOffset dato)
        {
            string a = (adresse ?? "").Trim();
            if (a.Length == 0 || !a.Contains('@') || ErAutomatisk(a))
            {
                return;
            }
            if (!Alle.TryGetValue(a, out Oppforing? o))
            {
                o = new Oppforing { Adresse = a };
                Alle[a] = o;
            }
            o.Antall++;
            if (dato > o.Sist)
            {
                o.Sist = dato;
            }
            string n = (navn ?? "").Trim().Trim('"', '\'');
            if (n.Length > 0 && !string.Equals(n, a, StringComparison.OrdinalIgnoreCase))
            {
                o.Navn = n;
            }
            o.Sok = Tekstsok.Normaliser(o.Navn + " " + o.Adresse);
        }

        /// <summary>
        /// Forslag til det som er skrevet: navn eller adresse som inneholder alle ordene, de som starter
        /// med teksten først, så de du har mest med å gjøre.
        /// </summary>
        public static IReadOnlyList<EmailAddress> Foresla(string tekst, int maks = 8, IEnumerable<string>? utenom = null)
        {
            string sok = Tekstsok.Normaliser(tekst.Trim());
            if (sok.Length == 0)
            {
                return Array.Empty<EmailAddress>();
            }
            var hopp = new HashSet<string>(utenom ?? Array.Empty<string>(), StringComparer.OrdinalIgnoreCase);
            // Søket deles og bygges én gang, ikke for hver adresse (gjennomgang 21.12.2026: hakking ved skriving)
            string[] ord = Tekstsok.Ord(sok);
            string medMellomrom = " " + sok;

            var kontoer = Epost.Alle
                .Where(k => !string.IsNullOrWhiteSpace(k.Email))
                .Select(k => new Oppforing
                {
                    Navn = k.DisplayName,
                    Adresse = k.Email,
                    Antall = 1,
                    Sok = Tekstsok.Normaliser(k.DisplayName + " " + k.Email),
                });

            return Alle.Values
                .Concat(kontoer.Where(k => !Alle.ContainsKey(k.Adresse)))
                .Where(o => !hopp.Contains(o.Adresse) && Tekstsok.Passer(o.Sok, ord))
                .OrderByDescending(o => o.Sok.StartsWith(sok, StringComparison.Ordinal) || o.Sok.Contains(medMellomrom, StringComparison.Ordinal))
                .ThenByDescending(o => o.Antall)
                .ThenByDescending(o => o.Sist)
                .Take(maks)
                .Select(o => new EmailAddress(o.Navn, o.Adresse))
                .ToList();
        }

        /// <summary>
        /// De du har mest med å gjøre, pluss dine egne kontoer, som «Navn &lt;adresse&gt;» – til stemmeknappen, så Claude
        /// velger blant ekte adresser i stedet for å stole på hvordan talegjenkjenningen hørte navnet (Tor 16.12.2026).
        /// </summary>
        public static IReadOnlyList<string> Viktigste(int maks = 300)
        {
            var egne = Epost.Alle.Where(k => !string.IsNullOrWhiteSpace(k.Email))
                .Select(k => (k.DisplayName ?? "") + " <" + k.Email + "> (Tors egen konto)");
            var andre = Alle.Values
                .OrderByDescending(o => o.Antall)
                .ThenByDescending(o => o.Sist)
                .Take(maks)
                .Select(o => (o.Navn.Length > 0 ? o.Navn + " " : "") + "<" + o.Adresse + ">");
            return egne.Concat(andre).ToList();
        }

        /// <summary>Navnet vi kjenner for adressen, eller tom tekst.</summary>
        public static string NavnFor(string adresse) =>
            Alle.TryGetValue(adresse.Trim(), out Oppforing? o) ? o.Navn : "";

        /// <summary>Adresser det ikke gir mening å skrive til (noreply o.l.).</summary>
        private static bool ErAutomatisk(string adresse)
        {
            string a = adresse.ToLowerInvariant();
            return a.StartsWith("noreply", StringComparison.Ordinal)
                || a.StartsWith("no-reply", StringComparison.Ordinal)
                || a.StartsWith("donotreply", StringComparison.Ordinal)
                || a.StartsWith("do-not-reply", StringComparison.Ordinal)
                || a.StartsWith("mailer-daemon", StringComparison.Ordinal);
        }

        /// <summary>
        /// Gjør skrevet tekst om til en adresse: «Navn &lt;adresse&gt;» eller bare adressen. Null når det ikke er en adresse.
        /// </summary>
        public static EmailAddress? Tolk(string tekst)
        {
            string t = tekst.Trim().Trim(',', ';').Trim();
            if (t.Length == 0)
            {
                return null;
            }
            int start = t.LastIndexOf('<');
            int slutt = t.LastIndexOf('>');
            if (start >= 0 && slutt > start)
            {
                string adr = t.Substring(start + 1, slutt - start - 1).Trim();
                string navn = t.Substring(0, start).Trim().Trim('"', '\'').Trim();
                return GyldigAdresse(adr) ? new EmailAddress(navn, adr) : null;
            }
            return GyldigAdresse(t) ? new EmailAddress(NavnFor(t), t) : null;
        }

        /// <summary>Ser ut som en e-postadresse (noe@noe.noe, uten mellomrom).</summary>
        public static bool GyldigAdresse(string adresse)
        {
            int at = adresse.IndexOf('@');
            return at > 0
                && at == adresse.LastIndexOf('@')
                && adresse.IndexOf('.', at) > at + 1
                && !adresse.EndsWith(".", StringComparison.Ordinal)
                && !adresse.Any(char.IsWhiteSpace);
        }
    }
}
