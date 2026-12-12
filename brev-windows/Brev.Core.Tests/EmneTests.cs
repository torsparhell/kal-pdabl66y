using Xunit;

namespace Brev.Core.Tests;

public class EmneTests
{
    [Theory]
    [InlineData("Hei", "Hei")]
    [InlineData("  Hei  ", "Hei")]
    [InlineData("***SPAM*** Hei", "Hei")]
    [InlineData("*****SPAM***** Hei", "Hei")]
    [InlineData("[SPAM] Hei", "Hei")]
    [InlineData("{Spam?} Hei", "Hei")]
    [InlineData("SPAM: Hei", "Hei")]
    [InlineData("Re: Hei", "Sv: Hei")]
    [InlineData("RE: SV: Svar: Hei", "Sv: Hei")]
    [InlineData("Fwd: Re: Hei", "Vs: Hei")]
    [InlineData("VS: FW: Hei", "Vs: Hei")]
    [InlineData("SV: ***SPAM*** Re: Hei", "Sv: Hei")]
    [InlineData("***SPAM*** Sv: Hei", "Sv: Hei")]
    [InlineData("Re[2]: Hei", "Sv: Hei")]
    [InlineData("RE (3): Hei", "Sv: Hei")]
    [InlineData("Sv： Hei", "Sv: Hei")]
    [InlineData("AW: WG: Hei", "Sv: Hei")]
    [InlineData("Resultat: bra", "Resultat: bra")]
    [InlineData("Svaret: 42", "Svaret: 42")]
    [InlineData("Re:", "Re:")]
    [InlineData("", "")]
    public void Ryddet_gir_hoyst_en_forstavelse(string emne, string ventet)
    {
        Assert.Equal(ventet, Emne.Ryddet(emne));
    }

    [Theory]
    [InlineData("Hei", "Sv: Hei")]
    [InlineData("Sv: Hei", "Sv: Hei")]
    [InlineData("Re: SV: Re: Hei", "Sv: Hei")]
    [InlineData("Vs: Hei", "Sv: Hei")]
    [InlineData("***SPAM*** Re: Hei", "Sv: Hei")]
    [InlineData("", "Sv:")]
    public void Svar_gir_noyaktig_en_Sv(string emne, string ventet)
    {
        Assert.Equal(ventet, Emne.Svar(emne));
    }

    [Theory]
    [InlineData("Hei", "Vs: Hei")]
    [InlineData("Re: Re: Hei", "Vs: Hei")]
    [InlineData("Fwd: Vs: Hei", "Vs: Hei")]
    [InlineData("", "Vs:")]
    public void Videresend_gir_noyaktig_en_Vs(string emne, string ventet)
    {
        Assert.Equal(ventet, Emne.Videresend(emne));
    }

    [Fact]
    public void Rent_fjerner_alle_forstavelser_og_spam_merker()
    {
        Assert.Equal("Hei", Emne.Rent("Sv: Vs: [SPAM] Re: Hei"));
        Assert.Equal("", Emne.Rent(null));
    }

    [Fact]
    public void UtenSpamMerke_fjerner_flere_merker_pa_rad()
    {
        Assert.Equal("Hei", Emne.UtenSpamMerke("[SPAM] {Spam?} SPAM: Hei"));
        Assert.Equal("Spamfilteret virker", Emne.UtenSpamMerke("Spamfilteret virker"));
    }
}

public class ThreadKeyTests
{
    [Fact]
    public void Forste_referanse_vinner()
    {
        var key = ThreadKey.From("<c@example.org>", "<b@example.org>", new[] { "<A@Example.org>", "<b@example.org>" }, "Sv: Hei");
        Assert.Equal("a@example.org", key);
    }

    [Fact]
    public void Uten_referanser_brukes_in_reply_to()
    {
        Assert.Equal("b@example.org", ThreadKey.From("<c@example.org>", " <b@example.org> ", Array.Empty<string>(), "Hei"));
    }

    [Fact]
    public void Forste_epost_i_en_samtale_bruker_sin_egen_id()
    {
        Assert.Equal("c@example.org", ThreadKey.From("<c@example.org>", null, null, "Hei"));
    }

    [Fact]
    public void Svar_og_original_far_samme_nokkel()
    {
        var original = ThreadKey.From("<rot@example.org>", null, null, "Møte");
        var svar = ThreadKey.From("<svar@example.org>", "<rot@example.org>", new[] { "<rot@example.org>" }, "Sv: Møte");
        Assert.Equal(original, svar);
    }

    [Fact]
    public void Uten_noen_id_brukes_emnet_uten_forstavelser()
    {
        Assert.Equal("emne:møte i dag", ThreadKey.From(null, "", null, "SV: Re: Møte i dag"));
        Assert.Equal(ThreadKey.From(null, null, null, "Møte i dag"), ThreadKey.From(null, null, null, "Vs: møte i DAG"));
    }
}
