using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

namespace Brev.Win.Services
{
    /// <summary>
    /// Feilmeldinger lagres i Supabase-tabellen <c>app_feil</c>, så Claude kan finne dem igjen etterpå –
    /// som Brev på iPhone og Mac (brev-ios/Brev/Services/Feillogg.swift). Raden får app = «brev» og
    /// plattform = «windows». Uten nett, eller når databasen ikke tar imot ennå, ligger feilen i
    /// %LOCALAPPDATA%\Brev\feil-ventende og sendes neste gang. Kaster aldri, og stopper aldri appen.
    /// Bare feilteksten sendes – ingen e-post, passord eller annet innhold.
    /// </summary>
    public static class Feillogg
    {
        // Prosjekt-adressen og den publiserbare nøkkelen er de samme som i iPhone-appen
        // (felles/Sources/Felles/Supabase.swift). Nøkkelen er laget for å ligge i apper; tabellen tar bare
        // imot nye rader fra den (RLS-policyen feil_inn), den kan ikke lese noe.
        private const string Adresse = "https://oqdjxiokzjepznvhbvkn.supabase.co/rest/v1/app_feil";
        private const string Nokkel = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH";

        private const int MaksVentende = 200;
        private const int DagerSomBeholdes = 30;

        private static readonly HttpClient Klient = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        private static readonly object SendLaas = new object();
        private static Task? _pagaende;

        private static string Mappe { get; } = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "feil-ventende");

        /// <summary>
        /// Lagrer feilen og sender den i bakgrunnen. <paramref name="sted"/>: hvor i appen (f.eks. «Sending»),
        /// <paramref name="melding"/>: det Tor fikk se, <paramref name="detaljer"/>: kode, rå feiltekst o.l.
        /// Kan kalles fra en hvilken som helst tråd.
        /// </summary>
        public static void Send(string sted, string melding, IDictionary<string, string>? detaljer = null)
        {
            try
            {
                var rad = new Dictionary<string, object>
                {
                    ["app"] = "brev",
                    ["plattform"] = "windows",
                    ["versjon"] = Versjon(),
                    ["sted"] = Kutt(sted, 200),
                    ["melding"] = Kutt(melding, 1500),
                    ["detaljer"] = (detaljer ?? new Dictionary<string, string>())
                        .ToDictionary(p => p.Key, p => Kutt(p.Value ?? "", 3000)),
                    ["tid"] = DateTimeOffset.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture),
                };
                Directory.CreateDirectory(Mappe);
                // Tidspunktet først i navnet, så de sendes i riktig rekkefølge
                string navn = DateTime.UtcNow.ToString("yyyyMMddHHmmssfff", CultureInfo.InvariantCulture) + "-" + Guid.NewGuid().ToString("N") + ".json";
                File.WriteAllText(Path.Combine(Mappe, navn), JsonSerializer.Serialize(rad), Encoding.UTF8);
            }
            catch
            {
                // Får vi ikke lagret feilen, står den fortsatt i loggfila
                return;
            }
            _ = SendLagredeAsync();
        }

        /// <summary>
        /// Sender feil som venter (ved oppstart og etter hver nye). Bare én sending om gangen: pågår en,
        /// gis den tilbake, så den som venter, venter på den.
        /// </summary>
        public static Task SendLagredeAsync()
        {
            lock (SendLaas)
            {
                if (_pagaende is { IsCompleted: false })
                {
                    return _pagaende;
                }
                _pagaende = Task.Run(SendAlleAsync);
                return _pagaende;
            }
        }

        private static async Task SendAlleAsync()
        {
            try
            {
                if (!Directory.Exists(Mappe))
                {
                    return;
                }
                List<string> filer = Directory.GetFiles(Mappe, "*.json").OrderBy(f => Path.GetFileName(f), StringComparer.Ordinal).ToList();

                // Ikke la køen vokse for alltid (f.eks. når databasen avviser i lang tid)
                foreach (string gammel in filer.Where(f => File.GetLastWriteTimeUtc(f) < DateTime.UtcNow.AddDays(-DagerSomBeholdes))
                             .Concat(filer.Take(Math.Max(0, filer.Count - MaksVentende))).Distinct().ToList())
                {
                    Slett(gammel);
                    filer.Remove(gammel);
                }

                // Med Tors innlogging, så databasen merker radene som hans (app_feil.fra_eier, sikkerhetsfunn 21.12.2026)
                string? tilgang = filer.Count > 0 ? await Kontohenting.Synk.TilgangEllerNullAsync().ConfigureAwait(false) : null;

                foreach (string fil in filer)
                {
                    string json;
                    try
                    {
                        json = File.ReadAllText(fil, Encoding.UTF8);
                    }
                    catch
                    {
                        Slett(fil);
                        continue;
                    }

                    HttpStatusCode kode = 0;
                    for (int forsok = 0; forsok < 2; forsok++)
                    {
                        try
                        {
                            using var foresporsel = new HttpRequestMessage(HttpMethod.Post, Adresse)
                            {
                                Content = new StringContent(json, Encoding.UTF8, "application/json"),
                            };
                            foresporsel.Headers.TryAddWithoutValidation("apikey", Nokkel);
                            if (tilgang != null) foresporsel.Headers.TryAddWithoutValidation("Authorization", "Bearer " + tilgang);
                            foresporsel.Headers.TryAddWithoutValidation("Prefer", "return=minimal");
                            using HttpResponseMessage svar = await Klient.SendAsync(foresporsel).ConfigureAwait(false);
                            kode = svar.StatusCode;
                        }
                        catch
                        {
                            return; // Uten nett: prøv neste gang
                        }
                        // Utløpt innlogging: send anonymt i stedet for å miste feilen
                        if (kode == HttpStatusCode.Unauthorized && tilgang != null) { tilgang = null; continue; }
                        break;
                    }

                    int tall = (int)kode;
                    if (tall >= 200 && tall < 300)
                    {
                        Slett(fil);
                    }
                    else if (kode == HttpStatusCode.Unauthorized || kode == HttpStatusCode.Forbidden)
                    {
                        // Databasen tar ikke imot fra Windows ennå (policyen) – behold feilene til den gjør det
                        return;
                    }
                    else if (tall >= 400 && tall < 500)
                    {
                        Slett(fil); // Raden er ugyldig og blir aldri godtatt
                    }
                    else
                    {
                        return; // Serverfeil: prøv neste gang
                    }
                }
            }
            catch
            {
                // Aldri gjøre vondt verre
            }
        }

        private static void Slett(string fil)
        {
            try
            {
                File.Delete(fil);
            }
            catch
            {
                // Prøves igjen neste gang
            }
        }

        private static string Versjon()
        {
            try
            {
                return UpdateService.Felles.DenneVersjonen;
            }
            catch
            {
                return "?";
            }
        }

        private static string Kutt(string tekst, int maks) =>
            tekst.Length <= maks ? tekst : tekst.Substring(0, maks);
    }
}
