using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core.Tests;

public class ServerTests
{
    private static DateTimeOffset P(int m, int d, int t = 0, int min = 0) => Tid.Paa(2027, m, d, t, min);
    private static JsonObject Obj(string s) => JsonNode.Parse(s)!.AsObject();

    /// <summary>Serverens almanakk_oppsett i minnet.</summary>
    private sealed class Rad(FalskServer s)
    {
        public JsonObject? Data;
        public DateTimeOffset Oppdatert;
        public string? Svar(string metode, string sti, JsonNode? j)
        {
            if (!sti.StartsWith("rest/v1/almanakk_oppsett")) return null;
            if (metode == "POST") (Data, Oppdatert) = (j.Felt("data")!.DeepClone().AsObject(), DateTimeOffset.Parse(j.Str("oppdatert")!));
            return Data == null ? "[]" : new JsonArray(new JsonObject { ["data"] = Data.DeepClone(), ["oppdatert"] = Js.Iso(Oppdatert) }).ToJsonString();
        }
        public int Skrevet => s.Kall.Count(k => k.Metode == "POST" && k.Sti.StartsWith("rest/v1/almanakk_oppsett"));
    }

    private static (Rigg R, FalskServer S, Rad Rad, Oppsettsynk O) Synk()
    {
        var (r, s) = (new Rigg(), new FalskServer());
        var rad = new Rad(s);
        s.Svar = rad.Svar;
        return (r, s, rad, new(s, r.Inn, r.Lager, () => r.Naa, r.Vent.Vent));
    }

    private const string FraMac = """
        {"sett":[{"id":"AAAAAAAA-0000-0000-0000-000000000001","navn":"Hjemme","ikon":"house","farge":"ukjent","kalendere":["KARI@example.com|kari@example.com","borte@example.com|x"]}],
         "standardkalender":"kari@forening.example.com|kari@forening.example.com","skjulte":["borte@example.com|y"],"visVær":true,"værsted":{"name":"Lillehammer","latitude":61.1,"longitude":10.5},
         "varselMinutter":30,"varsler":true,"fremtidig":{"a":1},"skjulBursdager":"feil type"}
        """;

    [Fact]
    public void Oppsettet_fra_mac_brukes_og_ukjente_felt_overlever() => Enkelttraad.Kjor(async () =>
    {
        var (r, _, rad, o) = Synk();
        (rad.Data, rad.Oppdatert) = (Obj(FraMac), r.Naa.AddDays(-1));
        await r.HentAsync();
        await o.SynkAsync();
        var v = r.Inn.Verdi;
        Assert.Equal((r.Privat.Id, "Hjemme", "house"), (v.Sett.Single().Kalendere.Single(), v.Sett[0].Navn, v.Sett[0].Ikon));
        Assert.Equal((r.Annen.Id, 30, "Lillehammer", true, 0), (v.Standardkalender, v.VarselMinutter, v.Vaersted?.Navn, v.VisVaer, rad.Skrevet));

        r.Naa = r.Naa.AddMinutes(5);
        r.Inn.Endre(i => i.VarselMinutter = 45);
        await o.Siste;
        Assert.Equal(1, rad.Skrevet);
        Assert.Equal(45, rad.Data.Heltall("varselMinutter"));
        Assert.Equal(1, rad.Data.Felt("fremtidig").Heltall("a"));
        var sett = rad.Data.Rader("sett").Single();
        Assert.Equal(("ukjent", "kari@example.com|kari@example.com,borte@example.com|x"), (sett.Str("farge"), string.Join(",", sett.Rader("kalendere"))));
        Assert.Equal("borte@example.com|y", rad.Data.Rader("skjulte").Single()!.ToString());
        await o.SynkAsync();
        Assert.Equal(1, rad.Skrevet);   // ingenting nytt: ingen skriving
    });

    [Fact]
    public void Uten_kontoliste_roeres_ikke_oppsettet() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, rad, o) = Synk();
        rad.Data = Obj(FraMac);
        await o.SynkAsync();
        Assert.Empty(s.Kall);
        Assert.Empty(r.Inn.Verdi.Sett);
    });

    [Fact]
    public void Synkfeil_vises_uten_banner_og_sendes_neste_gang() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, rad, o) = Synk();
        await r.HentAsync();
        s.Svar = (_, _, _) => throw new SupabaseFeil("Nede", 503, false);
        r.Inn.Endre(i => i.VarselMinutter = 5);
        await o.Siste;
        Assert.Contains("503", o.Feil);
        Assert.Null(r.Lager.Meldinger.Feil);
        s.Svar = rad.Svar;
        await o.SynkAsync();
        Assert.Equal((null, 5), (o.Feil, rad.Data.Heltall("varselMinutter")));
    });

    [Fact]
    public void Avvist_vakt_ligger_i_ko_til_den_er_sendt() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, _, o) = Synk();
        s.Svar = (_, _, _) => throw FalskServer.UtenNett;
        r.Google.Legg(r.Privat, "v1", "Dag", P(1, 6, 7), P(1, 6, 15));
        await r.HentAsync();
        r.Lager.AvvisTpo(r.Finn("Dag"), new(null, null, null, false, "n", "Oppdiktet vakt", Liste<string>.Tom));
        await r.Lager.BakgrunnFerdigAsync();
        await o.Siste;
        Assert.Single(r.Lager.TpoKlare);
        s.Svar = null;
        s.Kall.Clear();
        var nytt = new Oppsettsynk(s, r.Inn, r.NyttLager(), () => r.Naa, r.Vent.Vent);
        await nytt.SendAvvisteAsync();
        await nytt.SendAvvisteAsync();
        Assert.Equal("Oppdiktet vakt", Assert.Single(s.Kall).Json.Str("p_tekst"));
    });

    [Fact]
    public async Task Kalenderloggen_sendes_bare_naar_noe_er_nytt()
    {
        var (s, naa) = (new FalskServer(), Oppsett.Naa);
        var k = new Kalender { KontoId = Rigg.A, KalenderId = "kari@example.com", Navn = "Kari" };
        string mappe = Oppsett.Mappe();
        var l = new Kalenderlogg(s, mappe, () => naa);
        Loggrad[] rader = [new("a", "confirmed", "Møte", "2027-01-06T09:00:00Z", "2027-01-06T10:00:00Z", null, null)];
        await l.SynkAsync(k, P(1, 1), P(2, 1), rader);
        await new Kalenderlogg(s, mappe, () => naa).SynkAsync(k, P(1, 1), P(2, 1), rader);
        Assert.Single(s.Kall);
        await l.SynkAsync(k, P(1, 1), P(2, 1), [rader[0] with { Status = "cancelled" }]);
        Assert.Equal(2, s.Kall.Count);
        naa = naa.AddDays(2);
        await l.SynkAsync(k, P(1, 1), P(2, 1), [rader[0] with { Status = "cancelled" }]);
        Assert.Equal(3, s.Kall.Count);
        s.Svar = (_, _, _) => throw FalskServer.UtenNett;
        await l.SynkAsync(k, P(1, 1), P(2, 1), rader);   // feiler stille
    }

    // ---- Ny info fra e-post ----

    [Fact]
    public void Ny_info_oppdaterer_bare_det_som_er_valgt() => Enkelttraad.Kjor(async () =>
    {
        var (r, s) = (new Rigg(), new FalskServer());
        r.Google.Legg(r.Privat, "a1", "Kurs", P(1, 6, 8), P(1, 6, 10), mer: u => { u.Notat = "Ta med pc"; u.Deltakere = [Rigg.Ola]; });
        await r.HentAsync();
        s.Svar = (m, _, _) => m == "GET" ? $$"""
            [{"nokkel":"n1","event_id":"a1","emne":"Nytt rom","fra":"Eva","message_id":"<x@example.com>","endringer":[
               {"felt":"tid","gammel":"08:00","ny":"09:30","nyStart":"{{Js.Iso(P(1, 20, 9, 30))}}"},{"felt":"notat","ny":"Rom 3","valgt":true},{"felt":"sted","gammel":"","ny":"Oslo","valgt":false},{"felt":"ukjent","ny":"x"}]},
             {"nokkel":"n2","event_id":"a1","endringer":[]}, {"feil":1}]
            """ : "";
        var l = new Endringsliste(s, r.Lager);
        await l.HentAsync(r.Finn("Kurs"));
        var f = Assert.Single(l.For(r.Finn("Kurs")));
        Assert.Equal(("Ny info i e-post fra Eva", "«Nytt rom» · tid, notat, sted"), (f.Overskrift, f.Undertekst));
        Assert.Equal("Oppdatert i «Kari»", await l.OppdaterAsync(r.Finn("Kurs"), f));
        var h = r.Finn("Kurs");
        Assert.Equal((P(1, 6, 9, 30), P(1, 6, 11, 30), "Ta med pc\n\nRom 3", ""), (h.Start, h.Slutt, h.Notat, h.Sted));
        Assert.False(r.Google.Kall.Single().Send);
        Assert.Equal("oppdatert", s.Kall[^1].Json.Str("status"));
    });

    // ---- Finn et tidspunkt ----

    private const string Fid = "bbbbbbbb-0000-0000-0000-000000000001", T1 = "cccccccc-0000-0000-0000-000000000001", T2 = "cccccccc-0000-0000-0000-000000000002";
    private static string Undersokelse(string status = "apen", string? hold = null) => $$$"""
        [{"id":"{{{Fid}}}","token":"tok","tittel":"Planlegging","status":"{{{status}}}","varighet_min":60,"kalender":"kari@example.com|kari@example.com","inviterte":[{"epost":"ola@example.com","navn":"Ola"}],
          "tider":[{"id":"{{{T2}}}","start":"{{{Js.Iso(P(1, 13, 10))}}}","slutt":"{{{Js.Iso(P(1, 13, 11))}}}"},{"id":"{{{T1}}}","start":"{{{Js.Iso(P(1, 12, 10))}}}","slutt":"{{{Js.Iso(P(1, 12, 11))}}}","hold":{{{(hold == null ? "null" : $"\"{hold}\"")}}},"hold_kalender":"kari@example.com|kari@example.com"}],
          "svar":[{"id":"dddddddd-0000-0000-0000-000000000001","navn":"Ola","epost":"OLA@example.com","svar":{"{{{T1}}}":"ja","{{{T2}}}":"nei"}},
                  {"id":"dddddddd-0000-0000-0000-000000000002","navn":"Eva","epost":"eva@example.com","svar":{"{{{T1.ToUpperInvariant()}}}":"kanskje"}}]}]
        """;

    [Fact]
    public void Lager_undersokelse_og_holder_av_tidene_uten_beskjed() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, _, o) = Synk();
        await r.HentAsync();
        s.Svar = (m, sti, _) => sti == "rest/v1/mote_forslag" ? $$"""[{"id":"{{Fid}}","token":"tok"}]""" : m == "GET" ? Undersokelse() : "";
        var l = new Forslagslager(s, r.Lager, o, r.Mappe, () => r.Naa, r.Vent.Vent);
        var n = new NyttForslag(r.Privat.Id, () => r.Naa) { Tittel = "Planlegging" };
        Assert.True(n.Klikk(P(1, 12), 10.2) && n.Klikk(P(1, 13), 10));
        Assert.False(n.Klikk(P(1, 4), 10));   // har vært
        n.NyGjest = "ola";
        Assert.Null(await l.OpprettAsync(n));
        Assert.NotNull(l.Feil);   // ugyldig adresse stopper, ingenting er laget
        Assert.Empty(s.Kall);
        n.NyGjest = "ola@example.com";
        Assert.Equal("https://torsparhell.github.io/kal-pdabl66y/almanakk/forslag/?t=tok", (await l.OpprettAsync(n))!.Lenke);
        Assert.Equal(2, r.Google.Alt.Count);
        Assert.All(r.Google.Kall, k => Assert.False(k.Send));
        var tider = s.Kall.Single(k => k.Sti == "rest/v1/mote_forslag_tider").Json!.AsArray();
        Assert.All(tider, t => Assert.True(r.Google.Alt.ContainsKey((r.Privat.Id, t.Str("hold")!))));
    });

    [Fact]
    public void Telling_beste_og_gjester()
    {
        var f = Moteforslag.Les(JsonNode.Parse(Undersokelse())![0])!;
        var (en, to) = (f.Tider[0], f.Tider[1]);
        Assert.Equal((T1, "1 ja, 1 kanskje", "0 ja"), (f.Beste!.Id.ToString(), f.Tellingstekst(en), f.Tellingstekst(to)));
        Assert.Equal("Eva", f.NyePaaLenken.Single().Navn);
        Assert.Equal(["ola@example.com"], f.Gjester(en, new HashSet<string>()).Select(d => d.Id));
        Assert.Equal(["45 min", "1 t 15 min", "1,5 t", "2 t"], new[] { 45, 75, 90, 120 }.Select(Moteforslag.Varighet));
    }

    [Fact]
    public void Valgt_tid_lager_ett_mote_ogsaa_naar_statusen_feiler() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, _, o) = Synk();
        r.Google.Legg(r.Privat, "hold1", "Holdt av: Planlegging", P(1, 12, 10), P(1, 12, 11));
        await r.HentAsync();
        bool nede = true;
        s.Svar = (m, sti, _) => m == "PATCH" && nede ? throw new SupabaseFeil("Nede", 503, false) : m == "GET" ? sti.Contains("select=status") ? """[{"status":"apen"}]""" : Undersokelse(hold: "hold1") : "";
        Forslagslager Ny() => new(s, r.Lager, o, r.Mappe, () => r.Naa, r.Vent.Vent);
        var l = Ny();
        await l.HentAsync();
        var f = l.Alle.Single();
        Assert.Equal(["Lag møtet og send invitasjon til 1", "Lag møtet uten å sende"], l.Valg(f, f.Tider[0]).Select(v => v.Tekst));
        Assert.Null(await l.AvgjorAsync(f, f.Tider[0], send: true));
        Assert.Contains("503", l.Feil);
        Assert.Contains(r.Google.Alt.Keys, k => k.Id == "hold1");
        nede = false;
        l = Ny();   // appen er startet på nytt
        await l.HentAsync();
        var id = await l.AvgjorAsync(l.Alle.Single(), l.Alle.Single().Tider[0], send: true);
        Assert.Equal("Planlegging", r.Lager.Hendelse(id)!.Tittel);
        Assert.Equal(("opprett", true), r.Google.Kall.Single(k => k.Hva == "opprett") is var k ? (k.Hva, k.Send) : default);
        Assert.DoesNotContain(r.Google.Alt.Keys, x => x.Id == "hold1");
    });

    [Fact]
    public void Tid_valgt_paa_annen_enhet_gir_ikke_et_mote_til() => Enkelttraad.Kjor(async () =>
    {
        var (r, s, _, o) = Synk();
        await r.HentAsync();
        s.Svar = (_, sti, _) => sti.Contains("select=status") ? """[{"status":"avgjort"}]""" : Undersokelse("avgjort");
        var l = new Forslagslager(s, r.Lager, o, r.Mappe, () => r.Naa, r.Vent.Vent);
        var f = Moteforslag.Les(JsonNode.Parse(Undersokelse())![0])!;
        Assert.Null(await l.AvgjorAsync(f, f.Tider[0], send: true));
        Assert.Empty(r.Google.Kall);
        Assert.Contains("annen enhet", l.Feil);
    });

    [Fact]
    public void Ledige_tider_unngaar_det_som_er_opptatt()
    {
        var h = Kalenderlager.Indeks([new() { KalenderNokkel = "k", HendelseId = "a", Start = P(1, 6, 8), Slutt = P(1, 6, 10) },
            new() { KalenderNokkel = "k", HendelseId = "b", Start = P(1, 7), Slutt = P(1, 8), HeleDagen = true }]);
        var t = NyttForslag.LedigeTider(d => h.GetValueOrDefault(Tid.Lokal(d).Date) ?? [], 60, P(1, 5), 3, 8, 16, true, 6);
        Assert.Equal([P(1, 6, 10), P(1, 6, 12), P(1, 7, 8), P(1, 7, 12), P(1, 8, 8), P(1, 8, 12)], t.Select(x => x.Start));
    }

    // ---- Hele motoren ----

    [Fact]
    public void Motoren_starter_med_bare_gjoreliste_kontoen() => Enkelttraad.Kjor(async () =>
    {
        var s = new FalskServer { ErInnlogget = false };
        s.Svar = (_, sti, _) => sti.EndsWith("brev_kontoer_synk") ? """[{"konto_id":"11111111-1111-1111-1111-111111111111","type":"gmail","epost":"kari@example.com"}]"""
            : sti.EndsWith("brev-google-tilgang") ? """{"access_token":"kort","expires_in":3600}""" : "[]";
        var http = new FalskHttp((r, _) => FalskHttp.Json(r.RequestUri!.AbsolutePath.EndsWith("calendarList")
            ? """{"items":[{"id":"kari@example.com","summary":"Kari","accessRole":"owner","primary":true}]}"""
            : """{"items":[{"id":"a","summary":"Frokost","location":"Kafé","start":{"dateTime":"2027-01-06T08:00:00+01:00"},"end":{"dateTime":"2027-01-06T09:00:00+01:00"}}]}"""));
        string mappe = Oppsett.Mappe();
        using var m = new Motor(s, mappe, handler: http, klokke: () => Oppsett.Naa, vent: new FalskVent().Vent);
        await m.OppdaterAsync();
        Assert.Empty(s.Kall);
        await m.LoggInnAsync("kari@example.com", "test");
        await m.Lager.BakgrunnFerdigAsync();
        await m.Kalenderlogg.FerdigAsync();
        Assert.Equal("Frokost", m.Lager.Hendelser(P(1, 6)).Single().Tittel);
        Assert.All(http.Kall.Where(k => k.Url.Contains("google")), k => Assert.Equal("kort", k.Nokkel));
        Assert.All(http.Kall, k => Assert.Equal("GET", k.Metode));
        Assert.Contains(s.Kall, k => k.Sti == "rest/v1/rpc/kalender_logg_synk");
        Assert.Equal("I MORGEN", m.NesteDager().First().Tittel);

        var h = m.Lager.Hendelser(P(1, 6)).Single();
        Assert.Equal(["Rediger", "Dupliser", "Flytt til dagen etter", "Kopier", "Del", "Slett"], Hendelsesmeny.Valg(h, m.Lager).Select(v => v.Tekst));
        Assert.StartsWith("Frokost\n", Hendelsesmeny.Kopitekst(h));
        Assert.True(await m.GaaTilAsync(new(h.Id, h.Start)));

        // Nøkkelen skal aldri på disken
        m.Lager.LagreNaa();
        Assert.DoesNotContain(Directory.EnumerateFiles(mappe, "*", SearchOption.AllDirectories), f => File.ReadAllText(f).Contains("kort\""));
        await m.LoggUtAsync();
        Assert.Empty(m.Lager.Hendelser(P(1, 6)));
    });

    // ---- Stemme ----

    private sealed class Skjerm : ITaleskjerm
    {
        public List<string> Hendt { get; } = [];
        public Hendelse? Valgt { get; set; }
        public void Rediger(Hendelse h) => Hendt.Add("rediger");
        public void Dupliser(Hendelse h) => Hendt.Add("dupliser");
        public void Slett(Hendelse h) => Hendt.Add("slett");
        public void SpoerOmFlytting(Kalenderlager.Flytting f) => Hendt.Add("spør");
        public void VisHendelse(Hendelse h) => Hendt.Add("vis:" + h.Tittel);
        public void NyHendelse(string t, bool spoer) => Hendt.Add((spoer ? "spør ny:" : "ny:") + t);
        public void Sok(string t) => Hendt.Add("søk:" + t);
        public void SkrivUt() => Hendt.Add("skriv ut");
        public void Innstillinger() => Hendt.Add("innstillinger");
        public void NyUndersokelse() => Hendt.Add("undersøkelse");
        public void Aapne(string l) => Hendt.Add("åpne:" + l);
        public void Lagre() => Hendt.Add("lagre");
        public void Avbryt() => Hendt.Add("avbryt");
        public bool Angre() { Hendt.Add("angre"); return true; }
        public void Si(string b) => Hendt.Add("si:" + b);
    }

    [Fact]
    public void Talte_kommandoer() => Enkelttraad.Kjor(async () =>
    {
        using var m = new Motor(new FalskServer(), Oppsett.Mappe(), handler: new FalskHttp((_, _) => FalskHttp.Json("{}")), klokke: () => Oppsett.Naa, vent: new FalskVent().Vent);
        var sk = new Skjerm();
        var t = Tale.Lag(m, sk);
        foreach (string s in new[] { "Vis uke.", "neste", "gå til fredag", "slett", "Søk etter tannlege", "avbryt", "Styremøte fredag klokka 18", "ny hendelse kino i kveld" }) await t.UtforAsync(s);
        Assert.Equal((Visning.Uke, P(1, 8)), (m.Navigasjon.Visning, Tid.DagStart(m.Navigasjon.Dato)));
        Assert.Equal(["si:Velg en hendelse først.", "søk:tannlege", "avbryt", "ny:Styremøte fredag klokka 18", "ny:kino i kveld"], sk.Hendt);
    });

    private const string Mote = """{"id":"styre","summary":"Styremøte","start":{"dateTime":"2027-01-06T14:00:00+01:00"},"end":{"dateTime":"2027-01-06T15:00:00+01:00"}}""",
        Lunsj = """{"id":"lunsj","summary":"Lunsj med Per","start":{"dateTime":"2027-01-06T12:00:00+01:00"},"end":{"dateTime":"2027-01-06T13:00:00+01:00"}}""",
        Tann = """{"id":"tann","summary":"Tannlege","start":{"dateTime":"2027-01-19T09:00:00+01:00"},"end":{"dateTime":"2027-01-19T10:00:00+01:00"}}""",
        Fred1 = """{"id":"f1","summary":"Avdelingsmøte","start":{"dateTime":"2027-01-08T09:00:00+01:00"},"end":{"dateTime":"2027-01-08T10:00:00+01:00"}}""",
        Fred2 = """{"id":"f2","summary":"Klubbmøte","start":{"dateTime":"2027-01-08T12:00:00+01:00"},"end":{"dateTime":"2027-01-08T13:00:00+01:00"}}""";

    /// <summary>Det som begynner som en endring, et spørsmål eller en invitasjon, blir aldri en ny hendelse, og endrer heller aldri noe selv.</summary>
    [Theory]
    [InlineData("Flytt møtet til fredag", "si:Fant 3 hendelser som passer. Si navnet og dagen. Ingenting er endret.")]
    [InlineData("Flytt møtet i morgen til fredag", "vis:Styremøte|si:Trykk Rediger for å flytte den. Ingenting er endret.")]
    [InlineData("Kan du flytte styremøtet til fredag?", "vis:Styremøte|si:Trykk Rediger for å flytte den. Ingenting er endret.")]
    [InlineData("Flytt tannlegen til onsdag", "vis:Tannlege|si:Trykk Rediger for å flytte den. Ingenting er endret.")]
    [InlineData("Utsett lunsjen med Per til torsdag", "vis:Lunsj med Per|si:Trykk Rediger for å flytte den. Ingenting er endret.")]
    [InlineData("Avlys møtet i morgen", "vis:Styremøte|si:Trykk Slett for å velge hva som skal skje. Ingenting er endret.")]
    [InlineData("Slett møtet i morgen", "vis:Styremøte|si:Trykk Slett for å velge hva som skal skje. Ingenting er endret.")]
    [InlineData("Slett møtet på fredag", "si:Fant 2 hendelser som passer. Si navnet og dagen. Ingenting er endret.")]
    [InlineData("Slett møtet på fredag klokka tolv", "vis:Klubbmøte|si:Trykk Slett for å velge hva som skal skje. Ingenting er endret.")]
    [InlineData("Slett frisøren", "si:Fant ikke «frisøren». Ingenting er endret.")]
    [InlineData("Slett den", "si:Velg en hendelse først.")]
    [InlineData("Avlys den", "si:Si hvilken hendelse det gjelder. Ingenting er endret.")]
    [InlineData("Endre møtet i morgen til klokka 12", "vis:Styremøte|si:Trykk Rediger for å endre den. Ingenting er endret.")]
    [InlineData("Inviter Per til møtet i morgen", "vis:Styremøte|si:Trykk Rediger for å legge til deltakere. Ingenting er sendt.")]
    [InlineData("Inviter Kari til middag på lørdag klokka sju", "si:Fant ikke hendelsen. Lag den først, og legg til deltakerne i skjemaet. Ingenting er lagt inn eller sendt.")]
    [InlineData("Legg til Per på møtet i morgen", "vis:Styremøte|si:Trykk Rediger for å legge til deltakere. Ingenting er sendt.")]
    [InlineData("Legg til kake på lunsjen i morgen", "vis:Lunsj med Per|si:Trykk Rediger for å legge til «kake». Ingenting er endret.")]
    [InlineData("Legg til møte i morgen klokka to på Folkets hus", "spør ny:møte i morgen klokka to på Folkets hus")]
    [InlineData("Legg til middag på lørdag klokka seks", "ny:middag på lørdag klokka seks")]
    [InlineData("Legg til møte i morgen fem på halv tre", "ny:møte i morgen fem på halv tre")]
    [InlineData("Legg til konsert på lørdag klokka åtte på kvelden", "ny:konsert på lørdag klokka åtte på kvelden")]
    [InlineData("Når er tannlegen?", "vis:Tannlege")]
    [InlineData("Når har jeg tannlege", "vis:Tannlege")]
    [InlineData("Finn møte", "søk:møte")]
    [InlineData("Finn ledig tid", "undersøkelse")]
    [InlineData("Finn et tidspunkt", "undersøkelse")]
    [InlineData("Vis styremøtet", "vis:Styremøte")]
    [InlineData("Hvor er møtet i morgen", "si:Skjønte ikke spørsmålet. Si for eksempel «hva har jeg i morgen». Ingenting er endret.")]
    [InlineData("Hva heter hovedstaden", "si:Skjønte ikke spørsmålet. Si for eksempel «hva har jeg i morgen». Ingenting er endret.")]
    [InlineData("Kan du ringe Per", "si:Skjønte ikke hva «Kan du ringe Per» betyr. Ingenting er endret.")]
    [InlineData("Lagre den", "lagre")]
    [InlineData("Ny tannlegetime i morgen klokka ti", "ny:tannlegetime i morgen klokka ti")]
    public void Sagt(string tale, string hendt) => MedKalender(async (m, sk, t) =>
    {
        await t.UtforAsync(tale);
        Assert.Equal(hendt.Split('|'), sk.Hendt);
        Assert.Equal(0, m.Lager.VenterPaaSending);
    });

    [Theory]
    [InlineData("Vis fredag", 8, Visning.Dag)]
    [InlineData("Vis meg fredag", 8, Visning.Dag)]
    [InlineData("Hva har jeg i morgen?", 6, Visning.Dag)]
    [InlineData("Hva skjer på lørdag", 9, Visning.Dag)]
    [InlineData("Hva skjer", 5, Visning.Dag)]
    [InlineData("Har jeg noe i morgen", 6, Visning.Dag)]
    [InlineData("Vis neste uke", 12, Visning.Uke)]
    [InlineData("Hva har jeg neste uke", 12, Visning.Uke)]
    [InlineData("Vis uke 3", 18, Visning.Uke)]
    [InlineData("Vis dagen i morgen", 6, Visning.Dag)]
    [InlineData("Gå til neste uke", 12, Visning.Maaned)]
    [InlineData("Gå til fredag", 8, Visning.Maaned)]
    public void Dagen_vises(string tale, int dag, Visning v) => MedKalender(async (m, sk, t) =>
    {
        await t.UtforAsync(tale);
        Assert.Equal((P(1, dag), v), (Tid.DagStart(m.Navigasjon.Dato), m.Navigasjon.Visning));
        Assert.Empty(sk.Hendt);
    });

    /// <summary>«den» og «møtet» er hendelsen som er åpen.</summary>
    [Fact]
    public void Den_aapne_hendelsen() => MedKalender(async (m, sk, t) =>
    {
        sk.Valgt = m.Lager.Hendelser(P(1, 19)).Single();
        await t.UtforAsync("Flytt den til fredag");
        await t.UtforAsync("Inviter Per");
        Assert.Equal(["vis:Tannlege", "si:Trykk Rediger for å flytte den. Ingenting er endret.", "vis:Tannlege", "si:Trykk Rediger for å legge til deltakere. Ingenting er sendt."], sk.Hendt);
    });

    private static void MedKalender(Func<Motor, Skjerm, Felles.Core.Talekommandoer, Task> test) => Enkelttraad.Kjor(async () =>
    {
        var s = new FalskServer();
        s.Svar = (_, sti, _) => sti.EndsWith("brev_kontoer_synk") ? """[{"konto_id":"11111111-1111-1111-1111-111111111111","type":"gmail","epost":"kari@example.com"}]"""
            : sti.EndsWith("brev-google-tilgang") ? """{"access_token":"kort","expires_in":3600}""" : "[]";
        var http = new FalskHttp((r, _) => FalskHttp.Json(r.RequestUri!.AbsolutePath.EndsWith("calendarList")
            ? """{"items":[{"id":"kari@example.com","summary":"Kari","accessRole":"owner","primary":true}]}"""
            : $$"""{"items":[{{string.Join(",", Mote, Lunsj, Tann, Fred1, Fred2)}}]}"""));
        using var m = new Motor(s, Oppsett.Mappe(), handler: http, klokke: () => Oppsett.Naa, vent: new FalskVent().Vent);
        await m.LoggInnAsync("kari@example.com", "test");
        await m.Lager.BakgrunnFerdigAsync();
        var sk = new Skjerm();
        await test(m, sk, Tale.Lag(m, sk));
        await m.Lager.BakgrunnFerdigAsync();
    });
}
