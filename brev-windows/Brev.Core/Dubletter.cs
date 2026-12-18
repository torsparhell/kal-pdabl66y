namespace Brev.Core;

/// <summary>
/// Samme e-post i flere kontoer (Tor 18.12.2026, som på iPhone og Mac): tor@sparhell.no videresendes til Gmail, så
/// mye ligger i to innbokser. En konto med «skjul dubletter» (<see cref="Account.HideInbox"/>) viser bare det som
/// ikke finnes i en annen innboks. Kopiene finnes fortsatt, og arkiver/slett/lest/festet gjøres på dem også.
/// </summary>
public static class Dubletter
{
    /// <summary>ID-ene til kopiene som ikke skal vises i den samlede innboksen.</summary>
    public static HashSet<string> Kopier(IEnumerable<MessageSummary> innboks, IReadOnlySet<Guid> skjulerDubletter)
    {
        var alle = innboks.ToList();
        var kopier = new HashSet<string>();
        if (skjulerDubletter.Count == 0) return kopier;
        var synlige = new HashSet<string>(alle
            .Where(m => !skjulerDubletter.Contains(m.AccountId) && !string.IsNullOrEmpty(m.MessageId))
            .Select(m => Nokkel(m.MessageId!)));
        foreach (var m in alle)
        {
            if (skjulerDubletter.Contains(m.AccountId) && !string.IsNullOrEmpty(m.MessageId) && synlige.Contains(Nokkel(m.MessageId!)))
            {
                kopier.Add(m.Id);
            }
        }
        return kopier;
    }

    /// <summary>De andre kopiene av <paramref name="epost"/> (samme Message-ID, en annen konto).</summary>
    public static List<MessageSummary> AndreKopier(IEnumerable<MessageSummary> innboks, MessageSummary epost)
    {
        if (string.IsNullOrEmpty(epost.MessageId)) return new List<MessageSummary>();
        var n = Nokkel(epost.MessageId);
        return innboks.Where(m => m.Id != epost.Id && m.AccountId != epost.AccountId
            && !string.IsNullOrEmpty(m.MessageId) && Nokkel(m.MessageId!) == n).ToList();
    }

    private static string Nokkel(string id) => id.Trim().Trim('<', '>').Trim().ToLowerInvariant();
}
