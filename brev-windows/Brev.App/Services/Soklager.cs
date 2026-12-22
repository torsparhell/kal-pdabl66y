using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Det lokale lageret i appen (som iPhone/Mac 21.12.2026): de 1000 nyeste e-postene per konto (innboks, arkiv og
    /// sendt) ligger på PC-en med hode og tekst, uten bilder og vedlegg, så søket finner dem med en gang.
    /// Fylles i bakgrunnen, én e-post om gangen, så det Tor åpner selv slipper til imellom. Ikke på målt nett.
    /// Fila ligger i %LOCALAPPDATA%\Brev\sok\ (buffer – kan slettes, bygges opp igjen).
    /// </summary>
    public static class Soklager
    {
        /// <summary>Hvor mange e-poster per konto som ligger lokalt.</summary>
        public const int PerKonto = 1000;

        private static readonly object Laas = new object();
        private static EpostLager? _lager;
        private static bool _feilet;
        private static int _fyller;
        private static DateTime _sistFylt = DateTime.MinValue;

        /// <summary>Sendes (fra en bakgrunnstråd) når lageret har fått mer i seg.</summary>
        public static event EventHandler? Endret;

        private static string Fil => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "sok", "epost.db");

        /// <summary>Lageret, eller null når fila ikke kunne åpnes (da virker søket som før, bare uten lageret).</summary>
        public static EpostLager? Lager
        {
            get
            {
                lock (Laas)
                {
                    if (_lager != null || _feilet)
                    {
                        return _lager;
                    }
                    try
                    {
                        _lager = new EpostLager(Fil);
                    }
                    catch (Exception feil)
                    {
                        _feilet = true;
                        Logg.Feil("Åpne det lokale lageret", feil);
                        Feillogg.Send("Lokalt lager", Feiltekst.Norsk(feil), new Dictionary<string, string> { ["feil"] = feil.ToString() });
                    }
                    return _lager;
                }
            }
        }

        /// <summary>Hodene til e-post som nettopp er hentet (innboksen, en postkasse, søketreff) legges i lageret.</summary>
        public static void Legg(IEnumerable<MessageSummary> eposter)
        {
            List<MessageSummary> kopi = eposter.Where(m => !KladdLager.ErLokal(m)).ToList();
            if (kopi.Count == 0)
            {
                return;
            }
            _ = Task.Run(() =>
            {
                try
                {
                    Lager?.LagreHoder(kopi);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Legge hoder i det lokale lageret", feil);
                }
            });
        }

        /// <summary>Teksten til en e-post Tor har åpnet legges i lageret (da trengs den ikke hentes en gang til).</summary>
        public static void LeggTekst(MessageSummary epost, MessageBody innhold)
        {
            if (KladdLager.ErLokal(epost) || epost.IsDraft)
            {
                return;
            }
            _ = Task.Run(() =>
            {
                try
                {
                    Lager?.LagreTekst(epost, innhold.Text, innhold.Html);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Legge tekst i det lokale lageret", feil);
                }
            });
        }

        /// <summary>Det som er lagret av e-posten (tekst og HTML uten bilder), til leseren når serveren ikke svarer.</summary>
        public static MessageBody? Innhold(MessageSummary epost)
        {
            try
            {
                if (Lager?.Innhold(epost) is (var tekst, var html))
                {
                    return new MessageBody { Text = tekst, Html = html };
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese fra det lokale lageret", feil);
            }
            return null;
        }

        /// <summary>Søker i lageret (på en bakgrunnstråd).</summary>
        public static Task<List<MessageSummary>> SokAsync(Sokesporsmal sporsmal, int maks = 200) =>
            Task.Run(() =>
            {
                try
                {
                    return Lager?.Sok(sporsmal, maks) ?? new List<MessageSummary>();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Søke i det lokale lageret", feil);
                    return new List<MessageSummary>();
                }
            });

        /// <summary>Koster nettet penger eller er det begrenset (mobilnett, «målt tilkobling»)? Da fylles ikke lageret.</summary>
        private static bool MaaltNett()
        {
            try
            {
                var profil = global::Windows.Networking.Connectivity.NetworkInformation.GetInternetConnectionProfile();
                if (profil == null)
                {
                    return true; // Uten nett er det ingenting å hente
                }
                var kost = profil.GetConnectionCost();
                return kost.NetworkCostType != global::Windows.Networking.Connectivity.NetworkCostType.Unrestricted
                    || kost.Roaming || kost.OverDataLimit;
            }
            catch
            {
                return false;
            }
        }

        /// <summary>
        /// Fyller lageret i bakgrunnen: hodene til de 1000 nyeste per konto, og så teksten til dem som mangler den.
        /// Kjøres høyst hvert 20. minutt (og bare én om gangen). Stille ved feil – innboksen viser kontofeil selv.
        /// </summary>
        public static void FyllIBakgrunnen(bool tving = false)
        {
            if (!tving && DateTime.UtcNow - _sistFylt < TimeSpan.FromMinutes(20))
            {
                return;
            }
            if (Interlocked.Exchange(ref _fyller, 1) == 1)
            {
                return;
            }
            _sistFylt = DateTime.UtcNow;
            _ = Task.Run(async () =>
            {
                try
                {
                    await FyllAsync();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Fylle det lokale lageret", feil);
                }
                finally
                {
                    Interlocked.Exchange(ref _fyller, 0);
                }
            });
        }

        private static async Task FyllAsync()
        {
            EpostLager? lager = Lager;
            if (lager == null || MaaltNett())
            {
                return;
            }
            // Bakerst i køen hos hver konto: det Tor åpner og innboksen går alltid foran
            using IDisposable prioritet = MailService.Med(MailPrioritet.Bakgrunn);
            IReadOnlyList<Account> kontoer = Epost.Alle.ToList();
            lager.BeholdKontoer(kontoer.Select(k => k.Id).ToList());

            foreach (Account konto in kontoer)
            {
                // Hodene: innboks, arkiv (Gmail: «All Mail») og sendt – de 1000 nyeste til sammen, hver e-post én gang
                var nyeste = new Dictionary<string, MessageSummary>(StringComparer.Ordinal);
                foreach (MailFolderKind mappe in new[] { MailFolderKind.Archive, MailFolderKind.Sent, MailFolderKind.Inbox })
                {
                    try
                    {
                        // I biter på 250, så annet slipper til imellom
                        for (int hoppet = 0; hoppet < PerKonto; hoppet += 250)
                        {
                            IReadOnlyList<MessageSummary> bit = await Epost.Tjeneste.FetchHeadersAsync(konto, mappe, 250, hoppet);
                            foreach (MessageSummary m in bit)
                            {
                                if (!m.IsDraft)
                                {
                                    nyeste[EpostLager.Nokkel(m)] = m; // innboksen sist: den plassen gjelder når e-posten ligger flere steder
                                }
                            }
                            if (bit.Count < 250)
                            {
                                break;
                            }
                        }
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Hente hoder til det lokale lageret (" + mappe + ")", feil);
                    }
                }
                if (nyeste.Count == 0)
                {
                    continue;
                }
                List<MessageSummary> utvalg = nyeste.Values.OrderByDescending(m => m.Date).Take(PerKonto).ToList();
                lager.LagreHoder(utvalg);
                lager.Behold(konto.Id, PerKonto);
                Endret?.Invoke(null, EventArgs.Empty);

                // Teksten: nyeste først, én e-post per kall, så det Tor gjør selv slipper til imellom
                HashSet<string> har = lager.MedTekst(konto.Id);
                int hentet = 0;
                int feilPaaRad = 0;
                foreach (MessageSummary m in utvalg)
                {
                    if (har.Contains(EpostLager.Nokkel(m)))
                    {
                        continue;
                    }
                    if (Epost.Finn(konto.Id) == null || MaaltNett())
                    {
                        break;
                    }
                    try
                    {
                        (string? tekst, string? html) = await Epost.Tjeneste.FetchTextAsync(konto, m);
                        lager.LagreTekst(m, tekst, html);
                        feilPaaRad = 0;
                        if (++hentet % 50 == 0)
                        {
                            Endret?.Invoke(null, EventArgs.Empty);
                        }
                    }
                    catch (MailException feil) when (feil.Kind == MailErrorKind.MessageMissing)
                    {
                        // Flyttet eller slettet siden hodene ble hentet – tas neste runde
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Hente tekst til det lokale lageret", feil);
                        if (++feilPaaRad >= 5)
                        {
                            break; // Kontoen svarer ikke nå – prøves igjen neste runde
                        }
                    }
                    await Task.Delay(40);
                }
                Endret?.Invoke(null, EventArgs.Empty);
            }
        }
    }
}
