namespace Brev.Core;

/// <summary>Én rad i lista: den nyeste e-posten i samtalen, og alle e-postene raden står for (nyeste først).</summary>
public sealed record Samtalerad(MessageSummary Topp, IReadOnlyList<MessageSummary> Alle)
{
    /// <summary>Antall ulike e-poster (samme e-post i to mapper teller én gang).</summary>
    public int Antall => Alle.Select(m => string.IsNullOrEmpty(m.MessageId) ? m.Id : m.MessageId!).Distinct(StringComparer.OrdinalIgnoreCase).Count();
}

/// <summary>
/// Samler e-poster som hører sammen (Tor 26.12.2026), med samme regler som iPhone og Mac (MailStore.collapseThreads):
///  – felles Message-ID, In-Reply-To eller References, uansett hvor i kjeden,
///  – et svar uten slike hoder (Outlook o.l.) hører til den nærmeste eldre e-posten med samme emne, når de to har en
///    person felles,
///  – din egen videresending til deg selv hører til originalen, også når den kom ut av søppelpost.
/// Likt emne alene er aldri nok: to fakturaer er to rader, og en ny e-post etter svarene er en ny samtale (21.12.2026).
/// </summary>
public static class Samtaler
{
    private static readonly TimeSpan SvarFrist = TimeSpan.FromDays(90);
    private static readonly TimeSpan VideresendFrist = TimeSpan.FromDays(30);
    /// <summary>Klokka på to maskiner kan gå litt ulikt: originalen kan se ut til å være noen minutter nyere.</summary>
    private static readonly TimeSpan Slingring = TimeSpan.FromMinutes(5);
    private const int KortesteEmne = 4;

    /// <summary>Lista med én rad per samtale, nyeste øverst.</summary>
    /// <param name="vises">E-postene lista skal vise.</param>
    /// <param name="andre">Andre e-poster som er hentet (Sendt o.l.). De binder svarene sammen, men vises ikke.</param>
    /// <param name="egne">Dine egne e-postadresser.</param>
    public static IReadOnlyList<Samtalerad> Samle(IEnumerable<MessageSummary> vises, IEnumerable<MessageSummary> andre, IEnumerable<string> egne)
    {
        var alle = Unike(vises);
        var antallVist = alle.Count;
        var sett = alle.Select(m => m.Id).ToHashSet(StringComparer.Ordinal);
        alle.AddRange(andre.Where(m => sett.Add(m.Id)));
        var rot = Koble(alle, egne);

        var grupper = new Dictionary<int, List<MessageSummary>>();
        for (var i = 0; i < antallVist; i++)
        {
            if (!grupper.TryGetValue(rot[i], out var gruppe)) grupper[rot[i]] = gruppe = new List<MessageSummary>();
            gruppe.Add(alle[i]);
        }
        return grupper.Values.SelectMany(DelPaaKonto).Select(Rad)
            .OrderByDescending(r => r.Topp.Date).ThenByDescending(r => r.Topp.Uid).ToList();
    }

    /// <summary>Alle e-postene i samme samtale som <paramref name="epost"/>, eldste først. Samme e-post i flere mapper: én gang.</summary>
    public static IReadOnlyList<MessageSummary> Finn(MessageSummary epost, IEnumerable<MessageSummary> hentet, IEnumerable<string> egne)
    {
        var alle = Unike(hentet);
        var plass = alle.FindIndex(m => m.Id == epost.Id);
        if (plass < 0)
        {
            plass = alle.Count;
            alle.Add(epost);
        }
        var rot = Koble(alle, egne);
        return alle.Where((_, i) => rot[i] == rot[plass])
            .GroupBy(m => string.IsNullOrEmpty(m.MessageId) ? m.Id : m.MessageId!, StringComparer.OrdinalIgnoreCase)
            .Select(g => g.OrderBy(m => m.Id == epost.Id ? 0 : m.AccountId == epost.AccountId && m.Folder == epost.Folder ? 1 : IInnboks(m) ? 2 : 3).First())
            .OrderBy(m => m.Date).ToList();
    }

    private static bool IInnboks(MessageSummary m) => string.Equals(m.Folder, "INBOX", StringComparison.OrdinalIgnoreCase);

    private static List<MessageSummary> Unike(IEnumerable<MessageSummary> liste)
    {
        var sett = new HashSet<string>(StringComparer.Ordinal);
        return liste.Where(m => sett.Add(m.Id)).ToList();
    }

    private static Samtalerad Rad(List<MessageSummary> gruppe)
    {
        var alle = gruppe.OrderByDescending(m => m.Date).ThenByDescending(m => m.Uid).ToList();
        // Ulest når noe i samtalen er ulest, festet når noe er festet, binders når noe har vedlegg
        var topp = alle.Count == 1 ? alle[0] : alle[0] with
        {
            IsRead = alle.All(m => m.IsRead),
            IsFlagged = alle.Any(m => m.IsFlagged),
            HasAttachments = alle.Any(m => m.HasAttachments),
        };
        return new Samtalerad(topp, alle);
    }

    /// <summary>
    /// Ligger samme e-post i to kontoer og begge skal vises («Vis alt fra innboksen»), får hver konto sin rad som før.
    /// Ellers går samtalen på tvers av kontoene.
    /// </summary>
    private static IEnumerable<List<MessageSummary>> DelPaaKonto(List<MessageSummary> gruppe)
    {
        var dobbel = gruppe.Where(m => !string.IsNullOrEmpty(m.MessageId))
            .GroupBy(m => m.MessageId!, StringComparer.OrdinalIgnoreCase)
            .Any(g => g.Select(m => m.AccountId).Distinct().Count() > 1);
        return dobbel ? gruppe.GroupBy(m => m.AccountId).Select(g => g.ToList()) : new[] { gruppe };
    }

    /// <summary>Samtalen hver e-post hører til (samme tall = samme samtale).</summary>
    private static int[] Koble(List<MessageSummary> alle, IEnumerable<string> egneAdresser)
    {
        var over = Enumerable.Range(0, alle.Count).ToArray();
        int Finn(int i)
        {
            while (over[i] != i) i = over[i] = over[over[i]];
            return i;
        }
        void Slaa(int a, int b) => over[Finn(b)] = Finn(a);

        var eier = new Dictionary<string, int>(StringComparer.Ordinal);
        var paaEmne = new Dictionary<string, List<int>>(StringComparer.Ordinal);
        for (var i = 0; i < alle.Count; i++)
        {
            foreach (var id in Ider(alle[i]))
            {
                if (eier.TryGetValue(id, out var j)) Slaa(j, i);
                else eier[id] = i;
            }
            var emne = Emne.Rent(Raatt(alle[i])).ToLowerInvariant();
            if (emne.Length < KortesteEmne) continue;
            if (!paaEmne.TryGetValue(emne, out var liste)) paaEmne[emne] = liste = new List<int>();
            liste.Add(i);
        }

        var egne = new HashSet<string>(egneAdresser.Where(a => !string.IsNullOrWhiteSpace(a)).Select(a => a.Trim()), StringComparer.OrdinalIgnoreCase);
        foreach (var liste in paaEmne.Values.Where(l => l.Count > 1))
        {
            foreach (var i in liste)
            {
                var m = alle[i];
                int? maal = null;
                if (Emne.ErSvar(Raatt(m)) && UtenHoder(m))
                {
                    var mulige = liste.Where(j => j != i && Eldre(alle[j], m, SvarFrist) && HarFellesPerson(m, alle[j], egne)).ToList();
                    maal = Nyeste(alle, mulige.Where(j => !Emne.ErSvar(Raatt(alle[j])) && !Emne.ErVideresending(Raatt(alle[j])))) ?? Nyeste(alle, mulige);
                }
                else if (TilMegSelv(m, egne))
                {
                    maal = Original(alle, liste.Where(j => j != i && Eldre(alle[j], m, VideresendFrist) && !TilMegSelv(alle[j], egne)).ToList(), m);
                }
                if (maal is int funnet) Slaa(funnet, i);
            }
        }
        for (var i = 0; i < over.Length; i++) over[i] = Finn(i);
        return over;
    }

    private static string Raatt(MessageSummary m) => m.RawSubject.Length > 0 ? m.RawSubject : m.Subject;

    private static IEnumerable<string> Ider(MessageSummary m) =>
        m.References.Append(m.InReplyTo).Append(m.MessageId).Select(ThreadKey.Normalize).Where(id => id.Length > 0).Distinct(StringComparer.Ordinal);

    private static bool UtenHoder(MessageSummary m) =>
        ThreadKey.Normalize(m.InReplyTo).Length == 0 && m.References.All(r => ThreadKey.Normalize(r).Length == 0);

    private static bool Eldre(MessageSummary gammel, MessageSummary ny, TimeSpan frist) =>
        gammel.Date <= ny.Date + Slingring && ny.Date - gammel.Date <= frist;

    private static int? Nyeste(List<MessageSummary> alle, IEnumerable<int> plasser)
    {
        int? best = null;
        foreach (var j in plasser)
            if (best is not int b || alle[j].Date > alle[b].Date) best = j;
        return best;
    }

    /// <summary>
    /// Har svaret og den eldre e-posten en annen enn deg selv felles? Den som svarer, må ha fått eller sendt den, eller
    /// svaret må gå til avsenderen. Du er med på alt i innboksen, så du teller ikke.
    /// </summary>
    private static bool HarFellesPerson(MessageSummary svar, MessageSummary eldre, HashSet<string> egne)
    {
        bool Annen(string a) => !string.IsNullOrWhiteSpace(a) && !egne.Contains(a.Trim());
        var iEldre = eldre.To.Concat(eldre.Cc).Concat(eldre.ReplyTo).Select(a => a.Address).Append(eldre.FromAddress)
            .Where(Annen).Select(a => a.Trim()).ToHashSet(StringComparer.OrdinalIgnoreCase);
        if (Annen(svar.FromAddress) && iEldre.Contains(svar.FromAddress.Trim())) return true;
        var mottakere = svar.To.Concat(svar.Cc).Select(a => a.Address).Where(Annen);
        return Annen(svar.FromAddress)
            ? Annen(eldre.FromAddress) && mottakere.Any(a => string.Equals(a.Trim(), eldre.FromAddress.Trim(), StringComparison.OrdinalIgnoreCase))
            : mottakere.Any(a => iEldre.Contains(a.Trim()));
    }

    /// <summary>En videresending fra en av dine egne adresser til en av dine egne adresser.</summary>
    private static bool TilMegSelv(MessageSummary m, HashSet<string> egne) =>
        Emne.ErVideresending(Raatt(m)) && egne.Contains(m.FromAddress.Trim())
        && m.To.Concat(m.Cc).Any(a => egne.Contains((a.Address ?? "").Trim()));

    /// <summary>
    /// Originalen til videresendingen blant eldre e-poster med samme emne. Står hodet til originalen («Fra: …») i starten
    /// av teksten, må avsenderen stemme. Står det ikke der, må alle de mulige være fra samme avsender.
    /// </summary>
    private static int? Original(List<MessageSummary> alle, List<int> mulige, MessageSummary videresendt)
    {
        if (mulige.Count == 0) return null;
        var tekst = videresendt.Preview;
        var nevnt = mulige.Where(j =>
            (alle[j].FromAddress.Length > 0 && tekst.Contains(alle[j].FromAddress, StringComparison.OrdinalIgnoreCase))
            || (alle[j].FromName.Length > 2 && tekst.Contains(alle[j].FromName, StringComparison.OrdinalIgnoreCase))).ToList();
        if (nevnt.Count > 0) return Nyeste(alle, nevnt);
        if (HarHode(tekst)) return null;
        return mulige.Select(j => alle[j].FromAddress.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).Count() == 1 ? Nyeste(alle, mulige) : null;
    }

    private static readonly System.Text.RegularExpressions.Regex Hode = new(
        @"\b(fra|from|från|von)\s*:", System.Text.RegularExpressions.RegexOptions.IgnoreCase | System.Text.RegularExpressions.RegexOptions.CultureInvariant);

    private static bool HarHode(string tekst) => Hode.IsMatch(tekst);
}
