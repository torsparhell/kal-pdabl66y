using System.Text.Json.Nodes;
using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class HandleTests : Motortest
{
    private void Vare(string id, string navn, bool ferdig = false) => Db.Legg("hjem_liste",
        "{\"id\":\"" + id + "\",\"liste\":\"handle\",\"tekst\":\"" + navn + "\",\"done\":" + (ferdig ? "true,\"done_at\":\"2026-12-27T10:00:00Z\"" : "false") + ",\"created_at\":\"2026-12-27T0" + id[^1] + ":00:00Z\"}");

    [Fact]
    public void LeggTilKryssAvOgAngre()
    {
        Vare("v1", "Melk");
        Motor m = Lastet();
        Assert.Equal("Handle 1 ting", m.Handle.Tittel);
        Assert.Equal(LagtTil.Fantes, m.Handle.LeggTil(" melk "));
        Assert.Equal(LagtTil.Tom, m.Handle.LeggTil("  "));
        Assert.Equal(LagtTil.Ny, m.Handle.LeggTil("Egg"));
        Assert.Equal("Melk og egg", m.Handle.Undertekst);
        m.Handle.KryssAv("v1");
        Assert.True((bool)Db.Rad("hjem_liste", "v1")!["done"]!);
        m.Handle.AngreSiste();
        Assert.False((bool)Db.Rad("hjem_liste", "v1")!["done"]!);
        Assert.Equal("Melk", m.Handle.Varer[0].Navn);
    }

    [Fact]
    public void SlettingSendesNaarBoblenErBorte()
    {
        Vare("v1", "Melk");
        Motor m = Lastet();
        m.Handle.Slett("v1");
        Assert.NotNull(Db.Rad("hjem_liste", "v1"));
        // Lukkes appen nå, gjelder slettingen
        Motor ny = Ny();
        Assert.Single(ny.Handle.Koen);
        Klokke.Frem(6);
        Assert.Null(Db.Rad("hjem_liste", "v1"));
    }

    [Fact]
    public void UtenNettOgIngenDublett()
    {
        Motor m = Lastet();
        Db.Underveis = k => k.Metode == "POST" && !k.Sti.Contains("rpc") ? throw FalskSupabase.UtenNett : Task.CompletedTask;
        m.Handle.LeggTil("Kaffe");
        Assert.Equal("Uten nett", m.Handle.Frakoblet);
        Assert.Equal("1 endring", m.VentendeTekst);
        Db.Underveis = null;
        Motor ny = Lastet();
        Assert.Single(Db.Tabell("hjem_liste"));
        Assert.Equal("Kaffe", Assert.Single(ny.Handle.Varer).Navn);
        Assert.Null(ny.Handle.Frakoblet);
    }

    [Fact]
    public void AvvistVareKanProvesIgjen()
    {
        Motor m = Lastet();
        Db.Feil = k => k.Metode == "POST" && k.Tabell == "hjem_liste" ? FalskSupabase.Kode(400) : null;
        m.Handle.LeggTil("Ost");
        Assert.Contains("«Ost»", m.Handle.Feil!.Melding);
        Db.Feil = null;
        m.Handle.ProvIgjenAsync();
        Assert.Null(m.Handle.Feil);
        Assert.Equal("Ost", (string?)Db.Tabell("hjem_liste").Single()["tekst"]);
    }

    [Fact]
    public void PleierAaKjope()
    {
        Vare("v1", "Melk");
        Db.Svar["rest/v1/rpc/handle_varer"] = _ => """[{"tekst":"Melk","ganger":9},{"tekst":"Brød","ganger":5},{"tekst":"Rugbrød","ganger":4},{"tekst":"Ost","ganger":2}]""";
        Motor m = Lastet();
        Assert.Equal(new[] { "Brød", "Rugbrød", "Ost" }, m.Handle.Pleier().Select(k => k.Navn));
        Assert.Equal(new[] { "Brød", "Rugbrød" }, m.Handle.Forslag("br").Select(k => k.Navn));
    }

    [Theory]
    [InlineData("Melk", "Melk")]
    [InlineData("Melk|Egg|OLW-chips|C-vitamin", "Melk, egg, OLW-chips og C-vitamin")]
    [InlineData("A1|B|C|D|E|F|G|H", "A1, b, c, d, e og 3 til")]
    public void Varetekst(string navn, string tekst) => Assert.Equal(tekst, Handleliste.Varetekst(navn.Split('|')));
}
