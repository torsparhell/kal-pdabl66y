using System.Text.Json.Nodes;
using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class SiTests : Motortest
{
    private void Runde(string valg, string status = "klar", string id = "r1") => Db.Legg("gjoreliste_si",
        "{\"id\":\"" + id + "\",\"task_id\":\"a\",\"tekst\":\"Ferdig snart\",\"status\":\"" + status + "\",\"laget\":\"2026-12-28T09:00:00+00:00\",\"lukket\":false,\"valg\":[" + valg + "]}");

    private const string Alle = """
        {"type":"omskriv","tittel":"Skriv om","t":"Ny tittel","w":"Nytt notat"},
        {"type":"legg_bort","tittel":"Legg bort","til":"2027-01-04","grunn":"Venter på Kari"},
        {"type":"gjort","tittel":"Gjort"},
        {"type":"ny_oppgave","tittel":"Lag ny","t":"Ringe Kari"}
        """;

    private JsonObject R => Db.Rad("gjoreliste_si", "r1")!;

    [Fact]
    public async Task SendVentOgFaaSvar()
    {
        Oppgave("a");
        Motor m = Lastet();
        var klare = new List<string>();
        m.SiKlar += klare.Add;
        Db.Svar["functions/v1/gjoreliste-si"] = d => { Runde("", "jobber"); return """{"id":"r1"}"""; };
        Assert.True(await m.SiSendAsync("a", " Vet ikke helt "));
        Assert.True(m.Si("a")!.Jobber);
        R["status"] = "klar";
        R["valg"] = JsonNode.Parse("[" + Alle + "]");
        Klokke.Frem(3);
        Assert.False(m.Si("a")!.Jobber);
        Assert.Equal(4, m.Si("a")!.Valg.Count);
        Assert.Equal("a", Assert.Single(klare));
        int kall = Db.Kall.Count;
        Klokke.Frem(30);
        Assert.Equal(kall, Db.Kall.Count); // spør ikke mer
    }

    [Fact]
    public async Task UtenNettBeholdesTeksten()
    {
        Oppgave("a");
        Motor m = Lastet();
        Db.Feil = _ => FalskSupabase.UtenNett;
        Assert.False(await m.SiSendAsync("a", "Hei"));
        Assert.Null(m.Si("a"));
        Assert.Equal("Hei", m.Valg.SiKladd("a"));
        Assert.NotNull(m.SiFeil("a"));
    }

    [Fact]
    public void LeggBortVenterTilFerdig()
    {
        Oppgave("a");
        Runde(Alle);
        Motor m = Lastet();
        m.SiVelg("r1", 1);
        Assert.Null(m.Finn("a")!.BortTil);
        Assert.Equal(new[] { 0, 1, 3 }, m.Si("a")!.Valg.Select(v => v.Nr)); // «gjort» er borte
        m.SiFerdig("r1");
        Assert.Null(m.Si("a"));
        Assert.Equal("2027-01-04", (string?)Db.Rad("tasks", "a")!["snooze"]);
        Assert.Equal("Venter på Kari", (string?)Db.Rad("tasks", "a")!["snooze_grunn"]);
        Assert.True((bool)R["lukket"]!);
        Historikkrad h = Assert.Single(m.Historikk());
        Assert.Equal("Oppgave a: lagt bort til 4. januar", h.Tekst);

        m.AngreHistorikk(h);
        Assert.Null(m.Finn("a")!.BortTil);
        Assert.Null(m.Finn("a")!.BortGrunn);
        Assert.Empty(Db.Tabell("wins")); // poengene for å legge bort også
        Assert.True(m.Historikk()[0].Angret);
    }

    [Fact]
    public void OmskrivMedEnGangOgAngreValget()
    {
        Oppgave("a", "\"w\":\"Gammelt\"");
        Runde(Alle);
        Motor m = Lastet();
        m.SiVelg("r1", 0);
        Assert.Equal(("Ny tittel", "Nytt notat"), (m.Finn("a")!.Tittel, m.Finn("a")!.Notat));
        Assert.True(m.Si("a")!.Valg[0].Valgt);
        m.SiAngreValg("r1", 0);
        Assert.Equal(("Oppgave a", "Gammelt"), (m.Finn("a")!.Tittel, m.Finn("a")!.Notat));
        Assert.Empty((JsonArray)R["valgte"]!);
    }

    [Fact]
    public void NyOppgaveAngresIHistorikken()
    {
        Oppgave("a");
        Runde(Alle);
        Motor m = Lastet();
        m.SiVelg("r1", 3);
        Oppgave ny = m.Oppgaver.Single(t => t.Tittel == "Ringe Kari");
        m.AngreHistorikk(m.Historikk()[0]);
        Assert.True(m.Finn(ny.Id)!.Stroket);
        Assert.True(m.Finn("a")!.Apen);
    }

    [Fact]
    public void DelOppFraClaude()
    {
        Oppgave("a");
        Runde("""{"type":"del_opp","tittel":"Del opp","steg":[{"t":"En"},{"t":"To"}]},{"type":"omskriv","tittel":"Om","t":"X"}""");
        Motor m = Lastet();
        m.SiVelg("r1", 0);
        Assert.Equal(3, m.Oppgaver.Count);
        Assert.Single(m.Si("a")!.Valg); // omskriv gir ikke mening lenger
        m.SiAngreValg("r1", 0);
        Assert.Single(m.Oppgaver);
        Assert.True(m.Finn("a")!.Apen);
    }

    [Fact]
    public void NyeForslagErstatterGamle()
    {
        Oppgave("a", "\"forslag\":[{\"id\":\"g\",\"type\":\"annet\",\"tittel\":\"Gammelt\",\"status\":\"ny\"}]");
        Runde("""{"type":"forslag","tittel":"Nye","forslag":[{"type":"ring","tittel":"Ring","tlf":"12345678"}]}""");
        Motor m = Lastet();
        m.SiVelg("r1", 0);
        Forslag f = Assert.Single(m.Handlinger(m.Finn("a")!));
        Assert.Equal("Ring", f.Tittel);
        Assert.StartsWith("si", f.Id);
        Assert.Equal("avvist", m.Finn("a")!.Forslag[0].Status);
    }

    [Fact]
    public void SveipBortAltLukker()
    {
        Oppgave("a");
        Runde(Alle);
        Motor m = Lastet();
        foreach (int i in new[] { 0, 1, 2, 3 }) m.SiSveip("r1", i);
        Assert.Null(m.Si("a"));
        Assert.True((bool)R["lukket"]!);
        Assert.True(m.Finn("a")!.Apen);
    }

    [Fact]
    public void PassertDatoOgGammelRundeRyddes()
    {
        Oppgave("a");
        Runde("""{"type":"legg_bort","tittel":"Bort","til":"2026-12-28"},{"type":"stryk","tittel":"Stryk","beskrivelse":"Fra søndag 27. desember"}""");
        Db.Legg("gjoreliste_si", """{"id":"r0","task_id":"a","tekst":"x","status":"klar","laget":"2026-12-27T09:00:00+00:00","lukket":false}""");
        Motor m = Lastet();
        SiRad r = Assert.Single(m.Si("a")!.Valg);
        Assert.Equal(("stryk", "Fra i går"), (r.Type, r.Beskrivelse));
        Assert.True((bool)Db.Rad("gjoreliste_si", "r0")!["lukket"]!);
    }

    [Fact]
    public async Task FortellMerGjoerDetSomVentet()
    {
        Oppgave("a");
        Runde(Alle);
        Motor m = Lastet();
        m.SiVelg("r1", 2);
        Db.Svar["functions/v1/gjoreliste-si"] = _ => """{"id":"r2"}""";
        Assert.True(await m.SiSendAsync("a", "En ting til", "r1"));
        Assert.True(m.Finn("a")!.Gjort);
        Assert.Equal("r2", m.Si("a")!.RundeId);
        Assert.Equal("r1", (string?)Db.Kall.Last(k => k.Sti.StartsWith("functions")).Data!["forrige"]);
    }

    [Fact]
    public async Task TekstenLiggerIKladdenTilClaudeHarSvart()
    {
        Oppgave("a");
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Svar["functions/v1/gjoreliste-si"] = _ => """{"id":"r9"}""";
        Db.Underveis = k => k.Sti.StartsWith("functions/") ? stopp.Task : Task.CompletedTask;
        m.Valg.SettSiKladd("a", "Noe halvskrevet");
        Task<bool> sending = m.SiSendAsync("a", "Vet ikke helt");
        Assert.True(m.Sender);
        Assert.Equal("Noe halvskrevet · Vet ikke helt", Ny().Valg.SiKladd("a")); // lukket før svaret kom
        Task ferdig = m.GjorFerdigAsync();
        Assert.False(ferdig.IsCompleted);
        stopp.SetResult();
        await ferdig;
        Assert.True(await sending);
        Assert.False(m.Sender);
        Assert.Equal("Noe halvskrevet", m.Valg.SiKladd("a"));
    }
}
