using System.Text.Json.Nodes;
using Felles.Core;
using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class KoTests : Motortest
{
    private static bool Skriving(Kall k) => k.Metode != "GET";

    [Fact]
    public void UtenNettLiggerKoenOgSendesEtterOmstart()
    {
        Oppgave("a");
        Motor m = Lastet();
        Klokke.Frem(1);
        Db.Feil = _ => FalskSupabase.UtenNett;
        m.Fullfor("a");
        string id = m.NyOppgave("Kjøpe lyspærer")!;
        Assert.True(m.HarVentende);
        Assert.Equal("2 endringer", m.VentendeTekst);

        // Appen lukkes før hurtigbufferen er skrevet
        Motor ny = Ny();
        Assert.True(ny.Finn("a")!.Gjort);
        Assert.Equal("Kjøpe lyspærer", ny.Finn(id)!.Tittel);

        Db.Feil = null;
        Assert.True(ny.LastAsync().IsCompletedSuccessfully);
        Assert.False(ny.HarVentende);
        Assert.True((bool)Db.Rad("tasks", "a")!["done"]!);
        Assert.NotNull(Db.Rad("tasks", id));
        Assert.Null(ny.Feil);
    }

    [Fact]
    public void SvaretKomAldriTilbake_IngenDublett()
    {
        Motor m = Lastet();
        bool mistet = false;
        Db.Underveis = k =>
        {
            if (k.Metode != "POST" || mistet) return Task.CompletedTask;
            mistet = true;
            throw FalskSupabase.UtenNett; // lagret, men svaret forsvant
        };
        string id = m.NyOppgave("Ringe rørlegger")!;
        Assert.True(m.HarVentende);
        Db.Underveis = null;
        Assert.True(m.LastAsync().IsCompletedSuccessfully);
        Assert.False(m.HarVentende);
        Assert.Single(Db.Tabell("tasks"), r => (string?)r["id"] == id);
        Assert.Single(m.Oppgaver);
    }

    [Fact]
    public void LagetOgSlettetUtenNettSendesAldri()
    {
        Motor m = Lastet();
        Db.ErInnlogget = false;
        m.NyOppgave("Feil");
        m.AngreSiste();
        Assert.Empty(m.Koen);
        Assert.Empty(m.Oppgaver);
    }

    [Fact]
    public void SlettingSendesNaarInnsettingenKanHaNaaddFram()
    {
        Motor m = Lastet();
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        string id = m.NyOppgave("Feil")!;
        m.AngreSiste();
        Assert.Equal(new[] { OpArt.SettInn, OpArt.Slett }, m.Koen.Select(o => o.Art));
        Db.Feil = null;
        m.LastAsync();
        Assert.Null(Db.Rad("tasks", id));
    }

    [Fact]
    public void EndringerISammeRadSlaasSammen()
    {
        Oppgave("a");
        Motor m = Lastet();
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        m.SettKl("a", "18:00");
        m.EndreTekst("a", "Ny tekst", "");
        VentendeOp op = Assert.Single(m.Koen);
        Assert.Equal("18:00", (string?)op.Felter["kl"]);
        Assert.Equal("Ny tekst", (string?)op.Felter["t"]);
    }

    [Fact]
    public void AvvistEndringLaserIkkeKoen()
    {
        Oppgave("a");
        Oppgave("b");
        Motor m = Lastet();
        Db.Feil = k => k.Metode == "PATCH" && k.Sti.Contains("eq.a") ? FalskSupabase.Kode(400) : null;
        m.Fullfor("a");
        Assert.NotNull(m.Feil);
        Assert.Contains("ble ikke lagret", m.Feil!.Tekst);
        m.Fullfor("b");
        Assert.Empty(m.Koen);
        Assert.True((bool)Db.Rad("tasks", "b")!["done"]!);
        // Neste henting viser det som er sant
        m.LastAsync();
        Assert.False(m.Finn("a")!.Gjort);
        Assert.NotNull(m.Feil); // står til den lukkes
    }

    [Theory]
    [InlineData(500)]
    [InlineData(503)]
    [InlineData(429)]
    [InlineData(401)]
    public void MidlertidigFeilBeholderKoen(int kode)
    {
        Oppgave("a");
        Motor m = Lastet();
        Db.Feil = k => Skriving(k) ? FalskSupabase.Kode(kode) : null;
        m.Fullfor("a");
        Assert.Single(m.Koen);
        Db.Feil = null;
        m.LastAsync();
        Assert.Empty(m.Koen);
    }

    [Fact]
    public void BareEndredeFeltSendes()
    {
        Oppgave("a", "\"w\":\"Notat\",\"ukjent\":{\"x\":1}");
        Motor m = Lastet();
        m.Fullfor("a");
        JsonObject felt = (JsonObject)Db.Skrevet("tasks").Single().Data!;
        Assert.Equal(new[] { "done", "done_at", "updated_at" }, felt.Select(f => f.Key).OrderBy(k => k));
        Assert.Equal("2026-12-28T10:00:00Z", (string?)felt["done_at"]);
    }

    [Fact]
    public async Task EndringMensListaHentesOverskrivesIkke()
    {
        Oppgave("a");
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Underveis = k => k.Metode == "GET" && k.Tabell == "waiting" ? stopp.Task : Task.CompletedTask;
        Task last = m.LastAsync();
        m.Fullfor("a"); // sendt etter at oppgavene ble lest
        Assert.Empty(m.Koen);
        stopp.SetResult();
        await last;
        Assert.True(m.Finn("a")!.Gjort);
    }

    [Fact]
    public void EndringFraAnnenEnhetHentes()
    {
        Oppgave("a");
        Oppgave("b");
        Motor m = Lastet();
        Db.Rad("tasks", "a")!["t"] = "Endret på telefonen";
        Db.Rad("tasks", "a")!["updated_at"] = "v2";
        Db.Tabell("tasks").RemoveAll(r => (string?)r["id"] == "b");
        Db.Kall.Clear();
        m.MeldEndring("tasks");
        m.MeldEndring("tasks");
        Assert.Empty(Db.Kall);
        Klokke.Frem(1.1);
        Assert.Equal("Endret på telefonen", m.Finn("a")!.Tittel);
        Assert.Null(m.Finn("b"));
        Assert.Equal(2, Db.Kall.Count(k => k.Tabell == "tasks")); // stemplene, og raden som er endret
    }

    [Fact]
    public void SkadetKoMisterBareDetSkadde()
    {
        Disk.Skriv("ko.json", """{"ko":[{"art":"tull"},{"id":"1","art":"oppdater","tabell":"tasks","radId":"a","felter":{"done":true},"stempel":true}]}""");
        Oppgave("a");
        Motor m = Lastet();
        Assert.True((bool)Db.Rad("tasks", "a")!["done"]!);
        Assert.Contains(Feil, f => f.StartsWith("Køen på disken"));
        Assert.True(m.Finn("a")!.Gjort);
    }

    [Fact]
    public void DiskenTaalerSoppel()
    {
        foreach (string fil in new[] { "ko.json", "cache.json", "lokalt.json", "handle.json" }) Disk.Skriv(fil, "{ikke json");
        Oppgave("a");
        Assert.Single(Lastet().Oppgaver);
    }

    [Fact]
    public void SammeKontoBeholderKoen_AnnenKontoTommerAlt()
    {
        Oppgave("a");
        Motor m = Lastet();
        m.LoggInnAsync("en@example.com", "x");
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        m.Fullfor("a");
        m.LoggInnAsync("en@example.com", "x");
        Assert.Single(m.Koen);
        Db.Tabeller.Clear();
        m.LoggInnAsync("to@example.com", "x");
        Assert.Empty(m.Koen);
        Assert.Empty(m.Oppgaver);
    }

    [Fact]
    public async Task KoenLiggerTilKodenErGodtatt()
    {
        Oppgave("a");
        Motor m = Lastet();
        await m.LoggInnAsync("test@example.com", "x");
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        m.Fullfor("a");
        Db.Feil = null;
        (Db.ErInnlogget, Db.Konto, Db.KodeApp) = (false, null, true);
        int kall = Db.Kall.Count;
        Assert.Null(await m.LoggInnAsync("test@example.com", "x"));
        Assert.True(m.VenterPaaKode);
        Assert.False(m.Innlogget);
        await Assert.ThrowsAsync<SupabaseFeil>(() => m.BekreftKodeAsync("999999"));
        Assert.Single(m.Koen);
        Assert.Equal(kall, Db.Kall.Count);
        await m.BekreftKodeAsync("123456");
        Assert.True(m.Innlogget);
        Assert.Empty(m.Koen);
        Assert.Single(m.Oppgaver);
    }

    [Fact]
    public async Task FeilPassordOgUtlogging()
    {
        Oppgave("a");
        Motor m = Lastet();
        Assert.Equal("Feil e-post eller passord.", await m.LoggInnAsync("a@example.com", "feil"));
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        m.Fullfor("a");
        Assert.False(await m.LoggUtAsync());
        Assert.True(m.Innlogget);
        Assert.True(await m.LoggUtAsync(forkast: true));
        Assert.Empty(m.Oppgaver);
        Assert.Empty(Ny().Oppgaver);
    }

    [Fact]
    public async Task SvarEtterUtloggingKommerIkkeTilbake()
    {
        Oppgave("a");
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Underveis = k => k.Tabell == "waiting" ? stopp.Task : Task.CompletedTask;
        Task last = m.LastAsync();
        await m.LoggUtAsync();
        stopp.SetResult();
        await last;
        Assert.Empty(m.Oppgaver);
    }

    [Fact]
    public void HentingUtenNettViserGammelListe()
    {
        Oppgave("a");
        Motor m = Lastet();
        Db.Feil = _ => FalskSupabase.UtenNett;
        Task t = m.LastAsync();
        Klokke.Frem(1.5);
        Klokke.Frem(4);
        Assert.True(t.IsCompletedSuccessfully);
        Assert.Contains("Uten nett", m.Feil!.Tekst);
        Assert.Single(m.Oppgaver);
        Db.Feil = null;
        m.ProvIgjenAsync();
        Assert.Null(m.Feil);
    }

    [Fact]
    public void SorteringAvIder()
    {
        Motor m = Lastet();
        string a = m.NyOppgave("En")!, b = m.NyOppgave("To")!;
        Assert.NotEqual(a, b); // samme millisekund
        Assert.Equal("i" + Motor.Base36(Klokke.Naa.ToUnixTimeMilliseconds()), a);
    }

    [Fact]
    public void ListaLagresEtterHenting()
    {
        Oppgave("a");
        Lastet();
        Klokke.Frem(1);
        Db.ErInnlogget = false;
        Assert.Single(Ny().Oppgaver);
    }

    /// <summary>En kø som skjermtråden i appen: det som legges inn, kjøres når den tømmes.</summary>
    private sealed class Skjermtraad : SynchronizationContext
    {
        private readonly Queue<Action> _ko = new();
        public override void Post(SendOrPostCallback d, object? state) => _ko.Enqueue(() => d(state));
        public void Tom() { while (_ko.TryDequeue(out Action? a)) a(); }
    }

    [Fact]
    public void PaaSkjermtraadenKommerEndretSamlet()
    {
        var traad = new Skjermtraad();
        SynchronizationContext.SetSynchronizationContext(traad);
        try
        {
            Oppgave("a");
            var stopp = new TaskCompletionSource();
            Db.Underveis = _ => stopp.Task;
            var m = new Motor(Db, new Motoroppsett { Disk = Disk, Klokke = Klokke, Vent = Klokke.Vent, Tilfeldig = () => 0.99 });
            int endret = 0;
            m.Endret += () => endret++;
            Task last = m.LastAsync();
            stopp.SetResult();
            traad.Tom();
            Assert.True(last.IsCompletedSuccessfully);
            endret = 0;
            m.Fullfor("a");
            m.NyOppgave("To");
            Assert.True(m.Finn("a")!.Gjort); // synes straks
            Assert.Equal(0, endret);
            traad.Tom();
            Assert.InRange(endret, 1, 3);
            Assert.False(m.HarVentende);
        }
        finally { SynchronizationContext.SetSynchronizationContext(null); }
    }

    [Fact]
    public void Side1000HentesIDeler()
    {
        for (int i = 0; i < 1203; i++) Oppgave("n" + i.ToString("0000"));
        Assert.Equal(1203, Lastet().Oppgaver.Count);
    }

    // ---- Midlertidige feil ----

    private static SupabaseFeil Fornyelse(int? kode) => new("Innloggingen kunne ikke fornyes.", kode, utenNett: false) { IkkeSendt = true };

    /// <summary>Feil fra selve kallet, og fra fornyelsen av innloggingen før kallet ble sendt.</summary>
    [Theory]
    [InlineData(429, false)]
    [InlineData(500, false)]
    [InlineData(502, false)]
    [InlineData(503, false)]
    [InlineData(504, false)]
    [InlineData(429, true)]
    [InlineData(500, true)]
    [InlineData(502, true)]
    [InlineData(503, true)]
    [InlineData(504, true)]
    [InlineData(200, true)] // et svar som ikke kunne leses
    [InlineData(403, true)] // en brannmur foran serveren
    public void MidlertidigFeilSletterAldriNoe(int kode, bool fornyelse)
    {
        Oppgave("a");
        Motor m = Lastet();
        Db.Feil = k => Skriving(k) ? fornyelse ? Fornyelse(kode) : FalskSupabase.Kode(kode) : null;
        m.Fullfor("a");
        string id = m.NyOppgave("Ringe legen")!;
        m.Handle.LeggTil("Melk");
        for (int i = 0; i < 5; i++) { Klokke.Frem(60); m.TikkAsync(); }
        Assert.Contains(m.Koen, o => o.RadId == "a");
        Assert.Contains(m.Koen, o => o.RadId == id);
        Assert.Single(m.Handle.Koen);
        Assert.Null(m.Feil);
        Assert.Null(m.Handle.Feil);
        Assert.Equal("", m.Valg.NyKladd);

        // Også etter omstart, og alt kommer fram når serveren er tilbake
        Db.Feil = null;
        Motor ny = Ny();
        ny.LastAsync();
        Assert.False(ny.HarVentende);
        Assert.True((bool)Db.Rad("tasks", "a")!["done"]!);
        Assert.NotNull(Db.Rad("tasks", id));
        Assert.Single(Db.Tabell("hjem_liste"));
    }

    // ---- Avvist ny oppgave ----

    [Fact]
    public void AvvistNyOppgaveLiggerIKladdenOgVisesIBanneret()
    {
        Motor m = Lastet();
        string? tilbake = null;
        m.KladdLagtTilbake += t => tilbake = t;
        Db.Feil = k => k.Metode == "POST" && k.Tabell == "tasks" ? FalskSupabase.Kode(400) : null;
        m.NyOppgave("Ringe legen");
        Assert.Contains("«Ringe legen»", m.Feil!.Tekst);
        Assert.Contains("ble ikke lagret", m.Feil.Tekst);
        Assert.Equal("Ringe legen", m.Valg.NyKladd);
        Assert.Equal("Ringe legen", tilbake);
        Assert.Empty(m.Oppgaver);
        Assert.Empty(m.Koen);

        // En til: ingen av dem går tapt, og en delt lenke følger med
        m.NyDelt("Les saken", "https://www.example.com/sak", null);
        Assert.Equal("Ringe legen · Les saken · https://www.example.com/sak", m.Valg.NyKladd);
        Assert.Equal("Ringe legen · Les saken · https://www.example.com/sak", Ny().Valg.NyKladd);
    }

    [Fact]
    public async Task AvvistNyOppgaveTarMedSegDetSomVentetPaaDen()
    {
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Feil = k => k.Tabell == "tasks" && k.Metode == "POST" ? FalskSupabase.Kode(400) : null;
        Db.Underveis = k => k.Tabell == "chore_log" ? stopp.Task : Task.CompletedTask;
        Task last = m.LastAsync();
        m.NyGjort("Betalt strømmen");
        stopp.SetResult();
        await last;
        Assert.Equal("Betalt strømmen", m.Valg.NyKladd);
        Assert.DoesNotContain(m.Koen, o => o.Tabell == "tasks");
        Assert.Empty(Db.Tabell("tasks"));
    }

    // ---- Avslutning mens noe sendes ----

    [Fact]
    public async Task AvslutningVenterPaaSendingen_OgKoenLiggerPaaDiskenImens()
    {
        Oppgave("a");
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Underveis = k => k.Metode == "PATCH" ? stopp.Task : Task.CompletedTask;
        m.Fullfor("a");
        Task ferdig = m.GjorFerdigAsync();
        Assert.False(ferdig.IsCompleted);
        Assert.True(m.HarVentende);
        // Strømmen går før svaret kom: endringen ligger på disken og sendes ved neste oppstart
        m.SkrivNaa();
        Motor ny = Ny();
        Assert.Single(ny.Koen, o => o.RadId == "a");
        Assert.True(ny.Finn("a")!.Gjort);
        stopp.SetResult();
        await ferdig;
        Assert.False(m.HarVentende);
    }

    [Fact]
    public async Task AvslutningVenterPaaVarerOgSlettingIBoblen()
    {
        Motor m = Lastet();
        m.Handle.LeggTil("Melk");
        m.Handle.LeggTil("Egg");
        m.Handle.Slett(m.Handle.Varer[0].Id);
        await m.GjorFerdigAsync();
        Assert.Single(Db.Tabell("hjem_liste"));
        Assert.False(m.HarVentende);
    }

    // ---- Et gammelt svar ----

    [Fact]
    public async Task GammeltSvarOverskriverIkkeEnEndringSomVentetLengeIKoen()
    {
        Db.Config("gjoreliste-innstillinger", "{}");
        Oppgave("a");
        Motor m = Lastet();
        bool foer = m.Innstillinger.Samlet;
        Db.Feil = k => Skriving(k) ? FalskSupabase.UtenNett : null;
        m.EndreInnstillinger(i => i.Samlet = !foer);
        m.Fullfor("a");
        Klokke.Frem(60);
        // Hentingen har lest de gamle radene, men svaret er ikke framme
        var stopp = new TaskCompletionSource();
        Db.Underveis = k => k.Metode == "GET" && k.Tabell is "config" or "tasks" ? stopp.Task : Task.CompletedTask;
        Task last = m.LastAsync();
        Db.Feil = null;
        _ = m.TikkAsync();
        Assert.Empty(m.Koen);
        stopp.SetResult();
        await last;
        Assert.Equal(!foer, m.Innstillinger.Samlet);
        Assert.True(m.Finn("a")!.Gjort);
    }

    [Fact]
    public async Task GammeltSvarOverskriverIkkeHandlelista()
    {
        Motor m = Lastet();
        var stopp = new TaskCompletionSource();
        Db.Underveis = k => k.Metode == "GET" && k.Tabell == "hjem_liste" ? stopp.Task : Task.CompletedTask;
        Task last = m.Handle.LastAsync();
        m.Handle.LeggTil("Melk");
        stopp.SetResult();
        await last;
        Assert.Equal("Melk", Assert.Single(m.Handle.Varer).Navn);
    }

    // ---- Appen står åpen over midnatt ----

    [Fact]
    public void NyDagHentesOgPlanenSporresEtterTilDenErKommet()
    {
        Db.Config("dagsmal-plan", """{"dag":"2026-12-28","ned":0,"min":6,"maks":20}""");
        Oppgave("a");
        Motor m = Lastet();
        Assert.NotNull(m.DagsmalIDag);
        int Hentet() => Db.Kall.Count(k => k.Tabell == "config" && k.Metode == "GET");
        int foer = Hentet();
        m.TikkAsync();
        Assert.Equal(foer, Hentet());

        // 00:05: datoen har skiftet, men serveren har ikke laget planen
        Klokke.Sett("2026-12-28T23:05:00Z");
        Oppgave("b");
        m.TikkAsync();
        Assert.Equal(foer + 1, Hentet());
        Assert.NotNull(m.Finn("b"));
        Assert.Null(m.DagsmalIDag);
        Klokke.Frem(60);
        m.TikkAsync();
        Assert.Equal(foer + 1, Hentet());

        Db.Tabell("config").Clear();
        Db.Config("dagsmal-plan", """{"dag":"2026-12-29","ned":0,"min":6,"maks":20}""");
        Klokke.Frem(120);
        m.TikkAsync();
        Assert.Equal(6, m.DagsmalIDag);
        int etter = Hentet();
        Klokke.Frem(3600);
        m.TikkAsync();
        Assert.Equal(etter, Hentet());
    }

    [Fact]
    public void NyDagUtenNettHentesNaarNettetErTilbake()
    {
        Oppgave("a");
        Motor m = Lastet();
        Klokke.Sett("2026-12-28T23:05:00Z");
        Db.Feil = _ => FalskSupabase.UtenNett;
        m.TikkAsync();
        Klokke.Frem(200);
        Db.Feil = null;
        Oppgave("b");
        m.TikkAsync();
        Assert.NotNull(m.Finn("b"));
        Assert.Null(m.Feil);
    }
}
