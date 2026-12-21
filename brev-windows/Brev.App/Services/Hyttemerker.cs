using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Merket «Til Lillebu» / «Til Granholtet» på raden i lista (som Brev iPhone/Mac 21.12.2026): hytteregninger som
    /// Claude Haiku har foreslått sendt videre til hyttekomiteen. Brev på Windows spør ikke Haiku for å vise merket –
    /// det leser svarene som alt ligger i brev_fiken_vurdering (fra iPhone, Mac eller en e-post som er åpnet her).
    /// Brukes bare fra vindustråden.
    /// </summary>
    public static class Hyttemerker
    {
        private static readonly Dictionary<string, string> Hytter = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private static DateTime _sistHentet = DateTime.MinValue;
        private static bool _henter;

        /// <summary>Sendes når merkene er endret (radene i lista tegnes på nytt).</summary>
        public static event EventHandler? Endret;

        private static string Ren(string? nokkel) => (nokkel ?? "").Trim().Trim('<', '>');

        /// <summary>«  · Til Lillebu» for raden, eller tom tekst.</summary>
        public static string For(MessageSummary epost)
        {
            if (Hytter.Count == 0 || string.IsNullOrWhiteSpace(epost.MessageId))
            {
                return "";
            }
            return Hytter.TryGetValue(Ren(epost.MessageId), out string? hytte) ? "  · Til " + hytte : "";
        }

        /// <summary>Haiku har nettopp svart for en e-post som er åpnet her.</summary>
        public static void Sett(string nokkel, string hytte)
        {
            string navn = Navn(hytte);
            string ren = Ren(nokkel);
            if (ren.Length == 0 || (Hytter.TryGetValue(ren, out string? fra) && fra == navn))
            {
                return;
            }
            Hytter[ren] = navn;
            Endret?.Invoke(null, EventArgs.Empty);
        }

        private static string Navn(string hytte) =>
            hytte.Length == 0 ? hytte : char.ToUpperInvariant(hytte[0]) + hytte.Substring(1).ToLowerInvariant();

        /// <summary>Henter svarene som ligger i databasen (høyst hvert kvarter). Stille ved feil.</summary>
        public static async Task HentAsync()
        {
            if (_henter || !Kontohenting.ErInnlogget || DateTime.UtcNow - _sistHentet < TimeSpan.FromMinutes(15))
            {
                return;
            }
            _henter = true;
            try
            {
                string svar = await Kontohenting.Synk.RestHentAsync(
                    "brev_fiken_vurdering?select=nokkel,hytte&videre_til_hytte=is.true&hytte=not.is.null&order=laget.desc&limit=300");
                _sistHentet = DateTime.UtcNow;
                bool endret = false;
                using JsonDocument json = JsonDocument.Parse(svar);
                if (json.RootElement.ValueKind == JsonValueKind.Array)
                {
                    foreach (JsonElement e in json.RootElement.EnumerateArray())
                    {
                        string nokkel = e.TryGetProperty("nokkel", out JsonElement n) && n.ValueKind == JsonValueKind.String ? Ren(n.GetString()) : "";
                        string hytte = e.TryGetProperty("hytte", out JsonElement h) && h.ValueKind == JsonValueKind.String ? h.GetString() ?? "" : "";
                        if (nokkel.Length == 0 || hytte.Length == 0 || hytte == "ingen")
                        {
                            continue;
                        }
                        string navn = Navn(hytte);
                        if (!Hytter.TryGetValue(nokkel, out string? fra) || fra != navn)
                        {
                            Hytter[nokkel] = navn;
                            endret = true;
                        }
                    }
                }
                if (endret)
                {
                    Endret?.Invoke(null, EventArgs.Empty);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente hyttemerkene", feil);
            }
            finally
            {
                _henter = false;
            }
        }
    }
}
