using Xunit;

namespace Brev.Core.Tests;

/// <summary>Én rad per samtale i lista (Tor 26.12.2026). Alle navn og adresser er oppdiktet.</summary>
public class SamtalerTests
{
    private const string Meg = "ola@example.org";
    private const string MegPrivat = "ola.privat@example.com";
    private static readonly string[] Egne = { Meg, MegPrivat };
    private static readonly Guid Jobb = Guid.Parse("00000000-0000-0000-0000-000000000001");
    private static readonly Guid Privat = Guid.Parse("00000000-0000-0000-0000-000000000002");
    private static readonly DateTimeOffset Start = new(2026, 12, 14, 9, 0, 0, TimeSpan.FromHours(1));
    private static uint _uid;

    private static MessageSummary Ny(string emne, string fra, double dag, string? id = null, string? svarPaa = null, string[]? referanser = null,
        string til = Meg, Guid? konto = null, string mappe = "INBOX", string tekst = "", bool lest = true, bool festet = false) => new()
    {
        AccountId = konto ?? Jobb,
        Folder = mappe,
        Uid = ++_uid,
        MessageId = id ?? "id" + _uid + "@example.org",
        InReplyTo = svarPaa,
        References = referanser ?? Array.Empty<string>(),
        FromName = fra.Split('@')[0],
        FromAddress = fra,
        To = til.Split(' ').Select(a => new EmailAddress("", a)).ToList(),
        Subject = Emne.Ryddet(emne),
        RawSubject = emne,
        Preview = tekst,
        Date = Start.AddDays(dag),
        IsRead = lest,
        IsFlagged = festet,
    };

    private static IReadOnlyList<Samtalerad> Samle(params MessageSummary[] vises) => Samtaler.Samle(vises, Array.Empty<MessageSummary>(), Egne);

    [Fact]
    public void Svar_fra_tre_avsendere_i_samme_kjede_er_en_rad_ogsaa_over_datoskillet()
    {
        var a = Ny("Sv: Deltakerliste", "kari@example.net", 0, svarPaa: "rot@example.org");
        var b = Ny("Sv: Deltakerliste", "per@example.net", 1, referanser: new[] { "rot@example.org" });
        var c = Ny("Sv: Deltakerliste", "anne@example.net", 9, svarPaa: "mellom@example.org", referanser: new[] { "rot@example.org", "mellom@example.org" });
        var rad = Assert.Single(Samle(a, b, c));
        Assert.Equal(c.Id, rad.Topp.Id);
        Assert.Equal(c.Date, rad.Topp.Date);
        Assert.Equal(3, rad.Antall);
    }

    [Fact]
    public void Lenker_midt_i_kjeden_er_nok()
    {
        // Samme samtale, men References begynner ulikt – den gamle nøkkelen (første referanse) ga to samtaler
        var a = Ny("Sv: Budsjett", "kari@example.net", 0, id: "a@x", referanser: new[] { "rot@x" });
        var b = Ny("Sv: Budsjett", "per@example.net", 1, id: "b@x", svarPaa: "a@x", referanser: new[] { "a@x" });
        Assert.Single(Samle(a, b));
    }

    [Fact]
    public void Sendt_binder_svarene_sammen_uten_aa_vises()
    {
        var sendt = Ny("Sv: Budsjett", Meg, 1, id: "mitt@x", referanser: new[] { "a@x" }, til: "kari@example.net", mappe: "Sent");
        var a = Ny("Budsjett", "kari@example.net", 0, id: "a@x");
        var b = Ny("Sv: Budsjett", "kari@example.net", 2, svarPaa: "mitt@x");
        var rad = Assert.Single(Samtaler.Samle(new[] { a, b }, new[] { sendt }, Egne));
        Assert.Equal(new[] { b.Id, a.Id }, rad.Alle.Select(m => m.Id));
    }

    [Theory]
    [InlineData("Sommerfest 2027", "---------- Videresendt melding ---------- Fra: kari <kari@example.net> Dato: 14. desember")]
    [InlineData("***SPAM*** Sommerfest 2027", "Fra: kari")]
    [InlineData("Sommerfest 2027", "")]
    public void Original_og_videresending_til_meg_selv_er_en_rad(string emne, string tekst)
    {
        var original = Ny(emne, "kari@example.net", 0);
        var videresendt = Ny("Vs: Sommerfest 2027", Meg, 1, til: MegPrivat, konto: Privat, tekst: tekst);
        var rad = Assert.Single(Samle(original, videresendt));
        Assert.Equal(videresendt.Id, rad.Topp.Id);
        Assert.Equal(new[] { original.Id, videresendt.Id }, Samtaler.Finn(original, new[] { videresendt, original }, Egne).Select(m => m.Id));
    }

    [Fact]
    public void Videresending_kobles_ikke_til_feil_original()
    {
        var feil = Ny("Faktura", "butikk@example.net", 0);
        var annen = Ny("Faktura", "strom@example.net", 0.5);
        Assert.Equal(3, Samle(feil, annen, Ny("Vs: Faktura", Meg, 1, til: MegPrivat)).Count);
        Assert.Equal(2, Samle(feil, Ny("Vs: Faktura", Meg, 1, til: MegPrivat, tekst: "Fra: telefon <post@example.net>")).Count);
        var rader = Samle(feil, annen, Ny("Vs: Faktura", Meg, 1, til: MegPrivat, tekst: "Fra: Butikken <butikk@example.net>"));
        Assert.Equal(2, rader.Count);
        Assert.Contains(rader[0].Alle, m => m.Id == feil.Id);
    }

    [Fact]
    public void Likt_emne_alene_er_ikke_nok()
    {
        Assert.Equal(3, Samle(Ny("Faktura", "butikk@example.net", 0), Ny("Faktura", "butikk@example.net", 1), Ny("Faktura", "strom@example.net", 2)).Count);
        // Svar uten hoder fra en som ikke har noe med den andre e-posten å gjøre
        Assert.Equal(2, Samle(Ny("Faktura", "butikk@example.net", 0), Ny("Sv: Faktura", "per@example.net", 1)).Count);
        // Videresendt av en annen
        Assert.Equal(2, Samle(Ny("Faktura", "butikk@example.net", 0), Ny("Vs: Faktura", "per@example.net", 1)).Count);
    }

    [Fact]
    public void Svar_uten_hoder_samles_naar_personen_er_felles()
    {
        var original = Ny("Befaring", "kari@example.net", 0, til: Meg + " per@example.net");
        Assert.Single(Samle(original, Ny("SV: Befaring", "per@example.net", 1)));
        Assert.Single(Samle(original, Ny("SV: Befaring", "kari@example.net", 1)));
        Assert.Equal(2, Samle(original, Ny("SV: Befaring", "kari@example.net", 200)).Count);
    }

    [Fact]
    public void Ny_epost_med_samme_emne_etter_svaret_er_egen_rad()
    {
        // bv 45 og 50 (Tor 21.12.2026): en ny utgave av en utsendelse havnet under svarene på den gamle
        var forste = Ny("God jul", "kari@example.net", 0, id: "jul@x");
        var svar = Ny("Sv: God jul", "kari@example.net", 1);
        var medHode = Ny("Sv: God jul", "per@example.net", 1.5, svarPaa: "jul@x");
        var ny = Ny("God jul", "kari@example.net", 2);
        var rader = Samle(forste, svar, medHode, ny);
        Assert.Equal(2, rader.Count);
        Assert.Equal(ny.Id, Assert.Single(rader[0].Alle).Id);
    }

    [Fact]
    public void Raden_er_ulest_og_festet_naar_noe_i_samtalen_er_det()
    {
        var a = Ny("Hei der", "kari@example.net", 0, id: "a@x", lest: false, festet: true);
        var b = Ny("Sv: Hei der", "per@example.net", 1, svarPaa: "a@x");
        var rad = Assert.Single(Samle(a, b));
        Assert.False(rad.Topp.IsRead);
        Assert.True(rad.Topp.IsFlagged);
        Assert.True(rad.Alle[0].IsRead); // selve e-posten er urørt
    }

    [Fact]
    public void Samme_epost_i_to_kontoer_gir_en_rad_per_konto()
    {
        var a = Ny("Nytt fra laget", "kari@example.net", 0, id: "n@x");
        var kopi = Ny("Nytt fra laget", "kari@example.net", 0, id: "n@x", konto: Privat);
        Assert.Equal(2, Samle(a, kopi).Count);
        Assert.Single(Samtaler.Finn(a, new[] { kopi, a }, Egne));
    }

    [Fact]
    public void Sendt_kopi_av_videresendingen_vises_ikke_to_ganger_i_samtalen()
    {
        var iInnboks = Ny("Vs: Sommerfest", Meg, 1, id: "vs@x", til: MegPrivat);
        var iSendt = Ny("Vs: Sommerfest", Meg, 1, id: "vs@x", til: MegPrivat, mappe: "Sent");
        Assert.Equal(iInnboks.Id, Assert.Single(Samtaler.Finn(iInnboks, new[] { iSendt, iInnboks }, Egne)).Id);
    }
}
