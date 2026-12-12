using Xunit;

namespace Brev.Core.Tests;

public class SpesialmapperTests
{
    private static FolderInfo F(string fullName, MailFolderKind? use = null, bool all = false, bool selectable = true)
    {
        var index = fullName.LastIndexOfAny(new[] { '/', '.' });
        return new FolderInfo(fullName, index < 0 ? fullName : fullName[(index + 1)..], use, all, selectable);
    }

    [Fact]
    public void Serverens_merke_gaar_foran_navn()
    {
        var folders = new[] { F("INBOX"), F("Sent"), F("Utboks-arkiv", MailFolderKind.Sent) };
        Assert.Equal("Utboks-arkiv", SpecialFolders.Resolve(MailFolderKind.Sent, folders, isGmail: false)?.FullName);
    }

    [Theory]
    [InlineData(MailFolderKind.Sent, "INBOX.Sendt")]
    [InlineData(MailFolderKind.Drafts, "INBOX.Kladd")]
    [InlineData(MailFolderKind.Archive, "INBOX.Arkiv")]
    [InlineData(MailFolderKind.Trash, "INBOX.Papirkurv")]
    [InlineData(MailFolderKind.Spam, "INBOX.Søppelpost")]
    public void Norske_navn_finnes(MailFolderKind kind, string ventet)
    {
        var folders = new[]
        {
            F("INBOX"), F("INBOX.Sendt"), F("INBOX.Kladd"), F("INBOX.Arkiv"), F("INBOX.Papirkurv"), F("INBOX.Søppelpost"), F("INBOX.Kvitteringer"),
        };
        Assert.Equal(ventet, SpecialFolders.Resolve(kind, folders, isGmail: false)?.FullName);
    }

    [Theory]
    [InlineData(MailFolderKind.Sent, "Sent Items")]
    [InlineData(MailFolderKind.Drafts, "Drafts")]
    [InlineData(MailFolderKind.Trash, "Deleted Items")]
    [InlineData(MailFolderKind.Spam, "Junk E-mail")]
    [InlineData(MailFolderKind.Archive, "Archive")]
    public void Engelske_navn_finnes_uansett_store_og_smaa_bokstaver(MailFolderKind kind, string ventet)
    {
        var folders = new[] { F("INBOX"), F("SENT ITEMS"), F("drafts"), F("Deleted Items"), F("Junk E-mail"), F("archive") };
        Assert.Equal(ventet, SpecialFolders.Resolve(kind, folders, isGmail: false)?.FullName, ignoreCase: true);
    }

    [Fact]
    public void Gmail_bruker_All_Mail_som_arkiv()
    {
        var folders = new[]
        {
            F("INBOX"), F("[Gmail]", selectable: false), F("[Gmail]/All Mail", all: true), F("[Gmail]/Sent Mail", MailFolderKind.Sent),
            F("[Gmail]/Trash", MailFolderKind.Trash), F("[Gmail]/Spam", MailFolderKind.Spam), F("[Gmail]/Drafts", MailFolderKind.Drafts), F("Archive"),
        };
        Assert.Equal("[Gmail]/All Mail", SpecialFolders.Resolve(MailFolderKind.Archive, folders, isGmail: true)?.FullName);
        Assert.Equal("[Gmail]/Sent Mail", SpecialFolders.Resolve(MailFolderKind.Sent, folders, isGmail: true)?.FullName);
        Assert.Equal("[Gmail]/Trash", SpecialFolders.Resolve(MailFolderKind.Trash, folders, isGmail: true)?.FullName);
    }

    [Fact]
    public void Gmail_uten_merker_finnes_paa_navn_ogsaa_norsk()
    {
        var folders = new[] { F("INBOX"), F("[Gmail]/Alle e-poster"), F("[Gmail]/Sendt e-post"), F("[Gmail]/Papirkurv") };
        Assert.Equal("[Gmail]/Alle e-poster", SpecialFolders.Resolve(MailFolderKind.Archive, folders, isGmail: true)?.FullName);
        Assert.Equal("[Gmail]/Sendt e-post", SpecialFolders.Resolve(MailFolderKind.Sent, folders, isGmail: true)?.FullName);
        Assert.Equal("[Gmail]/Papirkurv", SpecialFolders.Resolve(MailFolderKind.Trash, folders, isGmail: true)?.FullName);
        Assert.True(SpecialFolders.IsGmailAllMail("[Gmail]/All Mail"));
        Assert.False(SpecialFolders.IsGmailAllMail("Prosjekt/All Mail"));
    }

    [Fact]
    public void Mappe_paa_overste_nivaa_gaar_foran_undermappe()
    {
        var folders = new[] { F("INBOX"), F("Prosjekt/Sent"), F("Sent") };
        Assert.Equal("Sent", SpecialFolders.Resolve(MailFolderKind.Sent, folders, isGmail: false)?.FullName);
    }

    [Fact]
    public void Mangler_mappen_gis_null()
    {
        var folders = new[] { F("INBOX"), F("Kvitteringer") };
        Assert.Null(SpecialFolders.Resolve(MailFolderKind.Archive, folders, isGmail: false));
    }

    [Fact]
    public void Mappe_som_ikke_kan_aapnes_velges_ikke()
    {
        var folders = new[] { F("INBOX"), F("Trash", selectable: false), F("Papirkurv") };
        Assert.Equal("Papirkurv", SpecialFolders.Resolve(MailFolderKind.Trash, folders, isGmail: false)?.FullName);
    }

    [Fact]
    public void Innboksen_er_INBOX()
    {
        var folders = new[] { F("Sent"), F("inbox") };
        Assert.Equal("inbox", SpecialFolders.Resolve(MailFolderKind.Inbox, folders, isGmail: false)?.FullName);
    }
}
