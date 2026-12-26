using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Almanakk.Skjerm.Prove;

/// <summary>Oppdiktede kontoer, kalendere og hendelser rundt torsdag 14. januar 2027, dagen i skissen.</summary>
internal static class Provedata
{
    public static readonly object Laas = new();
    private static readonly DateTimeOffset Startet = DateTimeOffset.Now;
    /// <summary>Klokka i prøvemodus begynner torsdag 14. januar 2027 kl. 09.12.</summary>
    public static DateTimeOffset Naa() => Tid.Paa(2027, 1, 14, 9, 12) + (DateTimeOffset.Now - Startet);

    public static readonly Googlekonto Privat = new(new Guid("11111111-1111-1111-1111-111111111111"), "tor@eksempel.no", "Tor Eksempel"),
        Kasserer = new(new Guid("22222222-2222-2222-2222-222222222222"), "kasserer@eksempel.no", "Kasserer Eksempel");

    public sealed record Kal(Googlekonto Konto, string Id, string Navn, string Farge, string Rolle = "owner", bool Primaer = false)
    {
        public JsonObject Json() => new() { ["id"] = Id, ["summary"] = Navn, ["backgroundColor"] = Farge, ["accessRole"] = Rolle, ["primary"] = Primaer };
    }

    private const string P = "tor@eksempel.no", J = "torjobb@gruppe.eksempel.no", F = "familie@gruppe.eksempel.no", O = "ola@oslo.lokmann.no", K = "kasserer@eksempel.no", R = "rom@gruppe.eksempel.no", B = "bursdager@gruppe.eksempel.no";

    public static readonly Kal[] Kalendere =
    [
        new(Privat, P, "Tor Eksempel", "#1D9E75", Primaer: true), new(Privat, J, "Tor jobbkalender", "#7F77DD"), new(Privat, F, "Familien", "#EF9F27"),
        new(Privat, B, "Bursdager", "#D4537E", "reader"), new(Privat, O, "Ola jobbkalender", "#888780", "reader"),
        new(Kasserer, K, "Kasserer Eksempel", "#2E86DE", Primaer: true), new(Kasserer, R, "Møterom Storstua", "#5F5E5A"),
    ];

    public static readonly Dictionary<string, Dictionary<string, JsonObject>> Google = Kalendere.ToDictionary(k => k.Id, _ => new Dictionary<string, JsonObject>());
    public static readonly List<JsonObject> Forslag = [], Endringer = [];
    public static readonly JsonSerializerOptions Lesbar = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    public static string Iso(DateTimeOffset d) => d.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);
    /// <summary>En dag i januar 2027. Tall over 31 fortsetter i februar.</summary>
    public static DateTimeOffset D(int dag, int time = 0, int minutt = 0) => Tid.LeggTilDager(Tid.Paa(2027, 1, 1, time, minutt), dag - 1);

    public static DateTimeOffset Tid1(JsonObject o, string felt)
    {
        var t = o[felt]!;
        return (string?)t["dateTime"] is { } dt ? DateTimeOffset.Parse(dt, CultureInfo.InvariantCulture) : Tid.FraLokal(DateTime.ParseExact((string)t["date"]!, "yyyy-MM-dd", CultureInfo.InvariantCulture));
    }

    public static IEnumerable<JsonObject> Forekomster(JsonObject o, Dictionary<string, JsonObject> alt)
    {
        if (o["recurrence"] is not JsonArray r || Regel.Les((string)r[0]!) is not { } regel) { yield return o; yield break; }
        DateTimeOffset start = Tid1(o, "start"), slutt = Tid1(o, "end");
        for (int n = 0; n < (regel.Antall ?? 80); n++)
        {
            var s = regel.Hyppighet switch
            {
                Hyppighet.Daglig => Tid.LeggTilDager(start, n * regel.Intervall), Hyppighet.Ukentlig => Tid.LeggTilDager(start, 7 * n * regel.Intervall),
                Hyppighet.Maanedlig => Tid.LeggTilMaaneder(start, n * regel.Intervall), _ => Tid.LeggTilAar(start, n * regel.Intervall),
            };
            if (regel.Til is { } til && s > til) yield break;
            string id = (string)o["id"]! + "_" + s.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'");
            if (alt.ContainsKey(id)) continue;
            var f = (JsonObject)o.DeepClone();
            f.Remove("recurrence");
            f["id"] = id;
            f["recurringEventId"] = (string)o["id"]!;
            f["start"] = new JsonObject { ["dateTime"] = Iso(s) };
            f["end"] = new JsonObject { ["dateTime"] = Iso(s + (slutt - start)) };
            yield return f;
        }
    }

    private static int _nr;
    private static JsonObject Legg(string kal, string tittel, DateTimeOffset start, DateTimeOffset slutt, bool dag = false, string? sted = null, string? notat = null, string? id = null, string? regel = null, params (string Navn, string? Status, bool Arr, bool Meg)[] folk)
    {
        var u = new Utkast { Tittel = tittel, Start = start, Slutt = slutt, HeleDagen = dag, Sted = sted ?? "", Notat = notat ?? "" };
        var o = (JsonObject)GoogleKalender.Felt(u).DeepClone();
        o["summary"] = tittel;
        foreach (string t in new[] { "start", "end" }) if (o[t] is JsonObject to) foreach (string n in to.Where(p => p.Value == null).Select(p => p.Key).ToList()) to.Remove(n);
        o["id"] = id ??= "prove" + ++_nr;
        if (regel != null) o["recurrence"] = new JsonArray(regel);
        if (folk.Length > 0)
            o["attendees"] = new JsonArray(folk.Select(f => (JsonNode?)new JsonObject
            {
                ["email"] = f.Meg ? P : f.Navn.Split(' ')[0].ToLowerInvariant() + "@eksempel.no", ["displayName"] = f.Navn, ["responseStatus"] = f.Status, ["organizer"] = f.Arr, ["self"] = f.Meg,
            }).ToArray());
        Google[kal][id] = o;
        return o;
    }

    static Provedata()
    {
        // Ukene i skissen
        Legg(K, "Kurs", D(11), D(12), dag: true, sted: "Kurslokalet");
        var styre = Legg(P, "Styremøte (digitalt)", D(14, 10), D(14, 11, 30), sted: "Storgata 1", id: "styremote", notat: "Saker: budsjett, årsmøte og valgkomité.\n\nMøtelenke: https://meet.google.com/abc-defg-hij",
            folk: [("Kari Eksempel", "accepted", true, false), ("Tor Eksempel", "accepted", false, true), ("Ola Eksempel", "needsAction", false, false)]);
        styre["attachments"] = new JsonArray(new JsonObject { ["title"] = "Saksliste.pdf", ["fileUrl"] = "https://drive.google.com/file/d/prove/view", ["mimeType"] = "application/pdf" });
        styre["hangoutLink"] = "https://meet.google.com/abc-defg-hij";
        Legg(F, "Middag", D(14, 18), D(14, 20), sted: "Hos mormor");
        Legg(P, "Hyttetur", D(16), D(17), dag: true, sted: "Eksempelfjellet");
        Legg(P, "Tannlege", D(19, 9), D(19, 9, 45), sted: "Tannlegevakta, Prøveveien 12");
        Legg(J, "Natt 22–06", D(20, 22), D(21, 6), notat: "tog 1407 Oslo S → Eksempelstad");
        Legg(F, "Kino", D(22, 19), D(22, 21, 30), sted: "Sentrum kino");
        // Resten av måneden
        Legg(J, "Tidligvakt", D(4, 6, 10), D(4, 14, 20)); Legg(J, "Tidligvakt", D(5, 6, 10), D(5, 14, 20));
        Legg(J, "Dobbelttur", D(7, 15), D(8, 11, 30), notat: "Tur 412 · overnatting\ntog 601 Oslo S → Prøvestad\ntog 602 Prøvestad → Oslo S");
        Legg(J, "Natt 23–07", D(3, 23), D(4, 7));
        Legg(P, "Fri", D(1), D(3), dag: true);
        Legg(J, "Seinvakt", D(25, 14), D(25, 22, 30));
        Legg(J, "Seinvakt", D(26, 14), D(26, 22, 30), id: "endretvakt", notat: "Husk ny uniform\n\n––– Fra Jobb –––\n⚠️ Endret i TPO\nVakta er flyttet til kl. 15:30\nTPO-forslag: Seinvakt|" + D(26, 15, 30).ToUnixTimeSeconds() + "|" + D(26, 23, 45).ToUnixTimeSeconds() + "|prove-1|Vakta er flyttet til kl. 15:30\nTPO-nå: 15:30–23:45 Prøvestad\n––– slutt Jobb –––");
        Legg(J, "Natt 22–06", D(27, 22), D(28, 6)); Legg(J, "Natt 22–06", D(31, 22), D(32, 6));
        Legg(O, "Ola tidligvakt", D(20, 7), D(20, 15)); Legg(O, "Ola tidligvakt", D(22, 7), D(22, 15));
        Legg(P, "Trening", D(5, 17), D(5, 18), sted: "Prøvehallen", id: "trening", regel: "RRULE:FREQ=WEEKLY;INTERVAL=1");
        Legg(K, "Regnskapsmøte", D(21, 13), D(21, 14, 30), sted: "Møterommet", id: "regnskap", folk: [("Kasserer Eksempel", "accepted", true, true), ("Kari Eksempel", "accepted", false, false), ("Anne-Birgitte Lillevold-Kristoffersen", "tentative", false, false)]);
        Legg(P, "Frokost", D(29, 8), D(29, 8, 30)); Legg(P, "Levere bilen på verksted", D(29, 8, 45), D(29, 9), sted: "Prøveverkstedet"); Legg(K, "Telefonmøte med banken", D(29, 10), D(29, 10, 30));
        Legg(F, "Foreldremøte", D(29, 10, 15), D(29, 11, 15), sted: "Skolen"); Legg(P, "Lunsj med Per", D(29, 12), D(29, 13)); Legg(F, "Svømming", D(29, 16), D(29, 17)); Legg(F, "Filmkveld", D(29, 19), D(29, 22));
        Legg(B, "Mormor bursdag", D(13), D(13), dag: true); Legg(B, "Per bursdag", D(28), D(28), dag: true);
        Legg(K, "Årsmøte i foreningen med valg, regnskap og innkomne forslag", D(34, 18), D(34, 21), sted: "Folkets hus");
        Legg(F, "Vinterferie", D(53), D(57), dag: true); Legg(P, "Bilen på EU-kontroll", D(40, 8), D(40, 9)); Legg(P, "Middag med naboene", D(37, 18), D(37, 21));
        Legg(P, "Nyttårsfrokost", Tid.Paa(2026, 12, 31, 10), Tid.Paa(2026, 12, 31, 12)); Legg(F, "Julebesøk", Tid.Paa(2026, 12, 27), Tid.Paa(2026, 12, 29), dag: true);

        Endringer.Add(new JsonObject
        {
            ["nokkel"] = "prove-endring", ["event_id"] = "regnskap", ["kalender_id"] = K, ["status"] = "ny", ["emne"] = "Nytt tidspunkt for regnskapsmøtet", ["fra"] = "Kari Eksempel", ["message_id"] = "<prove@eksempel.no>",
            ["endringer"] = new JsonArray(
                new JsonObject { ["felt"] = "tid", ["gammel"] = "13:00–14:30", ["ny"] = "14:00–15:30", ["nyStart"] = Iso(D(21, 14)), ["nySlutt"] = Iso(D(21, 15, 30)), ["valgt"] = true },
                new JsonObject { ["felt"] = "sted", ["gammel"] = "Møterommet", ["ny"] = "Kantina", ["valgt"] = true }),
        });

        Guid t1 = new("33333333-0000-0000-0000-000000000001"), t2 = new("33333333-0000-0000-0000-000000000002"), t3 = new("33333333-0000-0000-0000-000000000003");
        JsonObject T(Guid id, DateTimeOffset s) => new() { ["id"] = id.ToString(), ["start"] = Iso(s), ["slutt"] = Iso(s.AddHours(1)) };
        JsonObject S(int n, string navn, string epost, string a, string b, string c, string? kommentar = null, bool? godkjent = null) => new()
        {
            ["id"] = new Guid(n, 0, 0, new byte[8]).ToString(), ["navn"] = navn, ["epost"] = epost, ["svar"] = new JsonObject { [t1.ToString()] = a, [t2.ToString()] = b, [t3.ToString()] = c },
            ["kommentar"] = kommentar, ["oppdatert"] = Iso(D(13, 10 + n)), ["godkjent"] = godkjent,
        };
        Forslag.Add(new JsonObject
        {
            ["id"] = "44444444-4444-4444-4444-444444444444", ["token"] = "prove", ["tittel"] = "Planlegge årsmøtet", ["beskrivelse"] = "Vi går gjennom sakslista og fordeler oppgaver.", ["sted"] = "Folkets hus", ["varighet_min"] = 60,
            ["status"] = "apen", ["oppdatert"] = Iso(D(13, 9)), ["frist"] = Iso(D(18, 12)),
            ["inviterte"] = new JsonArray(new JsonObject { ["epost"] = "kari@eksempel.no", ["navn"] = "Kari Eksempel" }, new JsonObject { ["epost"] = "ola@eksempel.no", ["navn"] = "Ola Eksempel" }, new JsonObject { ["epost"] = "per@eksempel.no", ["navn"] = "Per Eksempel" }),
            ["tider"] = new JsonArray(T(t1, D(19, 17)), T(t2, D(20, 17)), T(t3, D(21, 18))),
            ["svar"] = new JsonArray(S(1, "Kari Eksempel", "kari@eksempel.no", "nei", "ja", "ja"), S(2, "Ola Eksempel", "ola@eksempel.no", "ja", "ja", "kanskje", "Kan komme litt seint på torsdag."), S(3, "Anne-Birgitte Lillevold", "anne@eksempel.no", "ja", "ja", "nei")),
        });
        Forslag.Add(new JsonObject
        {
            ["id"] = "55555555-5555-5555-5555-555555555555", ["token"] = "prove2", ["tittel"] = "Dugnad", ["varighet_min"] = 180, ["status"] = "avgjort", ["valgt_tid"] = t1.ToString(), ["oppdatert"] = Iso(D(10, 9)),
            ["inviterte"] = new JsonArray(), ["tider"] = new JsonArray(T(t1, D(30, 11))), ["svar"] = new JsonArray(),
        });
    }

    public static JsonObject Epost()
    {
        string tekst = "Hei alle sammen\n\nVelkommen til styremøte torsdag kl. 10. Sakslista ligger ved.\n\nSaker:\n1. Budsjettet for 2027\n2. Årsmøtet i februar\n3. Valgkomiteen\n4. Eventuelt\n\nSi fra hvis du ikke kan.\n\nHilsen Kari";
        JsonObject H(string n, string v) => new() { ["name"] = n, ["value"] = v };
        return new()
        {
            ["id"] = "epost1", ["internalDate"] = D(8, 12, 40).ToUnixTimeMilliseconds().ToString(), ["snippet"] = "Hei",
            ["payload"] = new JsonObject
            {
                ["mimeType"] = "text/plain", ["headers"] = new JsonArray(H("From", "Kari Eksempel <kari@eksempel.no>"), H("To", "styret@eksempel.no"), H("Subject", "Styremøte torsdag 14. januar"), H("Message-ID", "<styremote@eksempel.no>")),
                ["body"] = new JsonObject { ["data"] = Convert.ToBase64String(Encoding.UTF8.GetBytes(tekst)).Replace('+', '-').Replace('/', '_') },
            },
        };
    }

    public static JsonObject Yr()
    {
        string[] symbol = ["cloudy", "snow", "clearsky_day", "partlycloudy_day", "lightsnow", "cloudy", "fair_day", "rain", "cloudy"];
        double[] grader = [-3, -1, -6, -4, -2, -3, 0, 2, 1];
        return new() { ["properties"] = new JsonObject { ["timeseries"] = new JsonArray(symbol.Select((s, i) => (JsonNode?)new JsonObject
        {
            ["time"] = Iso(D(14 + i, 12)), ["data"] = new JsonObject
            {
                ["instant"] = new JsonObject { ["details"] = new JsonObject { ["air_temperature"] = grader[i] } }, ["next_6_hours"] = new JsonObject { ["summary"] = new JsonObject { ["symbol_code"] = s } },
            },
        }).ToArray()) } };
    }

    /// <summary>Innstillingene prøven begynner med: to sett med hurtigknapp, og et sted for været.</summary>
    public static void Forbered(string mappe)
    {
        var inn = new Innstillingslager(Path.Combine(mappe, "innstillinger.json"), Naa);
        if (inn.Verdi.Sett.Count > 0) return;
        string N(Googlekonto k, string id) => Kalender.Nokkel(k.Id, id);
        inn.Endre(v =>
        {
            v.Sett.Add(new() { Navn = "Jobb", Ikon = "tram", Kalendere = Liste.Lag<string>([N(Privat, J), N(Kasserer, K), N(Privat, O)]) });
            v.Sett.Add(new() { Navn = "Privat", Ikon = "person", Kalendere = Liste.Lag<string>([N(Privat, P), N(Privat, F), N(Privat, B)]) });
            v.Vaersted = new("Eksempelby", 60.1, 10.2);
            v.Vaktslutt = Vaktslutt.Avkortet;
        });
    }
}
