using Xunit;

namespace Brev.Core.Tests;

public class MappekoTests
{
    [Fact]
    public async Task Trykket_mappe_gaar_foran_og_bakgrunn_sist()
    {
        var ko = new Mappeko();
        await ko.VentAsync(MailPrioritet.Vanlig); // opptatt
        var rekkefolge = new List<string>();
        Task Still(string navn, MailPrioritet p) => ko.VentAsync(p).ContinueWith(_ => { lock (rekkefolge) rekkefolge.Add(navn); },
            TaskContinuationOptions.ExecuteSynchronously);

        var bakgrunn = Still("lager", MailPrioritet.Bakgrunn);
        var vanlig1 = Still("innboks", MailPrioritet.Vanlig);
        var vanlig2 = Still("flytt", MailPrioritet.Vanlig);
        var mappe1 = Still("arkiv", MailPrioritet.Forst);
        var mappe2 = Still("sendt", MailPrioritet.Forst);
        Assert.Equal(5, ko.IKo);

        foreach (var venter in new[] { mappe2, mappe1, vanlig1, vanlig2, bakgrunn })
        {
            ko.Slipp();
            await venter.WaitAsync(TimeSpan.FromSeconds(5));
        }
        // Siste trykk først, så vanlig arbeid i rekkefølge, bakgrunnen til slutt
        Assert.Equal(new[] { "sendt", "arkiv", "innboks", "flytt", "lager" }, rekkefolge);
        ko.Slipp();
        await ko.VentAsync(MailPrioritet.Bakgrunn).WaitAsync(TimeSpan.FromSeconds(5)); // ledig igjen
    }

    [Fact]
    public async Task Avbrutt_i_ko_kjores_aldri()
    {
        var ko = new Mappeko();
        await ko.VentAsync(MailPrioritet.Vanlig);
        using var avbryt = new CancellationTokenSource();
        var gammel = ko.VentAsync(MailPrioritet.Forst, avbryt.Token);
        var ny = ko.VentAsync(MailPrioritet.Forst);
        avbryt.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => gammel);
        Assert.Equal(1, ko.Droppet);
        Assert.Equal(1, ko.IKo);
        ko.Slipp();
        await ny.WaitAsync(TimeSpan.FromSeconds(5));
        ko.Slipp();
        Assert.Equal(0, ko.IKo);
    }
}
