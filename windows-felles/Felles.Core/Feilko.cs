using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>
/// Feilmeldinger lagres i Supabase-tabellen <c>app_feil</c> (plattform = «windows»), så Claude finner dem igjen. Hver feil
/// legges først i en kø på disken og sendes i bakgrunnen; uten nett ligger den der til neste gang. Kaster aldri.
/// Bare feilteksten sendes – aldri passord, nøkler eller innhold.
///
/// Appnavnet må stå i regelen <c>feil_inn</c> i databasen, ellers avvises alt. «gjoreliste» og «budsjett» står der.
/// </summary>
public sealed class Feilko
{
    private const int MaksVentende = 200;
    private const int DagerSomBeholdes = 30;
    /// <summary>Så mange avvisninger på rad betyr at databasen ikke tar imot fra appen, ikke at én rad er feil.</summary>
    private const int MaksAvvist = 3;

    private static readonly TimeSpan Frist = TimeSpan.FromSeconds(15);

    private readonly string _app;
    private readonly string _mappe;
    private readonly Func<string> _versjon;
    private readonly Func<CancellationToken, Task<string?>>? _tilgang;
    private readonly HttpClient _http;
    private readonly string _adresse;
    private readonly object _laas = new();
    private Task? _pagaende;
    private bool _nye;

    /// <param name="app">Navnet i app_feil, for eksempel «gjoreliste» eller «budsjett».</param>
    /// <param name="mappe">Køen på disken, vanligvis <see cref="Appmapper.VentendeFeil"/>.</param>
    /// <param name="tilgang">Innloggingen, så databasen merker radene som Tors (fra_eier). Uten den sendes de anonymt.</param>
    public Feilko(string app, string mappe, Func<string> versjon, Func<CancellationToken, Task<string?>>? tilgang = null,
        HttpMessageHandler? handler = null, string? adresse = null)
    {
        _app = app;
        _mappe = mappe;
        _versjon = versjon;
        _tilgang = tilgang;
        _http = handler == null ? new HttpClient() : new HttpClient(handler, disposeHandler: false);
        _http.Timeout = Frist;
        _adresse = (adresse ?? Supabaseprosjekt.Adresse).TrimEnd('/') + "/rest/v1/app_feil";
    }

    /// <summary>Lagrer feilen og sender den i bakgrunnen. Kan kalles fra alle tråder.</summary>
    /// <param name="sted">Hvor i appen, for eksempel «Lagre gjøremål».</param>
    /// <param name="melding">Det Tor fikk se.</param>
    /// <param name="detaljer">Kode, rå feiltekst og lignende.</param>
    public void Send(string sted, string melding, IReadOnlyDictionary<string, string>? detaljer = null)
    {
        try
        {
            var rad = new Dictionary<string, object>
            {
                ["app"] = _app,
                ["plattform"] = "windows",
                ["versjon"] = Versjon(),
                ["sted"] = Kutt(sted, 200),
                // Databasen tar høyst 4000 byte i meldingen og 20 000 i detaljene
                ["melding"] = Kutt(melding, 3000),
                ["detaljer"] = (detaljer ?? new Dictionary<string, string>()).Take(5).ToDictionary(p => Kutt(p.Key, 100), p => Kutt(p.Value, 3000)),
                ["tid"] = DateTimeOffset.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture),
            };
            // Tidspunktet først i navnet, så de sendes i riktig rekkefølge. Atomisk, så en sending som går, aldri leser en halv fil.
            string navn = DateTime.UtcNow.ToString("yyyyMMddHHmmssfff", CultureInfo.InvariantCulture) + "-" + Guid.NewGuid().ToString("N") + ".json";
            Atomisk.Skriv(Path.Combine(_mappe, navn), JsonSerializer.Serialize(rad));
        }
        catch
        {
            return; // Får vi ikke lagret feilen, står den fortsatt i loggfila
        }
        _ = SendLagredeAsync();
    }

    /// <summary>
    /// Sender det som venter (ved oppstart, etter innlogging og etter hver nye feil). Bare én sending om gangen; kommer det
    /// en ny feil mens den går, tas den med før den er ferdig.
    /// </summary>
    public Task SendLagredeAsync()
    {
        lock (_laas)
        {
            _nye = true;
            return _pagaende ??= Task.Run(TomAsync);
        }
    }

    private async Task TomAsync()
    {
        while (true)
        {
            lock (_laas)
            {
                if (!_nye)
                {
                    _pagaende = null;
                    return;
                }
                _nye = false;
            }
            try { await SendAlleAsync().ConfigureAwait(false); }
            catch { /* aldri gjøre vondt verre */ }
        }
    }

    private async Task SendAlleAsync()
    {
        if (!Directory.Exists(_mappe)) return;
        List<string> filer = Directory.GetFiles(_mappe, "*.json").OrderBy(Path.GetFileName, StringComparer.Ordinal).ToList();

        // Ikke la køen vokse for alltid
        foreach (string gammel in filer.Where(f => File.GetLastWriteTimeUtc(f) < DateTime.UtcNow.AddDays(-DagerSomBeholdes))
                     .Concat(filer.Take(Math.Max(0, filer.Count - MaksVentende))).Distinct().ToList())
        {
            Slett(gammel);
            filer.Remove(gammel);
        }
        if (filer.Count == 0) return;

        string? tilgang = _tilgang == null ? null : await _tilgang(CancellationToken.None).ConfigureAwait(false);
        int avvist = 0;
        foreach (string fil in filer)
        {
            string json;
            try
            {
                json = await File.ReadAllTextAsync(fil).ConfigureAwait(false);
            }
            catch
            {
                continue; // låst akkurat nå: neste gang
            }

            int kode = await PostAsync(json, tilgang).ConfigureAwait(false);
            if (kode == 401 && tilgang != null)
            {
                // Utløpt innlogging: send anonymt i stedet for å miste feilen
                tilgang = null;
                kode = await PostAsync(json, null).ConfigureAwait(false);
            }

            if (kode is >= 200 and < 300)
            {
                Slett(fil);
                avvist = 0;
            }
            else if (kode is 401 or 403)
            {
                // Avvist av regelen i databasen: behold feilen, men la den ikke stenge for de andre
                if (++avvist >= MaksAvvist) return;
            }
            else if (kode is 408 or 429 or 0 or >= 500)
            {
                return; // Uten nett, opptatt eller nede: prøv neste gang
            }
            else
            {
                Slett(fil); // Raden er ugyldig og blir aldri godtatt
            }
        }
    }

    /// <summary>Statuskoden, eller 0 uten kontakt.</summary>
    private async Task<int> PostAsync(string json, string? tilgang)
    {
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Post, _adresse)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json"),
            };
            req.Headers.TryAddWithoutValidation("apikey", Supabaseprosjekt.Nokkel);
            if (tilgang != null) req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + tilgang);
            req.Headers.TryAddWithoutValidation("Prefer", "return=minimal");
            using HttpResponseMessage svar = await _http.SendAsync(req).ConfigureAwait(false);
            return (int)svar.StatusCode;
        }
        catch
        {
            return 0;
        }
    }

    private static void Slett(string fil)
    {
        try { File.Delete(fil); }
        catch { /* prøves igjen neste gang */ }
    }

    private string Versjon()
    {
        try { return _versjon(); }
        catch { return "?"; }
    }

    /// <summary>Høyst så mange byte i UTF-8, uten å dele et tegn.</summary>
    internal static string Kutt(string? tekst, int maksBytes)
    {
        tekst ??= "";
        if (Encoding.UTF8.GetByteCount(tekst) <= maksBytes) return tekst;
        int bytes = 0, slutt = 0;
        foreach (Rune r in tekst.EnumerateRunes())
        {
            if (bytes + r.Utf8SequenceLength > maksBytes) break;
            bytes += r.Utf8SequenceLength;
            slutt += r.Utf16SequenceLength;
        }
        return tekst[..slutt];
    }
}
