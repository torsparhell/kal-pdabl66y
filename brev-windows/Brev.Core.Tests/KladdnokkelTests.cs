using Xunit;

namespace Brev.Core.Tests;

public class KladdnokkelTests
{
    private static readonly Dictionary<string, string> Fra = new()
    {
        ["x-brev-kladd"] = "NOKKEL", ["X-Brev-Kladd-Rev"] = "GAMMEL", ["X-Brev-Annet"] = "1",
    };

    [Fact]
    public void Kladden_beholder_nokkelen_og_faar_ny_revisjon_hver_gang()
    {
        var a = Kladdnokkel.TilKladd(Fra)!;
        var b = Kladdnokkel.TilKladd(Fra)!;
        Assert.Equal("NOKKEL", a["X-Brev-Kladd"]);
        Assert.Equal("1", a["X-Brev-Annet"]);
        Assert.False(a["X-Brev-Kladd-Rev"] == "GAMMEL");
        Assert.False(a["X-Brev-Kladd-Rev"] == b["X-Brev-Kladd-Rev"]);
    }

    [Fact]
    public void Sendt_epost_har_verken_nokkel_eller_revisjon()
    {
        Assert.Equal("X-Brev-Annet", Assert.Single(Kladdnokkel.TilSending(Fra)!).Key);
        Assert.Null(Kladdnokkel.TilSending(null));
        Assert.Null(Kladdnokkel.TilKladd(null));
    }

    [Fact]
    public void Kladd_uten_nokkel_faar_ingen_revisjon()
    {
        Assert.Empty(Kladdnokkel.TilKladd(new Dictionary<string, string>())!);
    }
}
