using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class TidOgTekstTests : Motortest
{
    [Fact]
    public void RettEtterMidnattTellerPaaDenNyeDagen()
    {
        Oppgave("a");
        Oppgave("b");
        Db.Rad("tasks", "a")!["done"] = true;
        Db.Rad("tasks", "a")!["done_at"] = "2026-12-27T23:30:00+00:00"; // 00:30 den 28. i Oslo
        Db.Rad("tasks", "b")!["done"] = true;
        Db.Rad("tasks", "b")!["done_at"] = "2026-12-27T22:30:00+00:00";
        Motor m = Lastet();
        Assert.Equal(1, m.Statistikk("2026-12-28").Antall);
        Assert.Equal(1, m.Statistikk("2026-12-27").Antall);
        Assert.Equal("a", Assert.Single(m.GjortIDag()).Id);
    }

    [Fact]
    public void NyDagMensAppenStaar()
    {
        Oppgave("a", "\"snooze\":\"2026-12-29\"");
        Motor m = Lastet();
        Assert.Empty(m.DagensListe().Rader);
        int endret = 0;
        m.Endret += () => endret++;
        Klokke.Sett("2026-12-28T22:59:00Z");
        m.TikkAsync();
        Assert.Empty(m.DagensListe().Rader);
        Klokke.Sett("2026-12-28T23:01:00Z");
        endret = 0;
        m.TikkAsync();
        Assert.True(endret > 0);
        Assert.Single(m.DagensListe().Rader);
        Assert.Equal((0, 0), m.Statistikk(m.IDag));
    }

    [Fact]
    public void KlokkeslettStyrerNaarDenVises()
    {
        Oppgave("a", "\"d\":\"2026-12-28\",\"kl\":\"18:30\"");
        Motor m = Lastet();
        Assert.Single(m.SenereIDag());
        Assert.Equal(1, m.Sidetall().Senere);
        Klokke.Sett("2026-12-28T17:31:00Z");
        m.TikkAsync();
        Assert.Single(m.DagensListe().Rader);
        Assert.Empty(m.SenereIDag());
    }

    [Fact]
    public void AnnenTidssoneBrukerLokalDag()
    {
        var tokyo = new Falskklokke("2026-12-28T16:00:00Z") { Sone = TimeZoneInfo.FindSystemTimeZoneById("Asia/Tokyo") };
        var t = new Tid(tokyo);
        Assert.Equal("2026-12-29", t.IDag);
        Assert.Equal("2026-12-29", t.LokalDag("2026-12-28T15:00:00+00:00"));
        Assert.Equal("2026-12-28", t.LokalDag("2026-12-28"));
    }

    [Fact]
    public void SommertidGirFortsattEnDag()
    {
        Klokke.Sett("2027-03-27T23:30:00Z"); // natt til 28. mars, klokka stilles kl. 02
        var t = new Tid(Klokke);
        Assert.Equal("2027-03-28", t.IDag);
        Assert.Equal("2027-03-29", t.Legg(t.IDag, 1));
        Assert.Equal(1, t.Diff("2027-03-29", "2027-03-28"));
        Assert.Equal("03:30", t.Kl(t.Lokalt("2027-03-28", 2, 30))); // finnes ikke, blir timen etter
        Assert.Equal("9999-12-31", t.Legg("9999-12-30", 100));
    }

    [Theory]
    [InlineData("2026-12-28T10:00:00Z")]
    [InlineData("2026-12-28T10:00:00.123456+00:00")]
    [InlineData("2026-12-28 10:00:00+00")]
    [InlineData("2026-12-28T11:00:00+01:00")]
    public void TidspunktFraDatabasen(string s) => Assert.Equal(Klokke.Naa, new Tid(Klokke).Les(s));

    [Theory]
    [InlineData("tull")]
    [InlineData("2026-12-28")]
    [InlineData("")]
    public void UgyldigTidspunkt(string s) => Assert.Null(new Tid(Klokke).Les(s));

    [Fact]
    public void Dagnavn()
    {
        var t = new Tid(Klokke);
        Assert.Equal(new[] { "i dag", "i dag", "i morgen", "ons 30.12" }, new[] { "2026-12-01", "2026-12-28", "2026-12-29", "2026-12-30" }.Select(t.Navn));
        Assert.Equal("man 4.1.2027", t.Kort("2027-01-04"));
        Assert.Equal("mandag 4. januar", t.Lang("2027-01-04"));
    }

    [Theory]
    [InlineData("Jeg har kjøpt tannbørste", "Kjøpt tannbørste")]
    [InlineData("at jeg har nettopp ringt Kari", "Ringt Kari")]
    [InlineData("vasket bilen", "Vasket bilen")]
    [InlineData("gjort: rydde", "Rydde")]
    [InlineData("Kjøpe tannbørste", null)]
    [InlineData("Jeg har lyst på kaffe", null)]
    [InlineData("Jeg har møte i morgen", null)]
    public void AlleredeGjort(string tekst, string? gjort) => Assert.Equal(gjort, Core.Tekst.AlleredeGjort(tekst));

    [Theory]
    [InlineData("Frist mandag 28.12", "Frist i dag")]
    [InlineData("Sendt søndag 27. desember", "Sendt i går")]
    [InlineData("Versjon 28.12", "Versjon 28.12")]
    [InlineData("Møtet er tirsdag 29.12", "Møtet er tirsdag 29.12")]
    public void RelativeDager(string inn, string ut) => Assert.Equal(ut, Core.Tekst.RelativeDager(inn, "2026-12-28"));

    [Fact]
    public void LangTekstBlirPunkter()
    {
        var (kort, punkter) = Core.Tekst.Deler("Avtalen er sendt. Ola svarer kl. 14. Så skal den signeres.");
        Assert.Equal("Avtalen er sendt", kort);
        Assert.Equal(2, punkter.Count);
        Assert.Equal(("26.11:", " Sendt"), Core.Tekst.DatoForst("26.11: Sendt"));
    }

    [Fact]
    public void Lenkene()
    {
        Assert.Equal(2, Lenker.Finn("Se https://example.com/a, og www.example.org.").Count);
        Assert.Null(Lenker.Nett("file:///c:/x"));
        Assert.Equal("æ b", Lenker.OppgaveFra(Lenker.TilOppgave("æ b")));
        Assert.Null(Lenker.Ring("ikke et nummer"));
    }

    [Fact]
    public void UkjenteOgOdelagteRaderStopperIkkeLista()
    {
        Oppgave("a", "\"nytt_felt\":[1,2],\"i\":\"tull\",\"m\":2.5,\"log\":\"feil\",\"src\":{},\"forslag\":[null,3,{\"tittel\":5}],\"hjelp\":\"x\",\"score_juster\":[1],\"snooze\":7,\"avtale\":null");
        Db.Legg("tasks", """{"id":null,"t":"Uten id"}""");
        Db.Legg("tasks", """{"id":"uten-tittel"}""");
        Db.Legg("tasks", """{"id":"minst","t":"Bare det nødvendige"}""");
        Db.Legg("wins", """{"id":"w"}""");
        Db.Legg("waiting", """{"id":"v"}""");
        Db.Legg("meetings", """{"id":"m","d":"ikke dato","time":"25:99","end":""}""");
        Db.Legg("chore_log", """{"id":"c"}""");
        Db.Legg("tellere_vis", """{"id":"t","igjen":"mange"}""");
        Db.Legg("gjoreliste_hendelser", """{"id":"h","tid":"tull"}""");
        Db.Config("dagsmal-plan", "ikke json");
        Db.Config("gjoreliste-innstillinger", """{"antall":"ni","plakat":3,"vekt":[],"spill":{"gull":1}}""");
        Motor m = Lastet();
        Assert.Equal(2, m.Oppgaver.Count);
        Assert.Equal(12, m.Innstillinger.Antall);
        // Alt en skjerm leser
        foreach (Oppgave t in m.Oppgaver) _ = (m.Score(t), m.Poeng(t), m.IkkeNaaValgene(t), m.Uke(t), m.KanKlar(t), Motor.FraLinje(t), m.LagtBortTekst(t), m.AvtaleLinje(t));
        _ = (m.DagensListe(), m.Topp(), m.AjourTekst(), m.AjourLinje(), m.AjourTrend(), m.Gjort(), m.Historikk(), m.VenterListe(), m.Sidetall(), m.SideProsjekter(), m.DagensHjemmeting(), m.GjortLinje());
        foreach (Eksperiment e in Eksperiment.Alle) _ = m.Maling(e);
        foreach (Kjedegruppe g in Kjeder.Grupper) _ = m.KjedeMeny(g.Id);
        m.SjekkSidenSist();
        // Ukjente felt står fortsatt i raden
        m.Fullfor("a");
        Assert.Equal("[1,2]", Tekst(Db.Rad("tasks", "a")!["nytt_felt"]));
        Assert.Empty(Feil);
    }

    [Fact]
    public void MoetetBestemmerNaarOppgavenVises()
    {
        Db.Legg("meetings", """{"id":"m","d":"2026-12-28","time":"12:00","end":"13:00"}""");
        Oppgave("papirene", "\"mt\":\"m\"");
        Oppgave("etter", "\"after\":\"m\"");
        Motor m = Lastet();
        Assert.Empty(m.DagensListe().Rader); // hører til møtet til det er over
        Klokke.Sett("2026-12-28T12:01:00Z");
        m.TikkAsync();
        Assert.Equal(2, m.DagensListe().Rader.Count);
    }

    [Fact]
    public void UkaOgIMoete()
    {
        Oppgave("a", "\"avtale\":{\"dato\":\"2026-12-30\",\"forslag_dato\":\"2026-12-29\",\"valg\":[{\"id\":\"1\",\"tittel\":\"Tannlege\"}]}");
        Db.Svar["rest/v1/rpc/gjoreliste_uke"] = d => """[{"tittel":"Møte","start_tekst":"2026-12-28T10:30:00+01:00","slutt_tekst":"2026-12-28T11:30:00+01:00","kalender":"Jobb"},{"tittel":"Fri","start_tekst":"2026-12-29","kalender":"Privat"}]""";
        Motor m = Lastet();
        Kalenderuke u = m.Uke(m.Finn("a")!)!;
        Assert.False(u.Hentet);
        m.TikkAsync();
        Assert.True(m.BorteNa);
        u = m.Uke(m.Finn("a")!)!;
        Assert.Equal("10:30", u.Dager[0].Hendelser[0].Klokke);
        Assert.True(u.Dager[1].Foreslatt);
        m.Valg.SkjulteKalendere = new[] { "Privat" };
        Assert.Empty(m.Uke(m.Finn("a")!)!.Dager[1].Hendelser);
        m.GodtaDato("a", true);
        Assert.Equal("2026-12-29", (string?)Db.Rad("tasks", "a")!["avtale"]!["godtatt"]);
        Klokke.Frem(1900);
        m.TikkAsync();
        Assert.False(m.BorteNa);
    }

    [Fact]
    public void EkteFilerOverleverOmstart()
    {
        UtenKontekst();
        string mappe = Path.Combine(Path.GetTempPath(), "gjoreliste-test-" + Guid.NewGuid());
        try
        {
            Oppgave("a");
            Motor Fra() => new(Db, new Motoroppsett { Mappe = mappe, Klokke = Klokke, Vent = Klokke.Vent });
            Motor m = Fra();
            m.LastAsync();
            m.Valg.NyKladd = "Halvskrevet";
            m.Fullfor("a");
            m.SkrivNaa();
            Db.ErInnlogget = false;
            Motor ny = Fra();
            Assert.True(ny.Finn("a")!.Gjort);
            Assert.Equal("Halvskrevet", ny.Valg.NyKladd);
        }
        finally { if (Directory.Exists(mappe)) Directory.Delete(mappe, true); }
    }
}
