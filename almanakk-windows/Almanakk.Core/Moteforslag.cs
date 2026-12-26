using System.Net.Http;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>En spørreundersøkelse: «Når passer det?». Folk svarer på nettsiden uten innlogging.</summary>
public sealed record Moteforslag
{
    public sealed record Tidspunkt(Guid Id, DateTimeOffset Start, DateTimeOffset Slutt, string? Hold, string? HoldKalender);
    public sealed record Svarrad(Guid Id, string Navn, string? Epost, IReadOnlyDictionary<string, string> Svar, string? Kommentar, DateTimeOffset Oppdatert, bool? Godkjent);
    public sealed record Invitert(string Epost, string? Navn);

    public required Guid Id { get; init; }
    public required string Token { get; init; }
    public string Tittel { get; init; } = "";
    public string? Beskrivelse { get; init; }
    public string? Sted { get; init; }
    public int VarighetMin { get; init; } = 60;
    /// <summary>«e-post|kalender-id».</summary>
    public string? Kalender { get; init; }
    public string Status { get; init; } = "apen";
    public Guid? ValgtTid { get; init; }
    public string? HendelseId { get; init; }
    public DateTimeOffset? Frist { get; init; }
    public IReadOnlyList<Invitert> Inviterte { get; init; } = [];
    public DateTimeOffset Oppdatert { get; init; }
    /// <summary>Tidligste først.</summary>
    public IReadOnlyList<Tidspunkt> Tider { get; init; } = [];
    public IReadOnlyList<Svarrad> Svar { get; init; } = [];

    private const string Nettside = "https://torsparhell.github.io/kal-pdabl66y/almanakk/forslag/";
    internal static string LagLenke(string token) => Nettside + "?t=" + token;
    public string Lenke => LagLenke(Token);
    public bool Aapen => Status == "apen";
    public bool Avgjort => Status == "avgjort";
    public Tidspunkt? Valgt => Tider.FirstOrDefault(t => t.Id == ValgtTid);

    public bool ErInvitert(Svarrad s) => !string.IsNullOrEmpty(s.Epost) && Inviterte.Any(i => i.Epost.Equals(s.Epost, StringComparison.OrdinalIgnoreCase));
    /// <summary>Svarte med e-post uten å være invitert. Tor velger om de skal få invitasjonen.</summary>
    public bool VenterPaaTor(Svarrad s) => !string.IsNullOrEmpty(s.Epost) && !ErInvitert(s) && s.Godkjent == null;
    public IReadOnlyList<Svarrad> NyePaaLenken => Svar.Where(VenterPaaTor).OrderBy(s => s.Oppdatert).ToList();

    /// <summary>«ja», «kanskje», «nei» eller null.</summary>
    public static string? SvarPaa(Svarrad s, Tidspunkt t) =>
        s.Svar.GetValueOrDefault(t.Id.ToString("D")) ?? s.Svar.GetValueOrDefault(t.Id.ToString("D").ToUpperInvariant());

    /// <summary>De som får invitasjonen: inviterte, og godkjente fra lenken som ikke har svart nei på tiden.</summary>
    public List<Deltaker> Gjester(Tidspunkt t, IReadOnlySet<string> mine) =>
        Inviterte.Select(i => new Deltaker(i.Epost, i.Navn))
            .Concat(Svar.Where(s => (ErInvitert(s) || s.Godkjent == true) && !string.IsNullOrEmpty(s.Epost) && SvarPaa(s, t) != "nei").Select(s => new Deltaker(s.Epost!, s.Navn)))
            .Where(d => d.Epost != "" && !mine.Contains(d.Id)).DistinctBy(d => d.Id).ToList();

    public (int Ja, int Kanskje, int Nei) Telling(Tidspunkt t)
    {
        int N(string hva) => Svar.Count(s => SvarPaa(s, t) == hva);
        return (N("ja"), N("kanskje"), N("nei"));
    }
    /// <summary>«3 ja, 1 kanskje».</summary>
    public string Tellingstekst(Tidspunkt t) => Telling(t) is var c ? $"{c.Ja} ja" + (c.Kanskje > 0 ? $", {c.Kanskje} kanskje" : "") : "";

    /// <summary>Tiden flest kan. «Kanskje» teller halvt.</summary>
    public Tidspunkt? Beste
    {
        get
        {
            double P(Tidspunkt t) => Telling(t) is var c ? c.Ja + c.Kanskje / 2.0 : 0;
            return Tider.MaxBy(P) is { } b && P(b) > 0 ? b : null;
        }
    }

    public string StatusTekst => Status switch { "avgjort" => "Avgjort", "avlyst" => "Avlyst", _ => Svar.Count == 0 ? "Venter på svar" : Svar.Count + " har svart" };

    /// <summary>«tir. 12., ons. 13.» på telefonens korte liste.</summary>
    public string KortSvar(Svarrad s)
    {
        string? Dager(string hva) => Tider.Where(t => SvarPaa(s, t) == hva).Select(t => Norsk.Dato(t.Start, "EEE d.")).ToList() is { Count: > 0 } l ? string.Join(", ", l) : null;
        return Dager("ja") ?? (Dager("kanskje") is { } k ? "Kanskje " + k : "Kan ikke");
    }

    /// <summary>«Har ikke svart: …» for en åpen undersøkelse, eller null.</summary>
    public string? HarIkkeSvart
    {
        get
        {
            var svart = Svar.Select(s => s.Epost?.ToLowerInvariant()).ToHashSet();
            var mangler = Inviterte.Where(i => !svart.Contains(i.Epost.ToLowerInvariant())).Select(i => string.IsNullOrEmpty(i.Navn) ? i.Epost : i.Navn).ToList();
            return Aapen && mangler.Count > 0 ? "Har ikke svart: " + string.Join(", ", mangler) : null;
        }
    }

    public static string Varighet(int m) => m < 60 ? $"{m} min" : m % 60 == 0 ? $"{m / 60} t" : m % 60 == 30 ? $"{m / 60},5 t" : $"{m / 60} t {m % 60} min";

    /// <summary>Et utkast i e-postprogrammet. Tor sender selv.</summary>
    public string Epostutkast => "mailto:" + string.Join(",", Inviterte.Select(i => Uri.EscapeDataString(i.Epost).Replace("%40", "@")))
        + "?subject=" + Uri.EscapeDataString("Når passer det? " + Tittel) + "&body=" + Uri.EscapeDataString(
            $"Hei!\r\n\r\nJeg prøver å finne en tid for «{Tittel}». Kryss av for tidene som passer deg her:\r\n{Lenke}\r\n\r\nDet tar under ett minutt og krever ingen innlogging.\r\n\r\nHilsen Tor");

    internal static Moteforslag? Les(JsonNode? r)
    {
        static Guid? G(JsonNode? n, string felt) => Guid.TryParse(n.Str(felt), out var g) ? g : null;
        if (G(r, "id") is not { } id || r.Str("token") is not { } token) return null;
        return new()
        {
            Id = id, Token = token, Tittel = r.Str("tittel") ?? "", Beskrivelse = r.Str("beskrivelse"), Sted = r.Str("sted"), VarighetMin = r.Heltall("varighet_min") ?? 60,
            Kalender = r.Str("kalender"), Status = r.Str("status") ?? "apen", ValgtTid = G(r, "valgt_tid"), HendelseId = r.Str("hendelse"), Frist = r.Tid("frist"),
            Oppdatert = r.Tid("oppdatert") ?? default,
            Inviterte = r.Rader("inviterte").Select(i => i.Str("epost") is { } e ? new Invitert(e, i.Str("navn")) : null).OfType<Invitert>().ToList(),
            Tider = r.Rader("tider").Select(t => G(t, "id") is { } tid && t.Tid("start") is { } s && t.Tid("slutt") is { } e ? new Tidspunkt(tid, s, e, t.Str("hold"), t.Str("hold_kalender")) : null)
                .OfType<Tidspunkt>().OrderBy(t => t.Start).ToList(),
            Svar = r.Rader("svar").Select(s => G(s, "id") is { } sid ? new Svarrad(sid, s.Str("navn") ?? "", s.Str("epost"),
                (s.Felt("svar") as JsonObject)?.Where(p => p.Value is JsonValue v && v.TryGetValue(out string? _)).ToDictionary(p => p.Key, p => p.Value!.GetValue<string>()) ?? [],
                s.Str("kommentar"), s.Tid("oppdatert") ?? default, s.Bool("godkjent")) : null).OfType<Svarrad>().OrderBy(s => s.Oppdatert).ToList(),
        };
    }
}

public sealed class Forslagsfeil(string melding, Exception? indre = null) : Exception(melding, indre);

/// <summary>Skjemaet for en ny spørreundersøkelse, i tre steg: Hva, Når og Hvem.</summary>
public sealed class NyttForslag
{
    public static readonly IReadOnlyList<int> Varigheter = [15, 30, 45, 60, 90, 120, 180];
    public const string FristFeil = "Svarfristen må være fram i tid og før den første foreslåtte tiden.";

    private readonly Func<DateTimeOffset> _naa;
    private int _varighet = 60, _fra = 8, _til = 17;

    public NyttForslag(string? kalender, Func<DateTimeOffset>? klokke = null)
    {
        _naa = klokke ?? (() => DateTimeOffset.Now);
        KalenderNokkel = kalender;
        Uke = Tid.Mandag(Tid.LeggTilDager(_naa(), 1));
        Frist = Tid.LeggTilDager(_naa(), 3);
    }

    public string Tittel { get; set; } = "";
    public string Beskrivelse { get; set; } = "";
    public string Sted { get; set; } = "";
    public string? KalenderNokkel { get; set; }
    public bool HoldAv { get; set; } = true;
    public bool HarFrist { get; set; }
    public DateTimeOffset Frist { get; set; }
    public List<Tidsrom> Tider { get; private set; } = [];
    public List<Deltaker> Inviterte { get; } = [];
    public string NyGjest { get; set; } = "";
    public DateTimeOffset Uke { get; set; }
    public bool Helg { get; set; }
    public int FraKl { get => _fra; set => _fra = Math.Clamp(value, 6, _til - 2); }
    public int TilKl { get => _til; set => _til = Math.Clamp(value, _fra + 2, 23); }

    /// <summary>Tidene som alt er valgt, får den nye varigheten.</summary>
    public int VarighetMin
    {
        get => _varighet;
        set { _varighet = value; Tider = Tider.Select(t => new Tidsrom(t.Start, t.Start.AddMinutes(value))).ToList(); }
    }

    public IReadOnlyList<DateTimeOffset> Dager => Enumerable.Range(0, Helg ? 7 : 5).Select(n => Tid.LeggTilDager(Tid.Mandag(Uke), n)).ToList();

    /// <summary>Klikk i uka: halvtimen legges til eller tas bort. Gir false når tiden har vært.</summary>
    public bool Klikk(DateTimeOffset dag, double timer)
    {
        var start = Timeblokk.KlikketTid(timer, dag);
        if (Tider.FindIndex(t => t.Start <= start && t.Slutt > start) is >= 0 and var i) { Tider.RemoveAt(i); return true; }
        if (start <= _naa()) return false;
        LeggTil([new(start, start.AddMinutes(_varighet))]);
        return true;
    }

    public void LeggTil(IEnumerable<Tidsrom> tider) => Tider = Tider.Concat(tider).DistinctBy(t => t.Start).OrderBy(t => t.Start).ToList();

    /// <summary>«Finn ledige tider» i uka som vises.</summary>
    public int FinnLedige(Kalenderlager lager)
    {
        var fra = Tid.Maks(_naa(), Tid.LeggTilDager(Tid.Mandag(Uke), -1));
        var funnet = LedigeTider(lager.Hendelser, _varighet, fra, 7, _fra, _til, !Helg, 6);
        LeggTil(funnet);
        return funnet.Count;
    }

    /// <summary>Halvtimessteg, høyst to per dag: ett før og ett etter kl. 12. Heldagshendelser teller ikke som opptatt.</summary>
    public static List<Tidsrom> LedigeTider(Func<DateTimeOffset, IReadOnlyList<Hendelse>> hendelser, int varighetMin, DateTimeOffset fra, int dager = 14, int fraKl = 8, int tilKl = 16, bool hverdager = true, int antall = 6)
    {
        var ut = new List<Tidsrom>();
        for (int n = 1; n <= dager && ut.Count < antall; n++)
        {
            var dag = Tid.LeggTilDager(Tid.DagStart(fra), n);
            if (hverdager && Tid.Ukedagsindeks(dag) >= 5) continue;
            var opptatt = hendelser(dag).Where(h => !h.HeleDagen).ToList();
            var (t, grense, formiddag, funnet) = (Tid.Kl(dag, fraKl), Tid.Kl(dag, tilKl), false, 0);
            while (t.AddMinutes(varighetMin) <= grense && funnet < 2)
            {
                var slutt = t.AddMinutes(varighetMin);
                bool etter = Tid.Lokal(t).Hour >= 12;
                if (!opptatt.Any(h => h.Start < slutt && h.Slutt > t) && (funnet == 0 || (etter && formiddag)))
                {
                    ut.Add(new(t, slutt));
                    funnet++;
                    formiddag = !etter;
                    t = Tid.Maks(slutt, Tid.Kl(dag, 12));
                }
                else t = t.AddMinutes(30);
            }
        }
        return ut.Take(antall).ToList();
    }

    /// <summary>Legger til en hel adresse. Gir feilteksten når den ikke er hel, ellers null.</summary>
    public string? LeggTilGjest(string tekst, string? navn = null)
    {
        if (tekst.Trim() == "") return null;
        if (Deltaker.HelAdresse(tekst) is not { } e) return Deltaker.UgyldigTekst(tekst);
        if (Inviterte.All(d => d.Id != e.ToLowerInvariant())) Inviterte.Add(new(e, string.IsNullOrEmpty(navn) ? null : navn));
        NyGjest = "";
        return null;
    }

    public bool FristOk => !HarFrist || (Frist > _naa() && (Tider.Count == 0 || Frist <= Tider[0].Start));

    /// <summary>Steg 1 er Når, 2 er Hvem og 3 er «Lag forslag».</summary>
    public bool KanGaaTil(int steg) => steg <= 0 || (Tittel.Trim() != "" && (steg == 1 || (Tider.Count > 0 && (steg == 2 || (!string.IsNullOrEmpty(KalenderNokkel) && FristOk)))));

    public string Oppsummering => $"{Norsk.Antall(Tider.Count, "tid", "tider")} · {Moteforslag.Varighet(_varighet)} · {(Inviterte.Count == 0 ? "alle med lenken" : Norsk.Antall(Inviterte.Count, "invitert", "inviterte"))}";
}

/// <summary>Spørreundersøkelsene (tabellene mote_forslag, mote_forslag_tider og mote_forslag_svar).</summary>
public sealed class Forslagslager
{
    private sealed record Laget(Guid Utkast, string? Hendelse);
    private static readonly Dictionary<string, string> Tilbake = new() { ["Prefer"] = "return=representation" };

    private readonly ISupabase _server;
    private readonly Kalenderlager _lager;
    private readonly Oppsettsynk _oppsett;
    private readonly string _lagetFil;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private DateTimeOffset _sist;
    private Task? _henting;

    public Forslagslager(ISupabase server, Kalenderlager lager, Oppsettsynk oppsett, string mappe, Func<DateTimeOffset>? klokke = null, Func<TimeSpan, CancellationToken, Task>? vent = null)
    {
        (_server, _lager, _oppsett) = (server, lager, oppsett);
        _lagetFil = Path.Combine(mappe, "moteforslag-laget.json");
        _naa = klokke ?? (() => DateTimeOffset.Now);
        _vent = vent ?? Task.Delay;
    }

    public event Action? Endret;
    public IReadOnlyList<Moteforslag> Alle { get; private set; } = [];
    /// <summary>I sidemenyen: de åpne, og de som er endret siste to uker.</summary>
    public IReadOnlyList<Moteforslag> IMenyen => Alle.Where(f => f.Aapen || f.Oppdatert > _naa().AddDays(-14)).ToList();
    public bool Laster { get; private set; }
    public bool Jobber { get; private set; }
    public string? Feil { get; private set; }
    public void LukkFeil() { Feil = null; Endret?.Invoke(); }
    public Moteforslag? Finn(Guid id) => Alle.FirstOrDefault(f => f.Id == id);
    private IReadOnlySet<string> Mine => _lager.Kontoer.Select(k => k.Epost.ToLowerInvariant()).ToHashSet();
    /// <summary>Tallet i «Lag møtet og send invitasjon til 3».</summary>
    public int AntallGjester(Moteforslag f, Moteforslag.Tidspunkt t) => f.Gjester(t, Mine).Count;

    /// <summary>Valgene når Tor trykker «Velg» på en tid. Verdien er om invitasjonen sendes.</summary>
    public IReadOnlyList<Knappevalg<bool>> Valg(Moteforslag f, Moteforslag.Tidspunkt t) => AntallGjester(f, t) is > 0 and var n
        ? [new($"Lag møtet og send invitasjon til {n}", true), new("Lag møtet uten å sende", false)] : [new("Lag møtet", false)];
    public const string AvlysTekst = "Avlys og fjern «Holdt av»-tidene", SlettTekst = "Slett undersøkelsen og alle svarene";

    // ---- Hente ----

    public Task HentVedVisningAsync() => _henting is { IsCompleted: false } h ? h : _naa() - _sist < TimeSpan.FromSeconds(10) ? Task.CompletedTask : HentAsync();

    public async Task HentAsync()
    {
        // En henting som er i gang, kan ha startet før endringen: vent, og hent så på nytt
        if (_henting is { IsCompleted: false } h) await h;
        if (_henting is { IsCompleted: false } andre) { await andre; return; }
        await (_henting = HentNaaAsync());
    }

    private async Task HentNaaAsync()
    {
        if (!_server.ErInnlogget) { Alle = []; Endret?.Invoke(); return; }
        Laster = true;
        Endret?.Invoke();
        try
        {
            var svar = await Send(HttpMethod.Get, "mote_forslag?select=*,tider:mote_forslag_tider(*),svar:mote_forslag_svar(id,navn,epost,svar,kommentar,oppdatert,godkjent)&order=opprettet.desc&limit=200");
            Alle = svar.Rader().Select(Moteforslag.Les).OfType<Moteforslag>().ToList();
            _sist = _naa();
            Feil = null;
        }
        catch (Forslagsfeil f) { Feil = f.Message; }
        finally { Laster = false; Endret?.Invoke(); }
    }

    private async Task<JsonNode?> Send(HttpMethod metode, string sti, JsonNode? kropp = null, bool tilbake = false)
    {
        for (bool igjen = false; ; igjen = true)
            try { return Js.Les(await _server.SendAsync(metode, "rest/v1/" + sti, kropp?.ToJsonString(Js.Valg), tilbake ? Tilbake : null)); }
            catch (SupabaseFeil f)
            {
                // Utløpt nøkkel: kallet ble ikke utført, så det er trygt å prøve én gang til
                if (!igjen && f.Status == 401 && (f.Raa?.Contains("PGRST303") == true || f.Raa?.Contains("JWT expired") == true)) { await _vent(TimeSpan.FromSeconds(2), CancellationToken.None); continue; }
                throw new Forslagsfeil(f.UtenNett ? f.Message
                    : f.Status is 401 or 403 ? "Innloggingen for «Finn et tidspunkt» har gått ut. Logg inn på nytt under Innstillinger → Synk."
                    : f.Status >= 500 ? $"Tjenesten svarer ikke akkurat nå (feilkode {f.Status})." : $"Serveren avviste endringen (feilkode {f.Status}).", f);
            }
    }

    /// <summary>Kjører én handling om gangen, og viser feilen. Gir standardverdien når den feilet eller en annen er i gang.</summary>
    private async Task<T?> Kjor<T>(Func<Task<T>> jobb)
    {
        if (Jobber) return default;
        Jobber = true;
        Feil = null;
        Endret?.Invoke();
        try { return await jobb(); }
        catch (Exception e) when (e is Forslagsfeil or GoogleFeil) { Feil = e.Message; return default; }
        finally { Jobber = false; Endret?.Invoke(); }
    }

    // ---- Opprette ----

    public Task<Moteforslag?> OpprettAsync(NyttForslag n) => Kjor<Moteforslag?>(async () =>
    {
        if (!_server.ErInnlogget) throw new Forslagsfeil("Logg inn under Innstillinger → Synk for å bruke «Finn et tidspunkt» (samme konto som Gjøreliste).");
        // En adresse som står igjen i feltet, tas med. Er den ikke hel, stoppes det her i stedet for at personen glemmes
        if (n.LeggTilGjest(n.NyGjest) is { } ugyldig) throw new Forslagsfeil(ugyldig);
        if (!n.KanGaaTil(3)) throw new Forslagsfeil(n.FristOk ? "Fyll ut tittel, tider og kalender først." : NyttForslag.FristFeil);
        var maal = _lager.Kalender(n.KalenderNokkel) ?? throw new Forslagsfeil("Fant ingen kalender å lage møtet i.");
        var rad = new JsonObject
        {
            ["tittel"] = n.Tittel.Trim(), ["beskrivelse"] = n.Beskrivelse, ["sted"] = n.Sted, ["varighet_min"] = n.VarighetMin,
            ["arrangor"] = _lager.Konto(maal.KontoId)?.Navn is { Length: > 0 } navn && !navn.Contains('@') ? navn : "Tor Sparhell",
            ["inviterte"] = new JsonArray(n.Inviterte.Select(d =>
            {
                var o = new JsonObject { ["epost"] = d.Epost };
                if (!string.IsNullOrEmpty(d.Navn)) o["navn"] = d.Navn;
                return (JsonNode?)o;
            }).ToArray()),
        };
        string? kalender = _oppsett.TilServer(maal.Id);
        if (kalender != null) rad["kalender"] = kalender;
        if (n.HarFrist) rad["frist"] = Js.Iso(n.Frist);
        var laget = (await Send(HttpMethod.Post, "mote_forslag", rad, tilbake: true)).Rader().FirstOrDefault();
        if (!Guid.TryParse(laget.Str("id"), out var id) || laget.Str("token") is not { } token) throw new Forslagsfeil("Fikk ikke forslaget tilbake.");

        // Tidene holdes av i kalenderen, så de ikke blir tatt mens folk svarer
        var tider = n.Tider.OrderBy(t => t.Start).ToList();
        var hold = await Task.WhenAll(tider.Select(async t =>
        {
            if (!n.HoldAv) return null;
            var u = new Utkast
            {
                Tittel = "Holdt av: " + n.Tittel.Trim(), Start = t.Start, Slutt = t.Slutt, Sted = n.Sted, Varsel = -1,
                Notat = "Foreslått tid i en spørreundersøkelse. Fjernes når tiden er bestemt.\n\nSvar: " + Moteforslag.LagLenke(token),
            };
            try
            {
                if (await _lager.LagreAsync(u, maal, Omfang.Alle, send: false) is not { } hid || _lager.Hendelse(hid) is not { } h) return null;
                if (!Kalenderlager.ErLokal(hid)) return h;
                // Bare i køen uten nett: koblingen til forslaget ville manglet, og holdet aldri blitt fjernet
                await _lager.SlettAsync(h, Omfang.DenneBare, send: false);
                return null;
            }
            catch (GoogleFeil) { return null; }
        }));
        try
        {
            await Send(HttpMethod.Post, "mote_forslag_tider", new JsonArray(tider.Select((t, i) => (JsonNode?)new JsonObject
            {
                ["forslag"] = id.ToString("D"), ["start"] = Js.Iso(t.Start), ["slutt"] = Js.Iso(t.Slutt),
                ["hold"] = hold[i]?.HendelseId, ["hold_kalender"] = hold[i] == null ? null : kalender,
            }).ToArray()));
        }
        catch (Forslagsfeil)
        {
            // Uten tider er forslaget ubrukelig: rydd det og holdene bort
            foreach (var h in hold.OfType<Hendelse>())
                try { await _lager.SlettAsync(h, Omfang.DenneBare, send: false); } catch (GoogleFeil) { }
            try { await Send(HttpMethod.Delete, "mote_forslag?id=eq." + id); } catch (Forslagsfeil) { }
            throw;
        }
        await HentAsync();
        for (int i = 0; i < 2 && Finn(id) == null; i++) { await _vent(TimeSpan.FromSeconds(1.5), CancellationToken.None); await HentAsync(); }
        if (Finn(id) is not { } f) throw new Forslagsfeil("Forslaget er laget, men lista kunne ikke hentes. Lag det ikke på nytt – oppdater lista.");
        int mangler = n.HoldAv ? hold.Count(h => h == null) : 0;
        if (mangler > 0) Feil = (mangler == 1 ? "Én" : mangler.ToString()) + " av tidene ble ikke holdt av i kalenderen. Forslaget er laget og lenken virker.";
        return f;
    });

    // ---- Avgjøre, avlyse og slette ----

    private Dictionary<string, Laget> LesLaget() => Js.LesFil<Dictionary<string, Laget>>(_lagetFil) ?? [];
    private void Husk(string nokkel, Laget? l)
    {
        var alle = LesLaget();
        if (l == null) alle.Remove(nokkel); else alle[nokkel] = l;
        Js.SkrivFil(_lagetFil, alle);
    }
    private static string Nokkel(Moteforslag f, Moteforslag.Tidspunkt t) => f.Id + "." + t.Id;

    /// <summary>Lager møtet på den valgte tiden. Gir id-en til hendelsen, så skjermen kan vise den.</summary>
    public Task<string?> AvgjorAsync(Moteforslag f, Moteforslag.Tidspunkt tid, bool send) => Kjor<string?>(async () =>
    {
        // Finnes ikke kalenderen her, spørres det ikke stille om en annen: møtet skal ligge der Tor bestemte
        if (f.Kalender is { } fast && (_oppsett.FraServer(fast) is not { } lokal || _lager.Kalender(lokal) == null))
            throw new Forslagsfeil("Kalenderen møtet skal ligge i, finnes ikke på denne PC-en. Velg tiden på iPhone eller Mac.");
        var maal = (f.Kalender is { } k ? _lager.Kalender(_oppsett.FraServer(k)) : null) ?? _lager.Standard ?? throw new Forslagsfeil("Fant ingen kalender å lage møtet i.");
        var laget = LesLaget();
        string nokkel = Nokkel(f, tid);
        // Er tiden alt valgt på en annen enhet, ville et møte til og en ny invitasjon gått ut herfra
        string? status = (await Send(HttpMethod.Get, "mote_forslag?select=status&id=eq." + f.Id)).Rader().FirstOrDefault().Str("status");
        if (status != "apen" && !(status == "avgjort" && laget.ContainsKey(nokkel)))
        {
            await HentAsync();
            throw new Forslagsfeil(status switch
            {
                null => "Undersøkelsen er slettet på en annen enhet.",
                "avgjort" => "Tiden er alt valgt på en annen enhet. Ingenting ble laget eller sendt.",
                _ => "Undersøkelsen er avlyst på en annen enhet. Ingenting ble laget eller sendt.",
            });
        }
        if (f.Tider.FirstOrDefault(t => t.Id != tid.Id && laget.GetValueOrDefault(Nokkel(f, t))?.Hendelse is { } hid && _lager.Hendelse(hid) != null) is { } annen)
            throw new Forslagsfeil($"Møtet er alt laget {Norsk.Dato(annen.Start, "EEEE d. MMMM")}. Velg den tiden, eller slett møtet i kalenderen først.");
        // Møtet først, så statusen, og holdene til slutt. Feiler noe underveis, står resten som før
        string? id;
        if (laget.GetValueOrDefault(nokkel) is { Hendelse: { } finnes }) id = _lager.Hendelse(finnes) != null ? finnes : null;
        else
        {
            var gjester = f.Gjester(tid, Mine);
            // Samme id ved nytt forsøk, også om appen ble lukket midt i: aldri to møter og to invitasjoner
            var uid = laget.GetValueOrDefault(nokkel)?.Utkast ?? Guid.NewGuid();
            Husk(nokkel, new(uid, null));
            var u = new Utkast { Id = uid, Tittel = f.Tittel, Start = tid.Start, Slutt = tid.Slutt, Sted = f.Sted ?? "", Notat = f.Beskrivelse ?? "", Deltakere = gjester.TilListe(), Varsel = -1 };
            id = await _lager.LagreAsync(u, maal, Omfang.Alle, send && gjester.Count > 0);
            Husk(nokkel, new(uid, id ?? ""));
        }
        var rad = new JsonObject { ["status"] = "avgjort", ["valgt_tid"] = tid.Id.ToString("D"), ["oppdatert"] = Js.Iso(_naa()) };
        string? hendelse = _lager.Hendelse(id) is { } e && !Kalenderlager.ErLokal(e.HendelseId) ? e.HendelseId : null;
        if (hendelse != null) rad["hendelse"] = hendelse;
        await Send(HttpMethod.Patch, "mote_forslag?id=eq." + f.Id, rad);
        Husk(nokkel, null);
        int staar = await FjernHoldAsync(f);
        Bytt(f with { Status = "avgjort", ValgtTid = tid.Id, HendelseId = hendelse ?? f.HendelseId });
        await HentOgSiFraAsync(staar);
        return id;
    });

    private void Bytt(Moteforslag ny) { Alle = Alle.Select(f => f.Id == ny.Id ? ny : f).ToList(); Endret?.Invoke(); }

    private async Task HentOgSiFraAsync(int staar)
    {
        await HentAsync();
        if (staar > 0) Feil = staar == 1 ? "Én «Holdt av»-hendelse kunne ikke fjernes fra kalenderen. Slett den i kalenderen."
            : staar + " «Holdt av»-hendelser kunne ikke fjernes fra kalenderen. Slett dem i kalenderen.";
    }

    /// <summary>«Legg til» eller «Avvis» på en som svarte via lenken.</summary>
    public Task GodkjennAsync(Moteforslag.Svarrad s, bool ja) => Kjor(async () =>
    {
        await Send(HttpMethod.Patch, "mote_forslag_svar?id=eq." + s.Id, new JsonObject { ["godkjent"] = ja });
        await HentAsync();
        return true;
    });

    public Task AvlysAsync(Moteforslag f) => Kjor(async () =>
    {
        int staar = await FjernHoldAsync(f);
        await Send(HttpMethod.Patch, "mote_forslag?id=eq." + f.Id, new JsonObject { ["status"] = "avlyst", ["oppdatert"] = Js.Iso(_naa()) });
        await HentOgSiFraAsync(staar);
        return true;
    });

    /// <summary>Gir true når den er slettet, så skjermen kan lukke detaljene.</summary>
    public Task<bool> SlettAsync(Moteforslag f) => Kjor(async () =>
    {
        int staar = f.Aapen ? await FjernHoldAsync(f) : 0;
        await Send(HttpMethod.Delete, "mote_forslag?id=eq." + f.Id);
        Alle = Alle.Where(x => x.Id != f.Id).ToList();
        await HentOgSiFraAsync(staar);
        return true;
    });

    /// <summary>Fjerner «Holdt av»-hendelsene. Gir hvor mange som ble stående.</summary>
    private async Task<int> FjernHoldAsync(Moteforslag f)
    {
        var svar = await Task.WhenAll(f.Tider.Where(t => t.Hold != null).Select(async t =>
        {
            string? nokkel = t.HoldKalender is { } k ? _oppsett.FraServer(k) : _lager.Standard?.Id;
            // Kontoen finnes ikke her: la koblingen stå, så en annen enhet kan fjerne holdet
            if (nokkel == null || _lager.Kalender(nokkel) == null) return (Id: t.Id, Borte: false);
            var h = _lager.Hendelse(nokkel + "|" + t.Hold) ?? new Hendelse { KalenderNokkel = nokkel, HendelseId = t.Hold!, Start = t.Start, Slutt = t.Slutt };
            try { await _lager.SlettAsync(h, Omfang.DenneBare, send: false); return (Id: t.Id, Borte: true); }
            catch (GoogleFeil) { return (Id: t.Id, Borte: false); }
        }));
        var borte = svar.Where(s => s.Borte).Select(s => s.Id).ToList();
        if (borte.Count > 0)
            try { await Send(HttpMethod.Patch, $"mote_forslag_tider?id=in.({string.Join(",", borte)})", new JsonObject { ["hold"] = null }); } catch (Forslagsfeil) { }
        return svar.Length - borte.Count;
    }
}
