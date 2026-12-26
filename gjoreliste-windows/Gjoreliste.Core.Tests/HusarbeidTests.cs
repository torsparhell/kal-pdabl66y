using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class HusarbeidTests : Motortest
{
    [Fact]
    public void KlesvaskFraStartTilBonus()
    {
        Motor m = Lastet();
        var varsler = new List<Varsel>();
        m.VarselEndret += varsler.Add;
        m.LoggSteg("vask-pa");
        Assert.Equal(18, m.Statistikk("2026-12-28").Poeng);
        // Hver påminnelse har fast id og kommer etter ventetiden sin
        Oppgave tork = m.Oppgaver.Single(t => t.Id.EndsWith("-vask-tork")), brett = m.Oppgaver.Single(t => t.Id.EndsWith("-vask-brett"));
        Assert.Equal(("12:00", "14:00"), (tork.Kl, brett.Kl)); // kl. 11 i Oslo + 1 time, + 2 til
        Assert.False(m.ErApen(tork));
        Assert.Equal(2, varsler.Count(v => v.Naar != null));
        Assert.Equal(1, m.StegIDag("klesvask"));
        Assert.True(m.HarApenRunde("klesvask"));

        Klokke.Frem(3700);
        Assert.True(m.ErApen(tork));
        m.Fullfor(tork.Id);
        m.LoggSteg("vask-brett");
        Assert.Equal(18 + 18 + 20 + 15, m.Statistikk("2026-12-28").Poeng);
        Assert.Contains("Kjeden fullført! +15 bonus", m.Angre!.Tekst);
        Assert.Empty(m.Oppgaver);
        Assert.Empty(Db.Tabell("tasks"));
        Assert.Equal(4, Db.Tabell("chore_log").Count);
        Assert.Empty(Db.Tabell("wins")); // dem lager databasen

        m.AngreSiste();
        Assert.Equal(18 + 18, m.Statistikk("2026-12-28").Poeng);
        Assert.Equal(2, Db.Tabell("chore_log").Count);
        Assert.Single(m.Oppgaver);
    }

    [Fact]
    public void PoengeneTellesIkkeToGangerNaarDatabasenHarLagetRaden()
    {
        Motor m = Lastet();
        m.LoggSteg("mat-ut");
        string id = (string)Db.Tabell("chore_log").Single()["id"]!;
        Db.Legg("wins", "{\"id\":\"chore-" + id + "\",\"d\":\"2026-12-28\",\"pts\":18}");
        m.LastAsync();
        Assert.Equal((1, 18), m.Statistikk("2026-12-28"));
    }

    [Fact]
    public void FontenenKrysserAvOppgavenSin()
    {
        Oppgave("fontvann", "\"e\":3,\"m\":5");
        Motor m = Lastet();
        int poeng = m.Poeng(m.Finn("fontvann")!);
        m.LoggSteg("font-vann");
        Assert.Equal("2026-12-31", m.Finn("fontvann")!.Neste);
        Assert.Equal(poeng, m.Statistikk("2026-12-28").Poeng);
        Assert.Equal(0, (int)Db.Tabell("chore_log").Single()["pts"]!);
        m.AngreSiste();
        Assert.Empty(m.Finn("fontvann")!.Logg);
        Assert.Equal(0, m.Statistikk("2026-12-28").Poeng);
        Assert.True(m.ErApen(m.Finn("fontvann")!));
    }

    [Fact]
    public void ElisabethOgAltRen()
    {
        Motor m = Lastet();
        m.LoggSteg("oppvask-ut", "elisabeth");
        Assert.Equal(0, m.Statistikk("2026-12-28").Poeng);
        m.LoggSteg("oppvask-benk", "clean");
        Assert.Equal(13, m.Statistikk("2026-12-28").Poeng);
        m.LoggSteg("oppvask-inn");
        m.LoggSteg("oppvask-vask", "na");
        Assert.DoesNotContain("bonus", m.Angre!.Tekst); // ikke alle er gjort av Tor
        Assert.False(m.HarApenRunde("oppvask"));
    }

    [Fact]
    public void TrykkHjemmeFeiresEnGang()
    {
        Motor m = Lastet();
        var feiret = new List<Feiring>();
        m.Feiring += feiret.Add;
        Db.Legg("chore_log", """{"id":"k1","chore":"rest-ut","at":"2026-12-28T10:00:00+00:00","log_day":"2026-12-28","kind":"done","pts":18,"feires":18,"label":"Ta ut restavfallet"}""");
        m.MeldEndring("chore_log");
        Klokke.Frem(0.3);
        m.MeldEndring("chore_log");
        Klokke.Frem(0.3);
        Assert.Equal(new Feiring("Ta ut restavfallet", 18), Assert.Single(feiret));
    }

    [Fact]
    public void VarselTrykkVirkerSomILista()
    {
        Motor m = Lastet();
        m.LoggSteg("rest-ut");
        string id = m.Oppgaver.Single().Id;
        Assert.Single(m.Varsler());
        m.VarselTrykk(id, "gjort");
        Assert.Empty(m.Varsler());
        Assert.Equal(18 + 15 + 5, m.Statistikk("2026-12-28").Poeng);
    }

    [Fact]
    public void AngreIHistorikken()
    {
        Motor m = Lastet();
        m.LoggSteg("papp-ut");
        Historikkrad r = Assert.Single(m.Historikk());
        Assert.Equal("Ta ut pappen", r.Tekst);
        Assert.Equal("man 28.12. kl. 11:00", r.NaarTekst);
        m.AngreHistorikk(r);
        Assert.Empty(m.Historikk());
        Assert.Empty(Db.Tabell("chore_log"));
    }
}
