using System.Security.Cryptography;
using System.Text;
using Xunit;
using static Felles.Core.Tests.FalskNett;

namespace Felles.Core.Tests;

public class InnstillingsfilTests
{
    public sealed class Valg { public int Tall { get; set; } = 3; public string? Navn { get; set; } }

    [Fact]
    public void Lagres_og_leses_igjen_uten_rester()
    {
        using var m = new Mappe();
        string fil = m.Fil(Path.Combine("under", "valg.json"));
        var a = new Innstillingsfil<Valg>(fil);
        int endret = 0;
        a.Endret += (_, _) => endret++;
        Assert.Equal(3, a.Verdi.Tall);
        a.Verdi.Navn = "Blåbær";
        Assert.True(a.Lagre());
        Assert.True(a.Lagre());
        Assert.Equal(2, endret);
        Assert.Equal("Blåbær", new Innstillingsfil<Valg>(fil).Verdi.Navn);
        Assert.Single(Directory.GetFiles(Path.GetDirectoryName(fil)!));
    }

    [Fact]
    public void Uleselig_fil_tas_vare_pa()
    {
        using var m = new Mappe();
        File.WriteAllText(m.Fil("v.json"), "{ødelagt");
        Assert.Equal(3, new Innstillingsfil<Valg>(m.Fil("v.json")).Verdi.Tall);
        Assert.Single(Directory.GetFiles(m.Sti, "*.uleselig-*"));
    }

    [Fact]
    public void Laast_fil_skrives_ikke_over()
    {
        using var m = new Mappe();
        File.WriteAllText(m.Fil("v.json"), """{"Tall":9}""");
        Innstillingsfil<Valg> f;
        using (new FileStream(m.Fil("v.json"), FileMode.Open, FileAccess.Read, FileShare.None)) f = new Innstillingsfil<Valg>(m.Fil("v.json"));
        Assert.True(f.VarLaast);
        f.Verdi.Tall = 1;
        Assert.False(f.Lagre());
        Assert.Contains("9", File.ReadAllText(m.Fil("v.json")));
    }
}

public class TalekommandoerTests
{
    private static Talekommandoer Lag() => new Talekommandoer("oppgaven", "e-posten")
        .Legg("ferdig", _ => Task.CompletedTask, "ferdig", "kryss av")
        .Legg("slett", _ => Task.CompletedTask, "slett")
        .Legg("sok", _ => Task.CompletedTask, "søk etter *", "finn *")
        .Legg("handle", _ => Task.CompletedTask, "legg til i handlelista *")
        .Legg("ny", _ => Task.CompletedTask, "legg til *")
        .Legg("avbryt", _ => Task.CompletedTask, Talekommandoer.Avbrytord);

    [Theory]
    [InlineData("Ferdig.", "ferdig", "")]
    [InlineData("Kryss av den, takk.", "ferdig", "")]
    [InlineData("Slett e-posten nå", "slett", "")]
    [InlineData("Glem det!", "avbryt", "")]
    [InlineData("Søk etter Kari Nordmann.", "sok", "Kari Nordmann")]
    [InlineData("Legg til: kjøpe en liter melk", "ny", "kjøpe en liter melk")]
    [InlineData("Legg til i handlelista brød, ost og 2,5 kg mel", "handle", "brød, ost og 2,5 kg mel")]
    public void Kjenner_igjen(string tale, string navn, string resten) => Assert.Equal(new Talevalg(navn, resten), Lag().Tolk(tale));

    [Theory]
    [InlineData("Slett alt det gamle og skriv til Ola")]
    [InlineData("Nei takk")]
    [InlineData("Takk")]
    [InlineData("Søk etter")]
    [InlineData("Jeg må søke etter jobb")]
    [InlineData("den")]
    [InlineData("")]
    [InlineData(null)]
    public void Alt_annet_er_fritekst(string? tale) => Assert.Null(Lag().Tolk(tale));

    [Fact]
    public async Task Utfor_kaller_riktig_handling()
    {
        var gjort = new List<string>();
        var t = new Talekommandoer()
            .Legg("sok", r => { gjort.Add("søk:" + r); return Task.CompletedTask; }, "finn *")
            .Fritekst(s => { gjort.Add("fri:" + s); return Task.CompletedTask; });
        Assert.Equal("sok", (await t.UtforAsync("Finn melk"))?.Navn);
        Assert.Null(await t.UtforAsync(" Ring Ola i morgen. "));
        Assert.Null(await t.UtforAsync("  "));
        Assert.Equal(new[] { "søk:melk", "fri:Ring Ola i morgen." }, gjort);
    }

    [Fact]
    public void Uttrykk_med_bare_fyllord_nektes() =>
        Assert.Throws<ArgumentException>(() => new Talekommandoer("oppgaven").Legg("x", _ => Task.CompletedTask, "den oppgaven"));
}

public class TalemodellTests
{
    private static readonly byte[] God = Encoding.UTF8.GetBytes("god modell");
    private static readonly string Sum = Convert.ToHexString(SHA256.HashData(God));

    private static Talemodell Lag(Mappe m, HttpMessageHandler? nett = null) =>
        new(m.Fil("brev"), m.Fil("felles"), nett ?? new FalskNett(_ => throw new InvalidOperationException("skal ikke laste ned")), Sum, 1, TimeSpan.FromMilliseconds(200));

    private static string Legg(Mappe m, string mappe, byte[] innhold)
    {
        Directory.CreateDirectory(m.Fil(mappe));
        string fil = Path.Combine(m.Fil(mappe), Talemodell.Filnavn);
        File.WriteAllBytes(fil, innhold);
        return fil;
    }

    private static HttpResponseMessage Fil(byte[] b) => new(System.Net.HttpStatusCode.OK) { Content = new ByteArrayContent(b) };

    [Fact]
    public async Task Brevs_modell_brukes_uten_nedlasting()
    {
        using var m = new Mappe();
        string brev = Legg(m, "brev", God);
        var t = Lag(m);
        Assert.True(t.Finnes);
        await t.LastNedAsync();
        Assert.Equal(brev, await t.KlarAsync());
    }

    [Fact]
    public async Task Odelagt_modell_hos_Brev_rores_ikke_men_byttes_ut()
    {
        using var m = new Mappe();
        string brev = Legg(m, "brev", new byte[] { 1 });
        var t = Lag(m, new FalskNett(_ => Fil(God)));
        await Assert.ThrowsAsync<NorskFeil>(() => t.KlarAsync());
        Assert.True(File.Exists(brev));
        Assert.False(t.Finnes);
        var prosent = new List<int>();
        await t.LastNedAsync(prosent.Add);
        Assert.Equal(100, prosent[^1]);
        Assert.StartsWith(m.Fil("felles"), await t.KlarAsync());
        Assert.Single(Directory.GetFiles(m.Fil("felles")));
    }

    [Fact]
    public async Task Feil_innhold_slettes()
    {
        using var m = new Mappe();
        var t = Lag(m, new FalskNett(_ => Fil(new byte[] { 1, 2 })));
        await Assert.ThrowsAsync<NorskFeil>(() => t.LastNedAsync());
        Assert.False(t.Finnes);
        Assert.Empty(Directory.GetFiles(m.Fil("felles")));
    }

    [Fact]
    public async Task Nedlasting_som_stopper_opp_gis_opp()
    {
        using var m = new Mappe();
        var t = Lag(m, new FalskNett(async (_, ct) => { await Task.Delay(Timeout.Infinite, ct); return Svar(200); }));
        Assert.Contains("stoppet opp", (await Assert.ThrowsAsync<NorskFeil>(() => t.LastNedAsync())).Message);
        using var avbryt = new CancellationTokenSource(20);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => t.LastNedAsync(null, avbryt.Token));
    }
}

public class LydTests
{
    [Fact]
    public void Stereo_48k_flyttall_blir_16k_mono_likt_uansett_oppdeling()
    {
        var inn = new byte[4800 * 8];
        for (int i = 0; i < 4800; i++)
        {
            float v = (float)(0.5 * Math.Sin(2 * Math.PI * 440 * i / 48000));
            BitConverter.TryWriteBytes(inn.AsSpan(i * 8), v);
            BitConverter.TryWriteBytes(inn.AsSpan(i * 8 + 4), v);
        }
        byte[] hel = new Til16k(48000, 2, 32, true).Gjor(inn, inn.Length);
        Assert.Equal(1600 * 2, hel.Length);
        Assert.InRange(Lyd.Rms(hel), 0.34, 0.36);
        var delt = new Til16k(48000, 2, 32, true);
        var biter = new List<byte>();
        for (int i = 0; i < inn.Length; i += 1000 * 8)
        {
            byte[] bit = inn[i..Math.Min(inn.Length, i + 1000 * 8)];
            biter.AddRange(delt.Gjor(bit, bit.Length));
        }
        Assert.Equal(hel, biter.ToArray());
    }

    [Fact]
    public void Svak_lyd_forsterkes_og_sterk_er_urort()
    {
        byte[] svak = BitConverter.GetBytes((short)1000), sterk = BitConverter.GetBytes((short)-32768);
        Assert.Equal(16000, BitConverter.ToInt16(Lyd.Forsterk(svak)));
        Assert.Same(sterk, Lyd.Forsterk(sterk));
        Assert.Equal(0, Lyd.Rms(Array.Empty<byte>()));
    }

    [Fact]
    public void Terskel_og_wav()
    {
        Assert.Equal(0.0005, Lyd.Terskel(0, 0));
        Assert.Equal(0.05, Lyd.Terskel(1, 0), 6);
        Assert.Equal(0.02, Lyd.Terskel(1, 1), 6);
        using var s = new MemoryStream();
        Lyd.SkrivWav(s, new byte[10]);
        Assert.Equal(54, s.Length);
        Assert.Equal("WAVEfmt ", Encoding.ASCII.GetString(s.ToArray(), 8, 8));
    }
}

public class FeiltekstTests
{
    [Fact]
    public void Norsk_og_kode()
    {
        var nett = new SupabaseFeil("Fikk ikke kontakt.", null, true, indre: new HttpRequestException("x", new System.Net.Sockets.SocketException(11001)));
        Assert.Equal("Fikk ikke kontakt.", Feiltekst.Norsk(new AggregateException(nett)));
        Assert.Equal("Uten nett · SocketException (HostNotFound)", Feiltekst.Kode(nett));
        Assert.Equal("HTTP 403", Feiltekst.Kode(new SupabaseFeil("x", 403, false)));
        Assert.Contains("NotSupportedException", Feiltekst.Norsk(new NotSupportedException("english")));
        Assert.DoesNotContain("english", Feiltekst.Norsk(new NotSupportedException("english")));
    }
}
