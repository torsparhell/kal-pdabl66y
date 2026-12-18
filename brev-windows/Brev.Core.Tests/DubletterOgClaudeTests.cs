using Xunit;

namespace Brev.Core.Tests;

public sealed class DubletterOgClaudeTests
{
    private static readonly Guid Sparhell = Guid.Parse("11111111-1111-1111-1111-111111111111");
    private static readonly Guid Gmail = Guid.Parse("22222222-2222-2222-2222-222222222222");

    private static MessageSummary E(Guid konto, uint uid, string? mid) => new() { AccountId = konto, Uid = uid, MessageId = mid };

    [Fact]
    public void Kopien_i_kontoen_som_skjuler_dubletter_skjules_men_det_som_bare_ligger_der_vises()
    {
        var a = E(Gmail, 1, "abc@x");
        var kopi = E(Sparhell, 7, "<ABC@x>");
        var bareHer = E(Sparhell, 8, "ny@x");
        var kopier = Dubletter.Kopier(new[] { a, kopi, bareHer }, new HashSet<Guid> { Sparhell });
        Assert.Contains(kopi.Id, kopier);
        Assert.DoesNotContain(a.Id, kopier);
        Assert.DoesNotContain(bareHer.Id, kopier);
    }

    [Fact]
    public void Ingen_konto_skjuler_dubletter_gir_ingen_kopier()
    {
        var kopier = Dubletter.Kopier(new[] { E(Gmail, 1, "a"), E(Sparhell, 2, "a") }, new HashSet<Guid>());
        Assert.Empty(kopier);
    }

    [Fact]
    public void Andre_kopier_finner_samme_e_post_i_andre_kontoer()
    {
        var a = E(Gmail, 1, "abc@x");
        var kopi = E(Sparhell, 7, "abc@x");
        var annen = E(Sparhell, 8, "annen@x");
        var r = Dubletter.AndreKopier(new[] { a, kopi, annen }, a);
        Assert.Single(r);
        Assert.Equal(kopi.Id, r[0].Id);
        Assert.Empty(Dubletter.AndreKopier(new[] { a }, E(Gmail, 9, null)));
    }

    [Fact]
    public void Claude_svaret_leses_med_nivaer_og_hopper_over_tomme_valg()
    {
        const string json = """
        {"id":"1","les":"Tarald finner ingen betaling.","grunnlag":["Tråden"],"sekunder":14.2,
         "hint":["Purr i januar",""],
         "valg":[
          {"tittel":"Utkast: send detaljene","beskrivelse":"175 kr","type":"utkast","tekst":"Hei Tarald,","svar_alle":false},
          {"tittel":"Svar","type":"neste","neste":{"les":"Hvordan?","valg":[{"tittel":"Kort","type":"utkast","tekst":"Hei"},{"tittel":"Vent","type":"i_morgen","hint":"Mandag"}]}},
          {"tittel":"Tomt utkast","type":"utkast"},
          {"tittel":"","type":"arkiver"},
          {"tittel":"Gjøremål","type":"gjoremal","t":"Sjekk Vipps","w":"HVA DU GJØR: sjekk"}
         ]}
        """;
        var s = ClaudeSvar.FraJson(json);
        Assert.Equal(3, s.Valg.Count);
        Assert.Equal(ClaudeValgType.Utkast, s.Valg[0].Type);
        Assert.Equal(ClaudeValgType.Neste, s.Valg[1].Type);
        Assert.Equal(2, s.Valg[1].Neste!.Valg.Count);
        Assert.Equal("Mandag", s.Valg[1].Neste!.Valg[1].Hint);
        Assert.Equal("Sjekk Vipps", s.Valg[2].GjoremalTittel);
        Assert.Single(s.Hint);
    }

    [Fact]
    public void Claude_uten_valg_gir_feil()
    {
        Assert.Throws<KontosynkException>(() => ClaudeSvar.FraJson("""{"id":"1","les":"x","valg":[]}"""));
    }
}
