using Xunit;

namespace Brev.Core.Tests;

public sealed class AccountStoreTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), "brev-test-" + Guid.NewGuid().ToString("N"));

    public void Dispose()
    {
        try { if (Directory.Exists(_dir)) Directory.Delete(_dir, recursive: true); } catch (IOException) { }
    }

    private static Account Imap() => new()
    {
        DisplayName = "Kari Nordmann",
        Label = "Jobb",
        Email = "kari@example.com",
        Username = "kari",
        ImapHost = "imap.example.com",
        SmtpHost = "smtp.example.com",
        SmtpPort = 587,
        Signature = "Hilsen Kari\nÆØÅ",
    };

    [Fact]
    public void Kontoene_overlever_lagring_og_lesing()
    {
        var store = new AccountStore(_dir);
        store.Load();
        Assert.Empty(store.Accounts);

        var imap = Imap();
        var gmail = Account.ForGmail("kari@example.org", "Kari Nordmann");
        store.Upsert(imap);
        store.Upsert(gmail);

        var again = new AccountStore(_dir);
        again.Load();
        Assert.Null(again.LoadWarning);
        Assert.Equal(new[] { imap, gmail }, again.Accounts);
        Assert.Equal(AccountKind.Gmail, again.Find(gmail.Id)?.Kind);
        Assert.Equal(993, again.Find(imap.Id)?.ImapPort);
        Assert.Equal(587, again.Find(imap.Id)?.SmtpPort);
    }

    [Fact]
    public void Upsert_erstatter_konto_med_samme_id_og_Remove_fjerner()
    {
        var store = new AccountStore(_dir);
        var account = Imap();
        store.Upsert(account);
        store.Upsert(account with { Label = "Privat" });

        Assert.Single(store.Accounts);
        Assert.Equal("Privat", store.Accounts[0].Label);

        Assert.True(store.Remove(account.Id));
        Assert.False(store.Remove(account.Id));

        var again = new AccountStore(_dir);
        again.Load();
        Assert.Empty(again.Accounts);
    }

    [Fact]
    public void Fila_har_samme_feltnavn_som_iPhone_utgaven_og_ingen_hemmeligheter()
    {
        var store = new AccountStore(_dir);
        store.Upsert(Account.ForGmail("kari@example.org", "Kari Nordmann"));

        var json = File.ReadAllText(store.FilePath);
        Assert.Contains("\"kind\": \"gmail\"", json);
        Assert.Contains("\"imapHost\": \"imap.gmail.com\"", json);
        Assert.Contains("\"displayName\": \"Kari Nordmann\"", json);
        Assert.DoesNotContain("password", json);
        Assert.DoesNotContain("token", json);
    }

    [Fact]
    public void Lagring_etterlater_ingen_midlertidige_filer()
    {
        var store = new AccountStore(_dir);
        store.Upsert(Imap());
        store.Upsert(Account.ForGmail("kari@example.org", "Kari"));

        Assert.Equal(new[] { AccountStore.FileName }, Directory.GetFiles(_dir).Select(Path.GetFileName).ToArray());
    }

    [Fact]
    public void Uleselig_fil_gir_tom_liste_advarsel_og_sikkerhetskopi()
    {
        Directory.CreateDirectory(_dir);
        var store = new AccountStore(_dir);
        File.WriteAllText(store.FilePath, "{ dette er ikke JSON");

        store.Load();

        Assert.Empty(store.Accounts);
        Assert.NotNull(store.LoadWarning);
        Assert.Contains("uleselig", string.Join(" ", Directory.GetFiles(_dir)));
    }

    [Fact]
    public void Hemmelighetslageret_i_minnet_lagrer_og_sletter()
    {
        var secrets = new InMemorySecretStore();
        var id = Guid.NewGuid();
        Assert.Null(secrets.Get(SecretKeys.Password(id)));
        secrets.Set(SecretKeys.Password(id), "hemmelig");
        Assert.Equal("hemmelig", secrets.Get(SecretKeys.Password(id)));
        Assert.NotEqual(SecretKeys.Password(id), SecretKeys.GoogleRefreshToken(id));
        secrets.Delete(SecretKeys.Password(id));
        Assert.Null(secrets.Get(SecretKeys.Password(id)));
    }
}
