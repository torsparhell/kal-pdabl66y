using System.Globalization;
using System.Text;

namespace Almanakk.Core;

/// <summary>Kalenderfiler (.ics) inn og ut.</summary>
public static class Kalenderfil
{
    public const string Fantikke = "Fant ingen hendelse i kalenderfila.",
        ErInvitasjon = "Fila er en møteinvitasjon. Svar på den i Brev, så havner møtet i kalenderen uten en kopi.";

    // ---- Inn ----

    /// <summary>Et utkast fra fila, eller en feiltekst til banneret. <c>Merknad</c> er det i fila som ikke kom med.</summary>
    public static (Utkast? Utkast, string? Feil, string? Merknad) Les(string filsti)
    {
        byte[] data;
        try
        {
            if (new FileInfo(filsti).Length >= 5_000_000) return (null, Fantikke, null);
            data = File.ReadAllBytes(filsti);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return (null, "Kalenderfila kunne ikke leses.", null); }
        string tekst;
        try { tekst = new UTF8Encoding(false, true).GetString(data); }
        catch (DecoderFallbackException) { tekst = Encoding.Latin1.GetString(data); }
        var (u, feil) = Tolk(tekst.TrimStart('\uFEFF'));
        return (u, feil, u == null ? null : Merknad(tekst));
    }

    /// <summary>Skjemaet tar én hendelse. Har fila flere, eller gjentas hendelsen, må Tor få vite det.</summary>
    public static string? Merknad(string tekst)
    {
        var linjer = tekst.Split('\n').Select(l => l.Trim().ToUpperInvariant()).ToList();
        int antall = linjer.Count(l => l == "BEGIN:VEVENT");
        bool gjentas = linjer.SkipWhile(l => l != "BEGIN:VEVENT").TakeWhile(l => l != "END:VEVENT").Any(l => l.StartsWith("RRULE") || l.StartsWith("RDATE"));
        return (antall > 1, gjentas) switch
        {
            (true, true) => $"Fila har {antall} hendelser, og den første gjentas. Bare den første gangen er med her.",
            (true, false) => $"Fila har {antall} hendelser. Bare den første er med her.",
            (false, true) => "Hendelsen gjentas i fila. Bare den første gangen er med her. Velg «Gjentakelse» hvis resten skal med.",
            _ => null,
        };
    }

    private sealed record Felt(Dictionary<string, string> Param, string Verdi);

    public static (Utkast? Utkast, string? Feil) Tolk(string tekst)
    {
        string samlet = tekst.Replace("\r\n", "\n").Replace('\r', '\n').Replace("\n ", "").Replace("\n\t", "");
        var felt = new Dictionary<string, Felt>();
        bool inne = false, invitasjon = false;
        int under = 0;
        foreach (string raa in samlet.Split('\n'))
        {
            string linje = raa.Trim(), stor = linje.ToUpperInvariant();
            if (!inne)
            {
                if (stor.Replace(" ", "") is "METHOD:REQUEST" or "METHOD:COUNTER" or "METHOD:CANCEL" or "METHOD:REPLY") invitasjon = true;
                inne = stor == "BEGIN:VEVENT";
                continue;
            }
            if (stor.StartsWith("BEGIN:")) { under++; continue; }
            if (stor.StartsWith("END:")) { if (under-- == 0) break; continue; }
            int kolon = Verdikolon(linje);
            if (under > 0 || kolon <= 0) continue;
            string[] deler = linje[..kolon].Split(';');
            var param = new Dictionary<string, string>();
            foreach (string p in deler.Skip(1))
                if (p.IndexOf('=') is > 0 and var i) param[p[..i].ToUpperInvariant()] = p[(i + 1)..].Trim('"');
            felt.TryAdd(deler[0].ToUpperInvariant(), new(param, linje[(kolon + 1)..]));
        }
        // En kopi av andres møte skal aldri bli en egen hendelse
        if (invitasjon) return (null, ErInvitasjon);
        if (!felt.TryGetValue("DTSTART", out var s) || Dato(s) is not { } start) return (null, Fantikke);
        bool heldags = s.Verdi.Trim().Length == 8 || s.Param.GetValueOrDefault("VALUE")?.ToUpperInvariant() == "DATE";
        var varighet = felt.TryGetValue("DURATION", out var du) ? Varighet(du.Verdi) : null;
        var slutt = felt.TryGetValue("DTEND", out var e) ? Dato(e) : null;
        slutt ??= varighet is { } v ? heldags ? Tid.LeggTilDager(start, (int)Math.Max(1, v.TotalDays)) : start + v : null;
        string T(string navn) => felt.TryGetValue(navn, out var f) ? RenTekst(f.Verdi) : "";
        return (new Utkast
        {
            Tittel = T("SUMMARY"), Sted = T("LOCATION"), Notat = T("DESCRIPTION"), Varsel = -1, Start = start, HeleDagen = heldags,
            Slutt = heldags ? Tid.Maks(start, slutt is { } h ? Tid.LeggTilDager(h, -1) : start) : slutt > start ? slutt.Value : start.AddHours(1),
        }, null);
    }

    private static int Verdikolon(string l)
    {
        bool hermetegn = false;
        for (int i = 0; i < l.Length; i++)
        {
            if (l[i] == '"') hermetegn = !hermetegn;
            if (l[i] == ':' && !hermetegn) return i;
        }
        return -1;
    }

    private static DateTimeOffset? Dato(Felt f)
    {
        string v = f.Verdi.Trim().ToUpperInvariant();
        bool Les(string s, string moenster, out DateTime d) => DateTime.TryParseExact(s, moenster, CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
        if (Les(v, "yyyyMMdd", out var dag)) return Tid.FraLokal(dag);
        if (v.EndsWith('Z')) return Les(v[..^1], "yyyyMMdd'T'HHmmss", out var utc) ? new DateTimeOffset(utc, TimeSpan.Zero) : null;
        if (!Les(v, "yyyyMMdd'T'HHmmss", out var lokal)) return null;
        // .NET kjenner både «Europe/Oslo» og «W. Europe Standard Time»
        TimeZoneInfo? sone = null;
        if (f.Param.GetValueOrDefault("TZID") is { } tz) TimeZoneInfo.TryFindSystemTimeZoneById(tz, out sone);
        return Tid.FraLokal(lokal, sone);
    }

    private static TimeSpan? Varighet(string verdi)
    {
        string v = verdi.Trim().ToUpperInvariant().TrimStart('+');
        if (!v.StartsWith('P')) return null;
        double sek = 0;
        string tall = "";
        bool tid = false;
        foreach (char c in v[1..])
        {
            if (c == 'T') { tid = true; continue; }
            if (char.IsAsciiDigit(c)) { tall += c; continue; }
            if (!int.TryParse(tall, out int n)) return null;
            tall = "";
            double? enhet = (c, tid) switch { ('W', _) => 7 * 86400, ('D', _) => 86400, ('H', _) => 3600, ('M', true) => 60, ('S', _) => 1, _ => null };
            if (enhet == null) return null;
            sek += n * enhet.Value;
        }
        return sek is > 0 and < 1e10 ? TimeSpan.FromSeconds(sek) : null;
    }

    private static string RenTekst(string s)
    {
        var ut = new StringBuilder();
        bool kode = false;
        foreach (char c in s)
        {
            if (kode) { ut.Append(c is 'n' or 'N' ? '\n' : c); kode = false; }
            else if (c == '\\') kode = true;
            else ut.Append(c);
        }
        return ut.ToString().Trim();
    }

    // ---- Ut («Del») ----

    public static string Filnavn(Hendelse h)
    {
        string navn = string.Concat(h.Tittel.Select(c => "/\\:*?\"<>|".Contains(c) || char.IsControl(c) ? ' ' : c)).Trim();
        if (navn.Length > 80) navn = navn[..(char.IsHighSurrogate(navn[79]) ? 79 : 80)];
        navn = navn.TrimEnd('.', ' ');   // Windows tåler ikke punktum på slutten
        return (navn == "" ? "Hendelse" : navn) + ".ics";
    }

    /// <summary>En kopi av hendelsen uten deltakere, med egen id så den ikke blandes med originalen.</summary>
    public static string Lag(Hendelse h, DateTimeOffset naa)
    {
        static string Utc(DateTimeOffset d) => d.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture);
        static string Dag(DateTimeOffset d) => Tid.Lokal(d).ToString("yyyyMMdd", CultureInfo.InvariantCulture);
        static string T(string s) => s.Replace("\\", "\\\\").Replace(";", "\\;").Replace(",", "\\,").Replace("\r\n", "\\n").Replace("\n", "\\n").Replace("\r", "\\n");
        var l = new List<string>
        {
            "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Sparhell//Almanakk//NO", "CALSCALE:GREGORIAN", "METHOD:PUBLISH", "BEGIN:VEVENT",
            $"UID:{h.HendelseId}-delt@sparhell.no", "DTSTAMP:" + Utc(naa),
        };
        if (h.HeleDagen) l.AddRange(["DTSTART;VALUE=DATE:" + Dag(h.Start), "DTEND;VALUE=DATE:" + Dag(h.Slutt > h.Start ? h.Slutt : Tid.LeggTilDager(h.Start, 1))]);
        else l.AddRange(["DTSTART:" + Utc(h.Start), "DTEND:" + Utc(h.Slutt > h.Start ? h.Slutt : h.Start.AddHours(1))]);
        l.Add("SUMMARY:" + T(h.Tittel));
        if (!string.IsNullOrEmpty(h.Sted)) l.Add("LOCATION:" + T(h.Sted));
        if (!string.IsNullOrEmpty(h.Notat)) l.Add("DESCRIPTION:" + T(h.Notat));
        l.AddRange(["END:VEVENT", "END:VCALENDAR"]);
        return string.Concat(l.Select(x => Brett(x) + "\r\n"));
    }

    /// <summary>Høyst 75 byte per linje, aldri midt i et tegn.</summary>
    private static string Brett(string linje)
    {
        var ut = new StringBuilder();
        int bytes = 0;
        foreach (var r in linje.EnumerateRunes())
        {
            if (bytes + r.Utf8SequenceLength > 75) { ut.Append("\r\n "); bytes = 1; }
            ut.Append(r.ToString());
            bytes += r.Utf8SequenceLength;
        }
        return ut.ToString();
    }
}
