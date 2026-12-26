using System.Text.Json.Nodes;
using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class HandlingTests : Motortest
{
    private JsonObject Rad(string id) => Db.Rad("tasks", id)!;

    [Fact]
    public void GjortOgAngre()
    {
        Oppgave("a", "\"w\":\"Notat\"");
        Motor m = Lastet();
        m.Fullfor("a");
        Assert.EndsWith("+15 poeng", m.Angre!.Tekst);
        // Claude endrer noe annet imens. Angre lar det stå
        Rad("a")["hast"] = 12;
        m.AngreSiste();
        Assert.False(m.Finn("a")!.Gjort);
        Assert.False((bool)Rad("a")["done"]!);
        Assert.Null(Rad("a")["done_at"]);
        Assert.Equal(12, (int)Rad("a")["hast"]!);
        Assert.Null(m.Angre);
    }

    [Fact]
    public void DobbeltklikkTellerEnGang()
    {
        Oppgave("tody-a", "\"e\":7");
        Motor m = Lastet();
        m.Fullfor("tody-a");
        m.Fullfor("tody-a");
        Assert.Single(m.Finn("tody-a")!.Logg);
        Assert.Equal("2027-01-04", (string?)Rad("tody-a")["next"]);
        Assert.False(m.ErApen(m.Finn("tody-a")!));
    }

    [Fact]
    public void BoblenForsvinnerEtterTreSekunder()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.Stryk("a");
        Klokke.Frem(2.9);
        Assert.NotNull(m.Angre);
        Klokke.Frem(0.2);
        Assert.Null(m.Angre);
    }

    [Theory]
    [InlineData("uviktig", "Strøket.")]
    [InlineData("ikke_flere", "Strøket. Lager ikke flere sånne.")]
    public void StrykFordi(string grunn, string boble)
    {
        Oppgave("a");
        Motor m = Lastet();
        m.Stryk("a", Strykvalg.Alle.Single(v => v.Grunn == grunn));
        Assert.Equal(boble, m.Angre!.Tekst);
        Assert.Equal(grunn, (string?)Rad("a")["stryk_grunn"]);
        m.AngreSiste();
        Assert.Null(Rad("a")["stryk_grunn"]);
    }

    [Fact]
    public void VarAlleredeGjort()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.Stryk("a", Strykvalg.Alle[0]);
        Assert.True(m.Finn("a")!.Gjort);
        Assert.False(m.Finn("a")!.Stroket);
    }

    [Fact]
    public void IkkeNaaValgene()
    {
        Oppgave("a", "\"ikke_naa_forslag\":{\"tekst\":\"Etter styremøtet\",\"til\":\"2027-01-12\"}");
        Oppgave("b", "\"snooze\":\"2026-12-30\"");
        Motor m = Lastet();
        IReadOnlyList<IkkeNaaValg> v = m.IkkeNaaValgene(m.Finn("a")!);
        Assert.Equal(new[] { "Etter styremøtet", "Noen dager", "En ukes tid" }, v.Select(x => x.Navn));
        Assert.True(v[0].FraClaude);
        Assert.Equal("2026-12-31", v[1].Til); // den 30. har alt en
        Assert.Equal("2027-01-04", v[2].Til);
    }

    [Theory]
    [InlineData("2026-12-10T10:00:00Z", "Etter jul", "2026-12-27")]
    [InlineData("2026-12-23T10:00:00Z", "Etter jul", "2026-12-27")]
    [InlineData("2026-12-24T10:00:00Z", "Etter nyttår", "2027-01-04")]
    [InlineData("2027-03-10T10:00:00Z", "Etter påske", "2027-03-30")] // 1. påskedag er 28. mars 2027
    [InlineData("2027-06-20T10:00:00Z", "Etter ferien", "2027-08-11")]
    [InlineData("2027-10-01T10:00:00Z", null, null)]
    public void Sesongvalg(string tid, string? navn, string? til)
    {
        Klokke.Sett(tid);
        var s = Ny().Sesongvalg();
        Assert.Equal(navn, s?.Navn);
        Assert.Equal(til, s?.Til);
    }

    [Fact]
    public void LeggBortGirPoengEnGangPerDag()
    {
        Oppgave("a", "\"imp\":5"); // 25 poeng, en tredel = 8
        Motor m = Lastet();
        m.LeggBortTil("a", "2027-01-10");
        Assert.Equal(8, m.Statistikk("2026-12-28").Poeng);
        Assert.Equal("utsatt-a-2026-12-28", (string?)Db.Tabell("wins").Single()["id"]);
        m.HentTilbake("a");
        m.LeggBortTil("a", "2027-01-11");
        Assert.Single(Db.Tabell("wins"));
    }

    [Fact]
    public void AngreLeggBortTarPoengene()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.IkkeNaa("a");
        Assert.Single(Db.Tabell("wins"));
        m.AngreSiste();
        Assert.Empty(Db.Tabell("wins"));
        Assert.Null(Rad("a")["snooze"]);
        Assert.True(m.ErApen(m.Finn("a")!));
    }

    [Fact]
    public void LagtBortTekster()
    {
        Oppgave("a", "\"snooze\":\"2027-01-04\",\"snooze_grunn\":\"Venter på svar\"");
        Oppgave("b", "\"snooze\":\"9999-12-31\"");
        Oppgave("c", "\"snooze\":\"2026-12-29\"");
        Motor m = Lastet();
        Assert.Equal(new[] { "Kommer tilbake om 1 dag", "Venter på svar. Den kommer tilbake om 7 dager.", "På ubestemt tid" },
            m.LagtBort().Select(m.LagtBortTekst));
    }

    [Fact]
    public void NoenUkerOgTilbake()
    {
        Oppgave("a", laget: "2026-12-01T06:00:00+00:00");
        Motor m = Lastet();
        m.LeggBortLenge("a", ubestemt: false);
        Assert.Equal("2027-01-25", (string?)Rad("a")["lang_til"]);
        Assert.True(m.ErLangtBort(m.Finn("a")!));
        m.HentTilbake("a");
        Assert.Equal("2026-12-28", (string?)Rad("a")["lang_til"]);
        Assert.Null(Rad("a")["snooze"]);
    }

    [Fact]
    public void GjentakelseLagres()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.SettGjentas("a", 7);
        Assert.Equal(7, (int)Rad("a")["e"]!);
        Assert.Equal("Gjentas hver uke.", m.Angre!.Tekst);
    }

    [Fact]
    public void AlleredeGjortFinnesFraFoer()
    {
        Oppgave("a", tittel: "Kjøpt tannbørste");
        Motor m = Lastet();
        m.NyGjort("kjøpt tannbørste");
        Assert.Single(m.Oppgaver);
        Assert.True(m.Finn("a")!.Gjort);
        m.NyGjort("Vasket bilen");
        Assert.Equal(2, m.Oppgaver.Count);
        m.AngreSiste();
        Assert.Single(m.Oppgaver);
        Assert.Single(Db.Tabell("tasks"));
    }

    [Fact]
    public void DelOppOgAngre()
    {
        Oppgave("a", "\"imp\":5,\"forslag\":[{\"id\":\"f\",\"type\":\"del_opp\",\"tittel\":\"Del\",\"status\":\"ny\",\"ekstra\":1,\"steg\":[{\"t\":\"Først\",\"m\":5},{\"t\":\"Så\"}]}]");
        Motor m = Lastet();
        m.DelOpp("a");
        Assert.Equal(new[] { "a-s1", "a-s2" }, m.KjedeSteg(m.Finn("a-s1")!).Select(t => t.Id));
        Assert.True(m.ErApen(m.Finn("a-s1")!));
        Assert.False(m.ErApen(m.Finn("a-s2")!)); // vises når det første er gjort
        Assert.Equal(5, m.Finn("a-s2")!.Viktighet);
        Assert.Equal("delt_opp", (string?)Rad("a")["stryk_grunn"]);
        Assert.Equal(1, (int)Rad("a")["forslag"]![0]!["ekstra"]!); // ukjente felt følger med
        m.AngreSiste();
        Assert.Single(Db.Tabell("tasks"));
        Assert.True(m.Finn("a")!.Apen);
        Assert.Equal("ny", m.Finn("a")!.Forslag[0].Status);
    }

    [Fact]
    public void StegetEtterVisesNaarDetFoersteErGjort()
    {
        Oppgave("a-s1", "\"kjede_id\":\"a\",\"steg\":1,\"steg_av\":2");
        Oppgave("a-s2", "\"kjede_id\":\"a\",\"steg\":2,\"steg_av\":2");
        Motor m = Lastet();
        Assert.Equal("a-s1", Assert.Single(m.DagensListe().Rader).Oppgave.Id);
        m.Fullfor("a-s1");
        Listerad r = Assert.Single(m.DagensListe().Rader);
        Assert.Equal("a-s2", r.Oppgave.Id);
        Assert.True(r.ErKort);
    }

    [Fact]
    public void ForslagMedLenkeEpostOgTelefon()
    {
        Oppgave("a", "\"forslag\":[{\"id\":\"1\",\"type\":\"epost\",\"tittel\":\"Svar\",\"til\":\"kari@example.com\",\"emne\":\"Hei & hå\"},{\"id\":\"2\",\"type\":\"lenke\",\"tittel\":\"Bestill\",\"lenke\":\"javascript:alert(1)\"}]",
            laget: "2026-12-01T06:00:00+00:00");
        Motor m = Lastet();
        Assert.True(m.KanKlar(m.Finn("a")!));
        Forslag[] f = m.Handlinger(m.Finn("a")!).ToArray();
        Uri u = m.UtforForslag("a", f[0]).Apne!;
        Assert.StartsWith("mailto:kari@example.com?", u.OriginalString);
        Assert.Contains("Hei%20%26%20h", u.OriginalString);
        Assert.Equal("apnet", m.Finn("a")!.Forslag[0].Status);
        Assert.Null(m.UtforForslag("a", f[1]).Apne); // bare http og https åpnes
    }

    [Fact]
    public void GiTilOgVenter()
    {
        Db.Config("gjoreliste-personer", """["Kari","Ola"]""");
        Oppgave("a", tittel: "Bestille rom");
        Motor m = Lastet();
        Assert.True(m.KanGisBort(m.Finn("a")!));
        m.GiTil("a", "Kari");
        Assert.Equal("Send utkastet til Kari: Bestille rom", m.Finn("a")!.Tittel);
        Assert.Equal("Kari", (string?)Rad("a")["hjelp"]!["gi_til"]);
        Assert.False(m.KanGisBort(m.Finn("a")!));

        Rad("a")["deleg"] = "Kari";
        Rad("a")["deleg_at"] = "2026-12-28";
        Rad("a")["updated_at"] = "v9";
        m.LastAsync();
        Assert.Empty(m.DagensListe().Rader);
        Venterrad v = Assert.Single(m.VenterListe());
        Assert.Equal("2026-12-31", v.PurrDag);
        m.TilbakeTilMeg(v);
        Assert.Single(m.DagensListe().Rader);
    }

    [Fact]
    public void PurrOgSvar()
    {
        Db.Legg("waiting", """{"id":"v","who":"Ola","what":"Tilbud","purr":"2026-12-20"}""");
        Motor m = Lastet();
        Assert.Equal((1, 1), m.VenterTall());
        m.PurrSenere(m.VenterListe()[0]);
        Assert.Equal("2026-12-31", (string?)Db.Rad("waiting", "v")!["snooze"]);
        Assert.Equal((1, 0), m.VenterTall());
        m.HarSvart(m.VenterListe()[0]);
        Assert.Empty(m.VenterListe());
        m.AngreSiste();
        Assert.Single(m.VenterListe());
        Assert.False((bool)Db.Rad("waiting", "v")!["answered"]!);
    }

    [Fact]
    public void HjelpTrinn()
    {
        Oppgave("a", "\"hjelp\":{\"status\":\"ny\",\"knapp\":\"Lag\",\"nytt_felt\":7,\"steg\":[{\"id\":\"s\",\"tittel\":\"Velg\",\"pa\":true,\"valg\":[{\"id\":\"1\",\"tittel\":\"A\",\"valgt\":true},{\"id\":\"2\",\"tittel\":\"B\"}]}]}");
        Motor m = Lastet();
        m.HjelpVelg("a", "s", "2");
        Assert.Equal(new[] { false, true }, m.Finn("a")!.Hjelp!.Steg[0].Valg.Select(v => v.Valgt));
        m.HjelpTrinn("a", "s", false);
        m.HjelpBestill("a");
        Assert.Equal("bestilt", (string?)Rad("a")["hjelp"]!["status"]);
        Assert.Equal(7, (int)Rad("a")["hjelp"]!["nytt_felt"]!);
        m.AngreSiste();
        Assert.Equal("ny", m.Finn("a")!.Hjelp!.Status);
    }

    [Fact]
    public void SorteringsrundenKanGaaTilbake()
    {
        Oppgave("a", "\"sorteres\":true");
        Oppgave("b", "\"sorteres\":true");
        Db.Rad("tasks", "b")!["origin"] = "ios";
        Motor m = Lastet();
        Assert.Equal("a", Assert.Single(m.SorteringsListe()).Id);
        Sorteringssteg s = m.Sorter("a", Sortering.Stryk)!;
        Assert.Empty(m.SorteringsListe());
        m.AngreSortering(s);
        Assert.Single(m.SorteringsListe());
        Assert.True(m.Finn("a")!.Apen);
    }

    [Fact]
    public void SokFinnerApneFoerst()
    {
        Oppgave("a", tittel: "Male gjerdet");
        Oppgave("b", "\"w\":\"Husk MALING\"");
        Motor m = Lastet();
        m.Fullfor("a");
        Assert.Equal(new[] { "b", "a" }, m.Sok("mal").Select(t => t.Id));
        Assert.Empty(m.Sok("  "));
    }

    [Fact]
    public void GjortListaStemmerMedToppen()
    {
        Oppgave("a", "\"log\":[\"2026-12-28\"]");
        Rad("a")["done"] = true;
        Rad("a")["done_at"] = "2026-12-28T08:00:00+00:00";
        Db.Legg("waiting", """{"id":"v","who":"Ola","what":"Tilbud","answered":true,"answered_at":"2026-12-28"}""");
        Db.Legg("wins", """{"id":"w","d":"2026-12-28","pts":9,"t":"Ekstra","src":"brev"}""");
        Motor m = Lastet();
        Gjortdag iDag = m.Gjort().Dager[0];
        Assert.Equal(m.Statistikk("2026-12-28").Poeng, iDag.Poeng);
        Assert.Equal(iDag.Poeng, iDag.Rader.Sum(r => r.Poeng));
        m.AngreGjort(iDag.Rader.Single(r => r.Id == "t:a"));
        Assert.True(m.Finn("a")!.Apen);
    }

    [Fact]
    public void ListaHarKortEtterHverTredjeRad()
    {
        Db.Config("gjoreliste-innstillinger", """{"antall":3,"forste_stor":true}""");
        for (int i = 0; i < 20; i++) Oppgave("n" + i.ToString("00"));
        Oppgave("kort", "\"forslag\":[{\"id\":\"1\",\"type\":\"annet\",\"tittel\":\"Gjør det\"}]", laget: "2026-12-01T06:00:00+00:00");
        Motor m = Lastet();
        Dagsliste l = m.DagensListe();
        Assert.Equal(9, l.Rader.Count); // 3 + 5 og ett kort
        Assert.True(l.Rader[0].Stor);
        Assert.Equal(3, l.Rader.ToList().FindIndex(r => r.ErKort));
        Assert.Equal(5, l.Igjen);
        l = m.DagensListe(15);
        Assert.Equal((0, true), (l.Igjen, l.KanVisFaerre));
    }

    [Fact]
    public void ForsteKortStarOverstNarOppgavenIkkeErStor()
    {
        Db.Config("gjoreliste-innstillinger", """{"antall":3,"forste_stor":false}""");
        for (int i = 0; i < 20; i++) Oppgave("n" + i.ToString("00"));
        foreach (string id in new[] { "kort1", "kort2" })
            Oppgave(id, "\"forslag\":[{\"id\":\"1\",\"type\":\"annet\",\"tittel\":\"Gjør det\"}]", laget: "2026-12-01T06:00:00+00:00");
        List<Listerad> rader = Lastet().DagensListe().Rader.ToList();
        Assert.Equal(new[] { 0, 4 }, Enumerable.Range(0, rader.Count).Where(i => rader[i].ErKort));
        Assert.Equal(10, rader.Count);
    }

    [Fact]
    public void PlakatenDekkerListaOgMerket()
    {
        Klokke.Sett("2026-12-31T10:00:00Z");
        Db.Config("dagsmal-plan", """{"dag":"2026-12-31","ned":0,"min":6,"maks":20}""");
        Db.Config("gjoreliste-innstillinger", "{}");
        Oppgave("a", "\"ring\":true");
        Motor m = Lastet();
        Assert.Equal("Godt nyttår!", m.Plakat!.Tittel);
        Assert.Equal(0, m.Merketall);
        Assert.Single(m.PlakatOppgaver());
        m.SettPlakat(nede: true);
        Assert.Null(m.Plakat);
        Assert.NotNull(m.PlakatTattNed);
        Assert.Contains("\"nede\":\"2026-12-31\"", (string)Db.Rad("config", "gjoreliste-innstillinger")!["tekst"]!);
    }

    [Fact]
    public void InnstillingerDelesOgBeholderUkjenteFelt()
    {
        Db.Config("gjoreliste-innstillinger", """{"antall":9,"fra_ny_app":{"a":[1]}}""");
        Motor m = Lastet();
        Assert.Equal(9, m.Innstillinger.Antall);
        m.EndreInnstillinger(i => i.Antall = 40);
        JsonNode lagret = JsonNode.Parse((string)Db.Rad("config", "gjoreliste-innstillinger")!["tekst"]!)!;
        Assert.Equal(15, (int)lagret["antall"]!);
        Assert.NotNull(lagret["fra_ny_app"]);
        Assert.Null(Db.Rad("config", "gjoreliste-innstillinger")!["updated_at"]);
    }

    [Fact]
    public void GlemOgAngre()
    {
        Db.Config("gjoreliste-laert", """[{"id":"1","tekst":"Kort tekst"},{"id":"2","tekst":"Annet"}]""");
        Motor m = Lastet();
        m.Glem("1");
        Assert.Single(m.Laert);
        m.AngreSiste();
        Assert.Equal(2, JsonNode.Parse((string)Db.Rad("config", "gjoreliste-laert")!["tekst"]!)!.AsArray().Count);
    }

    [Fact]
    public void SidenSistViserBareDetSomKomMensManVarBorte()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.SjekkSidenSist();
        m.Fullfor("a");
        m.MerkSidenSistSett();
        Db.Legg("wins", """{"id":"brev-svar-9","d":"2026-12-28","pts":12,"t":"Svarte Kari"}""");
        m.HentFramAsync();
        Assert.Equal("+12 fra Brev mens du var borte", m.SidenSist!.Tekst);
        Assert.Equal((15, 27), (m.SidenSist.Fra, m.SidenSist.Til));
        m.HentFramAsync();
        m.MerkSidenSistSett();
        Assert.False(m.SidenSist!.Ny);
    }

    [Fact]
    public void SporsmalOgSvar()
    {
        Db.Config("gjoreliste-innstillinger", """{"spill":{"gull":"pa"}}""");
        Oppgave("a");
        Oppgave("b");
        Motor m = Lastet();
        Terning = 0.01;
        m.Fullfor("a");
        Assert.Null(m.Sporsmal);
        Klokke.Frem(3.5);
        Assert.NotNull(m.Sporsmal);
        m.Svar(true);
        Assert.Null(m.Sporsmal);
        Assert.Equal(1, m.Maling(Eksperiment.Gull).Opp);
        Assert.Contains(Db.Tabell("spill_logg"), r => (string?)r["hendelse"] == "svar" && (int?)r["verdi"] == 1);
    }

    [Fact]
    public void AutoErLiktPaaAlleEnheter()
    {
        // djb2 av «2026-12-28-gull» mod 10 under 7, regnet ut utenfor motoren
        ulong h = 5381;
        foreach (char c in "2026-12-28-gull") h = unchecked(h * 33 + c);
        Assert.Equal(h % 10 < 7, Ny().Aktiv(Eksperiment.Gull));
        int paa = Enumerable.Range(0, 1000).Count(i => Ny().Aktiv(Eksperiment.Gull, Ny().Tid.Legg("2026-01-01", i)));
        Assert.InRange(paa, 600, 800);
    }

    [Fact]
    public void StrykRorerIkkeEnOppgaveSomErGjort()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.Fullfor("a");
        Klokke.Frem(5);
        m.Stryk("a");
        Klokke.Frem(5);
        Assert.False(m.Finn("a")!.Stroket);
        Assert.NotEqual("true", Tekst(Db.Rad("tasks", "a")!["dropped"]));
        Assert.Null(m.Angre);
    }

    [Fact]
    public void GjortPaaTelefonen_NyttKryssBeholderTidspunktet()
    {
        Oppgave("a");
        Motor m = Lastet();
        JsonObject rad = Db.Rad("tasks", "a")!;
        (rad["done"], rad["done_at"], rad["updated_at"]) = (true, "2026-12-28T10:00:01Z", "v2");
        m.MeldEndring("tasks");
        Klokke.Frem(3600);
        m.Fullfor("a");
        Assert.Equal("2026-12-28T10:00:01Z", (string?)Db.Rad("tasks", "a")!["done_at"]);
    }

    [Fact]
    public void SorteringRorerIkkeEtKortSomErGjortImens()
    {
        Oppgave("a", "\"sorteres\":true");
        Motor m = Lastet();
        m.Fullfor("a");
        Assert.Null(m.Sorter("a", Sortering.Stryk));
        Assert.False(m.Finn("a")!.Stroket);
    }

    [Fact]
    public void AngreStaarSaaLengeMikrofonenErIBruk()
    {
        Oppgave("a");
        Motor m = Lastet();
        bool snakker = true;
        m.AngreHoldes = () => snakker;
        m.Fullfor("a");
        Klokke.Frem(20);
        Assert.NotNull(m.Angre);
        snakker = false;
        Klokke.Frem(1.1);
        Assert.Null(m.Angre);

        snakker = true;
        m.Handle.LeggTil("Melk");
        m.Handle.KryssAv(m.Handle.Varer[0].Id);
        Klokke.Frem(30);
        Assert.True(m.AngreSiste());
        Assert.Single(m.Handle.Varer);
        Assert.False(m.AngreSiste());
    }

    [Fact]
    public void HjemmetingLeggesSammenIMoete()
    {
        Db.Config("hjemme-mal", """{"standard":3}""");
        for (int i = 0; i < 7; i++) Oppgave("tody-" + i, "\"m\":10", "Vask " + i + " (Tody)");
        Db.Svar["rest/v1/rpc/gjoreliste_uke"] = _ => """[{"tittel":"Møte","start_tekst":"2026-12-28T10:30:00+01:00","slutt_tekst":"2026-12-28T11:30:00+01:00","kalender":"Jobb"}]""";
        Motor m = Lastet();
        Hjemmedel d = m.Hjemmedel();
        Assert.Equal(3, d.Rader.Count);
        Assert.Null(d.Sammenlagt);
        Assert.Equal("Vis 3 andre", d.Andre);

        m.TikkAsync();
        Assert.True(m.BorteNa);
        d = m.Hjemmedel();
        Assert.Empty(d.Rader);
        Assert.Equal("Vis 3 hjemmeting – du er borte nå", d.Sammenlagt);
        Assert.Null(d.Andre);

        m.VisHjemmeLikevel();
        Assert.Equal(3, m.Hjemmedel().Rader.Count);

        // Neste møte legger dem sammen igjen
        Klokke.Frem(1900);
        m.TikkAsync();
        Assert.Null(m.Hjemmedel().Sammenlagt);
        Klokke.Sett("2026-12-28T10:00:00Z");
        m.TikkAsync();
        Assert.NotNull(m.Hjemmedel().Sammenlagt);
    }
}
