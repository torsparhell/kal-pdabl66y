using System.Globalization;
using System.Text;

namespace Brev.Core;

/// <summary>Svaret en deltaker har gitt på en møteinvitasjon (PARTSTAT).</summary>
public enum Motesvar
{
    Ingen,
    Godtatt,
    Kanskje,
    Avslatt,
}

/// <summary>Det Brev trenger fra kalenderdelen (text/calendar, .ics) i en e-post.</summary>
public sealed record KalenderInfo
{
    /// <summary>REQUEST, REPLY, CANCEL … (store bokstaver), eller tom.</summary>
    public string Metode { get; init; } = "";
    public string Tittel { get; init; } = "";
    public DateTimeOffset? Start { get; init; }
    public bool Heldag { get; init; }
    public string? Sted { get; init; }
    public string? Arrangor { get; init; }
    /// <summary>Den første deltakeren som har svart (i et svar er det avsenderen).</summary>
    public string? SvarFra { get; init; }
    public Motesvar Svar { get; init; }
}

/// <summary>
/// Leser kalenderdelen i møteinvitasjoner og møtesvar, og lager én norsk linje om den («Kari har godtatt:
/// Styremøte · ons. 3. feb. 2027 kl. 09:00»). Samme regler som Invitation.parse i brev-ios.
/// Kaster aldri.
/// </summary>
public static class Kalender
{
    private static readonly string[] Dager = { "søn.", "man.", "tir.", "ons.", "tor.", "fre.", "lør." };
    private static readonly string[] Maaneder = { "jan.", "feb.", "mars", "apr.", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des." };

    /// <summary>Leser første VEVENT. null når teksten ikke er en kalender.</summary>
    public static KalenderInfo? Les(string? ics)
    {
        if (string.IsNullOrWhiteSpace(ics) || ics.IndexOf("BEGIN:VCALENDAR", StringComparison.OrdinalIgnoreCase) < 0) return null;
        try
        {
            // Linjer som starter med mellomrom/tab er fortsettelse av linja over (RFC 5545)
            var tekst = ics.Replace("\r\n", "\n").Replace("\r", "\n").Replace("\n ", "").Replace("\n\t", "");
            string metode = "";
            var iHendelse = false;
            var felt = new Dictionary<string, (Dictionary<string, string> Param, string Verdi)>(StringComparer.Ordinal);
            string? svarFra = null;
            var svar = Motesvar.Ingen;

            foreach (var raa in tekst.Split('\n'))
            {
                var linje = raa.TrimEnd();
                if (linje.StartsWith("METHOD:", StringComparison.OrdinalIgnoreCase) && !iHendelse)
                    metode = linje[7..].Trim().ToUpperInvariant();
                if (string.Equals(linje, "BEGIN:VEVENT", StringComparison.OrdinalIgnoreCase)) { iHendelse = true; continue; }
                if (string.Equals(linje, "END:VEVENT", StringComparison.OrdinalIgnoreCase)) break;
                if (!iHendelse) continue;

                var kolon = VerdiKolon(linje);
                if (kolon < 0) continue;
                var deler = linje[..kolon].Split(';');
                var navn = deler[0].Trim().ToUpperInvariant();
                var verdi = linje[(kolon + 1)..];
                var param = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                foreach (var p in deler.Skip(1))
                {
                    var lik = p.IndexOf('=');
                    if (lik > 0) param[p[..lik].Trim()] = p[(lik + 1)..].Trim().Trim('"');
                }

                if (navn == "ATTENDEE")
                {
                    var status = param.TryGetValue("PARTSTAT", out var s) ? s.ToUpperInvariant() : "";
                    var dette = status switch
                    {
                        "ACCEPTED" => Motesvar.Godtatt,
                        "TENTATIVE" => Motesvar.Kanskje,
                        "DECLINED" => Motesvar.Avslatt,
                        _ => Motesvar.Ingen,
                    };
                    if (dette != Motesvar.Ingen && svar == Motesvar.Ingen)
                    {
                        svar = dette;
                        var cn = param.TryGetValue("CN", out var c) ? c.Trim() : "";
                        svarFra = cn.Length > 0 ? cn : UtenMailto(verdi);
                    }
                }
                if (!felt.ContainsKey(navn)) felt[navn] = (param, verdi);
            }

            if (!iHendelse) return null;

            DateTimeOffset? start = null;
            var heldag = false;
            if (felt.TryGetValue("DTSTART", out var dt))
            {
                var v = dt.Verdi.Trim();
                heldag = (dt.Param.TryGetValue("VALUE", out var type) && string.Equals(type, "DATE", StringComparison.OrdinalIgnoreCase)) || v.Length == 8;
                start = Dato(v, dt.Param.TryGetValue("TZID", out var tz) ? tz : null);
            }

            string? arrangor = null;
            if (felt.TryGetValue("ORGANIZER", out var org))
                arrangor = org.Param.TryGetValue("CN", out var cn) && cn.Trim().Length > 0 ? cn.Trim() : UtenMailto(org.Verdi);

            var sted = felt.TryGetValue("LOCATION", out var loc) ? Ryddet(loc.Verdi) : "";
            return new KalenderInfo
            {
                Metode = metode,
                Tittel = felt.TryGetValue("SUMMARY", out var sum) ? Ryddet(sum.Verdi) : "",
                Start = start,
                Heldag = heldag,
                Sted = sted.Length > 0 ? sted : null,
                Arrangor = string.IsNullOrWhiteSpace(arrangor) ? null : arrangor,
                SvarFra = string.IsNullOrWhiteSpace(svarFra) ? null : svarFra,
                Svar = svar,
            };
        }
        catch (Exception)
        {
            return null;
        }
    }

    /// <summary>
    /// Én norsk linje om kalenderdelen. <paramref name="avsender"/> brukes når kalenderen ikke sier hvem som svarte.
    /// Tom streng når det ikke er noe å si.
    /// </summary>
    public static string Linje(KalenderInfo? info, string? avsender = null)
    {
        if (info == null) return "";
        var tittel = info.Tittel.Length > 0 ? info.Tittel : "møtet";
        var naar = Naar(info);
        var tid = naar.Length > 0 ? " · " + naar : "";
        var sb = new StringBuilder();

        if (info.Metode == "CANCEL")
        {
            sb.Append("Avlyst: ").Append(tittel).Append(tid);
        }
        else if (info.Metode == "REPLY" || (info.Metode != "REQUEST" && info.Svar != Motesvar.Ingen))
        {
            tittel = UtenSvarord(tittel);
            var hvem = !string.IsNullOrWhiteSpace(info.SvarFra) ? info.SvarFra!
                : !string.IsNullOrWhiteSpace(avsender) ? avsender!.Trim() : "Deltakeren";
            var verb = info.Svar switch
            {
                Motesvar.Godtatt => " har godtatt: ",
                Motesvar.Kanskje => " har svart kanskje på: ",
                Motesvar.Avslatt => " har avslått: ",
                _ => " har svart på: ",
            };
            sb.Append(hvem).Append(verb).Append(tittel).Append(tid);
        }
        else
        {
            sb.Append("Invitasjon: ").Append(tittel).Append(tid);
            if (info.Sted != null) sb.Append(" · ").Append(info.Sted);
            if (info.Arrangor != null) sb.Append(" · fra ").Append(info.Arrangor);
        }
        return sb.ToString();
    }

    /// <summary>«ons. 3. feb. 2027 kl. 09:00» i PC-ens tidssone, heldagsmøter uten klokkeslett.</summary>
    public static string Naar(KalenderInfo info, TimeZoneInfo? sone = null)
    {
        if (info.Start is not DateTimeOffset start) return "";
        var lokal = info.Heldag ? start.DateTime : TimeZoneInfo.ConvertTime(start, sone ?? TimeZoneInfo.Local).DateTime;
        var dato = Dager[(int)lokal.DayOfWeek] + " " + lokal.Day + ". " + Maaneder[lokal.Month - 1] + " " + lokal.Year;
        return info.Heldag ? dato : dato + " kl. " + lokal.ToString("HH:mm", CultureInfo.InvariantCulture);
    }

    // Outlook legger svaret først i tittelen i svaret («Accepted: Styremøte») – det står alt i linja
    private static readonly string[] Svarord =
    {
        "tentatively accepted:", "accepted:", "tentative:", "declined:", "godtatt:", "akseptert:",
        "foreløpig godtatt:", "foreløpig:", "kanskje:", "avslått:", "avvist:",
    };

    private static string UtenSvarord(string tittel)
    {
        foreach (var ord in Svarord)
        {
            if (tittel.StartsWith(ord, StringComparison.OrdinalIgnoreCase))
            {
                var rest = tittel[ord.Length..].Trim();
                return rest.Length > 0 ? rest : tittel;
            }
        }
        return tittel;
    }

    /// <summary>Kolonet som skiller navn/parametre fra verdien (ikke et kolon inne i hermetegn).</summary>
    private static int VerdiKolon(string linje)
    {
        var sitert = false;
        for (var i = 0; i < linje.Length; i++)
        {
            if (linje[i] == '"') sitert = !sitert;
            else if (linje[i] == ':' && !sitert) return i;
        }
        return -1;
    }

    private static string UtenMailto(string verdi)
    {
        var v = verdi.Trim();
        return v.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase) ? v[7..].Trim() : v;
    }

    private static string Ryddet(string s) =>
        s.Replace("\\n", " ").Replace("\\N", " ").Replace("\\,", ",").Replace("\\;", ";").Replace("\\\\", "\\").Trim();

    private static DateTimeOffset? Dato(string verdi, string? tzid)
    {
        if (verdi.Length == 8)
        {
            return DateTime.TryParseExact(verdi, "yyyyMMdd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)
                ? new DateTimeOffset(d, TimeSpan.Zero)
                : null;
        }
        var utc = verdi.EndsWith('Z') || verdi.EndsWith('z');
        var ren = utc ? verdi[..^1] : verdi;
        if (!DateTime.TryParseExact(ren, new[] { "yyyyMMdd'T'HHmmss", "yyyyMMdd'T'HHmm" }, CultureInfo.InvariantCulture, DateTimeStyles.None, out var tid))
            return null;
        if (utc) return new DateTimeOffset(DateTime.SpecifyKind(tid, DateTimeKind.Unspecified), TimeSpan.Zero);

        var sone = Sone(tzid) ?? TimeZoneInfo.Local;
        try
        {
            return new DateTimeOffset(tid, sone.GetUtcOffset(tid));
        }
        catch (ArgumentException)
        {
            return new DateTimeOffset(tid, TimeZoneInfo.Local.GetUtcOffset(tid));
        }
    }

    /// <summary>Tidssonen fra TZID: Windows-navn («W. Europe Standard Time») og IANA-navn («Europe/Oslo») virker begge.</summary>
    private static TimeZoneInfo? Sone(string? tzid)
    {
        if (string.IsNullOrWhiteSpace(tzid)) return null;
        try
        {
            return TimeZoneInfo.FindSystemTimeZoneById(tzid.Trim());
        }
        catch (Exception)
        {
            // Outlook kan skrive egne navn («(UTC+01:00) Amsterdam, Berlin …») – da gjetter vi på PC-ens sone
            return null;
        }
    }
}

/// <summary>Det leseren skal vise når e-posten ikke har noen tekst å vise (så leseren aldri blir helt tom).</summary>
public static class Lesetekst
{
    /// <summary>Har HTML-en noe å vise: tekst eller bilder (ikke bare tomme tagger, stil og mellomrom)?</summary>
    public static bool HarInnhold(string? html)
    {
        if (string.IsNullOrWhiteSpace(html)) return false;
        // Store HTML-er har innhold (og FraHtml kan gi opp på dem) – vis dem som før
        if (html.Length > 20_000 || html.Contains("<img", StringComparison.OrdinalIgnoreCase)) return true;
        return !string.IsNullOrWhiteSpace(Forhandsvisning.FraHtml(html));
    }

    /// <summary>Kort norsk linje om hva e-posten inneholder, når den ikke har tekst.</summary>
    public static string Tom(MessageBody innhold)
    {
        var n = innhold.Attachments.Count;
        if (n == 0) return "Denne e-posten har ingen tekst.";
        var navn = string.Join(", ", innhold.Attachments.Take(3).Select(a => a.Name));
        if (n > 3) navn += " og " + (n - 3) + " til";
        return (n == 1 ? "Denne e-posten har ingen tekst, bare ett vedlegg: " : "Denne e-posten har ingen tekst, bare " + n + " vedlegg: ")
            + navn + ". Klikk på vedlegget over for å åpne det.";
    }
}
