using System.Text;
using System.Text.Json;
using Xunit;
using static Felles.Core.Tests.FalskNett;

namespace Felles.Core.Tests;

public class FeilkoTests
{
    private static Feilko Ko(Mappe m, HttpMessageHandler nett, string? tilgang = null) =>
        new("budsjett", m.Sti, () => "0.1.7", _ => Task.FromResult(tilgang), nett);

    private static int Venter(Mappe m) => Directory.GetFiles(m.Sti, "*.json").Length;

    [Fact]
    public async Task Sendes_med_app_plattform_og_innlogging_og_slettes()
    {
        using var m = new Mappe();
        var nett = new FalskNett(_ => Svar(201));
        var ko = Ko(m, nett, "t");
        ko.Send("Lagre", "Det gikk ikke", new Dictionary<string, string> { ["kode"] = "HTTP 500" });
        await ko.SendLagredeAsync();
        Assert.Equal(0, Venter(m));
        var kall = Assert.Single(nett.Alle);
        Assert.Equal("Bearer t", kall.Hoder["Authorization"]);
        var rad = JsonDocument.Parse(kall.Innhold!).RootElement;
        Assert.Equal("budsjett", rad.GetProperty("app").GetString());
        Assert.Equal("windows", rad.GetProperty("plattform").GetString());
        Assert.Equal("0.1.7", rad.GetProperty("versjon").GetString());
        Assert.Equal("HTTP 500", rad.GetProperty("detaljer").GetProperty("kode").GetString());
    }

    [Theory]
    [InlineData(0, 1)]
    [InlineData(401, 1)]
    [InlineData(403, 1)]
    [InlineData(408, 1)]
    [InlineData(429, 1)]
    [InlineData(500, 1)]
    [InlineData(400, 0)]
    public async Task Beholdes_nar_det_kan_ga_senere(int kode, int igjen)
    {
        using var m = new Mappe();
        var ko = Ko(m, new FalskNett(_ => kode == 0 ? throw new HttpRequestException("nede") : Svar(kode)));
        ko.Send("a", "b");
        await ko.SendLagredeAsync();
        Assert.Equal(igjen, Venter(m));
    }

    [Fact]
    public async Task Utlopt_innlogging_sendes_anonymt()
    {
        using var m = new Mappe();
        var ko = Ko(m, new FalskNett(k => Svar(k.Hoder.ContainsKey("Authorization") ? 401 : 201)), "gammel");
        ko.Send("a", "b");
        await ko.SendLagredeAsync();
        Assert.Equal(0, Venter(m));
    }

    [Fact]
    public async Task En_avvist_rad_stenger_ikke_for_de_andre()
    {
        using var m = new Mappe();
        bool nede = true;
        var ko = Ko(m, new FalskNett(k => Svar(nede ? 500 : k.Innhold!.Contains("avvises") ? 403 : 201)));
        ko.Send("a", "avvises");
        await Task.Delay(5);
        ko.Send("a", "god");
        await ko.SendLagredeAsync();
        Assert.Equal(2, Venter(m));
        nede = false;
        await ko.SendLagredeAsync();
        Assert.Equal(1, Venter(m));
    }

    [Fact]
    public async Task Feil_som_kommer_mens_koen_sendes_tas_med()
    {
        using var m = new Mappe();
        var spurt = new TaskCompletionSource();
        var slipp = new TaskCompletionSource();
        var ko = Ko(m, new FalskNett(async (_, _) => { spurt.TrySetResult(); await slipp.Task; return Svar(201); }));
        ko.Send("a", "første");
        await spurt.Task;
        ko.Send("a", "andre");
        var ferdig = ko.SendLagredeAsync();
        slipp.SetResult();
        await ferdig;
        Assert.Equal(0, Venter(m));
    }

    [Fact]
    public void Kutt_teller_byte_og_deler_ikke_tegn()
    {
        Assert.Equal("ææ", Feilko.Kutt("æææ", 5));
        Assert.Equal("a", Feilko.Kutt("a😀b", 4));
        Assert.True(Encoding.UTF8.GetByteCount(Feilko.Kutt(new string('–', 3000), 3000)) <= 3000);
        Assert.Equal("", Feilko.Kutt(null, 5));
    }
}
