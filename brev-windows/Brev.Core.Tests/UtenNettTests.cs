using System.Text;
using MimeKit;
using Xunit;

namespace Brev.Core.Tests;

public class UtenNettTests
{
    private static MessageSummary E(Guid konto, uint uid) =>
        new() { AccountId = konto, Uid = uid, Date = new DateTimeOffset(2026, 12, 1, 12, (int)uid, 0, TimeSpan.Zero) };

    [Fact]
    public void Kontoen_som_ikke_svarer_beholder_epostene_sine_i_innboksen()
    {
        Guid a = Guid.NewGuid(), b = Guid.NewGuid();
        var gamle = new[] { E(a, 1), E(b, 2), E(b, 3) };
        var svar = new UnifiedInbox(new[] { E(a, 5) }, new[] { new AccountFailure(b, new MailException(MailErrorKind.Network, "uten nett")) });

        // 3 er arkivert herfra og skal ikke tilbake; den gamle fra a er borte fordi a svarte
        Assert.Equal(new uint[] { 5, 2 }, svar.MedGamle(gamle, m => m.Uid == 3).Select(m => m.Uid));
        Assert.Equal(new uint[] { 5 }, new UnifiedInbox(new[] { E(a, 5) }, Array.Empty<AccountFailure>()).MedGamle(gamle, _ => false).Select(m => m.Uid));
    }

    [Fact]
    public void Nytt_passord_paa_pcen_skrives_ikke_over_av_det_gamle_fra_serveren()
    {
        var lager = new InMemorySecretStore();
        var id = Guid.NewGuid();
        Assert.True(SecretKeys.TaImotPassord(lager, id, "gammelt"));

        SecretKeys.HuskGammelt(lager, id, "gammelt");
        lager.Set(SecretKeys.Password(id), "nytt");
        Assert.False(SecretKeys.TaImotPassord(lager, id, "gammelt"));
        Assert.Equal("nytt", lager.Get(SecretKeys.Password(id)));

        // Byttet på iPhone også: ingenting å gjøre, og neste bytte der gjelder igjen
        Assert.False(SecretKeys.TaImotPassord(lager, id, "nytt"));
        Assert.True(SecretKeys.TaImotPassord(lager, id, "enda nyere"));
        Assert.Equal("enda nyere", lager.Get(SecretKeys.Password(id)));
    }

    [Fact]
    public void Feil_passord_foerst_og_riktig_etterpaa_beholdes_ved_kontosynk()
    {
        var lager = new InMemorySecretStore();
        var forsok = new Passordforsok(lager);
        var id = Guid.NewGuid();
        SecretKeys.TaImotPassord(lager, id, "gammelt");

        foreach (var skrevet in new[] { "feil", "riktig", "riktig" })
        {
            forsok.Prov(id, lager.Get(SecretKeys.Password(id)), skrevet);
            lager.Set(SecretKeys.Password(id), skrevet);
        }
        SecretKeys.HuskGammelt(lager, id, forsok.Virket(id));

        Assert.False(SecretKeys.TaImotPassord(lager, id, "gammelt"));
        Assert.Equal("riktig", lager.Get(SecretKeys.Password(id)));
        Assert.Null(forsok.Virket(id));
    }

    [Fact]
    public void Feil_passord_beholdes_ikke_som_det_gamle_etter_omstart()
    {
        var lager = new InMemorySecretStore();
        var id = Guid.NewGuid();
        SecretKeys.TaImotPassord(lager, id, "gammelt");

        // Feil passord, så startes Brev på nytt (ny Passordforsok, samme lager), så det riktige
        new Passordforsok(lager).Prov(id, lager.Get(SecretKeys.Password(id)), "feil");
        lager.Set(SecretKeys.Password(id), "feil");
        var etterOmstart = new Passordforsok(lager);
        etterOmstart.Prov(id, lager.Get(SecretKeys.Password(id)), "riktig");
        lager.Set(SecretKeys.Password(id), "riktig");
        SecretKeys.HuskGammelt(lager, id, etterOmstart.Virket(id));

        Assert.False(SecretKeys.TaImotPassord(lager, id, "gammelt"));
        Assert.Equal("riktig", lager.Get(SecretKeys.Password(id)));
    }

    [Fact]
    public void Send_senere_gir_ascii_med_korte_linjer_og_uten_blindkopi()
    {
        var tekst = string.Concat(Enumerable.Repeat("Blåbærsyltetøy og ærfugl. ", 200));
        var raa = MessageComposer.BuildRaw(new OutgoingMessage
        {
            From = new EmailAddress("Pål Ås", "meg@example.com"),
            To = new[] { new EmailAddress("Kari", "kari@example.org") },
            Bcc = new[] { new EmailAddress("", "skjult@example.net") },
            Subject = "Æøå",
            TextBody = tekst,
            HtmlBody = "<div>" + tekst + "</div>",
        });

        Assert.All(raa, c => Assert.True(c < 128));
        Assert.All(raa.Split('\n'), l => Assert.True(l.Length <= 998));
        Assert.DoesNotContain("skjult@example.net", raa);
        var lest = MimeMessage.Load(new MemoryStream(Encoding.ASCII.GetBytes(raa)));
        Assert.Equal(tekst.Trim(), lest.TextBody.Trim());
        Assert.Equal("Æøå", lest.Subject);
    }
}
