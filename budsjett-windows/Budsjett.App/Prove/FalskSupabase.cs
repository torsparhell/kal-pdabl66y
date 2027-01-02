using System.Net.Http;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Win.Prove
{
    /// <summary>Klokka i prøven starter alltid samme dag, så bildene blir like hver gang.</summary>
    internal sealed class Proveklokke : IKlokke
    {
        private readonly DateTimeOffset _fra = new DateTimeOffset(2026, 12, 26, 10, 15, 0, TimeSpan.FromHours(1));
        private readonly System.Diagnostics.Stopwatch _gatt = System.Diagnostics.Stopwatch.StartNew();

        public DateTimeOffset Naa => _fra + _gatt.Elapsed;

        public Task Vent(TimeSpan tid, CancellationToken avbryt = default) => Task.Delay(tid, avbryt);
    }

    /// <summary>
    /// En liten budsjett-tjeneste i minnet. Alle navn, beløp og kontoer er oppdiktede. Klassen har ingen nettklient, så ingenting
    /// i prøven kan sendes noe sted. Endringer virker til appen lukkes.
    /// </summary>
    internal sealed class FalskSupabase : ISupabase
    {
        private const string Rot = "functions/v1/budsjett/";
        private const string Naa = "2026-12-01";
        private readonly object _laas = new object();

        private sealed class Kat
        {
            public string Id = "", Navn = "", Gruppe = "";
            public string? Spesial, MalType, MalDato, Notat, KortKonto;
            public bool Skjult;
            public decimal? Mal, Snitt;
            public int Nr;
            public decimal Inn;
        }

        private sealed class Trans
        {
            public string Id = "", Konto = "", Dato = "", Kilde = "bank";
            public decimal Belop;
            public string? Motpart, Tekst, Notat, Kategori, Overforing, Detalj;
            public bool Godkjent = true, Venter;
            public JsonArray Deler = new JsonArray();
            public JsonObject? Forslag;
        }

        private readonly List<(string Id, string Navn, int Nr)> _grupper = new List<(string, string, int)>
        {
            ("g-fast", "Faste kostnader", 1), ("g-var", "Variable kostnader", 2), ("g-spar", "Sparing", 3), ("g-kort", "Kredittkort", 9),
        };
        private readonly List<Kat> _kat = new List<Kat>();
        private readonly List<Trans> _trans = new List<Trans>();
        private readonly List<JsonObject> _kontoer = new List<JsonObject>();
        private readonly List<JsonObject> _skjulte = new List<JsonObject>();
        private readonly Dictionary<(string Maned, string Kat), decimal> _fordelt = new Dictionary<(string, string), decimal>();
        private readonly Dictionary<string, decimal> _endretPrognose = new Dictionary<string, decimal>();
        private readonly JsonArray _regler, _planlagte, _mal, _koblinger;
        private readonly decimal _sumVedStart;
        private int _nr = 1000;

        public FalskSupabase()
        {
            string[] args = Environment.GetCommandLineArgs();
            ErInnlogget = !args.Contains("innlogging");
            UtenNett = args.Contains("--uten-nett");

            Kategori("k-husleie", "Husleie", "g-fast", 11000, 0, 11000, "manedlig", 11000);
            Kategori("k-strom", "Strøm", "g-fast", 1400, 0, 1250);
            Kategori("k-nett", "Mobil og internett", "g-fast", 900, 0, 890, "manedlig", 900);
            Kategori("k-forsikring", "Forsikring for hus, innbo og reise", "g-fast", 1150, 5750, 1120, "innen_dato", 13800, "2027-08-01");
            Kategori("k-mat", "Dagligvarer", "g-var", 6000, 0, 5800, "manedlig", 7000);
            Kategori("k-kafe", "Kafé/restaurant", "g-var", 1500, 0, 1420);
            Kategori("k-transport", "Transport", "g-var", 900, 120, 860);
            Kategori("k-klar", "Klær", "g-var", 600, 0, 740);
            Kategori("k-diverse", "Diverse", "g-var", 500, 990, 610, notat: "Alt som ikke har en egen kategori ennå");
            Kategori("k-ferie", "Ferie", "g-spar", 2000, 14000, 1900, "innen_dato", 30000, "2027-07-01");
            Kategori("k-buffer", "Buffer", "g-spar", 1000, 38000, 0, "saldo", 45000);
            Kategori("k-tilbake", "Lån til felles", "g-spar", 0, 1240, 0);
            Kategori("k-gammel", "Treningsstudio", "g-var", 0, 0, 0).Skjult = true;
            Kategori("k-inntekt", "Inntekt", "g-fast", 0, 0, 0).Spesial = "inntekt";
            Kat kort = Kategori("k-kort", "Betaling Kredittkort", "g-kort", 0, 2350, 0);
            kort.Spesial = "kredittkort";
            kort.KortKonto = "c-kort";

            LagKonto("c-bruk", "Brukskonto", "brukskonto", 18430.25m, 18430.25m, "Eksempelbanken");
            LagKonto("c-regning", "Regningskonto", "brukskonto", 9120, 9470, "Eksempelbanken");
            LagKonto("c-buffer", "Bufferkonto", "sparekonto", 39000, 39000, "Eksempelbanken");
            LagKonto("c-kort", "Kredittkort", "kredittkort", -2350.5m, -2350.5m, "Prøvebanken");
            LagKonto("c-kontant", "Kontanter", "kontanter", 400, null, null);
            LagKonto("c-lan", "Billån", "lan", -86400, null, null, false);
            LagKonto("c-spar", "Sparing til oppussing på hytta", "sparekonto", 74000, 74000, "Eksempelbanken", false);
            _skjulte.Add(new JsonObject { ["id"] = "c-gammel", ["navn"] = "Gammel sparekonto", ["type"] = "sparekonto", ["pa_budsjett"] = false, ["bank"] = "Prøvebanken" });

            _koblinger = (JsonArray)JsonNode.Parse("""
                [{"id":"b1","aspsp":"Eksempelbanken","status":"aktiv","gyldig_til":"2027-04-12T10:00:00Z","sist_synk":"2026-12-26T04:50:00Z"},
                 {"id":"b2","aspsp":"Prøvebanken","status":"aktiv","gyldig_til":"2026-12-31T10:00:00Z","sist_synk":"2026-12-26T04:50:00Z"}]
                """)!;
            _regler = (JsonArray)JsonNode.Parse("""
                [{"id":"r1","monster":"Matbutikken","kategori":"Dagligvarer"},{"id":"r2","monster":"Bakeriet","kategori":"Kafé/restaurant"},
                 {"id":"r3","monster":"Bysykkel og kollektivtrafikk i hele regionen","kategori":"Transport"},{"id":"r4","monster":"Strømselskapet","kategori":"Strøm"}]
                """)!;
            _planlagte = (JsonArray)JsonNode.Parse("""
                [{"id":"p1","konto_id":"c-regning","belop":-11000,"motpart":"Utleier","kategori_id":"k-husleie","neste":"2027-01-01","gjentakelse":"manedlig"},
                 {"id":"p2","konto_id":"c-regning","belop":-445,"motpart":"Nettleverandøren","kategori_id":"k-nett","neste":"2027-01-05","gjentakelse":"manedlig"},
                 {"id":"p3","konto_id":"c-bruk","belop":32500,"motpart":"Arbeidsgiver","kategori_id":"k-inntekt","neste":"2027-01-12","gjentakelse":"manedlig"},
                 {"id":"p4","konto_id":"c-regning","belop":-6900,"motpart":"Forsikringsselskapet","kategori_id":"k-forsikring","notat":"Halvårlig","neste":"2027-02-01","gjentakelse":"arlig"}]
                """)!;
            _mal = (JsonArray)JsonNode.Parse("""
                [{"id":"m1","navn":"Oppussing på hytta","malbelop":120000,"dato":"2028-06-01","konto_id":"c-spar","ferdig":false},
                 {"id":"m2","navn":"Buffer på tre måneders utgifter","malbelop":75000,"kategori_id":"k-buffer","ferdig":false,"notat":"Fylles litt hver måned"},
                 {"id":"m3","navn":"Ny elsykkel","malbelop":36000,"konto_id":"c-buffer","ferdig":true}]
                """)!;
            Transaksjoner();
            _sumVedStart = Sum(Naa);
        }

        /// <summary>Later som nettet er borte.</summary>
        public bool UtenNett { get; set; }

        /// <summary>Så lenge kommer ingen svar.</summary>
        public Task? Port { get; set; }

        /// <summary>Later som innloggingen er utløpt.</summary>
        public void Utlop() => _ = LoggUtAsync();

        // ---- Innlogging ----

        public bool ErInnlogget { get; private set; }
        public string? Konto => ErInnlogget ? "kari@example.com" : null;
        public event EventHandler? InnloggingEndret;

        public async Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
        {
            await Task.Delay(300, avbryt);
            ErInnlogget = true;
            InnloggingEndret?.Invoke(this, EventArgs.Empty);
        }

        public Task LoggUtAsync()
        {
            ErInnlogget = false;
            InnloggingEndret?.Invoke(this, EventArgs.Empty);
            return Task.CompletedTask;
        }

        // ---- Dataene ----

        private Kat Kategori(string id, string navn, string gruppe, decimal fordelt, decimal inn, decimal snitt, string? malType = null, decimal? mal = null, string? dato = null, string? notat = null)
        {
            var k = new Kat { Id = id, Navn = navn, Gruppe = gruppe, Inn = inn, Snitt = snitt == 0 ? null : snitt, MalType = malType, Mal = mal, MalDato = dato, Notat = notat, Nr = _kat.Count };
            _kat.Add(k);
            if (fordelt != 0)
            {
                _fordelt[(Naa, id)] = fordelt;
            }
            return k;
        }

        private void LagKonto(string id, string navn, string type, decimal saldo, decimal? bank, string? banknavn, bool med = true)
        {
            var k = new JsonObject { ["id"] = id, ["navn"] = navn, ["type"] = type, ["pa_budsjett"] = med, ["saldo"] = saldo, ["bank"] = banknavn, ["koblet"] = banknavn != null };
            if (bank != null)
            {
                k["saldo_bank"] = bank;
                k["saldo_tid"] = "2026-12-26T04:50:00Z";
            }
            _kontoer.Add(k);
        }

        private Trans Ny(string dato, string motpart, decimal belop, string? kategori, string konto = "c-bruk")
        {
            var t = new Trans { Id = "t" + _nr++, Dato = dato, Motpart = motpart, Tekst = motpart.ToUpperInvariant(), Belop = belop, Kategori = kategori, Konto = konto };
            _trans.Add(t);
            return t;
        }

        private static JsonObject Forslaget(params (string Id, string Navn)[] andre) => new JsonObject
        {
            ["kilde"] = "historikk",
            ["alternativer"] = new JsonArray(andre.Select(a => (JsonNode?)new JsonObject { ["id"] = a.Id, ["navn"] = a.Navn }).ToArray()),
        };

        private void Transaksjoner()
        {
            Ny("2026-12-22", "Matbutikken", -412.50m, "k-mat");
            Ny("2026-12-19", "Bakeriet", -89, "k-mat");
            Ny("2026-12-18", "Matbutikken", -734.20m, "k-mat");
            Ny("2026-12-15", "Torget Frukt og Grønt", -248, "k-mat");
            Ny("2026-12-12", "Matbutikken", -891.40m, "k-mat");
            Ny("2026-12-08", "Lavprismarkedet på Storsenteret", -1102.90m, "k-mat").Notat = "Storhandel til jul";
            Ny("2026-12-03", "Matbutikken", -822, "k-mat");
            Ny("2026-12-21", "Kafé Hjørnet", -186, "k-kafe");
            Ny("2026-12-16", "Pizzeria Prøve", -524, "k-kafe", "c-kort");
            Ny("2026-12-11", "Kafé Hjørnet", -142, "k-kafe");
            Ny("2026-12-05", "Restaurant Fjordgløtt", -498, "k-kafe", "c-kort");
            Ny("2026-12-01", "Utleier", -11000, "k-husleie", "c-regning");
            Ny("2026-12-14", "Strømselskapet", -900, "k-strom", "c-regning");
            Ny("2026-12-05", "Nettleverandøren", -445, "k-nett", "c-regning");
            Ny("2026-12-07", "Mobilselskapet", -399, "k-nett", "c-regning");
            Ny("2026-12-09", "Bysykkel", -99, "k-transport");
            Ny("2026-12-02", "Kollektivtrafikken", -814, "k-transport");
            Ny("2026-12-13", "Klesbutikken", -349, "k-klar", "c-kort");
            Ny("2026-12-12", "Arbeidsgiver", 32500, "k-inntekt");
            Ny("2026-12-06", "Skattekontoret", 1240, "k-inntekt");
            Trans delt = Ny("2026-12-10", "Varehuset", -640, null);
            delt.Deler = new JsonArray(
                new JsonObject { ["id"] = "d1", ["kategori_id"] = "k-diverse", ["belop"] = -390, ["notat"] = "Lyspærer" },
                new JsonObject { ["id"] = "d2", ["kategori_id"] = "k-klar", ["belop"] = -250 });
            Trans over = Ny("2026-12-13", "Til bufferkonto", -1000, null);
            over.Overforing = "c-buffer";

            // Til gjennomgang: tre med forslag og ett uten kategori
            Trans a = Ny("2026-12-24", "Blomsterbutikken", -299, "k-diverse");
            a.Godkjent = false;
            a.Forslag = Forslaget(("k-kafe", "Kafé/restaurant"));
            a.Forslag["ny_kategori"] = "Gaver";
            a.Detalj = "Gaver";
            Trans b = Ny("2026-12-23", "Kollektivtrafikken", -42, "k-transport");
            b.Godkjent = false;
            b.Forslag = Forslaget();
            Trans c = Ny("2026-12-23", "Bysykkel", -35, "k-transport");
            c.Godkjent = false;
            c.Forslag = Forslaget();
            Trans d = Ny("2026-12-24", "Nettbutikken Alt Mulig", -349, null);
            d.Godkjent = false;

            Trans faktura = Ny("2026-12-17", "Kortselskapet", -1850, null, "c-regning");
            faktura.Venter = true;
            faktura.Deler = new JsonArray(
                new JsonObject { ["id"] = "f1", ["kategori_id"] = "k-ferie", ["belop"] = -1200 },
                new JsonObject { ["id"] = "f2", ["kategori_id"] = "k-diverse", ["belop"] = -650 });

            // 17 måneder bakover, likt hver gang
            var tilfeldig = new Random(7);
            for (int m = 1; m <= 17; m++)
            {
                DateOnly maned = new DateOnly(2026, 12, 1).AddMonths(-m);
                string Dag(int dag) => maned.AddDays(dag - 1).ToString("yyyy-MM-dd");
                decimal Rundt(decimal snitt, double spredning) => -Math.Round(snitt * (decimal)(1 - spredning + tilfeldig.NextDouble() * 2 * spredning), 0);
                Ny(Dag(12), "Arbeidsgiver", maned.Month == 6 ? 44800 : m > 8 ? 31200 : 32500, "k-inntekt");
                Ny(Dag(1), "Utleier", m > 12 ? -10600 : -11000, "k-husleie", "c-regning");
                Ny(Dag(14), "Strømselskapet", Rundt(maned.Month is >= 5 and <= 9 ? 780 : 1500, 0.2), "k-strom", "c-regning");
                Ny(Dag(5), "Nettleverandøren", -445, "k-nett", "c-regning");
                Ny(Dag(7), "Mobilselskapet", -399, "k-nett", "c-regning");
                foreach (int dag in new[] { 3, 9, 15, 21, 27 })
                {
                    Ny(Dag(dag), dag == 15 ? "Lavprismarkedet på Storsenteret" : "Matbutikken", Rundt(1160, 0.35), "k-mat");
                }
                Ny(Dag(6), "Kafé Hjørnet", Rundt(320, 0.4), "k-kafe");
                Ny(Dag(19), "Restaurant Fjordgløtt", Rundt(1050, 0.5), "k-kafe", "c-kort");
                Ny(Dag(2), "Kollektivtrafikken", -814, "k-transport");
                Ny(Dag(23), "Klesbutikken", Rundt(740, 0.7), "k-klar", "c-kort");
                Ny(Dag(17), "Varehuset", Rundt(610, 0.6), "k-diverse");
                if (maned.Month is 2 or 8)
                {
                    Ny(Dag(1), "Forsikringsselskapet", -6720, "k-forsikring", "c-regning");
                }
                if (maned.Month == 7)
                {
                    Ny(Dag(8), "Feriehuset", -16400, "k-ferie");
                }
            }
            foreach (IGrouping<(string, string), (string Maned, string Kat, decimal Belop)> g in Deler().Where(x => string.CompareOrdinal(x.Maned, Naa) < 0).GroupBy(x => (x.Maned, x.Kat)))
            {
                if (g.Key.Item2 != "k-inntekt")
                {
                    _fordelt[g.Key] = Math.Ceiling(-g.Sum(x => x.Belop) / 100) * 100;
                }
            }
        }

        /// <summary>Et tall i JSON kan være lagret som int, double eller tekst; dette leser alle.</summary>
        private static decimal? Tall(JsonNode? n) => n == null ? null : decimal.Parse(n.ToJsonString(), System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture);

        private static string Maned(string dato) => dato[..7] + "-01";

        private IEnumerable<(string Maned, string Kat, decimal Belop)> Deler() => _trans.SelectMany(t => t.Deler.Count > 0
            ? t.Deler.Select(d => (Maned(t.Dato), (string?)d!["kategori_id"] ?? "", Tall(d["belop"])!.Value))
            : new[] { (Maned(t.Dato), t.Kategori ?? "", t.Belop) }).Where(x => x.Item2.Length > 0);

        private decimal Sum(string maned) => _fordelt.Where(f => f.Key.Maned == maned).Sum(f => f.Value);
        private decimal Fordelt(string maned, string kat) => _fordelt.GetValueOrDefault((maned, kat));
        private decimal Brukt(string maned, string kat) => Deler().Where(d => d.Maned == maned && d.Kat == kat).Sum(d => d.Belop);

        private decimal Tilgjengelig(string maned, Kat k)
        {
            if (string.CompareOrdinal(maned, Naa) < 0)
            {
                return Fordelt(maned, k.Id) + Brukt(maned, k.Id);
            }
            decimal inn = maned == Naa ? k.Inn : Math.Max(0, Tilgjengelig(DateOnly.Parse(maned).AddMonths(-1).ToString("yyyy-MM-dd"), k));
            return inn + Fordelt(maned, k.Id) + Brukt(maned, k.Id);
        }

        private decimal? Behov(string maned, Kat k) => k.MalType switch
        {
            "manedlig" => Math.Max(0, (k.Mal ?? 0) - Fordelt(maned, k.Id)),
            "saldo" => Math.Max(0, (k.Mal ?? 0) - Tilgjengelig(maned, k)),
            "innen_dato" => Math.Max(0, Math.Round(((k.Mal ?? 0) - Tilgjengelig(maned, k)) / 7)),
            _ => null,
        };

        // ---- Tjenesten ----

        public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null, IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
        {
            await Task.Delay(40, avbryt);
            if (Port is Task port)
            {
                await port.WaitAsync(avbryt);
            }
            if (UtenNett)
            {
                throw new SupabaseFeil("Uten nett", null, true, null, new HttpRequestException(HttpRequestError.ConnectionError));
            }
            if (!ErInnlogget)
            {
                throw new SupabaseFeil("Ikke logget inn", 401, false);
            }
            string handling = sti.StartsWith(Rot, StringComparison.Ordinal) ? sti[Rot.Length..] : "";
            JsonObject b = json == null ? new JsonObject() : JsonNode.Parse(json)!.AsObject();
            lock (_laas)
            {
                return (Les(handling, b) ?? Skriv(handling, b)).ToJsonString();
            }
        }

        private JsonNode? Les(string handling, JsonObject b)
        {
            string maned = (string?)b["maned"] ?? Naa;
            switch (handling)
            {
                case "stempel": return new JsonObject { ["s"] = "prove" };
                case "oversikt": return Oversikten(maned);
                case "kategorier": return Kategoriene();
                case "transaksjoner": return Lista(b);
                case "skjulte_kontoer": return new JsonObject { ["kontoer"] = Kopi(_skjulte) };
                case "koblinger": return new JsonObject { ["koblinger"] = _koblinger.DeepClone() };
                case "regler": return new JsonObject { ["regler"] = _regler.DeepClone() };
                case "planlagte": return new JsonObject { ["planlagte"] = _planlagte.DeepClone() };
                case "planlagte_kjor": return new JsonObject { ["fort"] = 0 };
                case "flytt_forslag":
                    return new JsonObject { ["forslag"] = (string?)b["kategori_id"] == "k-mat" ? new JsonObject { [_trans.First(t => t.Motpart == "Bakeriet").Id] = "k-kafe" } : new JsonObject() };
                case "banker":
                    return JsonNode.Parse("""
                        {"banker":[{"navn":"Eksempelbanken","beta":false,"maks_dager":180},{"navn":"Prøvebanken","beta":false,"maks_dager":180},{"navn":"Fjellbanken","beta":true,"maks_dager":90},
                        {"navn":"Kystbanken","beta":false,"maks_dager":180},{"navn":"Sparebanken Øst for Skogen og Omegn","beta":false,"maks_dager":180}]}
                        """);
                case "koble": return new JsonObject { ["url"] = "https://example.com/prove" };
                case "plan": return Planen();
                case "historikk": return Historikken((int?)b["maneder"] ?? 18);
                case "inntekter": return Inntektene(maned);
                case "pengealder_historikk":
                    int[] dager = { 12, 13, 13, 15, 14, 17, 18, 21, 20, 22, 24, 23, 26, 27, 27, 29, 30, 31 };
                    return new JsonObject { ["alder"] = new JsonArray(dager.Select((d, n) => (JsonNode?)new JsonObject { ["maned"] = new DateOnly(2025, 7, 1).AddMonths(n).ToString("yyyy-MM-dd"), ["dager"] = d }).ToArray()) };
                case "undergrupper":
                    return JsonNode.Parse("""{"undergrupper":[{"detalj":"Gaver","antall":9,"sum":-3120,"snitt_mnd":260},{"detalj":"Verktøy og hus","antall":6,"sum":-2480,"snitt_mnd":205},{"detalj":"Frisør","antall":4,"sum":-1960,"snitt_mnd":165}]}""");
                case "prognose": return Prognosen((string?)b["til"] ?? "2027-12-01");
                case "prognose_historikk": return Prognosehistorikk((string?)b["kategori_id"]);
            }
            return null;
        }

        private static JsonArray Kopi(IEnumerable<JsonObject> rader) => new JsonArray(rader.Select(r => (JsonNode?)r.DeepClone()).ToArray());

        private JsonNode Oversikten(string maned)
        {
            bool Uten(Trans t) => t.Kategori == null && t.Overforing == null && t.Deler.Count == 0;
            int uten = _trans.Count(Uten), ikke = _trans.Count(t => !t.Godkjent && !Uten(t));
            decimal inntekt = Deler().Where(d => d.Maned == maned && d.Kat == "k-inntekt").Sum(d => d.Belop);
            decimal klar = string.CompareOrdinal(maned, Naa) < 0 ? 0 : 4200 + _sumVedStart - _fordelt.Where(f => string.CompareOrdinal(f.Key.Maned, Naa) >= 0 && string.CompareOrdinal(f.Key.Maned, maned) <= 0).Sum(f => f.Value);
            var grupper = new JsonArray();
            foreach ((string id, string navn, int nr) in _grupper)
            {
                grupper.Add(new JsonObject
                {
                    ["id"] = id, ["navn"] = navn, ["sortering"] = nr,
                    ["kategorier"] = new JsonArray(_kat.Where(k => k.Gruppe == id && !k.Skjult && k.Spesial != "inntekt").Select(k => (JsonNode?)new JsonObject
                    {
                        ["id"] = k.Id, ["navn"] = k.Navn, ["spesial"] = k.Spesial, ["kort_konto_id"] = k.KortKonto, ["fordelt"] = Fordelt(maned, k.Id), ["aktivitet"] = Brukt(maned, k.Id),
                        ["tilgjengelig"] = Tilgjengelig(maned, k), ["mal_type"] = k.MalType, ["mal_belop"] = k.Mal, ["mal_dato"] = k.MalDato, ["mal_behov"] = Behov(maned, k), ["snitt12"] = k.Snitt, ["notat"] = k.Notat,
                    }).ToArray()),
                });
            }
            return new JsonObject
            {
                ["maned"] = maned, ["klar_til_fordeling"] = klar, ["inntekt_maned"] = inntekt, ["ukategorisert"] = uten, ["ikke_godkjent"] = ikke, ["til_gjennomgang"] = uten + ikke,
                ["grupper"] = grupper, ["kontoer"] = Kopi(_kontoer), ["pengealder"] = 31, ["koblinger"] = _koblinger.DeepClone(),
                ["til_gode"] = new JsonObject { ["navn"] = "Til gode for felles", ["kategori_id"] = "k-diverse", ["belop"] = 860, ["betalt"] = 400, ["fast"] = null },
                ["skylder_buffer"] = new JsonObject { ["navn"] = "Felles skylder Buffer", ["kategori_id"] = "k-buffer", ["belop"] = 1240, ["betalt"] = 0, ["fast"] = 400 },
            };
        }

        private JsonNode Kategoriene() => new JsonObject
        {
            ["grupper"] = new JsonArray(_grupper.Where(g => g.Id != "g-kort").Select(g => (JsonNode?)new JsonObject { ["id"] = g.Id, ["navn"] = g.Navn, ["sortering"] = g.Nr, ["skjult"] = false }).ToArray()),
            ["kategorier"] = new JsonArray(_kat.Select(k => (JsonNode?)new JsonObject
            {
                ["id"] = k.Id, ["navn"] = k.Navn, ["gruppe_id"] = k.Gruppe, ["gruppe"] = _grupper.First(g => g.Id == k.Gruppe).Navn, ["spesial"] = k.Spesial, ["skjult"] = k.Skjult,
                ["mal_type"] = k.MalType, ["mal_belop"] = k.Mal, ["mal_dato"] = k.MalDato, ["notat"] = k.Notat, ["sortering"] = k.Nr,
            }).ToArray()),
        };

        private string? Navn(string? kat) => _kat.FirstOrDefault(k => k.Id == kat)?.Navn;
        private string? Kontonavn(string? id) => (string?)_kontoer.FirstOrDefault(k => (string?)k["id"] == id)?["navn"];

        private JsonNode Lista(JsonObject f)
        {
            IEnumerable<Trans> l = _trans;
            bool Paa(string felt) => (bool?)f[felt] == true;
            if ((string?)f["konto_id"] is string konto) l = l.Where(t => t.Konto == konto);
            if ((string?)f["maned"] is string maned) l = l.Where(t => Maned(t.Dato) == Maned(maned));
            if ((string?)f["for_dato"] is string for_) l = l.Where(t => string.CompareOrdinal(t.Dato, for_) < 0);
            if ((string?)f["kategori_id"] is string kat) l = l.Where(t => t.Kategori == kat || t.Deler.Any(d => (string?)d!["kategori_id"] == kat));
            if (Paa("ikke_godkjent")) l = l.Where(t => !t.Godkjent);
            if (Paa("ukategorisert")) l = l.Where(t => t.Kategori == null && t.Overforing == null && t.Deler.Count == 0);
            if (Paa("venter_faktura")) l = l.Where(t => t.Venter);
            if ((string?)f["sok"] is { Length: > 0 } sok) l = l.Where(t => (t.Motpart + " " + t.Tekst + " " + t.Notat).Contains(sok, StringComparison.CurrentCultureIgnoreCase));
            l = l.OrderByDescending(t => t.Dato, StringComparer.Ordinal).ThenBy(t => t.Id, StringComparer.Ordinal).Skip((int?)f["offset"] ?? 0).Take((int?)f["limit"] ?? 500);
            return new JsonObject
            {
                ["transaksjoner"] = new JsonArray(l.Select(t => (JsonNode?)new JsonObject
                {
                    ["id"] = t.Id, ["konto_id"] = t.Konto, ["konto"] = Kontonavn(t.Konto), ["dato"] = t.Dato, ["belop"] = t.Belop, ["motpart"] = t.Motpart, ["tekst"] = t.Tekst, ["notat"] = t.Notat,
                    ["kategori_id"] = t.Kategori, ["kategori"] = Navn(t.Kategori), ["overforing_konto_id"] = t.Overforing, ["overforing_konto"] = Kontonavn(t.Overforing), ["godkjent"] = t.Godkjent,
                    ["kilde"] = t.Kilde, ["deler"] = t.Deler.DeepClone(), ["forslag"] = t.Forslag?.DeepClone(), ["detalj"] = t.Detalj, ["venter_faktura"] = t.Venter,
                }).ToArray()),
            };
        }

        private JsonNode Planen()
        {
            var snitt = new JsonArray();
            string[] siste = { "2026-11-01", "2026-10-01", "2026-09-01" };
            foreach (Kat k in _kat.Where(k => !k.Skjult))
            {
                snitt.Add(new JsonObject { ["id"] = k.Id, ["navn"] = k.Navn, ["gruppe"] = k.Gruppe, ["spesial"] = k.Spesial, ["snitt_mnd"] = -Math.Round(siste.Sum(m => Brukt(m, k.Id)) / 3, 2) });
            }
            return new JsonObject
            {
                ["snitt"] = snitt,
                ["gjeld"] = new JsonArray(new JsonObject { ["id"] = "c-lan", ["navn"] = "Billån", ["type"] = "lan", ["rente"] = 6.95, ["saldo"] = -86400 },
                    new JsonObject { ["id"] = "c-kort", ["navn"] = "Kredittkort", ["type"] = "kredittkort", ["rente"] = 22.9, ["saldo"] = -2350.5 }),
                ["mal"] = _mal.DeepClone(),
            };
        }

        private JsonNode Historikken(int antall)
        {
            List<string> m = Enumerable.Range(0, antall).Select(n => new DateOnly(2026, 12, 1).AddMonths(n - antall + 1).ToString("yyyy-MM-dd")).ToList();
            var utgifter = new JsonArray();
            foreach (IGrouping<(string Maned, string Kat), (string Maned, string Kat, decimal Belop)> g in Deler().Where(d => d.Kat != "k-inntekt" && m.Contains(d.Maned)).GroupBy(d => (d.Maned, d.Kat)))
            {
                utgifter.Add(new JsonObject { ["maned"] = g.Key.Maned, ["kategori"] = Navn(g.Key.Kat), ["sum"] = -g.Sum(x => x.Belop) });
            }
            var inntekt = new JsonArray();
            var netto = new JsonArray();
            decimal formue = -38000;
            foreach (string x in m)
            {
                decimal lonn = _trans.Where(t => Maned(t.Dato) == x && t.Motpart == "Arbeidsgiver").Sum(t => t.Belop);
                inntekt.Add(new JsonObject { ["maned"] = x, ["hvem"] = "Kari", ["sum"] = lonn });
                inntekt.Add(new JsonObject { ["maned"] = x, ["hvem"] = "Annet", ["sum"] = x.EndsWith("-06-01", StringComparison.Ordinal) ? 6200 : x == Naa ? 1240 : 0 });
                formue += lonn + Deler().Where(d => d.Maned == x && d.Kat != "k-inntekt").Sum(d => d.Belop) - 3400;
                netto.Add(new JsonObject { ["maned"] = x, ["sum"] = Math.Round(formue) });
            }
            return new JsonObject { ["maneder"] = new JsonArray(m.Select(x => (JsonNode?)x).ToArray()), ["utgifter"] = utgifter, ["inntekt"] = inntekt, ["nettoformue"] = netto };
        }

        private JsonNode Inntektene(string maned)
        {
            var mottatt = new JsonArray(_trans.Where(t => Maned(t.Dato) == Maned(maned) && t.Kategori == "k-inntekt").Select(t => (JsonNode?)new JsonObject { ["id"] = t.Id, ["navn"] = t.Motpart, ["dato"] = t.Dato, ["belop"] = t.Belop, ["fast"] = t.Motpart == "Arbeidsgiver" }).ToArray());
            bool naa = Maned(maned) == Naa;
            return new JsonObject
            {
                ["mottatt"] = mottatt,
                ["ikke_med"] = naa && _trans.All(t => t.Id != "t-vipps") ? new JsonArray(new JsonObject { ["id"] = "t-vipps", ["navn"] = "Tilbake for konsertbilletter", ["dato"] = "2026-12-20", ["belop"] = 450, ["fast"] = false }) : new JsonArray(),
                ["ventes"] = new JsonArray(),
            };
        }

        private JsonNode Prognosen(string til)
        {
            var maneder = new JsonArray();
            decimal samlet = 4200;
            for (DateOnly d = new DateOnly(2027, 1, 1); string.CompareOrdinal(d.ToString("yyyy-MM-dd"), til) <= 0; d = d.AddMonths(1))
            {
                string m = d.ToString("yyyy-MM-dd");
                bool innEndret = _endretPrognose.TryGetValue(m + "|", out decimal inn);
                inn = innEndret ? inn : d.Month == 6 ? 44800 : 32500;
                var poster = new JsonArray();
                decimal ut = 0;
                foreach (Kat k in _kat.Where(k => k.Spesial == null && !k.Skjult && k.Id != "k-tilbake"))
                {
                    decimal belop = k.MalType == "manedlig" ? k.Mal!.Value : k.Id == "k-ferie" ? 2300 : k.Id == "k-buffer" ? 1000 : k.Id == "k-strom" && d.Month is >= 5 and <= 9 ? 780 : k.Snitt ?? 0;
                    bool endret = _endretPrognose.TryGetValue(m + "|" + k.Id, out decimal ny);
                    belop = endret ? ny : belop;
                    ut += belop;
                    var p = new JsonObject { ["id"] = k.Id, ["navn"] = k.Navn, ["gruppe"] = _grupper.First(g => g.Id == k.Gruppe).Navn, ["belop"] = belop, ["kilde"] = endret ? "endret" : k.MalType == "manedlig" ? "mal" : "snitt", ["kan_angres"] = false };
                    p["grunn"] = endret ? "Satt av deg 26.12.2026." : k.Id == "k-strom" ? "Regnet av strømregningene fra i fjor." : k.MalType == "manedlig" ? "Månedsmålet du har satt." : "Snittet av de siste tolv månedene.";
                    if (k.Id == "k-ferie")
                    {
                        p["mal_belop"] = 30000;
                        p["spart"] = 16000;
                    }
                    poster.Add(p);
                }
                samlet += inn - ut;
                maneder.Add(new JsonObject { ["maned"] = m, ["inn"] = inn, ["inn_endret"] = innEndret, ["inn_videre"] = false, ["inn_kan_angres"] = false, ["ut"] = ut, ["til_overs"] = inn - ut, ["samlet"] = samlet, ["poster"] = poster });
            }
            var strom = new JsonArray(Enumerable.Range(1, 12).Select(n => (JsonNode?)new JsonObject { ["maned"] = $"2027-{n:00}-01", ["belop"] = n is >= 5 and <= 9 ? 780 : _kat.First(k => k.Id == "k-strom").Snitt ?? 0 }).ToArray());
            return new JsonObject { ["maneder"] = maneder, ["egne"] = new JsonObject { ["k-strom"] = strom } };
        }

        private JsonNode Prognosehistorikk(string? kat)
        {
            if (kat == null)
            {
                return new JsonObject { ["rader"] = new JsonArray(_trans.Where(t => t.Motpart == "Arbeidsgiver").OrderByDescending(t => t.Dato, StringComparer.Ordinal).Take(6).Select(t => (JsonNode?)new JsonObject { ["navn"] = t.Motpart, ["dato"] = t.Dato, ["belop"] = t.Belop }).ToArray()) };
            }
            if (kat == "k-ferie")
            {
                return JsonNode.Parse("""{"turer":true,"rader":[{"navn":"Feriehuset ved sjøen","dato":"2026-07-08","belop":16400}]}""")!;
            }
            return new JsonObject
            {
                ["rader"] = new JsonArray(Enumerable.Range(1, 6).Select(n => new DateOnly(2026, 12, 1).AddMonths(-n).ToString("yyyy-MM-dd")).Select(m => (JsonNode?)new JsonObject { ["dato"] = m, ["belop"] = -Brukt(m, kat) }).ToArray()),
            };
        }

        // ---- Endringer, bare i minnet ----

        private JsonNode Skriv(string handling, JsonObject b)
        {
            string maned = (string?)b["maned"] ?? Naa;
            string? id = (string?)b["id"];
            decimal Kr(string felt) => Tall(b[felt]) ?? 0;
            HashSet<string> ider = (b["ids"] as JsonArray)?.Select(x => (string)x!).ToHashSet() ?? new HashSet<string>();
            if (id != null)
            {
                ider.Add(id);
            }
            switch (handling)
            {
                case "fordel":
                    _fordelt[(maned, (string)b["kategori_id"]!)] = Kr("belop");
                    break;
                case "fordel_flere":
                    foreach (KeyValuePair<string, JsonNode?> f in b["belop"]!.AsObject())
                    {
                        _fordelt[(maned, f.Key)] = Tall(f.Value)!.Value;
                    }
                    break;
                case "flytt":
                    string fra = (string)b["fra_kategori_id"]!, til = (string)b["til_kategori_id"]!;
                    _fordelt[(maned, fra)] = Fordelt(maned, fra) - Kr("belop");
                    _fordelt[(maned, til)] = Fordelt(maned, til) + Kr("belop");
                    break;
                case "auto_fordel":
                case "fordel_smart":
                case "fordel_ki":
                    foreach (Kat k in _kat.Where(k => k.Spesial == null && !k.Skjult))
                    {
                        string forrige = DateOnly.Parse(maned).AddMonths(-1).ToString("yyyy-MM-dd");
                        decimal ny = (string?)b["modus"] switch
                        {
                            "forrige" => Fordelt(forrige, k.Id),
                            "brukt_forrige" => -Brukt(forrige, k.Id),
                            _ => Fordelt(maned, k.Id) + Math.Max(Behov(maned, k) ?? 0, -Tilgjengelig(maned, k)),
                        };
                        _fordelt[(maned, k.Id)] = Math.Max(Fordelt(maned, k.Id), ny);
                    }
                    break;
                case "sett_kategori":
                    foreach (Trans t in _trans.Where(t => ider.Contains(t.Id)))
                    {
                        t.Kategori = (string?)b["kategori_id"];
                        t.Godkjent = t.Kategori != null;
                        t.Forslag = null;
                    }
                    if (ider.Contains("t-vipps"))
                    {
                        Ny("2026-12-20", "Tilbake for konsertbilletter", 450, "k-inntekt").Id = "t-vipps";
                    }
                    if ((bool?)b["husk"] == true)
                    {
                        _regler.Add(new JsonObject { ["id"] = "r" + _nr++, ["monster"] = (string?)b["motpart"], ["kategori"] = Navn((string?)b["kategori_id"]) });
                    }
                    break;
                case "godkjenn":
                    foreach (Trans t in _trans.Where(t => ider.Contains(t.Id)))
                    {
                        t.Godkjent = true;
                    }
                    break;
                case "transaksjon_lagre":
                    Trans rad = _trans.FirstOrDefault(t => t.Id == id) ?? Ny(Naa, "", 0, null).Med(t =>
                    {
                        t.Id = (string?)b["ny_id"] ?? t.Id;
                        t.Kilde = "manuell";
                    });
                    rad.Konto = (string?)b["konto_id"] ?? rad.Konto;
                    rad.Dato = (string?)b["dato"] ?? rad.Dato;
                    rad.Belop = Kr("belop");
                    rad.Motpart = (string?)b["motpart"];
                    rad.Tekst = (string?)b["tekst"];
                    rad.Notat = (string?)b["notat"];
                    rad.Kategori = (string?)b["kategori_id"];
                    rad.Overforing = (string?)b["overforing_konto_id"];
                    rad.Deler = (b["deler"] as JsonArray)?.DeepClone().AsArray() ?? new JsonArray();
                    rad.Forslag = null;
                    rad.Godkjent = true;
                    return new JsonObject { ["ok"] = true, ["id"] = rad.Id };
                case "transaksjon_slett":
                    _trans.RemoveAll(t => ider.Contains(t.Id) && t.Kilde != "bank");
                    break;
                case "kategori_lagre":
                    Kat? kat = _kat.FirstOrDefault(k => k.Id == id);
                    if (kat == null)
                    {
                        kat = new Kat { Id = (string?)b["ny_id"] ?? "k" + _nr++, Nr = _kat.Count };
                        _kat.Add(kat);
                    }
                    kat.Navn = (string?)b["navn"] ?? kat.Navn;
                    kat.Gruppe = (string?)b["gruppe_id"] ?? kat.Gruppe;
                    kat.Skjult = (bool?)b["skjult"] ?? false;
                    kat.MalType = (string?)b["mal_type"];
                    kat.Mal = Tall(b["mal_belop"]);
                    kat.MalDato = (string?)b["mal_dato"];
                    kat.Notat = (string?)b["notat"];
                    return new JsonObject { ["ok"] = true, ["id"] = kat.Id };
                case "gruppe_lagre":
                    string gruppe = (string?)b["ny_id"] ?? "g" + _nr++;
                    _grupper.Add((gruppe, (string?)b["navn"] ?? "", 5));
                    return new JsonObject { ["ok"] = true, ["id"] = gruppe };
                case "konto_lagre":
                    KontoLagre(b, id);
                    break;
                case "avstem":
                    if (_kontoer.FirstOrDefault(k => (string?)k["id"] == (string?)b["konto_id"]) is JsonObject konto)
                    {
                        konto["saldo"] = Kr("saldo");
                    }
                    break;
                case "regel_slett": Fjern(_regler, ider); break;
                case "kobling_slett": Fjern(_koblinger, ider); break;
                case "langtidsmal_slett": Fjern(_mal, ider); break;
                case "planlagt_slett": Fjern(_planlagte, ider); break;
                case "langtidsmal_lagre": Lagre(_mal, b, id); break;
                case "planlagt_lagre": Lagre(_planlagte, b, id); break;
                case "prognose_sett":
                    string nokkel = maned + "|" + (string?)b["kategori_id"];
                    if (b["belop"] == null)
                    {
                        _endretPrognose.Remove(nokkel);
                    }
                    else
                    {
                        _endretPrognose[nokkel] = Kr("belop");
                    }
                    break;
            }
            return new JsonObject { ["ok"] = true };
        }

        private void KontoLagre(JsonObject b, string? id)
        {
            JsonObject? k = _kontoer.Concat(_skjulte).FirstOrDefault(x => (string?)x["id"] == id);
            if (k == null)
            {
                LagKonto((string?)b["ny_id"] ?? "c" + _nr++, (string?)b["navn"] ?? "", (string?)b["type"] ?? "annet", Tall(b["startsaldo"]) ?? 0, null, null, (bool?)b["pa_budsjett"] ?? true);
                return;
            }
            foreach (string felt in new[] { "navn", "type", "pa_budsjett" })
            {
                k[felt] = b[felt]?.DeepClone();
            }
            bool lukket = (bool?)b["lukket"] == true;
            if (lukket && _kontoer.Remove(k))
            {
                _skjulte.Add(k);
            }
            else if (!lukket && _skjulte.Remove(k))
            {
                k["saldo"] ??= 0;
                _kontoer.Add(k);
            }
        }

        private static void Fjern(JsonArray l, HashSet<string> ider)
        {
            foreach (JsonNode? n in l.Where(x => ider.Contains((string)x!["id"]!)).ToList())
            {
                l.Remove(n);
            }
        }

        private void Lagre(JsonArray l, JsonObject b, string? id)
        {
            var ny = (JsonObject)b.DeepClone();
            ny["id"] = id ?? (string?)b["ny_id"] ?? "n" + _nr++;
            int nr = l.ToList().FindIndex(x => (string?)x!["id"] == (string?)ny["id"]);
            if (nr >= 0)
            {
                l[nr] = ny;
            }
            else
            {
                l.Add(ny);
            }
        }
    }
}
