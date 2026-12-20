namespace Brev.Core;

/// <summary>En mappe på serveren, slik mappeoppslaget trenger den.</summary>
/// <param name="FullName">Hele navnet («INBOX.Sent», «[Gmail]/Sent Mail»).</param>
/// <param name="Name">Siste ledd av navnet («Sent», «Sent Mail»).</param>
/// <param name="SpecialUse">Merket serveren selv har satt (SPECIAL-USE), hvis noe.</param>
/// <param name="IsAllMail">Gmails «All Mail» (merket \All).</param>
/// <param name="Selectable">Mappen kan åpnes (ikke bare en beholder for undermapper).</param>
public sealed record FolderInfo(string FullName, string Name, MailFolderKind? SpecialUse = null, bool IsAllMail = false, bool Selectable = true);

/// <summary>
/// Finner spesialmappene hos en konto: først etter serverens egne merker (SPECIAL-USE), så etter
/// vanlige navn – engelske, norske og Gmails «[Gmail]/…».
/// </summary>
public static class SpecialFolders
{
    private static readonly Dictionary<MailFolderKind, string[]> Names = new()
    {
        [MailFolderKind.Sent] = new[] { "Sent", "Sent Items", "Sent Messages", "Sent Mail", "Sendt", "Sendte elementer", "Sendt e-post", "Sendte" },
        [MailFolderKind.Drafts] = new[] { "Drafts", "Draft", "Kladd", "Kladder", "Utkast" },
        [MailFolderKind.Archive] = new[] { "Archive", "Archives", "Arkiv", "Arkivert" },
        [MailFolderKind.Trash] = new[] { "Trash", "Deleted Items", "Deleted Messages", "Deleted", "Bin", "Papirkurv", "Slettede elementer", "Slettet" },
        [MailFolderKind.Spam] = new[] { "Spam", "Junk", "Junk E-mail", "Junk Email", "Junk Mail", "Bulk Mail", "Søppelpost", "Søppel", "Useriøs e-post" },
    };

    /// <summary>Navnene Gmail bruker på «All Mail» (engelsk og norsk).</summary>
    private static readonly string[] AllMailNames = { "All Mail", "Alle e-poster", "All e-post" };

    /// <summary>Navnet nye spesialmapper får når serveren mangler dem.</summary>
    public static string DefaultName(MailFolderKind kind) => kind switch
    {
        MailFolderKind.Inbox => "INBOX",
        MailFolderKind.Sent => "Sent",
        MailFolderKind.Drafts => "Drafts",
        MailFolderKind.Archive => "Archive",
        MailFolderKind.Trash => "Trash",
        MailFolderKind.Spam => "Spam",
        _ => kind.ToString(),
    };

    /// <summary>
    /// Mappen som brukes til <paramref name="kind"/>, eller null når kontoen ikke har noen.
    /// For Gmail er «arkivet» All Mail: å arkivere der betyr å ta e-posten ut av innboksen.
    /// </summary>
    public static FolderInfo? Resolve(MailFolderKind kind, IEnumerable<FolderInfo> folders, bool isGmail)
    {
        var list = folders.Where(f => f.Selectable).ToList();

        if (kind == MailFolderKind.Inbox)
            return list.FirstOrDefault(f => string.Equals(f.FullName, "INBOX", StringComparison.OrdinalIgnoreCase))
                ?? list.FirstOrDefault(f => f.SpecialUse == MailFolderKind.Inbox);

        if (kind == MailFolderKind.Archive && isGmail)
        {
            var all = list.FirstOrDefault(f => f.IsAllMail) ?? list.FirstOrDefault(f => IsGmailAllMail(f.FullName));
            if (all != null) return all;
        }

        // 1. Serverens eget merke
        var marked = list.FirstOrDefault(f => f.SpecialUse == kind);
        if (marked != null) return marked;

        // 2. Vanlige navn, i prioritert rekkefølge. Mapper på øverste nivå går foran undermapper.
        if (!Names.TryGetValue(kind, out var names)) return null;
        foreach (var name in names)
        {
            var hit = list
                .Where(f => f.SpecialUse == null || f.SpecialUse == kind)
                .Where(f => string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase)
                    || string.Equals(f.FullName, name, StringComparison.OrdinalIgnoreCase))
                .OrderBy(f => Depth(f))
                .ThenBy(f => f.FullName.Length)
                .FirstOrDefault();
            if (hit != null) return hit;
        }
        return null;
    }

    /// <summary>Ligner mappenavnet på Søppelpost («Spam», «Junk», «[Gmail]/Spam», «INBOX.Junk» …)?</summary>
    public static bool IsSpamName(string? fullName)
    {
        if (string.IsNullOrEmpty(fullName)) return false;
        string siste = fullName.Split('/', '.').Last();
        return Names[MailFolderKind.Spam].Any(n => string.Equals(n, siste, StringComparison.OrdinalIgnoreCase)
            || string.Equals(n, fullName, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>Er dette Gmails «All Mail» (der arkivert e-post ligger)?</summary>
    public static bool IsGmailAllMail(string? fullName)
    {
        if (string.IsNullOrEmpty(fullName)) return false;
        return AllMailNames.Any(n => fullName.EndsWith("/" + n, StringComparison.OrdinalIgnoreCase)
            && (fullName.StartsWith("[Gmail]", StringComparison.OrdinalIgnoreCase)
                || fullName.StartsWith("[Google Mail]", StringComparison.OrdinalIgnoreCase)));
    }

    /// <summary>Hvor dypt mappen ligger. «INBOX.Sent» og «[Gmail]/Sent Mail» regnes som øverste nivå.</summary>
    private static int Depth(FolderInfo folder)
    {
        var path = folder.FullName;
        foreach (var prefix in new[] { "INBOX.", "INBOX/", "[Gmail]/", "[Google Mail]/" })
        {
            if (path.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            {
                path = path[prefix.Length..];
                break;
            }
        }
        return path.Count(c => c == '/' || c == '.');
    }
}
