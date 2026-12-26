using System.Text.RegularExpressions;

namespace Brev.Core;

/// <summary>
/// Rydder emnefelt med lange kjeder av «Svar: Svar: SV: Re: Fwd: …» – samme regel som i iPhone-utgaven.
/// Visning: høyst én forstavelse («Sv: » eller «Vs: »). Svar og videresending: alltid nøyaktig én.
/// </summary>
public static class Emne
{
    private static readonly string[] SvarOrd = { "re", "sv", "svar", "aw", "antw" };
    private static readonly string[] VideresendOrd = { "vs", "fw", "fwd", "wg", "videresend", "videresendt" };

    /// <summary>Én forstavelse: ord, valgfri teller ([2] eller (2)), kolon. Også fullbreddekolon.</summary>
    private static readonly Regex Forstavelse = new(
        @"^\s*(" + string.Join("|", SvarOrd.Concat(VideresendOrd)) + @")\s*(\[\d+\]|\(\d+\))?\s*[:：]\s*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// <summary>
    /// Spam-merker som spamfilteret hos et webhotell setter foran emnet: «***SPAM***», «[SPAM]»,
    /// «{Spam?}», «SPAM:» o.l. Fjernes alltid – også i svar og videresending.
    /// </summary>
    private static readonly Regex SpamMerke = new(
        @"^\s*(\*+\s*spam\s*\*+|\[\s*spam\??\s*\]|\{\s*spam\??\s*\}|\(\s*spam\??\s*\)|spam\s*[:：])\s*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    /// <summary>Emnet uten spam-merke foran.</summary>
    public static string UtenSpamMerke(string? emne)
    {
        var s = emne ?? "";
        while (true)
        {
            var m = SpamMerke.Match(s);
            if (!m.Success || m.Length == 0) return s;
            s = s[m.Length..];
        }
    }

    /// <summary>Emnet uten noen Sv:/Re:/Vs:-forstavelser.</summary>
    public static string Rent(string? emne) => Splitt(emne).Resten;

    /// <summary>Er den ytterste forstavelsen et svar («Sv:», «Re:» …)?</summary>
    public static bool ErSvar(string? emne) => Splitt(emne).Første is string f && SvarOrd.Contains(f);

    /// <summary>Er den ytterste forstavelsen en videresending («Vs:», «Fwd:» …)?</summary>
    public static bool ErVideresending(string? emne) => Splitt(emne).Første is string f && VideresendOrd.Contains(f);

    /// <summary>Til visning: «Sv: » eller «Vs: » én gang foran, avhengig av den ytterste forstavelsen.</summary>
    public static string Ryddet(string? emne)
    {
        var (første, rest) = Splitt(emne);
        var helt = UtenSpamMerke(emne).Trim();
        if (første == null) return helt;
        if (rest.Length == 0) return helt;
        return (VideresendOrd.Contains(første) ? "Vs: " : "Sv: ") + rest;
    }

    /// <summary>Emnet til et svar: nøyaktig én «Sv: ».</summary>
    public static string Svar(string? emne)
    {
        var r = Rent(emne);
        return r.Length == 0 ? "Sv:" : "Sv: " + r;
    }

    /// <summary>Emnet til en videresending: nøyaktig én «Vs: ».</summary>
    public static string Videresend(string? emne)
    {
        var r = Rent(emne);
        return r.Length == 0 ? "Vs:" : "Vs: " + r;
    }

    /// <summary>(første forstavelse i små bokstaver, resten av emnet)</summary>
    private static (string? Første, string Resten) Splitt(string? emne)
    {
        var s = UtenSpamMerke(emne).Trim();
        string? første = null;
        while (true)
        {
            var m = Forstavelse.Match(s);
            if (!m.Success || m.Length == 0) break;
            første ??= m.Groups[1].Value.ToLowerInvariant();
            s = UtenSpamMerke(s[m.Length..]);
        }
        return (første, s.Trim());
    }
}

/// <summary>
/// Nøkkelen som samler e-poster i samme samtale: den første e-posten i kjeden (References),
/// ellers den det svares på (In-Reply-To), ellers e-postens egen Message-ID. Uten noen ID brukes emnet.
/// </summary>
public static class ThreadKey
{
    public static string From(string? messageId, string? inReplyTo, IEnumerable<string>? references, string? subject)
    {
        if (references != null)
        {
            foreach (var r in references)
            {
                var id = Normalize(r);
                if (id.Length > 0) return id;
            }
        }
        var reply = Normalize(inReplyTo);
        if (reply.Length > 0) return reply;
        var own = Normalize(messageId);
        if (own.Length > 0) return own;
        return "emne:" + Emne.Rent(subject).ToLowerInvariant();
    }

    /// <summary>Message-ID uten vinkelparenteser og mellomrom, med små bokstaver.</summary>
    public static string Normalize(string? messageId)
    {
        if (string.IsNullOrWhiteSpace(messageId)) return "";
        return messageId.Trim().Trim('<', '>').Trim().ToLowerInvariant();
    }
}
