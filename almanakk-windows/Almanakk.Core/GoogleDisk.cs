using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>Møtenotater og filer i Google Disk. Krever drive.file; uten den gir kallene <see cref="GoogleFeiltype.ManglerTilgang"/>.</summary>
public sealed partial class GoogleDisk(GoogleNett nett, string mappe)
{
    private const long Maks = 100_000_000;
    private const string Felt = "id,name,mimeType,webViewLink,iconLink", Filer = "https://www.googleapis.com/drive/v3/files";
    private readonly string _mapper = Path.Combine(mappe, "disk-mapper.json");

    // ---- Lenke: krever ingen tilgang ----

    [GeneratedRegex("/d/([A-Za-z0-9_-]{10,})")] private static partial Regex Dokumentid();

    /// <summary>Et vedlegg fra en lenke Tor limer inn. Null når det ikke er en nettadresse.</summary>
    public static Vedlegg? FraLenke(string tekst, string tittel = "")
    {
        string t = tekst.Trim();
        if (!Uri.TryCreate(t, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https") || u.Host == "") return null;
        string vert = u.Host.ToLowerInvariant();
        bool google = new[] { "google.com", "googleusercontent.com" }.Any(v => vert == v || vert.EndsWith("." + v));
        if (!google) return new(tittel == "" ? u.Host : tittel, t);
        string? id = Dokumentid().Match(t) is { Success: true } m ? m.Groups[1].Value
            : u.Query.TrimStart('?').Split('&').FirstOrDefault(p => p.StartsWith("id="))?[3..];
        var (mime, navn) = t.Contains("/document/") ? ("application/vnd.google-apps.document", "Google-dokument")
            : t.Contains("/spreadsheets/") ? ("application/vnd.google-apps.spreadsheet", "Google-regneark")
            : t.Contains("/presentation/") ? ("application/vnd.google-apps.presentation", "Google-presentasjon") : ((string?)null, "Fil fra Google Disk");
        return new(tittel == "" ? navn : tittel, t, mime, null, string.IsNullOrEmpty(id) ? null : Uri.UnescapeDataString(id));
    }

    // ---- Møtenotater ----

    /// <param name="delMed">Adressene som skal kunne redigere. Google sender dem ikke e-post.</param>
    public async Task<(Vedlegg Vedlegg, IReadOnlyList<string> IkkeDelt)> LagMotenotaterAsync(Utkast u, Guid konto, IEnumerable<string> delMed, CancellationToken avbryt = default)
    {
        string tittel = u.Tittel == "" ? "Møte" : u.Tittel, navn = $"Møtenotater – {tittel} – {Norsk.Dato(u.Start, "d. MMM yyyy")}";
        string id;
        var fil = await LastOppAsync(navn, Encoding.UTF8.GetBytes(Html(u, tittel)), "text/html", "application/vnd.google-apps.document", null, konto, avbryt).ConfigureAwait(false);
        id = fil.Str("id") ?? throw new GoogleFeil(GoogleFeiltype.Server, "Google Disk svarte uten fila.");
        var feilet = await Task.WhenAll(delMed.Select(e => e.ToLowerInvariant()).Distinct().Select(async e =>
        {
            try
            {
                await nett.SendAsync(konto, Googledel.DiskSkriv, HttpMethod.Post, $"{Filer}/{Uri.EscapeDataString(id)}/permissions?sendNotificationEmail=false",
                    new JsonObject { ["role"] = "writer", ["type"] = "user", ["emailAddress"] = e }, avbryt).ConfigureAwait(false);
                return null;
            }
            catch (GoogleFeil) { return e; }
        })).ConfigureAwait(false);
        return (LagVedlegg(fil, navn), feilet.OfType<string>().Order(StringComparer.Ordinal).ToList());
    }

    internal static string Html(Utkast u, string tittel)
    {
        static string E(string s) => s.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;");
        string naar = Norsk.StorForst(Norsk.Dato(u.Start, u.HeleDagen ? "EEEE d. MMMM yyyy" : "EEEE d. MMMM yyyy 'kl.' HH:mm") + (u.HeleDagen ? "" : "–" + Norsk.Klokke(u.Slutt)));
        var gjester = u.Gjester.ToList();
        return $"<html><body><h1>{E(tittel)}</h1><p><b>Når:</b> {E(naar)}</p>"
            + (u.Sted == "" ? "" : $"<p><b>Hvor:</b> {E(u.Sted)}</p>")
            + (gjester.Count == 0 ? "" : $"<p><b>Deltakere:</b> {string.Join(", ", gjester.Select(d => E(d.Visningsnavn)))}</p>")
            + "<h2>Saksliste</h2><ul><li></li></ul><h2>Notater</h2><p></p><h2>Vedtak</h2><ul><li></li></ul><h2>Oppgaver</h2><ul><li>☐ </li></ul></body></html>";
    }

    // ---- Opplasting ----

    public async Task<Vedlegg> LastOppAsync(string filsti, Guid konto, CancellationToken avbryt = default)
    {
        byte[] data;
        try
        {
            if (new FileInfo(filsti).Length > Maks) throw new GoogleFeil(GoogleFeiltype.Server, "Filen er for stor (maks 100 MB).");
            data = await File.ReadAllBytesAsync(filsti, avbryt).ConfigureAwait(false);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new GoogleFeil(GoogleFeiltype.Server, "Filen kunne ikke leses.", indre: e); }
        string navn = Path.GetFileName(filsti), type = MimeType(Path.GetExtension(filsti));
        string? forelder = await VedleggsmappeAsync(konto, avbryt).ConfigureAwait(false);
        JsonNode? fil;
        try { fil = await LastOppAsync(navn, data, type, null, forelder, konto, avbryt).ConfigureAwait(false); }
        catch (GoogleFeil f) when (f.Status == 404 && forelder != null)
        {
            // Tor har slettet mappa i Disk: legg fila øverst, og lag mappa på nytt neste gang
            Husk(konto, null);
            fil = await LastOppAsync(navn, data, type, null, null, konto, avbryt).ConfigureAwait(false);
        }
        return LagVedlegg(fil, navn);
    }

    private void Husk(Guid konto, string? id)
    {
        lock (_mapper)
        {
            var alle = Js.LesFil<Dictionary<Guid, string>>(_mapper) ?? [];
            if (id == null) alle.Remove(konto); else alle[konto] = id;
            Js.SkrivFil(_mapper, alle);
        }
    }

    private async Task<string?> VedleggsmappeAsync(Guid konto, CancellationToken avbryt)
    {
        if (Js.LesFil<Dictionary<Guid, string>>(_mapper)?.GetValueOrDefault(konto) is { } id) return id;
        try
        {
            var svar = Js.Les(await nett.SendAsync(konto, Googledel.DiskSkriv, HttpMethod.Post, Filer + "?fields=id",
                new JsonObject { ["name"] = "Almanakk-vedlegg", ["mimeType"] = "application/vnd.google-apps.folder" }, avbryt).ConfigureAwait(false));
            if (svar.Str("id") is { } ny) { Husk(konto, ny); return ny; }
        }
        catch (GoogleFeil f) when (f.Type is not (GoogleFeiltype.ManglerTilgang or GoogleFeiltype.MaaLoggeInn)) { /* uten mappe går det også */ }
        return null;
    }

    private async Task<JsonNode?> LastOppAsync(string navn, byte[] data, string type, string? somType, string? forelder, Guid konto, CancellationToken avbryt)
    {
        var meta = new JsonObject { ["name"] = navn };
        if (somType != null) meta["mimeType"] = somType;
        if (forelder != null) meta["parents"] = new JsonArray(forelder);
        Uri? sted;
        using (var svar = await nett.RaaAsync(konto, Googledel.DiskSkriv, () =>
        {
            var r = new HttpRequestMessage(HttpMethod.Post, "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=" + Felt)
            {
                Content = new StringContent(meta.ToJsonString(Js.Valg), Encoding.UTF8, "application/json"),
            };
            r.Headers.Add("X-Upload-Content-Type", type);
            r.Headers.Add("X-Upload-Content-Length", data.Length.ToString());
            return r;
        }, null, avbryt).ConfigureAwait(false)) sted = svar.Melding.Headers.Location;
        // Nøkkelen skal bare til Google
        if (sted is not { IsAbsoluteUri: true, Scheme: "https" } || !sted.Host.EndsWith(".googleapis.com")) throw new GoogleFeil(GoogleFeiltype.Server, "Google Disk ga ingen adresse for opplastingen.");
        return Js.Les(await nett.SendAsync(konto, Googledel.DiskSkriv, () =>
        {
            var r = new HttpRequestMessage(HttpMethod.Put, sted) { Content = new ByteArrayContent(data) };
            r.Content.Headers.ContentType = MediaTypeHeaderValue.Parse(type);
            return r;
        }, avbryt, TimeSpan.FromSeconds(120)).ConfigureAwait(false));
    }

    private static Vedlegg LagVedlegg(JsonNode? f, string navn)
    {
        string id = f.Str("id") ?? throw new GoogleFeil(GoogleFeiltype.Server, "Google Disk svarte uten fila.");
        return new(f.Str("name") ?? navn, f.Str("webViewLink") ?? $"https://drive.google.com/file/d/{id}/view", f.Str("mimeType"), f.Str("iconLink"), id);
    }

    internal static string MimeType(string endelse) => endelse.TrimStart('.').ToLowerInvariant() switch
    {
        "pdf" => "application/pdf", "png" => "image/png", "jpg" or "jpeg" => "image/jpeg", "heic" => "image/heic", "gif" => "image/gif",
        "txt" => "text/plain", "md" => "text/markdown", "csv" => "text/csv", "doc" => "application/msword",
        "docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "xls" => "application/vnd.ms-excel",
        "xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "ppt" => "application/vnd.ms-powerpoint",
        "pptx" => "application/vnd.openxmlformats-officedocument.presentationml.presentation", "zip" => "application/zip",
        "mp4" or "m4v" => "video/mp4", "mov" => "video/quicktime", "m4a" => "audio/mp4", "mp3" => "audio/mpeg", _ => "application/octet-stream",
    };
}

/// <summary>Knappene for vedlegg, i skjemaet og i hendelsen. Feil går i banneret; mangler tilgangen, står det ved knappen.</summary>
public sealed class Vedleggshandling(GoogleDisk disk, Kalenderlager lager, GoogleNett nett)
{
    public bool Jobber { get; private set; }
    public event Action? Endret;

    /// <summary>Forklaringen når kontoen ikke kan lagre i Disk, ellers null. Lenker virker uansett.</summary>
    public string? Mangler(Guid konto) => nett.Tilgang.Tekst(konto, Googledel.DiskSkriv);

    public Task<Vedlegg?> MotenotaterAsync(Utkast u, Guid konto, bool delMedDeltakerne) => Kjor(async () =>
    {
        var (v, ikkeDelt) = await disk.LagMotenotaterAsync(u, konto, delMedDeltakerne ? u.Gjester.Select(d => d.Epost) : []);
        if (ikkeDelt.Count > 0)
            lager.MeldFeil("Møtenotatene er laget, men disse fikk ikke tilgang: " + string.Join(", ", ikkeDelt), tjeneste: "Google Disk", sted: "vedlegg-deling");
        return v;
    });

    public Task<Vedlegg?> FilAsync(string sti, Guid konto) => Kjor(async () => (Vedlegg?)await disk.LastOppAsync(sti, konto));

    private async Task<Vedlegg?> Kjor(Func<Task<Vedlegg?>> jobb)
    {
        if (Jobber) return null;
        Jobber = true;
        Endret?.Invoke();
        try { return await jobb(); }
        catch (GoogleFeil f)
        {
            if (f.Type != GoogleFeiltype.ManglerTilgang) lager.MeldFeil(f.Message, f, "Google Disk", "vedlegg");
            return null;
        }
        finally { Jobber = false; Endret?.Invoke(); }
    }
}
