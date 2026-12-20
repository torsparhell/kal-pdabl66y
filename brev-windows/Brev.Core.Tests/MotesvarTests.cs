using Xunit;

namespace Brev.Core.Tests;

public class MotesvarTests
{
    private static MessageSummary Svar(string emne, int uid) => new()
    {
        Uid = (uint)uid, RawSubject = emne, Subject = emne, HasAttachments = true, FromAddress = "kari@eksempel.no",
    };

    [Fact]
    public void LeserSvaretIEmnet()
    {
        Assert.Equal((Moteinnsvar.Kanskje, "Styremøte"), Motesvarrad.Les("Tentative: Styremøte"));
        Assert.Equal((Moteinnsvar.Ja, "FU"), Motesvarrad.Les("Godtatt: FU"));
        Assert.Null(Motesvarrad.Les("Sv: Styremøte"));
    }

    [Fact]
    public void OppsummererFlereSvar()
    {
        var alle = new[] { Svar("Tentative: A", 1), Svar("Tentative: B", 2), Svar("Tentative: A", 3) };
        Assert.Equal(("Kanskje på 3 møter", "A (2) · B"), Motesvarrad.Oppsummering(alle));
        var blandet = new[] { Svar("Accepted: A", 1), Svar("Declined: B", 2) };
        Assert.Equal("Svar på 2 møter: 1 ja, 1 nei", Motesvarrad.Oppsummering(blandet)!.Value.Tittel);
    }
}
