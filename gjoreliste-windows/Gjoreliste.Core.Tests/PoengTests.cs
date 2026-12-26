using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

/// <summary>Fasiten er regnet ut for hånd fra scoreParts, poengDeler og pts i Score.swift og Store.swift.</summary>
public class PoengTests : Motortest
{
    [Theory]
    // prioritet 3 (standard) = 30, resten 0
    [InlineData("", "2026-12-28T06:00:00+00:00", 30, 15)]
    // 50 + frist i dag 20 + hast 14 + ventet 10 dager 5 = 89. Poeng 25 + 10 + 7 + 5
    [InlineData("\"imp\":5,\"frist\":\"2026-12-28\",\"hast\":14", "2026-12-18T06:00:00+00:00", 89, 47)]
    // frist om 2 dager 14, om 7 dager 7, om 8 dager 0
    [InlineData("\"frist\":\"2026-12-30\"", "2026-12-28T06:00:00+00:00", 44, 22)]
    [InlineData("\"frist\":\"2027-01-04\"", "2026-12-28T06:00:00+00:00", 37, 19)]
    [InlineData("\"frist\":\"2027-01-05\"", "2026-12-28T06:00:00+00:00", 30, 15)]
    // passert frist teller som i dag
    [InlineData("\"frist\":\"2026-12-01\"", "2026-12-28T06:00:00+00:00", 50, 25)]
    // uten hast: hastegrad 2 = 15, 1 = 8. 15/2 rundes opp til 8
    [InlineData("\"i\":2", "2026-12-28T06:00:00+00:00", 45, 23)]
    [InlineData("\"i\":1", "2026-12-28T06:00:00+00:00", 38, 19)]
    // hast_maks: summen bruker 4, poengene 20
    [InlineData("\"hast\":4,\"hast_maks\":25", "2026-12-28T06:00:00+00:00", 34, 25)]
    // ventet 40 dager: høyst 10 i summen, men 20 poeng
    [InlineData("\"imp\":1", "2026-11-18T06:00:00+00:00", 20, 25)]
    // én dag: 0,5 rundes til 1 i summen, ingen poeng
    [InlineData("", "2026-12-27T06:00:00+00:00", 31, 15)]
    // tre dager: 1,5 rundes til 2, poengene rundes ned
    [InlineData("", "2026-12-25T06:00:00+00:00", 32, 16)]
    // justert: frist av, hast halv (7 av 14)
    [InlineData("\"frist\":\"2026-12-28\",\"hast\":14,\"score_juster\":{\"frist\":0,\"hast\":0.5}", "2026-12-28T06:00:00+00:00", 37, 19)]
    public void Oppgavepoeng(string felt, string laget, int score, int poeng)
    {
        Oppgave("a", felt, laget: laget);
        Motor m = Lastet();
        Assert.Equal(score, m.Score(m.Finn("a")!));
        Assert.Equal(poeng, m.Poeng(m.Finn("a")!));
    }

    [Theory]
    [InlineData("tody-x", "\"m\":0", 15)]
    [InlineData("tody-x", "\"m\":5", 17)]
    [InlineData("tody-x", "\"m\":60", 25)]
    [InlineData("kjede-12345678-vask-tork", "\"m\":5", 17)]
    public void Husarbeid(string id, string felt, int poeng)
    {
        Oppgave(id, felt);
        Motor m = Lastet();
        Assert.Equal(poeng, m.Poeng(m.Finn(id)!));
    }

    [Theory]
    [InlineData("\"i\":0,\"m\":10", 13)]
    [InlineData("\"i\":1,\"m\":60", 40)]
    [InlineData("\"i\":2,\"m\":300", 60)]
    public void FoerNyePoengRegnesSomDa(string felt, int poeng)
    {
        Oppgave("a", "\"d\":\"2026-12-17\"," + felt);
        Db.Rad("tasks", "a")!["done"] = true;
        Db.Rad("tasks", "a")!["done_at"] = "2026-12-17T12:00:00+00:00";
        Motor m = Lastet();
        Assert.Equal(poeng, m.Poeng(m.Finn("a")!));
    }

    [Fact]
    public void GammelHistorikkGirTi()
    {
        Db.Legg("tasks", """{"id":"h","t":"Gammel","done":true,"i":2,"m":90}""");
        Motor m = Lastet();
        Assert.Equal(10, m.Poeng(m.Finn("h")!));
    }

    [Fact]
    public void VekterOgStandardFraInnstillingene()
    {
        Db.Config("gjoreliste-innstillinger", """{"standard":{"epost":5},"vekt":{"hast":2,"frist":0.5}}""");
        Oppgave("a", "\"src\":[{\"k\":\"E-post\"}],\"hast\":6,\"frist\":\"2026-12-28\"");
        Motor m = Lastet();
        Assert.Equal(50 + 12 + 10, m.Score(m.Finn("a")!));
        Assert.Equal(Prioritet.Hevet, m.PrioritetTil(m.Finn("a")!));
    }

    [Fact]
    public void Dagsummen()
    {
        Oppgave("a", "\"log\":[\"2026-12-28\",\"2026-12-28\",\"2026-12-20\"],\"e\":7");
        Oppgave("b");
        Db.Rad("tasks", "b")!["done"] = true;
        Db.Rad("tasks", "b")!["done_at"] = "2026-12-28T08:00:00+00:00";
        Db.Legg("waiting", """{"id":"v","who":"Kari","log":["2026-12-28"]}""");
        Db.Legg("wins", """{"id":"brev-svar-1","d":"2026-12-28","pts":7}""");
        Db.Legg("wins", """{"id":"utsatt-x-2026-12-28","d":"2026-12-28","pts":5}""");
        Db.Legg("wins", """{"id":"uten","d":"2026-12-28"}""");
        Motor m = Lastet();
        // a to ganger 15, b 15, venter 10, svar 7, utsatt 5 (ikke «gjort»), uten poeng = 15
        Assert.Equal((6, 82), m.Statistikk("2026-12-28"));
        Assert.Equal((1, 15), m.Statistikk("2026-12-20"));
    }

    [Theory]
    [InlineData(3, 6, 20, null, 2, 6)]
    [InlineData(5, 6, 20, null, 2, 7)]
    [InlineData(40, 6, 20, 3, 2, 23)]
    public void DagsmaletFoelgerPlanen(int ned, int min, int maks, int? lose, int nye, int mal)
    {
        Db.Config("dagsmal-plan", "{\"dag\":\"2026-12-28\",\"ned\":" + ned + ",\"min\":" + min + ",\"maks\":" + maks + (lose == null ? "" : ",\"lose\":" + lose) + "}");
        for (int i = 0; i < nye; i++) Oppgave("n" + i);
        Oppgave("gammel", laget: "2026-12-01T06:00:00+00:00");
        Oppgave("tody-a");
        Oppgave("steg", "\"steg\":1");
        Db.Rad("tasks", "steg")!["origin"] = "oppdelt";
        Assert.Equal(mal, Lastet().DagsmalIDag);
    }

    [Fact]
    public void UtenDagensPlanGjettesIkke()
    {
        Db.Config("dagsmal-plan", """{"dag":"2026-12-27","ned":5,"min":6,"maks":20}""");
        Motor m = Lastet();
        Assert.Null(m.DagsmalIDag);
        Assert.Equal(0, m.Merketall);
        Assert.Equal("0 gjort i dag.", m.Topp().Linje);
    }

    [Fact]
    public void ToppenOgMerketTellerNed()
    {
        Db.Config("dagsmal-plan", """{"dag":"2026-12-28","ned":0,"min":2,"maks":20,"poeng_per_oppgave":35}""");
        Oppgave("a", laget: "2026-12-01T06:00:00+00:00");
        Oppgave("b", laget: "2026-12-01T06:00:00+00:00");
        Motor m = Lastet();
        Assert.Equal((0, 2), (m.Topp().Verdi, m.Topp().Mal));
        Assert.Equal("2 oppgaver til dagsmålet.", m.Topp().Linje);
        Assert.Equal(2, m.Merketall);
        m.Fullfor("a");
        Assert.Equal("1 oppgave til dagsmålet.", m.Topp().Linje);
        m.Stryk("b");
        Assert.True(m.Topp().Nadd);
        Assert.Equal(0, m.Merketall);
    }

    [Fact]
    public void LosePoengBlirHeleOppgaver()
    {
        Db.Config("dagsmal-plan", """{"dag":"2026-12-28","ned":0,"min":6,"maks":20,"poeng_per_oppgave":20.4}""");
        Db.Legg("wins", """{"id":"teller-fiken-1","d":"2026-12-28","pts":50}""");
        Db.Legg("wins", """{"id":"spill-1","d":"2026-12-28","pts":500}""");
        Db.Legg("wins", """{"id":"chore-1","d":"2026-12-28","pts":18}""");
        Db.Legg("wins", """{"id":"chore-2","d":"2026-12-28","pts":15,"t":"Hele kjeden: oppvask"}""");
        Assert.Equal(3, Lastet().Lukket("2026-12-28"));
    }

    [Fact]
    public void NyeEtterMaletTellerIMorgen()
    {
        Db.Config("dagsmal-plan", """{"dag":"2026-12-28","ned":0,"min":1,"maks":20}""");
        Oppgave("a", laget: "2026-12-01T06:00:00+00:00");
        Motor m = Lastet();
        m.Fullfor("a");
        Klokke.Frem(60);
        m.NyOppgave("Kom etterpå");
        Assert.Equal(1, m.DagsmalIDag);
        Assert.Equal(0, m.InnPaaDag("2026-12-28"));
        Assert.Equal(1, m.InnPaaDag("2026-12-29"));
        // Også etter omstart
        Klokke.Frem(1);
        Assert.Equal(0, Ny().InnPaaDag("2026-12-28"));
    }

    [Fact]
    public void GullGirBonusSomKanAngres()
    {
        Db.Config("gjoreliste-innstillinger", """{"spill":{"gull":"pa","dagsmal":"av","ajour":"av"}}""");
        Oppgave("a");
        Motor m = Lastet();
        Terning = 0.05;
        m.Fullfor("a");
        Assert.Equal((1, 45), m.Statistikk("2026-12-28"));
        m.AngreSiste();
        Assert.Equal((0, 0), m.Statistikk("2026-12-28"));
        Assert.Empty(Db.Tabell("wins"));
    }

    [Fact]
    public void Prioritetsendring()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.Hev("a");
        Assert.Equal(50, m.Score(m.Finn("a")!));
        m.Hev("a");
        Assert.Equal(5, (int)Db.Rad("tasks", "a")!["imp"]!);
        m.Demp("a");
        Assert.Equal(3, (int)Db.Rad("tasks", "a")!["imp"]!);
    }

    [Fact]
    public void AjourdatoFoelgerTempoet()
    {
        // Sju gjort hver av de siste sju dagene og i dag: 7 om dagen, 14 igjen = 2 dager
        for (int d = 0; d <= 7; d++)
            for (int i = 0; i < 7; i++)
            {
                Oppgave("g" + d + i, laget: "2026-11-01T06:00:00+00:00");
                Db.Rad("tasks", "g" + d + i)!["done"] = true;
                Db.Rad("tasks", "g" + d + i)!["done_at"] = "2026-12-" + (28 - d) + "T08:00:00+00:00";
            }
        for (int i = 0; i < 14; i++) Oppgave("a" + i, laget: "2026-11-01T06:00:00+00:00");
        Motor m = Lastet();
        Assert.Equal("2026-12-30", m.Ajourdato());
        Assert.Equal("Ajour 30. des", m.AjourTekst());
    }

    [Fact]
    public void BunkenVokser()
    {
        for (int i = 0; i < 8; i++) Oppgave("a" + i);
        // 8 nye i dag veier 7 av 28: −2 per dag
        Assert.Equal("Ajour: 2 til om dagen", Lastet().AjourTekst());
    }

    [Fact]
    public void Hjemmeringen()
    {
        Db.Config("hjemme-mal", """{"standard":2,"dager":{"2026-12-28":3}}""");
        for (int i = 0; i < 5; i++) Oppgave("tody-" + i);
        Motor m = Lastet();
        Assert.Equal((0, 3), m.HjemmeStatus());
        Assert.Equal(3, m.DagensHjemmeting().Count);
        m.Fullfor("tody-0");
        Assert.Equal((1, 3), m.HjemmeStatus());
        Assert.Equal(2, m.DagensHjemmeting().Count);
    }
}
