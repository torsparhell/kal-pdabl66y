using System.Globalization;
using System.Net.Http;
using System.Text.Json.Nodes;

namespace Almanakk.Core;

/// <summary>En rad til kalenderloggen, også for slettede hendelser.</summary>
public sealed record Loggrad(string Id, string? Status, string? Tittel, string? Start, string? Slutt, string? Oppdatert, string? LagetAv);

/// <summary>Et tidsrom.</summary>
public readonly record struct Tidsrom(DateTimeOffset Start, DateTimeOffset Slutt)
{
    public bool Overlapper(DateTimeOffset fra, DateTimeOffset til) => Start < til && Slutt > fra;
}

/// <summary>
/// Google Calendar API. <c>send</c> er alltid et uttrykkelig valg: bare true gir e-post til deltakerne, og ingen
/// metode har den som standard.
/// </summary>
public interface IGoogleKalender
{
    Task<IReadOnlyList<Kalender>> KalendereAsync(Guid konto, CancellationToken avbryt = default);
    Task<IReadOnlyList<Hendelse>> HendelserAsync(Kalender k, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default);
    Task<IReadOnlyList<Hendelse>> SokAsync(Kalender k, string tekst, DateTimeOffset fra, DateTimeOffset til, int maks, CancellationToken avbryt = default);
    /// <summary>Én hendelse med reglene for gjentakelse (hovedhendelsen i en serie).</summary>
    Task<(Hendelse Hendelse, IReadOnlyList<string> Regler)> HentAsync(Kalender k, string id, CancellationToken avbryt = default);
    /// <summary>Hendelsen med alle feltene Google har, også dem appen ikke kjenner.</summary>
    Task<JsonObject> HentRaaAsync(Kalender k, string id, CancellationToken avbryt = default);
    /// <summary>Hvor mange forekomster som kommer før denne, også slettede (COUNT teller dem).</summary>
    Task<int> ForekomsterFoerAsync(Kalender k, string serie, Hendelse forekomst, CancellationToken avbryt = default);
    /// <summary>Ny hendelse. Samme <paramref name="id"/> ved et nytt forsøk gir aldri to.</summary>
    Task<Hendelse> OpprettAsync(Kalender k, JsonObject felt, bool send, string? id, CancellationToken avbryt = default);
    Task<Hendelse> EndreAsync(Kalender k, string id, JsonObject felt, bool send, CancellationToken avbryt = default);
    Task SlettAsync(Kalender k, string id, bool send, CancellationToken avbryt = default);
    /// <summary>Flytter til en annen kalender på samme konto.</summary>
    Task<Hendelse> FlyttAsync(Kalender fra, Kalender til, string id, bool send, CancellationToken avbryt = default);
    /// <summary>Når en kalender (et møterom) er opptatt. Kaster når den ikke kan leses; det er ikke det samme som ledig.</summary>
    Task<IReadOnlyList<Tidsrom>> OpptattAsync(Guid konto, string kalenderId, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default);
}

public sealed class GoogleKalender(GoogleNett nett) : IGoogleKalender
{
    private const string Base = "https://www.googleapis.com/calendar/v3";

    /// <summary>Kalles når en hel periode er hentet (kalenderloggen).</summary>
    public Action<Kalender, DateTimeOffset, DateTimeOffset, IReadOnlyList<Loggrad>>? Hentet { get; set; }
    /// <summary>Kalles når appen selv har endret noe: ny, endret eller slettet.</summary>
    public Action<Kalender, string, Loggrad>? Egen { get; set; }
    /// <summary>Google lagret, men svaret kunne ikke leses (feilloggen).</summary>
    public Action<Kalender, string>? UlestSvar { get; set; }

    private static string U(string s) => Uri.EscapeDataString(s);
    private static string Hendelsessti(Kalender k) => $"{Base}/calendars/{U(k.KalenderId)}/events";
    private static string Oppdatering(bool send) => "sendUpdates=" + (send ? "all" : "none");
    private Task<string> Send(Guid konto, HttpMethod m, string url, JsonNode? kropp, CancellationToken ct) => nett.SendAsync(konto, Googledel.Kalender, m, url, kropp, ct);

    public async Task<IReadOnlyList<Kalender>> KalendereAsync(Guid konto, CancellationToken avbryt = default)
    {
        var svar = Js.Les(await Send(konto, HttpMethod.Get, Base + "/users/me/calendarList?maxResults=250", null, avbryt).ConfigureAwait(false));
        return svar.Rader("items").Where(i => i.Str("id") != null).Select(i => new Kalender
        {
            KontoId = konto,
            KalenderId = i.Str("id")!,
            Navn = i.Str("summaryOverride") ?? i.Str("summary") ?? i.Str("id")!,
            Farge = i.Str("backgroundColor") ?? "#4285F4",
            KanSkrive = i.Str("accessRole") is "owner" or "writer",
            Primaer = i.Bool("primary") ?? false,
            Eier = i.Str("accessRole") == "owner",
        }).OrderBy(k => k.Primaer ? 0 : 1).ThenBy(k => k.Navn.ToLowerInvariant(), StringComparer.Ordinal).ToList();
    }

    public async Task<IReadOnlyList<Hendelse>> HendelserAsync(Kalender k, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default)
    {
        // Slettede tas med så kalenderloggen ser når noe ble slettet; de vises aldri. Avviser Google det, hentes det uten.
        try { return await PeriodeAsync(k, fra, til, true, avbryt).ConfigureAwait(false); }
        catch (GoogleFeil f) when (f.Type == GoogleFeiltype.Server && f.Status == 400) { return await PeriodeAsync(k, fra, til, false, avbryt).ConfigureAwait(false); }
    }

    private async Task<IReadOnlyList<Hendelse>> PeriodeAsync(Kalender k, DateTimeOffset fra, DateTimeOffset til, bool slettede, CancellationToken avbryt)
    {
        var ut = new List<Hendelse>();
        var logg = new List<Loggrad>();
        string? side = null;
        int sider = 0;
        do
        {
            string url = $"{Hendelsessti(k)}?timeMin={U(Js.Iso(fra))}&timeMax={U(Js.Iso(til))}&singleEvents=true&orderBy=startTime&maxResults=2500"
                + (slettede ? "&showDeleted=true" : "") + (side == null ? "" : "&pageToken=" + U(side));
            var svar = Js.Les(await Send(k.KontoId, HttpMethod.Get, url, null, avbryt).ConfigureAwait(false))
                ?? throw new GoogleFeil(GoogleFeiltype.Server, "Google Kalender svarte med noe appen ikke forsto.");
            foreach (var i in svar.Rader("items"))
            {
                if (LesHendelse(i, k) is { } h) ut.Add(h);
                if (Rad(i) is { } r) logg.Add(r);
            }
            side = svar.Str("nextPageToken");
        } while (side != null && ++sider < 10);
        if (side == null) Hentet?.Invoke(k, fra, til, logg);
        return ut;
    }

    public async Task<IReadOnlyList<Hendelse>> SokAsync(Kalender k, string tekst, DateTimeOffset fra, DateTimeOffset til, int maks, CancellationToken avbryt = default)
    {
        string url = $"{Hendelsessti(k)}?q={U(tekst)}&timeMin={U(Js.Iso(fra))}&timeMax={U(Js.Iso(til))}&singleEvents=true&orderBy=startTime&maxResults={maks}";
        var svar = Js.Les(await Send(k.KontoId, HttpMethod.Get, url, null, avbryt).ConfigureAwait(false));
        return svar.Rader("items").Select(i => LesHendelse(i, k)).OfType<Hendelse>().ToList();
    }

    public async Task<(Hendelse Hendelse, IReadOnlyList<string> Regler)> HentAsync(Kalender k, string id, CancellationToken avbryt = default)
    {
        var i = Js.Les(await Send(k.KontoId, HttpMethod.Get, Hendelsessti(k) + "/" + U(id), null, avbryt).ConfigureAwait(false));
        if (LesHendelse(i, k) is not { } h)
            throw i.Str("status") == "cancelled"
                ? new GoogleFeil(GoogleFeiltype.Server, "Google Kalender: hendelsen finnes ikke lenger.", 410)
                : new GoogleFeil(GoogleFeiltype.Server, "Google Kalender svarte med noe appen ikke forsto.");
        return (h, i.Rader("recurrence").OfType<JsonValue>().Select(v => v.ToString()).ToList());
    }

    public async Task<JsonObject> HentRaaAsync(Kalender k, string id, CancellationToken avbryt = default)
    {
        var i = Js.Les(await Send(k.KontoId, HttpMethod.Get, Hendelsessti(k) + "/" + U(id), null, avbryt).ConfigureAwait(false)) as JsonObject;
        if (i == null || i.Str("id") == null) throw new GoogleFeil(GoogleFeiltype.Server, "Google Kalender svarte med noe appen ikke forsto.");
        return i.Str("status") == "cancelled" ? throw new GoogleFeil(GoogleFeiltype.Server, "Google Kalender: hendelsen finnes ikke lenger.", 410) : i;
    }

    public async Task<int> ForekomsterFoerAsync(Kalender k, string serie, Hendelse forekomst, CancellationToken avbryt = default)
    {
        var alle = new List<(string? Id, DateTimeOffset? Start)>();
        string? side = null;
        int sider = 0;
        do
        {
            string url = $"{Hendelsessti(k)}/{U(serie)}/instances?showDeleted=true&maxResults=2500" + (side == null ? "" : "&pageToken=" + U(side));
            var svar = Js.Les(await Send(k.KontoId, HttpMethod.Get, url, null, avbryt).ConfigureAwait(false));
            alle.AddRange(svar.Rader("items").Select(i => (i.Str("id"), LesTid(i.Felt("originalStartTime")) ?? LesTid(i.Felt("start")))));
            side = svar.Str("nextPageToken");
        } while (side != null && ++sider < 5);
        var grense = alle.FirstOrDefault(a => a.Id == forekomst.HendelseId).Start ?? forekomst.OpprinneligStart;
        return alle.Count(a => a.Start < grense);
    }

    public async Task<Hendelse> OpprettAsync(Kalender k, JsonObject felt, bool send, string? id, CancellationToken avbryt = default)
    {
        // Tomme felt trengs bare ved endring
        felt = (JsonObject)felt.DeepClone();
        foreach (string n in new[] { "start", "end" })
            if (felt[n] is JsonObject t)
                foreach (string tom in t.Where(p => p.Value == null).Select(p => p.Key).ToList()) t.Remove(tom);
        if (id != null) felt["id"] = id;
        string url = $"{Hendelsessti(k)}?{Oppdatering(send)}&supportsAttachments=true" + (felt["conferenceData"] == null ? "" : "&conferenceDataVersion=1");
        try
        {
            string tekst;
            try { tekst = await Send(k.KontoId, HttpMethod.Post, url, felt, avbryt).ConfigureAwait(false); }
            catch (GoogleFeil f) when (f.Status == 400 && felt["conferenceData"] is JsonObject konferanse)
            {
                // Videomøtet kan ikke følge med til denne kontoen. Lenken virker likevel, så den legges i notatene
                felt.Remove("conferenceData");
                if (Videolenke(konferanse) is { } lenke && felt.Str("description")?.Contains(lenke) != true && felt.Str("location")?.Contains(lenke) != true)
                    felt["description"] = ((felt.Str("description") ?? "") + "\n\nVideomøte: " + lenke).Trim();
                tekst = await Send(k.KontoId, HttpMethod.Post, url.Replace("&conferenceDataVersion=1", ""), felt, avbryt).ConfigureAwait(false);
            }
            var svar = Js.Les(tekst);
            LoggEgen(k, "ny", svar);
            return Lagret(svar, k);
        }
        catch (GoogleFeil f) when (f.Status == 409 && id != null)
        {
            // Forrige forsøk kom fram selv om svaret ble borte. Ingen ny invitasjon sendes.
            return (await HentAsync(k, id, avbryt).ConfigureAwait(false)).Hendelse;
        }
    }

    public async Task<Hendelse> EndreAsync(Kalender k, string id, JsonObject felt, bool send, CancellationToken avbryt = default)
    {
        var svar = Js.Les(await Send(k.KontoId, HttpMethod.Patch, $"{Hendelsessti(k)}/{U(id)}?{Oppdatering(send)}&supportsAttachments=true", felt, avbryt).ConfigureAwait(false));
        LoggEgen(k, "endret", svar);
        return Lagret(svar, k);
    }

    public async Task SlettAsync(Kalender k, string id, bool send, CancellationToken avbryt = default)
    {
        try { await Send(k.KontoId, HttpMethod.Delete, $"{Hendelsessti(k)}/{U(id)}?{Oppdatering(send)}", null, avbryt).ConfigureAwait(false); }
        catch (GoogleFeil f) when (f.FinnesIkke) { return; }   // alt slettet
        Egen?.Invoke(k, "slettet", new(id, null, null, null, null, null, null));
    }

    public async Task<Hendelse> FlyttAsync(Kalender fra, Kalender til, string id, bool send, CancellationToken avbryt = default)
    {
        var svar = Js.Les(await Send(fra.KontoId, HttpMethod.Post, $"{Hendelsessti(fra)}/{U(id)}/move?destination={U(til.KalenderId)}&{Oppdatering(send)}", null, avbryt).ConfigureAwait(false));
        Egen?.Invoke(fra, "slettet", new(id, null, null, null, null, null, null));
        LoggEgen(til, "ny", svar);
        return Lagret(svar, til);
    }

    public async Task<IReadOnlyList<Tidsrom>> OpptattAsync(Guid konto, string kalenderId, DateTimeOffset fra, DateTimeOffset til, CancellationToken avbryt = default)
    {
        var kropp = new JsonObject
        {
            ["timeMin"] = Js.Iso(fra), ["timeMax"] = Js.Iso(til), ["timeZone"] = Tid.SoneNavn,
            ["items"] = new JsonArray(new JsonObject { ["id"] = kalenderId }),
        };
        var svar = Js.Les(await Send(konto, HttpMethod.Post, Base + "/freeBusy", kropp, avbryt).ConfigureAwait(false));
        // Uten tilgang svarer Google med «errors» og tom «busy»
        if (svar.Felt("calendars").Felt(kalenderId) is not { } kal || kal.Rader("errors").Any())
            throw new GoogleFeil(GoogleFeiltype.Server, "Fikk ikke lest kalenderen til rommet.");
        return kal.Rader("busy").Select(b => (S: b.Tid("start"), E: b.Tid("end"))).Where(b => b.S < b.E)
            .Select(b => new Tidsrom(b.S!.Value, b.E!.Value)).ToList();
    }

    // ---- Feltene som sendes ----

    /// <summary>En GUID uten bindestreker passer Googles regel for egne id-er.</summary>
    public static string KlientId(Guid g) => g.ToString("N");

    /// <summary>Feltene for hendelsen. Start og slutt kan være andre enn i utkastet (når en hel serie flyttes).</summary>
    public static JsonObject Felt(Utkast u, DateTimeOffset? start = null, DateTimeOffset? slutt = null)
    {
        var (a, b) = (start ?? u.Start, slutt ?? u.Slutt);
        var felt = new JsonObject
        {
            ["summary"] = Digitalt.Tittel(u, u.Tittel == "" ? "Ny hendelse" : u.Tittel),
            ["location"] = u.Sted,
            ["description"] = u.Notat,
        };
        // PATCH slår sammen med det som ligger hos Google: det andre feltet tømmes, ellers blir en hendelse med klokkeslett
        // aldri gjort om til heldags (og omvendt)
        if (u.HeleDagen)
        {
            var foerste = Tid.DagStart(a);
            felt["start"] = Heldag(foerste);
            felt["end"] = Heldag(Tid.LeggTilDager(Tid.Maks(foerste, Tid.DagStart(b)), 1));
        }
        else
        {
            felt["start"] = Klokke(a);
            felt["end"] = Klokke(b > a ? b : a.AddHours(1));
        }
        // Er varselet ikke endret i skjemaet, sendes alle varslene hendelsen hadde
        var varsler = u.Eksisterende is { Paaminnelser.Count: > 0 } e && e.Varsel == u.Varsel
            ? e.Paaminnelser.Select(p => new JsonObject { ["method"] = p.Metode, ["minutes"] = p.Minutter })
            : u.Varsel is >= 0 ? [new JsonObject { ["method"] = "popup", ["minutes"] = u.Varsel }] : [];
        bool standard = u.Varsel == null && !varsler.Any();
        felt["reminders"] = standard ? new JsonObject { ["useDefault"] = true }
            : new JsonObject { ["useDefault"] = false, ["overrides"] = new JsonArray(varsler.ToArray<JsonNode?>()) };
        felt["attendees"] = Deltakere(u.Deltakere);
        if (u.Vedlegg != null) felt["attachments"] = Vedleggsliste(u.Vedlegg);
        return felt;
    }

    private static JsonObject Heldag(DateTimeOffset d) =>
        new() { ["date"] = Tid.Lokal(d).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), ["dateTime"] = null, ["timeZone"] = null };
    private static JsonObject Klokke(DateTimeOffset d) => new() { ["dateTime"] = Js.Iso(d), ["timeZone"] = Tid.SoneNavn, ["date"] = null };

    private static string? Videolenke(JsonNode? konferanse) => konferanse.Rader("entryPoints").FirstOrDefault(p => p.Str("entryPointType") == "video").Str("uri");

    private static readonly string[] Bevares = ["conferenceData", "colorId", "visibility", "transparency", "guestsCanInviteOthers", "guestsCanModify", "guestsCanSeeOtherGuests"];

    /// <summary>Det appen ikke viser i skjemaet, men som skal følge med når hendelsen lages på nytt et annet sted.</summary>
    public static void Bevar(JsonObject felt, JsonObject fra)
    {
        foreach (string n in Bevares) if (!felt.ContainsKey(n) && fra[n] is { } v) felt[n] = v.DeepClone();
    }

    /// <param name="fra">Lista hos Google: «valgfri», kommentar og antall gjester en deltaker har skrevet, blir stående.</param>
    /// <param name="ny">Hendelsen lages på nytt: hvem som er arrangør og «meg», følger ikke med.</param>
    public static JsonArray Deltakere(IEnumerable<Deltaker> liste, IEnumerable<JsonNode?>? fra = null, bool ny = false) => new(liste.Select(d =>
    {
        var o = fra?.OfType<JsonObject>().FirstOrDefault(r => string.Equals(r.Str("email"), d.Epost, StringComparison.OrdinalIgnoreCase))?.DeepClone() as JsonObject ?? new JsonObject { ["email"] = d.Epost };
        if (ny) foreach (string n in new[] { "self", "organizer", "id" }) o.Remove(n);
        if (!string.IsNullOrEmpty(d.Navn)) o["displayName"] = d.Navn;
        if (d.Status != null) o["responseStatus"] = d.Status;
        return (JsonNode?)o;
    }).ToArray());

    public static JsonArray Vedleggsliste(IEnumerable<Vedlegg> liste) => new(liste.Select(v =>
    {
        var o = new JsonObject { ["fileUrl"] = v.Url, ["title"] = v.Tittel };
        if (v.MimeType != null) o["mimeType"] = v.MimeType;
        if (v.Ikon != null) o["iconLink"] = v.Ikon;
        if (v.FilId != null) o["fileId"] = v.FilId;
        return (JsonNode?)o;
    }).ToArray());

    // ---- Svaret ----

    private Hendelse Lagret(JsonNode? svar, Kalender k)
    {
        if (LesHendelse(svar, k) is { } h) return h;
        string hva = $"status {svar.Str("status") ?? "-"}, start {(svar.Felt("start") == null ? "mangler" : "finnes")}, slutt {(svar.Felt("end") == null ? "mangler" : "finnes")}";
        UlestSvar?.Invoke(k, hva);
        throw new GoogleFeil(GoogleFeiltype.LagretUlest, "Google Kalender lagret endringen, men svaret kunne ikke leses.", raa: hva);
    }

    private void LoggEgen(Kalender k, string handling, JsonNode? svar)
    {
        if (Rad(svar) is { } r) Egen?.Invoke(k, handling, r);
    }

    private static Loggrad? Rad(JsonNode? i) => i.Str("id") is not { } id ? null : new(id, i.Str("status"), i.Str("summary"),
        i.Felt("start").Str("dateTime") ?? i.Felt("start").Str("date"), i.Felt("end").Str("dateTime") ?? i.Felt("end").Str("date"),
        i.Str("updated"), i.Felt("creator").Str("email"));

    private static DateTimeOffset? LesTid(JsonNode? t) =>
        t.Tid("dateTime") ?? (DateTime.TryParseExact(t.Str("date"), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? Tid.FraLokal(d) : null);

    /// <summary>Hendelsen, eller null når den er slettet eller mangler tid.</summary>
    internal static Hendelse? LesHendelse(JsonNode? i, Kalender k)
    {
        if (i.Str("id") is not { } id || i.Str("status") == "cancelled"
            || LesTid(i.Felt("start")) is not { } start || LesTid(i.Felt("end")) is not { } slutt) return null;
        int? varsel = null;
        Liste<Paaminnelse>? paaminnelser = null;
        if (i.Felt("reminders") is { } r && r.Bool("useDefault") == false)
        {
            paaminnelser = r.Rader("overrides").Where(o => o.Heltall("minutes") != null)
                .Select(o => new Paaminnelse(o.Str("method") ?? "popup", o.Heltall("minutes")!.Value)).TilListe();
            varsel = paaminnelser.Count == 0 ? -1 : paaminnelser.Min(p => p.Minutter);
        }
        static string? Trygg(string? s) => s == null ? null : Notattekst.Trygg(s)?.AbsoluteUri;
        string? sted = i.Str("location"), notat = i.Str("description");
        return new Hendelse
        {
            KalenderNokkel = k.Id,
            HendelseId = id,
            Tittel = i.Str("summary") ?? "(Uten tittel)",
            Start = start,
            Slutt = slutt,
            HeleDagen = i.Felt("start").Str("dateTime") == null,
            Sted = sted,
            Notat = notat,
            SerieId = i.Str("recurringEventId"),
            Deltakere = i.Rader("attendees").Where(a => a.Str("email") != null).Select(a => new Deltaker(a.Str("email")!, a.Str("displayName"),
                a.Str("responseStatus"), a.Bool("organizer") ?? false, a.Bool("self") ?? false)).TilListe(),
            Varsel = varsel,
            Paaminnelser = paaminnelser,
            Videolenke = Trygg(Videolenke(i.Felt("conferenceData")))
                ?? Trygg(i.Str("hangoutLink")) ?? Hendelse.FinnVideolenke(sted, notat),
            Vedlegg = i.Felt("attachments") is not JsonArray v ? null : v.Where(x => Trygg(x.Str("fileUrl")) != null)
                .Select(x => new Vedlegg(x.Str("title") ?? new Uri(x.Str("fileUrl")!.Trim()).Segments[^1], Trygg(x.Str("fileUrl"))!, x.Str("mimeType"), x.Str("iconLink"), x.Str("fileId"))).TilListe(),
        };
    }
}
