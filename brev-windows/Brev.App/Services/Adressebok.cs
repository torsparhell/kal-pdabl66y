using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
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
            /// <summary>Navnet, normalisert – treff hvor som helst.</summary>
            public string NavnSok = "";
            /// <summary>Adressen delt i deler (ved @ . - _ +) med mellomrom foran hver – treff bare på starten av en del.</summary>
            public string AdrSok = "";
            /// <summary>Hvor mange ganger du har skrevet til adressen (fra Sendt-mappen og det du sender herfra).</summary>
            public int Skrevet;
        }

        private static readonly char[] Skilletegn = { '@', '.', '-', '_', '+', ' ' };

        /// <summary>Avsendere sett i Søppelpost: gir ikke forslag (med mindre du selv har skrevet til dem).</summary>
        private static readonly HashSet<string> Sperret = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        private static void Indekser(Oppforing o)
        {
            o.Sok = Tekstsok.Normaliser(o.Navn + " " + o.Adresse);
            o.NavnSok = Tekstsok.Normaliser(o.Navn);
            o.AdrSok = " " + string.Join(" ", Tekstsok.Normaliser(o.Adresse).Split(Skilletegn, StringSplitOptions.RemoveEmptyEntries));
        }

        /// <summary>
        /// Hvert ord i søket finnes i navnet, eller står først i en del av adressen (ikke midt i et ord) –
        /// som iPhone/Mac 15.12.2026. <paramref name="ordMedMellomrom"/> er de samme ordene med mellomrom foran.
        /// </summary>
        private static bool Treffer(Oppforing o, string[] ord, string[] ordMedMellomrom)
        {
            for (int i = 0; i < ord.Length; i++)
            {
                if (!o.NavnSok.Contains(ord[i], StringComparison.Ordinal) && !o.AdrSok.Contains(ordMedMellomrom[i], StringComparison.Ordinal))
                {
                    return false;
                }
            }
            return true;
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
                if (SpecialFolders.IsSpamName(e.Folder))
                {
                    // Søppelpost: avsenderen gir ikke forslag og glemmes
                    Sperr(e.FromAddress);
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
            LeggInn(navn, a, dato, skrevet: 0);
        }

        /// <summary>En adresse du har skrevet til: kommer alltid først blant forslagene, og er aldri sperret.</summary>
        public static void LeggSendt(string? navn, string? adresse, DateTimeOffset dato, int ganger = 1)
        {
            string a = (adresse ?? "").Trim();
            if (a.Length == 0 || !a.Contains('@') || ErAutomatisk(a))
            {
                return;
            }
            Sperret.Remove(a);
            LeggInn(navn, a, dato, Math.Max(1, ganger));
        }

        private static void Sperr(string? adresse)
        {
            string a = (adresse ?? "").Trim();
            if (a.Length == 0)
            {
                return;
            }
            if (Alle.TryGetValue(a, out Oppforing? kjent))
            {
                if (kjent.Skrevet > 0)
                {
                    return; // Du har skrevet til den selv
                }
                Alle.Remove(a);
            }
            Sperret.Add(a);
        }

        private static void LeggInn(string? navn, string a, DateTimeOffset dato, int skrevet)
        {
            if (skrevet == 0 && Sperret.Contains(a))
            {
                return;
            }
            if (!Alle.TryGetValue(a, out Oppforing? o))
            {
                o = new Oppforing { Adresse = a };
                Alle[a] = o;
            }
            o.Antall += Math.Max(1, skrevet);
            o.Skrevet += skrevet;
            if (dato > o.Sist)
            {
                o.Sist = dato;
            }
            string n = (navn ?? "").Trim().Trim('"', '\'');
            if (n.Length > 0 && !string.Equals(n, a, StringComparison.OrdinalIgnoreCase))
            {
                o.Navn = n;
            }
            Indekser(o);
        }

        // ---- Mottakerne i Sendt-mappen (500 siste per konto, høyst én gang i døgnet) ----

        private static string Fil => Path.Combine(Appmapper.Data, "adressebok.json");
        private static bool _lest;
        private static bool _henterSendt;
        private static DateTimeOffset _hentet = DateTimeOffset.MinValue;

        /// <summary>
        /// Henter mottakerne i Sendt hos alle kontoene (bare hodene, 500 siste per konto) høyst én gang i døgnet,
        /// og husker dem på PC-en mellom hver gang. Stille ved feil – forslagene fra e-posten som er hentet, virker uansett.
        /// </summary>
        public static async Task HentFraSendtAsync()
        {
            if (_henterSendt)
            {
                return;
            }
            _henterSendt = true;
            try
            {
                if (!_lest)
                {
                    _lest = true;
                    LesFil();
                }
                if (DateTimeOffset.Now - _hentet < TimeSpan.FromHours(24))
                {
                    return;
                }
                var funnet = new Dictionary<string, (string Navn, int Antall, DateTimeOffset Sist)>(StringComparer.OrdinalIgnoreCase);
                bool noeHentet = false;
                using IDisposable prioritet = MailService.Med(MailPrioritet.Bakgrunn); // bakerst i køen hos kontoen
                foreach (Account konto in Epost.Alle.ToList())
                {
                    try
                    {
                        foreach ((EmailAddress adresse, DateTimeOffset dato) in await Epost.Tjeneste.FetchSentRecipientsAsync(konto, 500))
                        {
                            string a = adresse.Address.Trim();
                            if (a.Length == 0)
                            {
                                continue;
                            }
                            funnet.TryGetValue(a, out (string Navn, int Antall, DateTimeOffset Sist) f);
                            funnet[a] = (string.IsNullOrWhiteSpace(adresse.Name) ? (f.Navn ?? "") : adresse.Name.Trim(), f.Antall + 1, dato > f.Sist ? dato : f.Sist);
                        }
                        noeHentet = true;
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Hente mottakerne i Sendt", feil);
                    }
                }
                if (!noeHentet)
                {
                    return; // Prøves igjen ved neste henting
                }
                // Det ferske svaret erstatter tallene fra forrige gang, så ingenting telles to ganger
                foreach (Oppforing o in Alle.Values)
                {
                    o.Antall = Math.Max(1, o.Antall - o.Skrevet);
                    o.Skrevet = 0;
                }
                foreach (KeyValuePair<string, (string Navn, int Antall, DateTimeOffset Sist)> par in funnet)
                {
                    LeggSendt(par.Value.Navn, par.Key, par.Value.Sist, par.Value.Antall);
                }
                _hentet = DateTimeOffset.Now;
                SkrivFil();
            }
            finally
            {
                _henterSendt = false;
            }
        }

        private static void LesFil()
        {
            try
            {
                if (!File.Exists(Fil))
                {
                    return;
                }
                if (JsonNode.Parse(File.ReadAllText(Fil)) is not JsonObject rot)
                {
                    return;
                }
                if (DateTimeOffset.TryParse((string?)rot["hentet"], out DateTimeOffset hentet))
                {
                    _hentet = hentet;
                }
                if (rot["adresser"] is JsonArray liste)
                {
                    foreach (JsonNode? node in liste)
                    {
                        if (node is not JsonObject o)
                        {
                            continue;
                        }
                        DateTimeOffset.TryParse((string?)o["sist"], out DateTimeOffset sist);
                        LeggSendt((string?)o["navn"], (string?)o["adresse"], sist, (int?)o["antall"] ?? 1);
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese adresseboka", feil);
            }
        }

        private static void SkrivFil()
        {
            try
            {
                var liste = new JsonArray();
                foreach (Oppforing o in Alle.Values.Where(p => p.Skrevet > 0))
                {
                    liste.Add(new JsonObject
                    {
                        ["navn"] = o.Navn,
                        ["adresse"] = o.Adresse,
                        ["antall"] = o.Skrevet,
                        ["sist"] = o.Sist.ToString("o"),
                    });
                }
                var rot = new JsonObject { ["hentet"] = _hentet.ToString("o"), ["adresser"] = liste };
                Directory.CreateDirectory(Appmapper.Data);
                File.WriteAllText(Fil, rot.ToJsonString());
            }
            catch (Exception feil)
            {
                Logg.Feil("Lagre adresseboka", feil);
            }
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
            string[] ord = sok.Split(Skilletegn, StringSplitOptions.RemoveEmptyEntries);
            string[] ordMedMellomrom = ord.Select(o => " " + o).ToArray();
            string medMellomrom = " " + sok;

            var kontoer = Epost.Alle
                .Where(k => !string.IsNullOrWhiteSpace(k.Email))
                .Select(k =>
                {
                    var egen = new Oppforing { Navn = k.DisplayName ?? "", Adresse = k.Email, Antall = 1 };
                    Indekser(egen);
                    return egen;
                });

            return Alle.Values
                .Concat(kontoer.Where(k => !Alle.ContainsKey(k.Adresse)))
                .Where(o => !hopp.Contains(o.Adresse) && Treffer(o, ord, ordMedMellomrom))
                // De du har skrevet til, kommer alltid først (som iPhone/Mac 15.12.2026)
                .OrderByDescending(o => o.Skrevet > 0)
                .ThenByDescending(o => o.Sok.StartsWith(sok, StringComparison.Ordinal) || o.Sok.Contains(medMellomrom, StringComparison.Ordinal))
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
