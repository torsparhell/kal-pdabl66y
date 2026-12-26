using Xunit;

namespace Brev.Core.Tests;

public class VipSynkTests
{
    [Fact]
    public void Endringene_sendes_i_rekkefolge()
    {
        var json = VipSynk.Argumenter(new[] { new VipEndring("kari@example.net", true), new VipEndring("kari@example.net", false) }).ToJsonString();
        Assert.Equal("{\"p_endringer\":[{\"slag\":\"vip\",\"verdier\":[\"kari@example.net\"],\"pa\":true},{\"slag\":\"vip\",\"verdier\":[\"kari@example.net\"],\"pa\":false}]}", json);
    }

    [Fact]
    public void Svaret_leses_og_demping_hoppes_over()
    {
        Assert.Equal(new[] { "kari@example.net" }, VipSynk.Les("{\"vip\":[\"Kari@Example.net\",\"\"],\"demp\":[\"a@x\"]}")!);
        Assert.Empty(VipSynk.Les("{\"vip\":[],\"demp\":[]}")!);
        Assert.Null(VipSynk.Les("{}"));
    }
}
