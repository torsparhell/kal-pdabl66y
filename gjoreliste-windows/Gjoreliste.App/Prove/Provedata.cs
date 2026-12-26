namespace Gjoremal.Prove;

/// <summary>Oppdiktede oppgaver, varer og poeng til prøvemodus. Ingen ekte navn, beløp eller avtaler.</summary>
internal static class Provedata
{
    private static readonly DateOnly IDag = new(2026, 12, 26);
    private static string Dag(int fra) => Tid.Skriv(IDag.AddDays(fra));
    private static string Kl(int dag, string kl) => Dag(dag) + "T" + kl + ":00Z";
    private static JsonArray L(params JsonNode?[] n) => new(n);

    private static JsonObject O(string id, string tittel, int alder, int imp = 3, int hast = 0, string p = "inn", string? w = null, string? frist = null, string kilde = "claude",
        Action<JsonObject>? mer = null)
    {
        var o = new JsonObject
        {
            ["id"] = id, ["t"] = tittel, ["w"] = w, ["p"] = p, ["c"] = "Data", ["m"] = 15, ["d"] = Dag(-alder), ["done"] = false, ["dropped"] = false, ["imp"] = imp, ["hast"] = hast,
            ["frist"] = frist, ["origin"] = kilde, ["created_at"] = Kl(-alder, "08:00"), ["updated_at"] = "v1", ["log"] = new JsonArray(), ["sorteres"] = false, ["ring"] = false,
        };
        mer?.Invoke(o);
        return o;
    }

    private static JsonObject Kilde(string slag, string? hvem, string naar, string? sitat, string? tittel, string? mid = null) => new()
        { ["k"] = slag, ["who"] = hvem, ["at"] = naar, ["q"] = sitat, ["t"] = tittel, ["mid"] = mid };

    /// <param name="side">Noen bilder trenger litt andre data.</param>
    public static void Fyll(FalskSupabase db, string side)
    {
        void T(JsonObject o) => db.Legg("tasks", o);
        // Hovedsiden har de samme oppgavene som skissen Tor valgte
        bool skisse = side == "hoved";
        _iMote = side is "mote" or "mote-vist" or "selvtest";
        db.AvviserNye = side == "avvist";

        // Dagens hjemmeting
        T(O("tody-stue-stovsug", "Støvsug stua (Tody)", 3, p: "hjem"));
        for (int i = 0; i < 2; i++)
            T(O("tody-gjort" + i, i == 0 ? "Vask badet (Tody)" : "Vann plantene (Tody)", 5, p: "hjem", mer: o => { o["done"] = true; o["done_at"] = Kl(0, "0" + (8 + i) + ":10"); }));
        if (side is "husarbeid" or "samlet" or "mote" or "mote-vist")
        {
            T(O("tody-kjokken-gulv", "Vask gulvet · kjøkkenet (Tody)", 6, p: "hjem", mer: o => o["m"] = 25));
            T(O("tody-bad-toalett", "Vask toalettet · bad nede (Tody)", 4, p: "hjem", mer: o => o["m"] = 10));
            T(O("tody-soverom-sengetoy", "Skift sengetøy · soverommet (Tody)", 9, p: "hjem"));
        }

        // Gjøremål
        T(O("t-utleier", "Svar utleieren om nøkkelen", 70, 3, 20, w: "Han lurer på når ekstranøkkelen kan leveres tilbake.", mer: o =>
        {
            o["src"] = L(Kilde("E-post", null, "13.12", "Hei! Når passer det at jeg henter ekstranøkkelen?", "Nøkkel", "prove-1@example.com"));
            o["forslag"] = L(new JsonObject
            {
                ["id"] = "f1", ["type"] = "epost", ["tittel"] = "Svar at nøkkelen leveres i januar", ["knapp"] = "Se utkastet", ["til"] = "utleier@example.com", ["emne"] = "Nøkkelen",
                ["hvorfor"] = "Han venter på svar, og utkastet er klart.",
                ["utkast"] = "Hei!\n\nJeg kan levere nøkkelen første uka i januar. Passer tirsdag ettermiddag?\n\nHilsen meg",
            });
        }));
        T(O("t-tannlege", "Bestill time hos tannlegen", 40, 3, 20, "helse", "Årlig kontroll. De har ledige timer uke 2 og 3. Se www.eksempel-tannlege.no", "2027-01-08", mer: o =>
        {
            o["src"] = L(Kilde("E-post", null, "16.11", "Det er på tide med årlig kontroll. Vi har ledige timer i uke 2 og 3.", "Innkalling til kontroll", "prove-2@example.com"));
            o["hjelp"] = new JsonObject
            {
                ["status"] = "ny", ["knapp"] = "Lag utkastet",
                ["steg"] = L(
                    new JsonObject { ["id"] = "tid", ["tittel"] = "Når passer det?", ["tekst"] = "Kalenderen er ledig begge ukene.", ["fast"] = true, ["valg"] = L(
                        new JsonObject { ["id"] = "a", ["tittel"] = "Uke 2, etter kl. 15", ["valgt"] = true }, new JsonObject { ["id"] = "b", ["tittel"] = "Uke 3, om morgenen" }) },
                    new JsonObject { ["id"] = "ta-med", ["tittel"] = "Spør om pris på tannrens", ["pa"] = false }),
            };
        }));
        T(O("t-posten", "Lever pakken på posten", 30, 3, 10));
        if (side != "tom")
        {
            if (!skisse)
            {
            // Klar til å trykke: et steg i en oppdeling, og en som har ligget
            T(O("t-bod", "Rydd boden før nyttår", 20, 3, 5, mer: o => { o["dropped"] = true; o["stryk_grunn"] = "delt_opp"; o["done_at"] = Kl(-3, "10:00"); }));
            string[] steg = { "Mål hylleplassen", "Bestill to hyller på nett", "Sett opp hyllene" };
            for (int i = 0; i < steg.Length; i++)
            {
                int n = i;
                T(O("t-bod-s" + (n + 1), steg[n], 20, 3, 5, w: n == 1 ? "Bredden er 80 cm.\n- To hyller holder\n- Levering tar en uke" : null, kilde: "oppdelt", mer: o =>
                {
                    (o["kjede_id"], o["steg"], o["steg_av"]) = ("t-bod", n + 1, 3);
                    if (n == 0) { o["done"] = true; o["done_at"] = Kl(-2, "11:00"); }
                    if (n == 1) o["forslag"] = L(
                        new JsonObject { ["id"] = "h1", ["type"] = "lenke", ["tittel"] = "Hyller i furu", ["knapp"] = "Se furuhyllene", ["lenke"] = "https://www.example.com/hyller", ["hvorfor"] = "Begge passer i bredden og er på lager." },
                        new JsonObject { ["id"] = "h2", ["type"] = "lenke", ["tittel"] = "Hyller i metall", ["knapp"] = "Se metallhyllene", ["lenke"] = "https://www.example.com/metall" });
                }));
            }
            T(O("t-verksted", "Ring verkstedet om vinterdekkene", 24, 3, 8, mer: o => o["forslag"] = L(
                new JsonObject { ["id"] = "r1", ["type"] = "ring", ["tittel"] = "Ring verkstedet", ["navn"] = "verkstedet", ["tlf"] = "+4700000000", ["hvorfor"] = "De åpner kl. 08 på mandag." })));
            T(O("t-mote", "Finn ny dag for møtet med styret i sameiet", 12, 3, 12, mer: o =>
            {
                o["avtale"] = new JsonObject { ["dato"] = Dag(9), ["forslag_dato"] = Dag(11), ["forslag_tekst"] = "Onsdagen er ledig for alle fem." };
                o["src"] = L(Kilde("Signal", "Kari", "14.12", "Mandag kolliderer. Kan vi ta en annen dag?", null));
            }));
            }
            string[] andre =
            {
                "Bestill passtime til sommerferien", "Send bilder fra hytteturen til Ola", "Finn en gave til bursdagen til mormor", "Meld flytting til strømselskapet",
                "Fornye biblioteklånet", "Sjekk røykvarslerne før nyttår", "Les gjennom innkallingen til årsmøtet og noter hva du vil ta opp når dere kommer til punktet om vedlikehold",
                "Rydd i skuffen med kabler", "Bytt lyspære i gangen", "Skriv takkekort til naboen", "Lever flasker", "Finn ut av feilen på dørklokka", "Bestill bord til nyttårslunsj", "Lad opp hodelykta",
            };
            for (int i = 0; i < andre.Length; i++)
            {
                int n = i;
                T(O("t-andre" + n, andre[n], 9 - n % 8, n == 7 ? 1 : 3, 6 - n % 6, n % 3 == 0 ? "helse" : n % 3 == 1 ? "hytta" : "inn", kilde: n % 4 == 0 ? "ios" : "claude", mer: o =>
                {
                    if (n == 5) o["ring"] = true;
                    if (n == 12) (o["kl"], o["d"]) = ("18:00", Dag(0));
                    if (n is 8 or 9 or 10 or 13) o["sorteres"] = true;
                    if (n == 8) o["src"] = L(Kilde("Claude", null, "23.12", "Lyset i gangen blinker", "Samtale"));
                }));
            }
        }
        T(O("t-dekk", "Bytt til sommerdekk", 60, mer: o => { o["snooze"] = Dag(100); o["snooze_grunn"] = "Vent til våren"; }));
        T(O("t-lakk", "Lakkere terrassebordet", 80, mer: o => { o["snooze"] = Tid.Ubestemt; o["lang_bort"] = Dag(-20); o["lang_til"] = Tid.Ubestemt; }));
        T(O("t-julekort", "Rydd bort julepynten", 5, mer: o => o["snooze"] = Dag(12)));
        T(O("t-gitt", "Bestill lokale til vårfesten", 15, mer: o => { o["deleg"] = "Kari"; o["deleg_at"] = Dag(-6); o["deleg_purr"] = Dag(2); }));
        T(O("t-repeterende", "Ta sikkerhetskopi av bildene", 2, mer: o => { o["e"] = 30; o["snooze"] = Dag(6); }));
        if (side == "lange")
            T(O("t-lang", "Sammenlign tilbudene på brannsikkerhetsutstyrsvedlikehold og velg leverandøren som kan komme på kveldstid før varmepumpeinstallatøren er ferdig", 12, 5, 20, "helse",
                string.Join("\n", Enumerable.Repeat("- Et langt punkt om saken som må få bryte over flere linjer uten at noe blir kuttet", 4)), "2027-01-04"));

        // Gjort i dag og ukene før. Mer ut enn inn, så ajour-datoen nærmer seg
        T(O("g1", "Betal regningen for avfall", 20, 5, 20, mer: o => { o["done"] = true; o["done_at"] = Kl(0, "09:20"); }));
        T(O("g2", "Send inn målerstanden", 6, 3, 12, mer: o => { o["done"] = true; o["done_at"] = Kl(0, "10:05"); }));
        int[] perDag = { 0, 3, 4, 2, 5, 3, 4, 2, 3 };
        for (int d = 1; d < perDag.Length; d++)
            for (int i = 0; i < perDag[d]; i++)
            {
                int dag = d, nr = i;
                T(O("h" + d + "-" + i, new[] { "Svar kurslederen", "Bestill time til bilen", "Kjøp frimerker", "Rydd skrivebordet", "Meld på til dugnaden", "Hent pakken", "Bytt batteri i røykvarsleren", "Send skjemaet til klubben" }[(d * 3 + i) % 8], 25 + d, 3, 8,
                    mer: o => { o[nr == 4 ? "dropped" : "done"] = true; o["done_at"] = Kl(-dag, "1" + nr + ":15"); }));
            }
        void Poeng(string id, string? t, int pts, int d = 0, string kl = "10:30") =>
            db.Legg("wins", new JsonObject { ["id"] = id, ["d"] = Dag(d), ["pts"] = pts, ["t"] = t, ["src"] = "prove", ["at"] = Kl(d, kl) });
        Poeng("brev-arkiv-" + Dag(0), "Arkiverte 4 e-poster", 45);
        Poeng("spill-g1", "Gull ×3", 186, kl: "09:20");
        Poeng("brev-svar-x1", "Svarte Ola", 30, -1);
        if (side is "nadd" or "nadd-strekning" or "nesten" or "nadd-na")
        {
            for (int i = 0; i < (side is "nadd" or "nadd-strekning" ? 5 : 3); i++) T(O("n" + i, "Unnagjort sak " + (i + 1), 15, 3, 10, mer: o => { o["done"] = true; o["done_at"] = Kl(0, "11:0" + o["t"]!.ToString()[^1]); }));
        }

        foreach (var (k, n) in new[] { ("inn", "Innboks"), ("helse", "Helse"), ("hytta", "Hytta"), ("hjem", "Hjem") }) db.Legg("projects", new JsonObject { ["id"] = k, ["k"] = k, ["n"] = n });
        db.Legg("waiting", new JsonObject { ["id"] = "v1", ["who"] = "Verkstedet", ["what"] = "Pris på reparasjon av døra. 18.12: De skulle ringe tilbake. 22.12: Purret på e-post.", ["purr"] = Dag(0), ["log"] = new JsonArray() });
        db.Legg("waiting", new JsonObject { ["id"] = "v2", ["who"] = "Ola", ["what"] = "Nøklene til hytta.", ["purr"] = Dag(5), ["log"] = new JsonArray() });

        db.Config("dagsmal-plan", new JsonObject { ["dag"] = Dag(0), ["ned"] = 0, ["min"] = 9, ["maks"] = 9, ["lose"] = 0, ["poeng_per_oppgave"] = 45 });
        db.Config("hjemme-mal", new JsonObject { ["standard"] = 3 });
        db.Config("gjoreliste-personer", L("Kari", "Ola", "Styrelederen"));
        db.Config("gjoreliste-laert", L(new JsonObject { ["id"] = "l1", ["tekst"] = "Ikke lag oppgaver av nyhetsbrev.", ["dato"] = Dag(-9) },
            new JsonObject { ["id"] = "l2", ["tekst"] = "Kvitteringer fra butikker skal ikke bli oppgaver.", ["dato"] = Dag(-4) }));
        db.Config("gjoreliste-innstillinger", new JsonObject
        {
            ["antall"] = 3, ["innbokser"] = side == "innbokser", ["topp"] = side is "strekning" or "nadd-strekning" ? "strekning" : "tavle", ["tody_samlet"] = side == "samlet", ["forste_stor"] = side == "samlet",
            ["plakat"] = new JsonObject { ["feriemodus"] = side == "plakat" }, ["spill"] = new JsonObject { ["sortering"] = "pa" },
        });
        db.Legg("tellere_vis", new JsonObject { ["id"] = "epost", ["navn"] = "Innboksene i Brev", ["enhet"] = "e-post", ["enheter"] = "e-poster", ["kilde"] = "brev", ["igjen"] = 23, ["tatt"] = 4,
            ["mal"] = 10, ["igjen_i_dag"] = 6, ["poeng_i_dag"] = 45, ["rekkefolge"] = 1 });
        db.Legg("tellere_vis", new JsonObject { ["id"] = "fiken", ["navn"] = "Fiken-innboksen", ["enhet"] = "bilag", ["enheter"] = "bilag", ["kilde"] = "fiken", ["igjen"] = 2, ["tatt"] = 1,
            ["mal"] = 5, ["igjen_i_dag"] = 2, ["hele"] = true, ["poeng_per"] = 5, ["poeng_tom"] = 20, ["poeng_i_dag"] = 5, ["rekkefolge"] = 2 });

        if (side != "tomhandle")
            foreach (string v in new[] { "Melk", "Egg", "Kaffe" }) db.Legg("hjem_liste", Vare("a-" + v, v, false, 0, v == "Egg" ? "Kari" : "Tor"));
        foreach (string v in new[] { "Brød", "Smør", "Oppvasktabletter" }) db.Legg("hjem_liste", Vare("b-" + v, v, true, -2, "Tor"));

        if (side is "si" or "sijobber") db.Legg("gjoreliste_si", SiRunde("si1", "t-posten", "Pakken må være framme før fredag", side == "si" ? "klar" : "jobber"));
        if (side == "sifeil") db.Legg("gjoreliste_si", SiRunde("si1", "t-posten", "Pakken må være framme før fredag", "feil"));
        db.Legg("gjoreliste_hendelser", new JsonObject { ["id"] = "e1", ["tid"] = Kl(0, "09:40"), ["task_id"] = "t-bod", ["tekst"] = "Rydd boden før nyttår: delt opp i 3 steg", ["symbol"] = "square.split.2x1" });
        if (!skisse) db.Legg("chore_log", new JsonObject { ["id"] = "c1", ["chore"] = "oppvask-ut", ["at"] = Kl(0, "11:30"), ["log_day"] = Dag(0), ["run"] = "runde-01", ["kind"] = "done", ["pts"] = 18, ["label"] = "Ta ut" });
        db.Legg("app_tilbakemelding", new JsonObject { ["id"] = "tb0", ["app"] = "gjoreliste", ["type"] = "design", ["tittel"] = "Mer luft mellom radene", ["status"] = "venter" });
    }

    private static JsonObject Vare(string id, string navn, bool kjopt, int dag, string av) => new()
        { ["id"] = id, ["liste"] = "handle", ["tekst"] = navn, ["done"] = kjopt, ["done_at"] = kjopt ? Kl(dag, "15:00") : null, ["laget_av"] = av, ["created_at"] = Kl(dag - 1, "09:00") };

    public static JsonObject SiRunde(string id, string oppgave, string tekst, string status) => new()
    {
        ["id"] = id, ["task_id"] = oppgave, ["tekst"] = tekst, ["status"] = status, ["lukket"] = false, ["laget"] = Kl(0, "11:50"), ["valgte"] = new JsonArray(), ["bortsveipet"] = new JsonArray(),
        ["feil"] = status == "feil" ? "Claude fikk ikke til dette. Prøv igjen." : null,
        ["valg"] = L(
            new JsonObject { ["type"] = "omskriv", ["tittel"] = "Skriv den om til «Send pakken som ekspress»", ["beskrivelse"] = "Vanlig post rekker det ikke før fredag.", ["t"] = "Send pakken som ekspress" },
            new JsonObject { ["type"] = "del_opp", ["tittel"] = "Del opp i to steg", ["beskrivelse"] = "Kjøp porto på nett, og lever på butikken.", ["steg"] = L(new JsonObject { ["t"] = "Kjøp porto på nett" }, new JsonObject { ["t"] = "Lever på butikken" }) },
            new JsonObject { ["type"] = "legg_bort", ["tittel"] = "Legg den bort til mandag", ["beskrivelse"] = "Posten er stengt i romjulshelga.", ["til"] = Dag(2) }),
    };

    /// <summary>Kalenderen har et møte akkurat nå.</summary>
    private static bool _iMote;

    public static JsonArray Uke(string fra)
    {
        JsonObject H(int dag, string start, string slutt, string tittel, string kalender) => new()
            { ["tittel"] = tittel, ["start_tekst"] = Tid.Skriv((Tid.Prov(fra) ?? IDag).AddDays(dag)) + "T" + start + ":00+01:00", ["slutt_tekst"] = Tid.Skriv((Tid.Prov(fra) ?? IDag).AddDays(dag)) + "T" + slutt + ":00+01:00", ["kalender"] = kalender };
        return L(H(0, "09:00", "10:00", "Planlegging", "Jobb"), H(0, "17:00", "19:00", "Styremøte i sameiet", "Privat"), H(1, "12:00", "13:00", "Lunsj med Ola", "Privat"),
            _iMote ? H(5, "12:30", "13:45", "Budsjettmøte", "Jobb") : null, H(3, "10:00", "11:30", "Kurs i førstehjelp", "Jobb"), H(4, "18:00", "20:00", "Kor", "Privat"));
    }

    public static JsonArray Varer() => L(new[] { "Brød", "Smør", "Ost", "Bananer", "Yoghurt", "Tomater", "Oppvasktabletter", "Pasta" }
        .Select((v, i) => (JsonNode?)new JsonObject { ["tekst"] = v, ["ganger"] = 12 - i }).ToArray());

    public static JsonObject Utkast(string oppgave) => new()
    {
        ["utkast"] = oppgave == "t-utleier" ? new JsonObject { ["konto"] = "prove@example.com", ["til"] = "utleier@example.com", ["emne"] = "Nøkkelen",
            ["tekst"] = "Hei!\n\nJeg kan levere nøkkelen første uka i januar. Passer tirsdag ettermiddag?\n\nHilsen meg" } : null,
    };

    /// <summary>Det PC-en husker fra før: hva som er sett, og ajour-datoen for tre dager siden.</summary>
    public static Disk Disk(string side, string liste)
    {
        var disk = new Disk(null);
        var husk = new JsonObject
        {
            ["liste"] = liste, ["sidenSistDag"] = Dag(0), ["ajourHist"] = new JsonObject { [Dag(-3)] = Dag(60) },
            ["sidenSistSett"] = L("w:spill-g1", "t:tody-gjort0:1", "t:tody-gjort1:1", "t:g1:1", "t:g2:1"),
        };
        if (side != "sidensist")
        {
            ((JsonArray)husk["sidenSistSett"]!).Add("w:brev-arkiv-" + Dag(0));
            for (int i = 0; i < 5; i++) ((JsonArray)husk["sidenSistSett"]!).Add("t:n" + i + ":1");
            husk["sidenSistVist"] = new JsonObject { ["dag"] = Dag(0), ["fra"] = 295, ["til"] = 340, ["kilder"] = L("Brev"), ["ny"] = false,
                ["rader"] = L(new JsonObject { ["id"] = "w:brev-arkiv-" + Dag(0), ["tittel"] = "Arkiverte 4 e-poster", ["pts"] = 45, ["kilde"] = "Brev" }) };
        }
        disk.Skriv("lokalt.json", husk.ToJsonString());
        return disk;
    }
}
