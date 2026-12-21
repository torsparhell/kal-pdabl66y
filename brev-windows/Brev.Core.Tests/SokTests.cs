using Xunit;

namespace Brev.Core.Tests;

public class SokTests
{
    private static MessageSummary Epost(string fra, string emne, string til = "tor@eksempel.no", string mid = "a@x", string mappe = "INBOX", uint uid = 1) => new()
    {
        AccountId = Guid.Parse("11111111-1111-1111-1111-111111111111"),
        Folder = mappe,
        Uid = uid,
        UidValidity = 7,
        MessageId = mid,
        FromName = fra,
        FromAddress = fra.ToLowerInvariant().Replace(' ', '.') + "@eksempel.no",
        To = new[] { new EmailAddress("Tor", til) },
        Subject = emne,
        RawSubject = emne,
        Date = new DateTimeOffset(2026, 12, 20, 10, 0, 0, TimeSpan.Zero).AddMinutes(uid),
    };

    [Fact]
    public void Sporsmalet_deles_i_ord_fraser_og_operatorer()
    {
        var q = new Sokesporsmal("fra:\"Ola Nordmann\" til:kari emne:faktura \"eksakt frase\" lønn");
        Assert.Equal(new[] { "Ola Nordmann" }, q.Fra);
        Assert.Equal(new[] { "kari" }, q.Til);
        Assert.Equal(new[] { "faktura" }, q.Emne);
        Assert.Equal(new[] { "eksakt frase" }, q.Fraser);
        Assert.Equal(new[] { "lønn" }, q.Ord);
        Assert.False(q.ErTomt);
        Assert.True(new Sokesporsmal("  ").ErTomt);
        Assert.True(new Sokesporsmal("fra:").ErTomt);
    }

    [Fact]
    public void Passer_ser_paa_hode_og_tekst()
    {
        var m = Epost("Ola Nordmann", "Faktura for desember");
        Assert.True(new Sokesporsmal("fra:ola faktura").Passer(m));
        Assert.False(new Sokesporsmal("fra:kari").Passer(m));
        Assert.False(new Sokesporsmal("togtider").Passer(m));
        Assert.True(new Sokesporsmal("togtider").Passer(m, "her er togtider for uka"));
        Assert.False(new Sokesporsmal("emne:togtider").Passer(m, "her er togtider for uka"));
    }

    [Fact]
    public void Lageret_finner_ord_som_bare_staar_i_teksten()
    {
        var fil = Path.Combine(Path.GetTempPath(), "brev-lager-" + Guid.NewGuid().ToString("N") + ".db");
        try
        {
            using (var lager = new EpostLager(fil))
            {
                var a = Epost("Ola Nordmann", "Faktura", mid: "a@x", uid: 1);
                var b = Epost("Kari Hansen", "Møte", mid: "b@x", uid: 2);
                lager.LagreHoder(new[] { a, b });
                lager.LagreTekst(b, null, "<html><style>p{}</style><p>Vi tar <b>Togtider</b> p&aring; m&oslash;tet</p></html>");

                Assert.Equal((2, 1), lager.Antall());
                Assert.Single(lager.Sok(new Sokesporsmal("togtider")));
                Assert.Equal("b@x", lager.Sok(new Sokesporsmal("togtider på møtet"))[0].MessageId);
                Assert.Single(lager.Sok(new Sokesporsmal("fra:ola")));
                Assert.Empty(lager.Sok(new Sokesporsmal("finnes-ikke")));
                Assert.Contains("b@x", lager.MedTekst(b.AccountId));

                // Flyttet til arkivet: samme e-post, ny plass, teksten beholdes
                lager.LagreHoder(new[] { b with { Folder = "Archive", Uid = 99 } });
                var treff = lager.Sok(new Sokesporsmal("togtider"));
                Assert.Single(treff);
                Assert.Equal("Archive", treff[0].Folder);
                Assert.Equal(99u, treff[0].Uid);
                Assert.Equal((2, 1), lager.Antall());

                lager.Behold(a.AccountId, 1);
                Assert.Equal(1, lager.Antall().Alle);
                Assert.Empty(lager.Sok(new Sokesporsmal("faktura")));
            }
        }
        finally
        {
            Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
            foreach (var f in new[] { fil, fil + "-wal", fil + "-shm" })
            {
                try { File.Delete(f); } catch (IOException) { }
            }
        }
    }
}
