namespace Almanakk.Core.Tests;

public class SkjemaTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private static void Kjor(Func<Rigg, Task> test) => Enkelttraad.Kjor(async () => { var r = new Rigg(); await r.HentAsync(); await test(r); });
    private static Skjema Nytt(Rigg r, Utkast u) => new(r.Lager, new(r.Mappe, () => r.Naa), u, null, () => r.Naa, r.Vent.Vent);

    [Fact]
    public void Deltakere_faar_aldri_beskjed_uten_valg() => Kjor(async r =>
    {
        var s = Nytt(r, Rigg.Ny("Møte"));
        await s.StartAsync();
        s.NyDeltaker = "ola@example.com";
        var valg = Assert.IsType<Lagresteg.VelgSending>(s.Lagre());
        Assert.Equal(["Lagre og send invitasjon", "Lagre uten å sende"], valg.Valg.Select(v => v.Tekst));
        Assert.Empty(r.Google.Kall);
        Assert.IsType<Lagresteg.Lagret>(s.Lagre(send: false));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.False(r.Google.Kall.Single().Send);
        // Uten gjester kan ingenting sendes, uansett hva skjermen sier
        s = Nytt(r, Rigg.Ny("Alene"));
        await s.StartAsync();
        s.Lagre(send: true);
        await r.Lager.BakgrunnFerdigAsync();
        Assert.False(r.Google.Kall[^1].Send);
    });

    [Fact]
    public void Ugyldig_adresse_stopper_lagringen() => Kjor(async r =>
    {
        var s = Nytt(r, Rigg.Ny("Møte"));
        await s.StartAsync();
        s.NyDeltaker = "ola@";
        Assert.IsType<Lagresteg.Stoppet>(s.Lagre());
        Assert.NotNull(s.Deltakerfeil);
        Assert.Empty(r.Google.Kall);
    });

    [Fact]
    public void Serie_spoer_om_omfang_og_ny_regel_kan_ikke_gjelde_bare_en() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "s1", "Yoga", P(1, 5, 9), P(1, 5, 10), "RRULE:FREQ=DAILY;COUNT=5");
        await r.HentAsync();
        var s = Nytt(r, Utkast.Rediger(r.Paa(1, 7).Single()));
        Assert.False(s.KanLagre);   // regelen er ikke hentet ennå
        await s.StartAsync();
        s.SettSted("Sal 2");
        Assert.Equal(3, Assert.IsType<Lagresteg.VelgOmfang>(s.Lagre()).Valg.Count);
        s.EndreRegel(x => x with { Antall = 8 });
        Assert.Equal(["Endre denne og alle senere", "Endre hele serien"], Assert.IsType<Lagresteg.VelgOmfang>(s.Lagre(Omfang.DenneBare)).Valg.Select(v => v.Tekst));
        Assert.IsType<Lagresteg.Lagret>(s.Lagre(Omfang.Alle));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(8, r.Lager.AlleHendelser.Count(h => h.Tittel == "Yoga" && h.Sted == "Sal 2"));
    });

    [Fact]
    public void Tidene_folger_hverandre() => Kjor(async r =>
    {
        var s = Nytt(r, Utkast.Paa(P(1, 6)));
        await s.StartAsync();
        s.SettTittel("Tannlege fredag kl 13");
        Assert.Equal("Fredag 8. januar kl. 13:00–14:00", s.Tolket);
        s.SettSlutt(P(1, 8, 14, 30));
        s.SettStart(P(1, 8, 15));
        Assert.Equal((P(1, 8, 16, 30), "1 t 30 min"), (s.U.Slutt, s.Varighet));
        s.SettSlutt(P(1, 8, 10));
        Assert.Equal(s.U.Start, s.U.Slutt);
        s.Avbryt();
        s = Nytt(r, new Utkast { Start = P(1, 8), Slutt = P(1, 9), HeleDagen = true });
        await s.StartAsync();
        s.SettStart(P(1, 11));
        s.SettHeleDagen(false);
        Assert.Equal((P(1, 11, 9), P(1, 12, 17)), (s.U.Start, s.U.Slutt));
    });

    [Fact]
    public void Kladd_overlever_lukking_men_ikke_avbryt() => Kjor(async r =>
    {
        var s = Nytt(r, Utkast.Paa(P(1, 6)));
        await s.StartAsync();
        s.SettTittel("Halvferdig");
        s.LagreKladd();
        var igjen = Nytt(r, Utkast.Paa(P(1, 7)));
        Assert.Equal((true, "Halvferdig"), (igjen.FraKladd, igjen.U.Tittel));
        Assert.False(Nytt(r, Rigg.Ny("Fra kalenderfil")).FraKladd);
        igjen.Avbryt();
        Assert.False(Nytt(r, Utkast.Paa(P(1, 6))).FraKladd);
        s = Nytt(r, Utkast.Paa(P(1, 6)));
        s.SettTittel("Gammel");
        s.LagreKladd();
        r.Naa = r.Naa.AddDays(2);
        Assert.False(Nytt(r, Utkast.Paa(P(1, 6))).FraKladd);
        await r.Lager.BakgrunnFerdigAsync();
    });

    [Fact]
    public void Slettevalg_sier_hele_handlingen()
    {
        var h = new Hendelse { KalenderNokkel = "k", HendelseId = "a", Tittel = "Møte", Start = P(1, 6), Slutt = P(1, 7) };
        Assert.False(SlettValg.TrengerValg(h));
        var arr = h with { Deltakere = [Rigg.Ola, new("kari@example.com", Arrangor: true, Meg: true)] };
        Assert.Equal(["Slett og send avlysning", "Skjul bare i min kalender"], SlettValg.Valg(arr).Select(v => v.Tekst));
        var gjest = h with { Deltakere = [Rigg.Ola with { Arrangor = true }, new("kari@example.com", Meg: true)] };
        Assert.Equal(["Slett fra kalenderen", "Skjul bare i min kalender"], SlettValg.Valg(gjest).Select(v => v.Tekst));
        Assert.Equal(3, SlettValg.Valg(h with { SerieId = "s" }).Count);
    }

    [Fact]
    public void Hurtigfelt_finner_kalenderen_og_lagrer() => Kjor(async r =>
    {
        var f = new Hurtigfelt(r.Lager, null, () => r.Naa) { Tekst = "Styremøte fredag kl 18–20 på Folkets hus /kass" };
        Assert.Equal(r.Annen.Id, f.Maal!.Id);
        var svar = await f.LagreAsync();
        Assert.Equal((P(1, 8), ""), (svar!.Value.Dag, f.Tekst));
        await r.Lager.BakgrunnFerdigAsync();
        Assert.Equal(("Styremøte", "Folkets hus"), r.Paa(1, 8).Single() is var h ? (h.Tittel, h.Sted) : default);
    });

    [Fact]
    public void Dupliser_til_flere_dager_uten_deltakere() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "a1", "Møte", P(3, 26, 22), P(3, 27, 6), mer: u => u.Deltakere = [Rigg.Ola]);
        r.Naa = P(3, 20);
        await r.HentAsync();
        var d = new Dupliser(r.Lager, r.Finn("Møte"));
        d.Veksle(P(3, 27));
        d.Veksle(P(4, 2));
        Assert.Equal("Legg til 2", d.Knapp);
        d.Lagre();
        await r.Lager.BakgrunnFerdigAsync();
        var natt = r.Lager.AlleHendelser.Single(h => h.Start == P(3, 27, 22));
        Assert.Equal((P(3, 28, 6), 0), (natt.Slutt, natt.Deltakere.Count));   // natta til sommertid
        Assert.All(r.Google.Kall, k => Assert.False(k.Send));
        d.MedDeltakere = true;
        d.Lagre();
        await r.Lager.BakgrunnFerdigAsync();
        Assert.True(r.Google.Kall[^1].Send);
    });

    [Fact]
    public void Kalenderfil_inn_og_ut()
    {
        var h = new Hendelse { KalenderNokkel = "k", HendelseId = "a", Tittel = "Møte; med, æøå " + new string('x', 90), Sted = "Oslo", Notat = "En\nto", Start = P(1, 6, 9), Slutt = P(1, 6, 10), Deltakere = [Rigg.Ola] };
        string fil = Kalenderfil.Lag(h, Oppsett.Naa);
        Assert.DoesNotContain("ola@", fil);
        Assert.All(fil.Split("\r\n"), l => Assert.True(System.Text.Encoding.UTF8.GetByteCount(l) <= 75));
        var u = Kalenderfil.Tolk(fil).Utkast!;
        Assert.Equal((h.Tittel, "Oslo", "En\nto", h.Start, h.Slutt), (u.Tittel, u.Sted, u.Notat, u.Start, u.Slutt));
        u = Kalenderfil.Tolk("BEGIN:VEVENT\nDTSTART;VALUE=DATE:20270106\nDTEND;VALUE=DATE:20270108\nX-UKJENT:1\nBEGIN:VALARM\nSUMMARY:nei\nEND:VALARM\nSUMMARY:Tur\nEND:VEVENT").Utkast!;
        Assert.Equal(("Tur", true, P(1, 6), P(1, 7)), (u.Tittel, u.HeleDagen, u.Start, u.Slutt));
        u = Kalenderfil.Tolk("BEGIN:VEVENT\nDTSTART;TZID=\"W. Europe Standard Time\":20270706T090000\nDURATION:PT1H30M\nEND:VEVENT").Utkast!;
        Assert.Equal((P(7, 6, 9), P(7, 6, 10, 30)), (u.Start, u.Slutt));
        Assert.Equal(Kalenderfil.ErInvitasjon, Kalenderfil.Tolk("METHOD:REQUEST\nBEGIN:VEVENT\nDTSTART:20270106T090000Z\nEND:VEVENT").Feil);
        Assert.Equal(Kalenderfil.Fantikke, Kalenderfil.Tolk("tull").Feil);
        Assert.Equal("a b.ics", Kalenderfil.Filnavn(h with { Tittel = "a/b." }));
    }

    [Fact]
    public void Varsler_naar_de_skal_vises()
    {
        Hendelse H(string id, DateTimeOffset s, int? varsel = null, bool heldag = false) => new() { KalenderNokkel = "k", HendelseId = id, Tittel = id, Start = s, Slutt = heldag ? Tid.LeggTilDager(s, 1) : s.AddHours(1), Varsel = varsel, HeleDagen = heldag };
        var inn = new Innstillinger { Varsler = true, VarselMinutter = 15 };
        var v = Varselplan.Lag([H("standard", P(1, 6, 12)), H("eget", P(1, 6, 12), 60), H("ingen", P(1, 6, 12), -1), H("heldag", P(1, 7), null, true), H("dagen før", P(1, 7), 600, true), H("om en måned", P(2, 6, 12))], inn, Oppsett.Naa);
        Assert.Equal([("eget", P(1, 6, 11)), ("standard", P(1, 6, 11, 45)), ("dagen før", P(1, 6, 14)), ("heldag", P(1, 7, 9))], v.Select(x => (x.Tittel, x.Naar)).OrderBy(x => x.Tittel == "eget" ? 0 : x.Tittel == "standard" ? 1 : x.Tittel == "dagen før" ? 2 : 3));
        Assert.Equal(v.Select(x => x.Naar).Order(), v.Select(x => x.Naar));
        Assert.Equal("I morgen", v.Single(x => x.Tittel == "dagen før").Tekst);
        Assert.Empty(Varselplan.Lag([H("a", P(1, 6, 12))], new() { Varsler = false }, Oppsett.Naa));
        var u = v[0].Utsatt(Oppsett.Naa);
        Assert.Equal((Oppsett.Naa.AddMinutes(10), "utsatt-" + v[0].Id), (u.Naar, u.Utsatt(Oppsett.Naa).Id));
        Assert.Equal(P(1, 6, 11, 5), Reisetid.Varsel(H("m", P(1, 6, 12)) with { Sted = "Oslo" }, 50, Oppsett.Naa).Naar);
    }

    [Fact]
    public void Utskrift_av_maaneden() => Kjor(async r =>
    {
        r.Google.Legg(r.Privat, "n", "Natt", P(1, 6, 22), P(1, 7, 6));
        await r.HentAsync();
        var u = Utskrift.Lag(new(r.Inn, () => r.Naa) { Visning = Visning.Maaned }, r.Lager);
        Assert.Equal((5, true), (u.Uker.Count, u.Liggende));
        Assert.Equal(["fra 22:00", "til 06:00"], u.Uker[1].SelectMany(d => d.Linjer).Select(l => l.Tid));
        Assert.False(u.Uker[0][0].IPerioden);
    });

    [Fact]
    public void Odelagte_filer_stopper_ikke_appen() => Enkelttraad.Kjor(async () =>
    {
        var r = new Rigg();
        r.Google.Legg(r.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await r.HentAsync();
        r.Lager.LagreIBakgrunnen(Rigg.Ny("Ny"), r.Privat, Omfang.Alle, false);
        await r.Lager.BakgrunnFerdigAsync();
        r.Lager.LagreNaa();
        foreach (string f in Directory.EnumerateFiles(r.Mappe, "*", SearchOption.AllDirectories)) File.WriteAllText(f, "{\"halv");
        var ny = new Rigg(r.Mappe);
        ny.Google.Legg(ny.Privat, "a1", "Frokost", P(1, 6, 8), P(1, 6, 9));
        await ny.HentAsync();
        Assert.Single(ny.Paa(1, 6));
    });
}
