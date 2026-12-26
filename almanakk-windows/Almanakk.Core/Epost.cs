using System.Globalization;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Almanakk.Core;

/// <summary>E-posten et møte kom fra.</summary>
public sealed record Epost(string FraNavn, string FraAdresse, string Til, DateTimeOffset Dato, string Emne, string Tekst, Liste<string> Vedlegg, string MessageId)
{
    /// <summary>Åpner den i Brev. Null når e-posten mangler Message-ID.</summary>
    public string? Brevlenke => MessageId == "" ? null : "brev://epost?id=&mid=" + Uri.EscapeDataString(MessageId);
    public const string UtenLenke = "E-posten mangler Message-ID, så Brev kan ikke finne den.";
    /// <summary>«Vis hele e-posten» vises.</summary>
    public bool ErLang => Tekst.Length > 400 || Tekst.Count(c => c == '\n') >= 7;
}

public abstract record Eposttilstand
{
    public sealed record Henter : Eposttilstand;
    public sealed record Funnet(Epost Epost) : Eposttilstand;
    public sealed record Ingen : Eposttilstand;
    public sealed record ManglerTilgang(Googlekonto Konto) : Eposttilstand;
}

/// <summary>Finner den opprinnelige e-posten i Gmail. Leser bare.</summary>
public sealed partial class Epostoppslag(GoogleNett nett, Kalenderlager lager)
{
    private const string Base = "https://gmail.googleapis.com/gmail/v1/users/me/messages";
    private readonly Dictionary<string, Eposttilstand> _tilstand = [];
    public event Action? Endret;

    public Eposttilstand? For(Hendelse h) => _tilstand.GetValueOrDefault(h.Id);
    public void Nullstill() { _tilstand.Clear(); Endret?.Invoke(); }

    /// <summary>Bare hendelser som ser ut til å komme fra en e-post: videresendt innhold i notatet, eller en annen arrangør.</summary>
    public static bool Kandidat(Hendelse h) => NotatErEpost(h.Notat) || h.Deltakere.Any(d => d.Arrangor && !d.Meg);

    /// <summary>Er notatet en kopi av e-posten, vises det ikke i tillegg til e-posten.</summary>
    public static bool NotatErEpost(string? notat)
    {
        string n = notat?.ToLowerInvariant() ?? "";
        string[] merker = ["opprinnelig avtale", "original appointment", "opprinnelig melding", "original message", "videresendt melding", "forwarded message"];
        return merker.Any(n.Contains) || ((n.Contains("fra:") || n.Contains("from:")) && (n.Contains("sendt:") || n.Contains("sent:") || n.Contains("emne:") || n.Contains("subject:")));
    }

    [GeneratedRegex(@"^\s*(vs|sv|fw|fwd|re|aw|wg|tr|videresend|invitasjon|oppdatert invitasjon|invitation|updated invitation|godtatt|akseptert|accepted)\s*:\s*", RegexOptions.IgnoreCase)]
    private static partial Regex Prefiks();
    [GeneratedRegex(@"\s*\(digitalt\)\s*$", RegexOptions.IgnoreCase)] private static partial Regex Merke();
    [GeneratedRegex(@"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}")] private static partial Regex Adresse();

    /// <summary>Emnet uten «SV:», «Invitasjon:» og «(digitalt)».</summary>
    internal static string Kjerne(string tittel)
    {
        string t = tittel.Trim();
        while (Prefiks().Match(t) is { Success: true } m) t = t[m.Length..];
        return Merke().Replace(t, "").Replace('"', ' ').Trim();
    }

    public async Task HentAsync(Hendelse h, bool paaNytt = false)
    {
        if (!Kandidat(h) || (!paaNytt && For(h) is { } f and not Eposttilstand.ManglerTilgang)) return;
        string kjerne = Kjerne(h.Tittel);
        var kontoer = lager.Kontoer.OrderBy(k => k.Id == h.KontoId ? 0 : 1).Take(3).ToList();
        if (kjerne.Length < 4 || kontoer.Count == 0) { Sett(h.Id, new Eposttilstand.Ingen()); return; }
        Sett(h.Id, new Eposttilstand.Henter());
        var avsendere = Adresse().Matches(h.Notat ?? "").Select(m => m.Value.ToLowerInvariant()).ToHashSet();
        Googlekonto? mangler = null;
        foreach (var k in kontoer)
        {
            try
            {
                if (await FinnAsync(kjerne, avsendere, k.Id) is { } e) { Sett(h.Id, new Eposttilstand.Funnet(e)); return; }
            }
            catch (GoogleFeil g) when (g.Type is GoogleFeiltype.ManglerTilgang or GoogleFeiltype.MaaLoggeInn || g.Status == 403) { mangler ??= k; }
            catch (GoogleFeil) { Sett(h.Id, null); return; }   // prøves igjen neste gang hendelsen åpnes
        }
        Sett(h.Id, mangler == null ? new Eposttilstand.Ingen() : new Eposttilstand.ManglerTilgang(mangler));
    }

    private void Sett(string id, Eposttilstand? t)
    {
        if (_tilstand.GetValueOrDefault(id) == t) return;
        if (t == null) _tilstand.Remove(id); else _tilstand[id] = t;
        Endret?.Invoke();
    }

    private Task<string> Hent(string url, Guid konto) => nett.SendAsync(konto, Googledel.Epost, HttpMethod.Get, url);

    private async Task<Epost?> FinnAsync(string emne, IReadOnlySet<string> avsendere, Guid konto)
    {
        var liste = Js.Les(await Hent($"{Base}?q={Uri.EscapeDataString($"subject:\"{emne}\" newer_than:2y")}&maxResults=5", konto));
        (int Poeng, Epost E)? beste = null;
        foreach (string id in liste.Rader("messages").Select(m => m.Str("id")).OfType<string>().Take(3))
        {
            if (Tolk(Js.Les(await Hent($"{Base}/{Uri.EscapeDataString(id)}?format=full", konto))) is not { } t) continue;
            int p = (t.Invitasjon ? 3 : 0) + (avsendere.Contains(t.Epost.FraAdresse.ToLowerInvariant()) ? 2 : 0)
                + (Kjerne(t.Epost.Emne).Contains(emne, StringComparison.CurrentCultureIgnoreCase) ? 1 : 0);
            if (beste is not { } b || p > b.Poeng) beste = (p, t.Epost);   // nyeste først, så den nyeste vinner ved likt
        }
        return beste?.E;
    }

    private static Dictionary<string, string> Hoder(JsonNode? del) => del.Rader("headers").Where(h => h.Str("name") != null && h.Str("value") != null)
        .GroupBy(h => h.Str("name")!.ToLowerInvariant()).ToDictionary(g => g.Key, g => g.Last().Str("value")!);

    internal static (Epost Epost, bool Invitasjon)? Tolk(JsonNode? m)
    {
        if (m.Felt("payload") is not JsonObject payload) return null;
        string? ren = null, html = null;
        var vedlegg = new List<string>();
        bool invitasjon = false;
        void Gaa(JsonNode? del, int dybde)
        {
            string type = del.Str("mimeType")?.ToLowerInvariant() ?? "", fil = del.Str("filename") ?? "";
            bool ics = fil.EndsWith(".ics", StringComparison.OrdinalIgnoreCase);
            invitasjon |= ics || type == "text/calendar";
            if (fil != "")
            {
                bool innebygd = type.StartsWith("image/") && Hoder(del).GetValueOrDefault("content-disposition", "").StartsWith("inline", StringComparison.OrdinalIgnoreCase);
                if (!innebygd && !ics) vedlegg.Add(fil);
            }
            else if (del.Felt("body").Str("data") is { } d)
            {
                if (type == "text/plain") ren ??= Dekod(d);
                if (type == "text/html") html ??= Dekod(d);
            }
            if (dybde < 30) foreach (var p in del.Rader("parts")) Gaa(p, dybde + 1);
        }
        Gaa(payload, 0);
        var hoder = Hoder(payload);
        var (navn, adresse) = Avsender(hoder.GetValueOrDefault("from", ""));
        var dato = long.TryParse(m.Str("internalDate"), out long ms) && ms is > 0 and < 100_000_000_000_000 ? DateTimeOffset.FromUnixTimeMilliseconds(ms) : DateTimeOffset.UtcNow;
        string tekst = Rydd(ren ?? (html != null ? UtenHtml(html) : WebUtility.HtmlDecode(m.Str("snippet") ?? "")));
        return (new(navn, adresse, Avsender(hoder.GetValueOrDefault("to", "")).Navn, dato, hoder.GetValueOrDefault("subject", ""), tekst, vedlegg.TilListe(), hoder.GetValueOrDefault("message-id", "")), invitasjon);
    }

    private static string? Dekod(string s)
    {
        string b = s.Replace('-', '+').Replace('_', '/').TrimEnd('=');
        try
        {
            byte[] d = Convert.FromBase64String(b.PadRight((b.Length + 3) / 4 * 4, '='));
            try { return new UTF8Encoding(false, true).GetString(d); }
            catch (DecoderFallbackException) { return Encoding.Latin1.GetString(d); }
        }
        catch (FormatException) { return null; }
    }

    internal static (string Navn, string Adresse) Avsender(string s)
    {
        string foerste = Regex.Match(s, "^(\"[^\"]*\"|[^,])*").Value, navn = foerste, adresse = foerste;
        int a = foerste.IndexOf('<'), b = foerste.LastIndexOf('>');
        if (a >= 0 && a < b) (navn, adresse) = (foerste[..a], foerste[(a + 1)..b]);
        (navn, adresse) = (navn.Trim(' ', '"', '\''), adresse.Trim());
        if (navn == "" || navn.Contains('@')) navn = CultureInfo.InvariantCulture.TextInfo.ToTitleCase(adresse.Split('@')[0]);
        return (navn, adresse);
    }

    private static string UtenHtml(string h)
    {
        h = Regex.Replace(h, @"<(style|script)[^>]*>.*?</\1>", "", RegexOptions.IgnoreCase | RegexOptions.Singleline);
        h = Regex.Replace(h, @"<br\s*/?>|</p>|</div>|</tr>|</li>", "\n", RegexOptions.IgnoreCase);
        return WebUtility.HtmlDecode(Regex.Replace(h, "<[^>]+>", "")).Replace('\u00A0', ' ');
    }

    private static string Rydd(string t) => Regex.Replace(Regex.Replace(t.Replace("\r\n", "\n"), @"[ \t]+\n", "\n"), @"\n{3,}", "\n\n").Trim();
}
