using System.Globalization;
using System.Text;

namespace Brev.Core;

/// <summary>
/// Svar på en møteinvitasjon (som InvitationReply i brev-ios): kalenderteksten (METHOD:REPLY) som sendes til
/// arrangøren, slik Mail, Outlook og Google Kalender gjør. Og en enkel kalenderfil for «Legg i kalender».
/// Kaster aldri.
/// </summary>
public static class Kalendersvar
{
    /// <summary>Linjene i første VEVENT, brettet ut, slått opp på navnet (UID, DTSTART …). ATTENDEE-linjene for seg.</summary>
    private static (Dictionary<string, string> Felt, List<string> Deltakere) Linjer(string ics)
    {
        var felt = new Dictionary<string, string>(StringComparer.Ordinal);
        var deltakere = new List<string>();
        var tekst = ics.Replace("\r\n", "\n").Replace("\r", "\n").Replace("\n ", "").Replace("\n\t", "");
        var inne = false;
        foreach (var raa in tekst.Split('\n'))
        {
            var linje = raa.TrimEnd();
            if (string.Equals(linje, "BEGIN:VEVENT", StringComparison.OrdinalIgnoreCase)) { inne = true; continue; }
            if (string.Equals(linje, "END:VEVENT", StringComparison.OrdinalIgnoreCase)) break;
            if (!inne) continue;
            int slutt = linje.IndexOfAny(new[] { ';', ':' });
            if (slutt <= 0) continue;
            var navn = linje[..slutt].Trim().ToUpperInvariant();
            if (navn == "ATTENDEE") deltakere.Add(linje);
            else if (!felt.ContainsKey(navn)) felt[navn] = linje;
        }
        return (felt, deltakere);
    }

    private static string? Adresse(string linje)
    {
        int i = linje.IndexOf("mailto:", StringComparison.OrdinalIgnoreCase);
        if (i < 0) return null;
        var a = linje[(i + 7)..].Trim().Trim('"', '>', '<').ToLowerInvariant();
        return a.Contains('@') ? a : null;
    }

    /// <summary>Arrangørens adresse og adressene til deltakerne (små bokstaver). Arrangøren er null når den mangler.</summary>
    public static (string? Arrangor, IReadOnlyList<string> Deltakere) Adresser(string? ics)
    {
        if (string.IsNullOrWhiteSpace(ics)) return (null, Array.Empty<string>());
        try
        {
            var (felt, deltakere) = Linjer(ics);
            string? arrangor = felt.TryGetValue("ORGANIZER", out var o) ? Adresse(o) : null;
            return (arrangor, deltakere.Select(Adresse).Where(a => a != null).Select(a => a!).Distinct().ToList());
        }
        catch (Exception)
        {
            return (null, Array.Empty<string>());
        }
    }

    /// <summary>Hendelsens UID (til å huske hva du har svart), eller null.</summary>
    public static string? Uid(string? ics)
    {
        if (string.IsNullOrWhiteSpace(ics)) return null;
        try
        {
            var (felt, _) = Linjer(ics);
            if (!felt.TryGetValue("UID", out var linje)) return null;
            int kolon = linje.IndexOf(':');
            var uid = kolon < 0 ? "" : linje[(kolon + 1)..].Trim();
            return uid.Length == 0 ? null : uid;
        }
        catch (Exception)
        {
            return null;
        }
    }

    /// <summary>
    /// Kalenderteksten som sendes til arrangøren. <paramref name="partstat"/> er ACCEPTED, TENTATIVE eller DECLINED.
    /// null når invitasjonen mangler UID.
    /// </summary>
    public static string? Lag(string? ics, string partstat, string deltaker, string navn)
    {
        if (string.IsNullOrWhiteSpace(ics)) return null;
        try
        {
            var (felt, _) = Linjer(ics);
            if (!felt.TryGetValue("UID", out var uid)) return null;
            var linjer = new List<string>
            {
                "BEGIN:VCALENDAR", "PRODID:-//Brev//Brev for Windows//NO", "VERSION:2.0", "METHOD:REPLY", "BEGIN:VEVENT", uid,
                "DTSTAMP:" + DateTime.UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture),
            };
            foreach (var nokkel in new[] { "SEQUENCE", "DTSTART", "DTEND", "RECURRENCE-ID", "ORGANIZER", "SUMMARY" })
            {
                if (felt.TryGetValue(nokkel, out var linje)) linjer.Add(linje);
            }
            linjer.Add("ATTENDEE;PARTSTAT=" + partstat + ";CN=\"" + navn.Replace("\"", "") + "\":mailto:" + deltaker);
            linjer.Add("END:VEVENT");
            linjer.Add("END:VCALENDAR");
            return string.Join("\r\n", linjer.Select(Brett)) + "\r\n";
        }
        catch (Exception)
        {
            return null;
        }
    }

    /// <summary>En kalenderfil med ett møte (til «Legg i kalender» for møter Claude har funnet i teksten).</summary>
    public static string Hendelse(string tittel, DateTimeOffset start, DateTimeOffset slutt, bool heldag, string? sted)
    {
        static string Rens(string s) => s.Replace("\\", "\\\\").Replace(";", "\\;").Replace(",", "\\,").Replace("\r", "").Replace("\n", "\\n");
        var linjer = new List<string>
        {
            "BEGIN:VCALENDAR", "PRODID:-//Brev//Brev for Windows//NO", "VERSION:2.0", "BEGIN:VEVENT",
            "UID:" + Guid.NewGuid().ToString("D") + "@brev",
            "DTSTAMP:" + DateTime.UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture),
        };
        if (heldag)
        {
            linjer.Add("DTSTART;VALUE=DATE:" + start.LocalDateTime.ToString("yyyyMMdd", CultureInfo.InvariantCulture));
            linjer.Add("DTEND;VALUE=DATE:" + start.LocalDateTime.AddDays(1).ToString("yyyyMMdd", CultureInfo.InvariantCulture));
        }
        else
        {
            linjer.Add("DTSTART:" + start.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture));
            linjer.Add("DTEND:" + slutt.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture));
        }
        linjer.Add("SUMMARY:" + Rens(tittel));
        if (!string.IsNullOrWhiteSpace(sted)) linjer.Add("LOCATION:" + Rens(sted));
        linjer.Add("END:VEVENT");
        linjer.Add("END:VCALENDAR");
        return string.Join("\r\n", linjer.Select(Brett)) + "\r\n";
    }

    /// <summary>Lange linjer brytes etter 74 byte (RFC 5545).</summary>
    private static string Brett(string linje)
    {
        if (Encoding.UTF8.GetByteCount(linje) <= 74) return linje;
        var ut = new StringBuilder();
        var naa = new StringBuilder();
        int byte_ = 0;
        foreach (var rune in linje.EnumerateRunes())
        {
            int n = rune.Utf8SequenceLength;
            if (byte_ + n > 74)
            {
                if (ut.Length > 0) ut.Append("\r\n ");
                ut.Append(naa);
                naa.Clear();
                byte_ = 1; // mellomrommet først på fortsettelseslinja teller med
            }
            naa.Append(rune.ToString());
            byte_ += n;
        }
        if (ut.Length > 0) ut.Append("\r\n ");
        ut.Append(naa);
        return ut.ToString();
    }
}
