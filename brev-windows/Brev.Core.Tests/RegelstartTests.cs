using Xunit;

namespace Brev.Core.Tests;

public class RegelstartTests
{
    [Fact]
    public void Ny_regel_er_av_og_passer_ingen_epost_for_den_slaas_paa()
    {
        var regel = Regel.Ny();
        regel.Betingelser[0].Felt = RegelFelt.HvorSomHelst;
        regel.Betingelser[0].Verdi = "fa";
        var epost = new MessageSummary { FromAddress = "kari@example.org", Subject = "Fakta" };

        Assert.False(regel.PaSlatt);
        Assert.False(regel.GjelderFor(epost));
        regel.PaSlatt = true;
        Assert.True(regel.GjelderFor(epost));
    }

    [Fact]
    public void Siste_handling_blir_staaende_naar_den_krysses_av()
    {
        var regel = Regel.Ny();
        regel.SettHandling(RegelHandling.Fest, true);
        regel.SettHandling(RegelHandling.Arkiver, false);
        Assert.Equal(new[] { RegelHandling.Fest }, regel.Handlinger);

        regel.SettHandling(RegelHandling.Fest, false);
        Assert.Equal(new[] { RegelHandling.Fest }, regel.Handlinger);
        Assert.Equal(RegelHandling.Fest, Regel.Tekst(regel.Raw, "action"));
    }
}
