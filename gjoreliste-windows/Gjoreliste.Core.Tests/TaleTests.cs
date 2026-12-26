using Gjoreliste.Core;
using Xunit;

namespace Gjoreliste.Core.Tests;

public class TaleTests : Motortest
{
    private sealed class Skjerm : ITaleskjerm
    {
        public string? Valgt { get; set; }
        public List<string> Gjort { get; } = new();
        public void VelgNeste() => Gjort.Add("neste");
        public void VelgForrige() => Gjort.Add("forrige");
        public void VisListe(string liste) => Gjort.Add("vis " + liste);
        public void Sok(string tekst) => Gjort.Add("søk " + tekst);
        public void Innstillinger() => Gjort.Add("innstillinger");
        public void Avbryt() => Gjort.Add("avbryt");
        public void Si(string beskjed) => Gjort.Add("si " + beskjed);
        public Motor? Motor { get; set; }
        public bool Angre() => Motor!.AngreSiste();
    }

    private readonly Skjerm _skjerm = new();

    private Motor Si(params string[] tale)
    {
        Motor m = _skjerm.Motor = Lastet();
        var t = Tale.Lag(m, _skjerm);
        foreach (string s in tale) Assert.True(t.UtforAsync(s).IsCompletedSuccessfully);
        return m;
    }

    [Theory]
    [InlineData("Kryss av den, takk.", "gjort")]
    [InlineData("Legg bort oppgaven", "ikke nå")]
    [InlineData("legg bort en uke", "en uke")]
    [InlineData("Legg bort på ubestemt tid", "på ubestemt tid")]
    [InlineData("det stemmer ikke", "stemmer ikke")]
    [InlineData("Vis i dag", "vis idag")]
    [InlineData("Hva venter jeg på?", "vis venter")]
    [InlineData("Legg til i handlelista melk og egg", "handle")]
    [InlineData("Legg til ringe Kari", "ny oppgave")]
    [InlineData("Søk etter fakturaen", "søk")]
    [InlineData("Jeg har tømt oppvaskmaskinen", "oppvask ut")]
    [InlineData("stopp", "avbryt")]
    [InlineData("Stryk de gamle abonnementene mine", null)]
    [InlineData("Ferdig med rapporten på fredag", null)]
    public void Tolkes(string tale, string? navn) => Assert.Equal(navn, Tale.Lag(Ny(), _skjerm).Tolk(tale)?.Navn);

    [Fact]
    public void PaaDenValgte()
    {
        Oppgave("a");
        _skjerm.Valgt = "a";
        Assert.True(Si("ferdig").Finn("a")!.Gjort);
    }

    [Fact]
    public void UtenValgtSiesDetFra()
    {
        Si("ferdig");
        Assert.Equal("si Velg en oppgave først.", Assert.Single(_skjerm.Gjort));
    }

    [Fact]
    public void FritekstBlirOppgaveEllerGjort()
    {
        Motor m = Si("bestille time hos frisøren", "Jeg har betalt strømmen");
        Assert.Equal("Bestille time hos frisøren", m.Oppgaver[0].Tittel);
        Assert.Equal("Betalt strømmen", m.Oppgaver[1].Tittel);
        Assert.True(m.Oppgaver[1].Gjort);
    }

    [Fact]
    public void FlereVarer()
    {
        Motor m = Si("handle melk, egg og kaffe");
        Assert.Equal(new[] { "Melk", "Egg", "Kaffe" }, m.Handle.Varer.Select(v => v.Navn));
        Assert.Equal("Lagt på handlelista: Melk, egg og kaffe.", m.Angre!.Tekst);
        Assert.True(m.Angre.Tydelig);
        Assert.True(m.AngreSiste());
        Assert.Empty(m.Handle.Varer);
        Assert.Empty(Db.Tabell("hjem_liste"));
    }

    [Fact]
    public void AngreUtenNoeAaAngreSiesDetFra()
    {
        Si("angre");
        Assert.Equal("si Det er ikke noe å angre.", Assert.Single(_skjerm.Gjort));
    }

    [Fact]
    public void AngreTarHandlelista()
    {
        Motor m = Si("handle melk");
        Klokke.Frem(7);
        m.Handle.KryssAv(m.Handle.Varer[0].Id);
        Assert.True(Tale.Lag(m, _skjerm).UtforAsync("angre").IsCompletedSuccessfully);
        Assert.Equal("Melk", Assert.Single(m.Handle.Varer).Navn);
        Assert.Empty(_skjerm.Gjort);
    }

    [Theory]
    [InlineData("husk å kjøpe batterier", "Ny oppgave: «Kjøpe batterier».")]
    [InlineData("ny oppgave kjøp batterier", "Ny oppgave: «Kjøp batterier».")]
    [InlineData("husk kvitteringen", "Ny oppgave: «Kvitteringen».")]
    [InlineData("jeg har betalt strømmen", null)]
    public void MedEnAapenOppgaveSierBoblenHvaSomBleLaget(string tale, string? boble)
    {
        Oppgave("a");
        _skjerm.Valgt = boble == null ? null : "a";
        Motor m = Si(tale);
        Assert.Equal(boble ?? "Gjort: «Betalt strømmen».", m.Angre!.Tekst);
        Assert.True(m.Angre.Tydelig);
        Assert.False(m.Finn("a")!.Gjort);
        m.AngreSiste();
        Assert.Single(m.Oppgaver);
    }

    [Fact]
    public void KommandoPaaEnGjortOppgaveEndrerIngenting()
    {
        Oppgave("a");
        _skjerm.Valgt = "a";
        Motor m = Si("ferdig", "stryk", "ikke nå");
        Assert.False(m.Finn("a")!.Stroket);
        Assert.Equal(new[] { "si Oppgaven er alt gjort.", "si Oppgaven er alt gjort." }, _skjerm.Gjort);
    }
}
