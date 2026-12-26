using System.Text.RegularExpressions;

namespace Gjoreliste.Core;

/// <summary>Lenker i notater, til andre apper og til oppgaver.</summary>
public static class Lenker
{
    private const RegexOptions Valg = RegexOptions.CultureInvariant | RegexOptions.IgnoreCase;

    private static readonly Regex Finner = new(
        @"(?<![\w@.])(?:https?://[^\s<>""«»]+|(?:[a-z0-9æøå](?:[a-z0-9æøå-]*[a-z0-9æøå])?\.)+(?:no|com|org|net|dk|se|fi|eu|io|ai|as|app|dev|gov|uk|de|fr)(?![\w.-]*@)(?![a-z0-9æøå])(?:[/?#][^\s<>""«»]*)?)", Valg);
    private static readonly HashSet<string> Engang = new(StringComparer.OrdinalIgnoreCase) { "code", "token", "access_token", "id_token", "auth", "magic", "otp", "ticket" };
    private static readonly Regex Innloggingssti = new(@"(^|/)(auth|login|signin|callback|oauth|magic|verify)(/|$)", Valg);

    /// <summary>Nettlenkene i teksten, i rekkefølge og uten gjentakelser.</summary>
    public static IReadOnlyList<Uri> Finn(string? tekst)
    {
        var ut = new List<Uri>();
        if (tekst == null || !tekst.Contains('.')) return ut;
        foreach (Match m in Finner.Matches(tekst))
        {
            string s = m.Value.TrimEnd('.', ',', ';', ':', '!', '?', '\'', '*');
            while (s.EndsWith(')') && s.Count(c => c == ')') > s.Count(c => c == '(')) s = s[..^1].TrimEnd('.', ',');
            if (!s.Contains("://", StringComparison.Ordinal)) s = "https://" + s;
            if (Uri.TryCreate(s, UriKind.Absolute, out Uri? u) && u.Scheme is "http" or "https" && u!.Host.Length > 0 && !ut.Contains(u)) ut.Add(u);
        }
        return ut;
    }

    /// <summary>Domenet og en kort sti, som «fiken.no – kjøp 123». Hele ledd, aldri kuttet midt i.</summary>
    public static string Kort(Uri u)
    {
        string vert = u.Host.StartsWith("www.", StringComparison.OrdinalIgnoreCase) ? u.Host[4..] : u.Host;
        string sti = "";
        foreach (string del in Uri.UnescapeDataString(u.AbsolutePath).Split('/', StringSplitOptions.RemoveEmptyEntries))
        {
            if (vert.Length + sti.Length + del.Length + 4 > 40) break;
            sti += (sti.Length == 0 ? "" : " ") + del;
        }
        return sti.Length == 0 ? vert : vert + " – " + sti;
    }

    /// <summary>En lenke som er trygg å åpne (http eller https), eller null.</summary>
    public static Uri? Nett(string? s) =>
        Uri.TryCreate(s?.Trim(), UriKind.Absolute, out Uri? u) && u.Scheme is "http" or "https" ? u : null;

    /// <summary>Engangslenker til innlogging virker bare én gang. Da åpnes forsiden i stedet.</summary>
    public static Uri Trygg(Uri u)
    {
        bool kode = u.Query.TrimStart('?').Split('&').Any(q => Engang.Contains(Uri.UnescapeDataString(q.Split('=')[0])));
        return kode || Innloggingssti.IsMatch(u.AbsolutePath) ? new Uri(u.GetLeftPart(UriPartial.Authority) + "/") : u;
    }

    /// <summary>Lenken som åpner e-posten i Brev. Eldre kilder har bare Gmail-lenka med Message-ID-en i søket.</summary>
    public static Uri? BrevLenke(Kilde k)
    {
        string? id = k.MeldingId;
        if (id == null && k.Url is string url)
        {
            const string merke = "rfc822msgid:";
            string s = Uri.UnescapeDataString(url);
            int i = s.IndexOf(merke, StringComparison.Ordinal);
            if (i >= 0) id = s[(i + merke.Length)..];
        }
        id = id?.Trim('<', '>', ' ');
        return string.IsNullOrEmpty(id) ? null : new Uri("brev://epost?mid=" + Uri.EscapeDataString("<" + id + ">"));
    }

    /// <summary>gjoreliste://task/ID gir ID.</summary>
    public static string? OppgaveFra(Uri? u) =>
        u is { IsAbsoluteUri: true, Scheme: "gjoreliste" } && u.Host == "task" && u.AbsolutePath.Trim('/') is { Length: > 0 } id
            ? Uri.UnescapeDataString(id.Split('/')[0]) : null;

    public static Uri TilOppgave(string id) => new("gjoreliste://task/" + Uri.EscapeDataString(id));

    public static Uri Epost(string? til, string? emne, string? tekst) =>
        new("mailto:" + Uri.EscapeDataString(til ?? "").Replace("%40", "@").Replace("%2C", ",")
            + "?subject=" + Uri.EscapeDataString(emne ?? "") + "&body=" + Uri.EscapeDataString(tekst ?? ""));

    public static Uri? Ring(string? nummer)
    {
        string n = string.Concat((nummer ?? "").Where(c => char.IsAsciiDigit(c) || c == '+'));
        return n.Length == 0 ? null : new Uri("tel:" + n);
    }

    /// <summary>Et kontaktkort (.vcf) for «Lagre i Kontakter».</summary>
    public static string? Kontaktkort(Forslag f)
    {
        if (Ring(f.Telefon) == null || string.IsNullOrWhiteSpace(f.Navn)) return null;
        static string Vern(string s) => s.Replace("\\", "\\\\").Replace(";", "\\;").Replace(",", "\\,").Replace("\r", "").Replace("\n", " ");
        return "BEGIN:VCARD\r\nVERSION:3.0\r\nFN:" + Vern(f.Navn.Trim()) + "\r\nN:" + Vern(f.Navn.Trim()) + ";;;;\r\nTEL;TYPE=CELL:"
            + Vern(f.Telefon!.Trim()) + "\r\nEND:VCARD\r\n";
    }
}
