using Felles.Core;

namespace Almanakk.Core;

/// <summary>En endring som venter på å bli sendt til Google.</summary>
public sealed record Koendring
{
    public Guid Id { get; init; } = Guid.NewGuid();
    public bool Slett { get; init; }
    /// <summary>Hendelsen slik den skal bli. <see cref="Core.Utkast.Eksisterende"/> er slik Tor så den: bare forskjellen sendes.</summary>
    public Utkast? Utkast { get; init; }
    public string TilKalender { get; init; } = "";
    public Omfang Omfang { get; init; }
    /// <summary>Tor valgte uttrykkelig å gi deltakerne beskjed om akkurat denne endringen.</summary>
    public bool Send { get; init; }
    /// <summary>Id-en på skjermen til en ny hendelse Google ikke har svart på ennå.</summary>
    public string? MidlertidigId { get; init; }
    /// <summary>Id-en endringen vises med. En annen enn hendelsens egen når den er flyttet til en annen kalender.</summary>
    public string? VistId { get; init; }
    /// <summary>Det som skal slettes.</summary>
    public Hendelse? Hendelse { get; init; }
    public string? KlientId { get; init; }
    /// <summary>Et forsøk kan ha kommet fram uten at svaret gjorde det. Da slås ingenting nytt sammen med endringen.</summary>
    public bool Forsokt { get; init; }

    internal Hendelse? Gjelder => Slett ? Hendelse : Utkast?.Eksisterende;
    /// <summary>«Ny: «Middag»», til lista over det som ikke er sendt.</summary>
    [System.Text.Json.Serialization.JsonIgnore]
    public string Tekst => (Slett ? "Slettet" : MidlertidigId != null ? "Ny" : "Endret") + ": «" + (Slett ? Hendelse!.Tittel : Utkast!.Tittel == "" ? "Ny hendelse" : Utkast.Tittel) + "»";
}

public sealed partial class Kalenderlager
{
    private static readonly TimeSpan Angrefrist = TimeSpan.FromSeconds(6.5), Boblefrist = TimeSpan.FromSeconds(6), Levetid = TimeSpan.FromSeconds(120);

    private readonly Kolager _kolager;
    private List<Koendring> _ko => _kolager.Alt.Ko;
    private List<Koendring> _avviste => _kolager.Alt.Avviste;
    private Dictionary<string, EkteId> _ider => _kolager.Alt.Ider;
    private bool _sender, _paaNytt;
    private Guid? _sendesNaa;
    /// <summary>Øker når alt byttes ut (utlogging, annen konto): et svar som var på vei, hører ikke hjemme her lenger.</summary>
    private int _epoke, _skrevet;
    internal int Epoke => _epoke;
    private readonly HashSet<Guid> _holdt = [];
    private readonly Dictionary<string, DateTimeOffset> _nyligSlettet = [], _nyligLagret = [];
    private Guid? _serieHentesFor;

    internal static bool ErLokal(string id) => id[(id.LastIndexOf('|') + 1)..].StartsWith("lokal-", StringComparison.Ordinal);

    /// <summary>Endringer som ikke er sendt ennå.</summary>
    public int VenterPaaSending => _ko.Count;
    public int VenterFor(Guid konto) => _ko.Count(o => (o.Slett ? o.Hendelse!.KontoId : Kalender(o.TilKalender)?.KontoId ?? o.Utkast?.Eksisterende?.KontoId) == konto);
    /// <summary>Noe sendes akkurat nå, eller kan fortsatt angres.</summary>
    public bool Arbeider => _sender || _holdt.Count > 0 || _tpoHoldt.Count > 0;
    /// <summary>Endringene Google avviste. <see cref="ProvIgjenAsync"/> sender dem på nytt, også etter en omstart.</summary>
    public IReadOnlyList<Koendring> Avviste => _avviste;
    /// <summary>Alt som ikke er sendt, med tittel. Vises før Tor logger ut.</summary>
    public IReadOnlyList<string> IkkeSendt => [.. _ko.Select(o => o.Tekst), .. _avviste.Select(o => o.Tekst), .. _kolager.Alt.Tpo.Select(t => "Avvist vakt: " + t.Tekst)];
    internal IReadOnlyList<Koendring> Ko => _ko;

    /// <summary>Usant når Tor ikke er logget inn, eller er logget inn med en annen konto enn den køen hører til.</summary>
    public Func<bool>? KanSende { get; set; }
    private bool SendingErLov => KanSende?.Invoke() != false;

    private bool LesKo()
    {
        if (_kolager.Lest) return true;
        if (!_kolager.Les(out var nye)) return false;
        if (nye.Count > 0) { VisVentende(); Bygg(); }
        return true;
    }

    private void LagreKo() { LesKo(); _kolager.Skriv(); }

    private void Bytt(Guid id, Func<Koendring, Koendring> endring)
    {
        int i = _ko.FindIndex(o => o.Id == id);
        if (i < 0) return;
        _ko[i] = endring(_ko[i]);
        LagreKo();
    }

    private void TaUt(Guid id) { _ko.RemoveAll(o => o.Id == id); LagreKo(); }

    private void MerkSlettet(params string[] ider)
    {
        _egenEndring = _naa();
        foreach (string id in ider) _nyligSlettet[id] = _naa();
    }

    private void SettLagret(Hendelse h) { _alle[h.Id] = h; MerkLagret(h.Id); }
    private void MerkLagret(string id) { _nyligLagret[id] = _naa(); _egenEndring = _naa(); }

    private static void Rydd(Dictionary<string, DateTimeOffset> d, DateTimeOffset grense)
    {
        foreach (string id in d.Where(p => p.Value <= grense).Select(p => p.Key).ToList()) d.Remove(id);
    }

    /// <summary>Det som er slettet her, men som et svar på vei fra Google fortsatt kan ha med.</summary>
    private HashSet<string> SlettedeIder()
    {
        Rydd(_nyligSlettet, _naa() - Levetid);
        return [.. _nyligSlettet.Keys, .. _ko.Where(o => o.Slett).Select(o => o.Hendelse!.Id)];
    }

    private HashSet<string> LagretEtter(DateTimeOffset start)
    {
        Rydd(_nyligLagret, _naa() - Levetid);
        return _nyligLagret.Where(p => p.Value >= start.AddSeconds(-5)).Select(p => p.Key).ToHashSet();
    }

    private HashSet<string> VentendeIder()
    {
        return _ko.Where(o => !o.Slett && o.Id != _serieHentesFor).SelectMany(o => new[] { o.Utkast?.Eksisterende?.Id, o.VistId }).OfType<string>().ToHashSet();
    }

    // ---- Id-ene: en skjerm som sto åpen da svaret kom, har den gamle ----

    /// <summary>Id-en hendelsen har nå. Den samme når den ikke er byttet.</summary>
    public string Oversett(string id) => !_alle.ContainsKey(id) && _ider.TryGetValue(id, out var e) ? e.Id : id;

    /// <summary>Hendelsen med id-ene den har nå, og ellers slik skjermen hadde den.</summary>
    private Hendelse Gjeldende(Hendelse h) =>
        _alle.ContainsKey(h.Id) || !_ider.TryGetValue(h.Id, out var e) ? h : MedId(h, e);

    private static Hendelse MedId(Hendelse h, EkteId e)
    {
        int i = e.Id.LastIndexOf('|');
        return h with { KalenderNokkel = e.Id[..i], HendelseId = e.Id[(i + 1)..], SerieId = e.Serie };
    }

    /// <summary>Forekomsten av serien som begynner da. Id-en regnes ut når måneden ikke er hentet.</summary>
    private EkteId Forekomst(string kalender, string serie, DateTimeOffset start, bool heldag)
    {
        var h = _alle.Values.FirstOrDefault(h => h.SerieId == serie && h.KalenderNokkel == kalender
            && (heldag ? Tid.SammeDag(h.OpprinneligStart, start) : (h.OpprinneligStart - start).Duration() < TimeSpan.FromMinutes(1)));
        string hale = heldag ? Tid.Lokal(start).ToString("yyyyMMdd") : start.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'");
        return new(h?.Id ?? $"{kalender}|{serie}_{hale}", serie);
    }

    private void Husk(string fra, EkteId til)
    {
        if (fra == til.Id) return;
        _ider.Remove(til.Id);
        foreach (string k in _ider.Where(p => p.Value.Id == fra).Select(p => p.Key).ToList()) _ider[k] = til;
        _ider[fra] = til;
        while (_ider.Count > 500) _ider.Remove(_ider.Keys.First());
    }

    // ---- Det skjermen viser mens endringen venter ----

    /// <summary>Det Tor endret i <paramref name="u"/> fra <paramref name="grunnlag"/>, lagt oppå <paramref name="paa"/>.</summary>
    internal static Utkast Anvend(Utkast paa, Utkast u, Utkast grunnlag)
    {
        var ny = paa with { };
        if (u.Tittel != grunnlag.Tittel) ny.Tittel = u.Tittel;
        if (u.Sted != grunnlag.Sted) ny.Sted = u.Sted;
        if (u.Notat != grunnlag.Notat) ny.Notat = u.Notat;
        if (u.HeleDagen != grunnlag.HeleDagen || u.Start != grunnlag.Start || u.Slutt != grunnlag.Slutt) (ny.HeleDagen, ny.Start, ny.Slutt) = (u.HeleDagen, u.Start, u.Slutt);
        if (u.Varsel != grunnlag.Varsel) ny.Varsel = u.Varsel;
        if (!u.Deltakere.Equals(grunnlag.Deltakere)) ny.Deltakere = u.Deltakere;
        if (!Equals(u.Vedlegg, grunnlag.Vedlegg)) ny.Vedlegg = u.Vedlegg;
        if (u.Gjentakelse != null || u.GjentakelseHentet) (ny.Gjentakelse, ny.GjentakelseHentet) = (u.Gjentakelse, u.GjentakelseHentet);
        return ny;
    }

    private Hendelse Vist(Koendring op)
    {
        var u = op.Utkast!;
        var naa = u.Eksisterende == null ? null : Hendelse(op.VistId) ?? Hendelse(u.Eksisterende.Id) ?? u.Eksisterende;
        if (naa != null) u = Anvend(Utkast.Rediger(naa), u, Utkast.Rediger(u.Eksisterende!));
        string? video = naa?.Videolenke == Core.Hendelse.FinnVideolenke(naa?.Sted, naa?.Notat) ? null : naa?.Videolenke;
        return new()
        {
            KalenderNokkel = op.TilKalender,
            HendelseId = op.VistId![(op.VistId!.LastIndexOf('|') + 1)..],
            Tittel = u.Tittel == "" ? "Ny hendelse" : u.Tittel,
            Start = u.Start,
            Slutt = u.HeleDagen ? Tid.LeggTilDager(Tid.DagStart(u.Slutt), 1) : u.Slutt,
            HeleDagen = u.HeleDagen,
            Sted = u.Sted == "" ? null : u.Sted,
            Notat = u.Notat == "" ? null : u.Notat,
            SerieId = naa?.SerieId,
            Deltakere = u.Deltakere,
            Varsel = u.Varsel,
            Videolenke = video ?? Core.Hendelse.FinnVideolenke(u.Sted, u.Notat),
            Vedlegg = u.Vedlegg ?? naa?.Vedlegg,
            Paaminnelser = naa != null && u.Varsel == naa.Varsel ? naa.Paaminnelser : null,
        };
    }

    private void Vis(Koendring op)
    {
        var h = Vist(op);
        if (op.Utkast!.Eksisterende is { } e && e.Id != op.VistId) _alle.Remove(e.Id);
        _alle[h.Id] = h;
    }

    /// <summary>Legger det som venter oppå det som kom fra disken eller Google.</summary>
    private void VisVentende(Guid? utenom = null)
    {
        foreach (var op in _ko.Where(o => o.Id != utenom).ToList())
            if (op.Slett) _alle.Remove(op.Hendelse!.Id); else if (op.VistId != null) Vis(op);
    }

    // ---- Lagre ----

    private string? StoppGjest(Hendelse? h, Omfang omfang) => omfang == Omfang.DenneOgSenere && h?.MegSomGjest() != null
        ? "Du er invitert til møtet, så du kan ikke endre «denne og alle senere». Velg bare denne eller hele serien." : null;

    /// <summary>
    /// Lagrer og venter på Google. Uten nett havner endringen i køen, og hendelsen vises likevel. Brukes når svaret trengs
    /// («Finn et tidspunkt»). Gir id-en til hendelsen, eller null når serien ble hentet på nytt.
    /// </summary>
    public async Task<string?> LagreAsync(Utkast utkast, Kalender til, Omfang omfang, bool send)
    {
        var u = utkast with { };
        if (StoppGjest(u.Eksisterende, omfang) is { } nei) throw new GoogleFeil(GoogleFeiltype.Server, nei);
        await SendKoAsync();
        if (u.Eksisterende is { } e) u.Eksisterende = Gjeldende(e);
        bool forsokt = false;
        string klientId = GoogleKalender.KlientId(u.Id);
        if (SendingErLov && _kolager.Lest && (u.Eksisterende == null || !_ko.Any(o => HengerSammen(o, u.Eksisterende))))   // eldre endringer av den samme må først
        {
            int foer = _skrevet;
            try
            {
                var ekte = await LagreNettAsync(u, til, omfang, send, klientId);
                return ekte is { Serie: null } ? ekte.Id : u.Eksisterende == null ? til.Id + "|" + klientId : null;
            }
            catch (GoogleFeil f) when (f.BliIKoen) { forsokt = !f.AldriSendt || _skrevet != foer; }
            catch (GoogleFeil f) when (f.Type == GoogleFeiltype.LagretUlest && u.Eksisterende == null)
            {
                // Hendelsen ER laget. En feil her ville fått Tor til å lage den en gang til
                await HentPaaNyttAsync();
                return til.Id + "|" + klientId;
            }
        }
        return LeggIKo(u, til, omfang, send, forsokt);
    }

    /// <summary>
    /// Viser endringen med en gang og sender den i bakgrunnen. Avviser Google den, kommer banneret. Gir id-en hendelsen har på skjermen.
    /// </summary>
    /// <param name="send">Bare true når Tor har valgt en knapp som sier at deltakerne får beskjed.</param>
    public string LagreIBakgrunnen(Utkast utkast, Kalender til, Omfang omfang, bool send)
    {
        var u = utkast with { };
        if (u.Eksisterende is { } gammel)
        {
            if (StoppGjest(gammel, omfang) is { } nei) { MeldFeil(nei + " Ingenting er endret."); return gammel.Id; }
            // Ble hendelsen flyttet til en annen kalender mens skjemaet sto åpent, følger endringen den dit, om ikke Tor valgte en annen selv
            var naa = Gjeldende(gammel);
            if (til.Id == gammel.KalenderNokkel) til = Kalender(naa.KalenderNokkel) ?? til;
            u.Eksisterende = naa;
        }
        til = Kalender(MoteromTilKasserer(u, til.Id)) ?? til;
        // Et booket rom svarer ja. Har det sagt nei (dobbeltbooket), skal det ikke bli «Ja» ved neste endring
        var rom = Moterom.Select(r => r.KalenderId.ToLowerInvariant()).ToHashSet();
        if (u.Deltakere.Any(d => rom.Contains(d.Id)))
            u.Deltakere = u.Deltakere.Select(d => rom.Contains(d.Id) && d.Status is null or "needsAction" ? d with { Status = "accepted" } : d).TilListe();
        if (u.Eksisterende is { } e) FlyttetReisevarsel(e.Id, u.Start);
        string id = LeggIKo(u, til, omfang, send);
        Bak(SendKoAsync);
        return id;
    }

    private string LeggIKo(Utkast u, Kalender til, Omfang omfang, bool send, bool forsokt = false)
    {
        // En ny hendelse som ikke er sendt, vises som én også når den gjentas
        if (u.Eksisterende is { } e0 && ErLokal(e0.Id)) omfang = Omfang.Alle;
        Koendring op;
        if (u.Eksisterende is { } e && SisteUsendte(e, omfang, send) is >= 0 and var i)
        {
            // Samme hendelse endret to ganger før noe er sendt, med samme valg om å sende: én endring
            var g = _ko[i];
            op = g with { TilKalender = til.Id, Utkast = Anvend(g.Utkast!, u, Utkast.Rediger(e)) };
            op = op with { VistId = til.Id + "|" + (g.MidlertidigId != null ? "lokal-" + g.Id.ToString("D") : g.Utkast!.Eksisterende!.HendelseId) };
            if (g.MidlertidigId != null) op = op with { MidlertidigId = op.VistId };
            if (g.VistId != op.VistId) { _alle.Remove(g.VistId!); if (g.MidlertidigId != null) Husk(g.VistId!, new(op.VistId!, null)); }
            _ko[i] = op;
        }
        else
        {
            op = new Koendring { Utkast = u, TilKalender = til.Id, Omfang = omfang, Send = send, KlientId = GoogleKalender.KlientId(u.Id), Forsokt = forsokt };
            string id = til.Id + "|" + (u.Eksisterende?.HendelseId ?? "lokal-" + op.Id.ToString("D"));
            op = op with { VistId = id, MidlertidigId = u.Eksisterende == null ? id : null };
            _ko.Add(op);
        }
        Vis(op);
        _egenEndring = _naa();
        LagreKo();
        Bygg();
        return op.VistId!;
    }

    /// <summary>
    /// Endringen den nye kan skrives inn i. Aldri en med et annet valg om å sende, aldri en som kan ha kommet fram, og aldri en
    /// som sendes akkurat nå: da blir den nye en egen endring etterpå, med bare sitt innhold.
    /// </summary>
    private int SisteUsendte(Hendelse h, Omfang omfang, bool send)
    {
        int i = _ko.FindLastIndex(o => HengerSammen(o, h));
        if (i < 0 || _ko[i] is not { Slett: false } g || g.Forsokt || g.Send != send || _sendesNaa == g.Id) return -1;
        if (g.VistId != h.Id && g.Utkast!.Eksisterende?.Id != h.Id) return -1;   // en annen forekomst i samme serie
        return g.MidlertidigId != null || g.Omfang == omfang ? i : -1;
    }

    private static bool HengerSammen(Koendring o, Hendelse h) => o.VistId == h.Id || o.Gjelder is { } g && (g.Id == h.Id || (h.SerieId != null && g.SerieId == h.SerieId));
    private static bool HengerSammen(Koendring o, Koendring a) => (a.Gjelder is { } h && HengerSammen(o, h)) || (a.VistId is { } v && (o.VistId == v || o.Gjelder?.Id == v));

    private Koendring? SlettingSomDekker(Koendring op)
    {
        if (op.Slett || op.Utkast?.Eksisterende is not { } e) return null;
        // Et forsøk kan ha laget en ny serie eller en kopi på en annen konto. Den må fram først, ellers blir den liggende igjen
        if (op.Forsokt && (op.Omfang == Omfang.DenneOgSenere || Konto(op.TilKalender) != e.KontoId)) return null;
        return _ko.Find(s => s.Slett && (s.Hendelse!.Id == e.Id || s.Hendelse.Id == op.VistId)
            && (e.SerieId == null || s.Omfang == Omfang.Alle || s.Omfang == op.Omfang || (s.Omfang == Omfang.DenneOgSenere && op.Omfang == Omfang.DenneBare)));
    }

    private static Guid Konto(string kalender) => Guid.TryParse(kalender.Split('|')[0], out var g) ? g : Guid.Empty;

    // ---- Slette ----

    /// <summary>Sletter og venter på Google. Uten nett legges slettingen i køen.</summary>
    public async Task SlettAsync(Hendelse h, Omfang omfang, bool send)
    {
        h = Gjeldende(h);
        if (StoppGjest(h, omfang) is { } nei) throw new GoogleFeil(GoogleFeiltype.Server, nei);
        if (ErLokal(h.Id)) { FjernLokal(h, send); return; }   // før køen sendes, ellers lages den hos Google i samme øyeblikk
        await SendKoAsync();
        if (SendingErLov && _kolager.Lest && !_ko.Any(o => HengerSammen(o, h)))
        {
            try { await SlettNettAsync(h, omfang, send); return; }
            catch (GoogleFeil f) when (f.BliIKoen) { }
        }
        LeggSletting(h, omfang, send);
    }

    private void LeggSletting(Hendelse h, Omfang omfang, bool send)
    {
        _ko.Add(new() { Slett = true, Omfang = omfang, Send = send, Hendelse = h });
        LagreKo();
        MerkSlettet(h.Id);
        _alle.Remove(h.Id);
        Bygg();
    }

    private void FjernLokal(Hendelse h, bool send)
    {
        var ny = _ko.Find(o => o.MidlertidigId == h.Id);
        if (ny != null && (_sendesNaa == ny.Id))
        {
            _ko.RemoveAll(o => o.Id != ny.Id && !o.Slett && o.Utkast?.Eksisterende?.Id == h.Id);
            _ko.Add(new() { Slett = true, Send = send && ny.Send, Omfang = Omfang.Alle, Hendelse = h });
            MerkSlettet(h.Id);
        }
        else
        {
            _ko.RemoveAll(o => o.MidlertidigId == h.Id || o.Gjelder?.Id == h.Id);
            if (ny is { Forsokt: true, Utkast: { } u })
            {
                // Google kan ha laget den uten at svaret kom fram: slett den der også. Finnes den ikke, er det ingen feil
                var der = new Hendelse { KalenderNokkel = ny.TilKalender, HendelseId = ny.KlientId!, Tittel = u.Tittel, Start = u.Start, Slutt = u.Slutt, HeleDagen = u.HeleDagen };
                _ko.Add(new() { Slett = true, Send = send && ny.Send, Hendelse = der });
                MerkSlettet(der.Id);
                Bak(SendKoAsync);
            }
        }
        LagreKo();
        _alle.Remove(h.Id);
        Bygg();
    }

    /// <summary>
    /// «Angre» på en ny hendelse: fjerner akkurat den som ble laget, funnet på id-en den fikk, aldri på tittel og tid. Ingen får beskjed.
    /// </summary>
    /// <param name="id">Det <see cref="LagreIBakgrunnen"/> ga.</param>
    public void AngreNy(string id)
    {
        id = Oversett(id);
        var h = Hendelse(id);
        if (ErLokal(id))
        {
            if (_ko.Find(o => o.MidlertidigId == id) is { } op) FjernLokal(h ?? Vist(op), false);
            else if (_avviste.RemoveAll(o => o.MidlertidigId == id || o.Gjelder?.Id == id) > 0) { LagreKo(); Endret?.Invoke(); }
            return;
        }
        string? serie = _ider.Values.FirstOrDefault(e => e.Id == id)?.Serie ?? h?.SerieId;
        int i = id.LastIndexOf('|');
        h ??= new() { KalenderNokkel = id[..i], HendelseId = id[(i + 1)..], SerieId = serie, Tittel = "Ny hendelse" };
        foreach (var e in _alle.Values.Where(e => serie != null && e.SerieId == serie && e.KalenderNokkel == h.KalenderNokkel).ToList()) { _alle.Remove(e.Id); MerkSlettet(e.Id); }
        LeggSletting(h, serie == null ? Omfang.DenneBare : Omfang.Alle, false);
        Bak(SendKoAsync);
    }

    /// <summary>
    /// Sletter på skjermen med en gang. Google får beskjed når angrebobla er borte. Gjentas hendelsen eller har den
    /// deltakere, skal Tor først ha valgt i <see cref="SlettValg"/>.
    /// </summary>
    public void SlettIBakgrunnen(Hendelse h, Omfang omfang, bool send)
    {
        h = Gjeldende(h);
        if (StoppGjest(h, omfang) is { } nei) { MeldFeil(nei + " Ingenting er slettet."); return; }
        if (ErLokal(h.Id)) { FjernLokal(h, send); return; }
        if (_ko.Any(o => o.Slett && o.Hendelse!.Id == h.Id)) return;   // dobbelttrykk
        if (!KanEndres(h)) { MeldFeil($"«{h.Tittel}» ligger i en kalender du ikke kan endre herfra."); return; }
        var op = new Koendring { Slett = true, Omfang = omfang, Send = send, Hendelse = h };
        _ko.Add(op);
        LagreKo();
        string tvilling = Tvilling(h);
        var borte = _alle.Values.Where(e => e.Id == h.Id || Tvilling(e) == tvilling
            || (omfang != Omfang.DenneBare && h.SerieId != null && e.SerieId == h.SerieId && (omfang == Omfang.Alle || e.Start >= h.Start))).ToList();
        if (borte.Count == 0) borte.Add(h);
        foreach (var e in borte) { _alle.Remove(e.Id); FjernReisevarsel(e.Id); }
        MerkSlettet(borte.Select(e => e.Id).ToArray());
        Bygg();
        _holdt.Add(op.Id);
        var boble = new Angreboble("Hendelsen er slettet", () => AngreSlett(new(h.Tittel, op.Id, borte.TilListe())));
        Meldinger.Boble = boble;
        Bak(async () =>
        {
            await _vent(Angrefrist, CancellationToken.None);
            await VentPaaMikrofonAsync(boble);
            _holdt.Remove(op.Id);
            if (ReferenceEquals(Meldinger.Boble, boble)) Meldinger.Boble = null;
            await SendKoAsync();
        });
    }

    /// <summary>Bobla blir stående mens dette er sant. Skjermen svarer på om mikrofonen er i bruk, så «angre» aldri kommer for sent.</summary>
    public Func<bool>? HoldBoble { get; set; }

    private async Task VentPaaMikrofonAsync(Angreboble b)
    {
        while (ReferenceEquals(Meldinger.Boble, b) && HoldBoble?.Invoke() == true) await _vent(TimeSpan.FromSeconds(1), CancellationToken.None);
    }

    private void AngreSlett(SlettetHendelse s)
    {
        Meldinger.Boble = null;
        if (!_holdt.Remove(s.OpId)) return;
        TaUt(s.OpId);
        foreach (var h in s.Fjernet) { _alle[h.Id] = h; _nyligSlettet.Remove(h.Id); }
        _egenEndring = _naa();
        Bygg();
        Bak(SendKoAsync);
    }

    // ---- Sende ----

    /// <summary>
    /// Sender køen i rekkefølge. Stopper uten nett og fortsetter neste gang. En konto som må logges inn på nytt, holder bare
    /// igjen sine egne endringer.
    /// </summary>
    public async Task SendKoAsync()
    {
        if (_sender) { _paaNytt = true; return; }
        if (!LesKo() || _ko.Count == 0 || !SendingErLov) return;
        _sender = true;
        try { do _paaNytt = false; while (await RundeAsync() && _paaNytt); }
        finally { (_sender, _sendesNaa) = (false, null); }
        Bygg();
    }

    /// <summary>Usant når resten må vente på nettet.</summary>
    private async Task<bool> RundeAsync()
    {
        var (sett, staar, stengt) = (new HashSet<Guid>(), new List<Koendring>(), new HashSet<Guid>());
        int nede = 0, epoke = _epoke;
        void Vent(Koendring o) { sett.Add(o.Id); staar.Add(o); }
        while (_ko.FirstOrDefault(o => !sett.Contains(o.Id)) is { } op)
        {
            if (!SendingErLov) return false;
            Guid[] kontoer = op.Slett ? [op.Hendelse!.KontoId] : op.Utkast!.Eksisterende is { } e ? [Konto(op.TilKalender), e.KontoId] : [Konto(op.TilKalender)];
            if (_holdt.Contains(op.Id) || kontoer.Any(stengt.Contains) || staar.Any(s => HengerSammen(s, op))) { Vent(op); continue; }
            // Endret og så slettet før noe ble sendt: bare slettingen går, på hendelsen slik Google har den
            if (SlettingSomDekker(op) is { } s)
            {
                if (_holdt.Contains(s.Id)) { Vent(op); continue; }
                Bytt(s.Id, o => o with { Hendelse = op.Utkast!.Eksisterende });
                TaUt(op.Id);
                continue;
            }
            _sendesNaa = op.Id;
            try
            {
                if (await SendEnAsync(op)) TaUt(op.Id); else Vent(op);
            }
            catch (GoogleFeil f) when (f.Type is GoogleFeiltype.UtenNett or GoogleFeiltype.Travel) { return false; }
            catch (GoogleFeil f) when (f.Type is GoogleFeiltype.MaaLoggeInn or GoogleFeiltype.ManglerTilgang)
            {
                Vent(op);
                // Med to kontoer er det ukjent hvem av dem det gjelder
                if (kontoer.Distinct().Count() == 1) { stengt.Add(kontoer[0]); TrengerInnlogging = TrengerInnlogging.Append(kontoer[0]).ToHashSet(); }
            }
            catch (GoogleFeil f) when (f.BliIKoen) { Vent(op); if (++nede == 3) return false; }
            catch (GoogleFeil f) { if (epoke == _epoke) await AvvisAsync(op, f, Beskriv(f)); }
            catch (OperationCanceledException) { return false; }
            catch (Exception f) { if (epoke == _epoke) await AvvisAsync(op, f, Feiltekst.Norsk(f)); }
            finally { _sendesNaa = null; }
            if (epoke == _epoke) continue;
            // Logget ut eller byttet konto imens: svaret hører ikke hjemme her
            _alle = [];
            Bygg(lagre: false);
            return false;
        }
        return true;
    }

    /// <summary>Endringen blir liggende blant de avviste, sammen med dem som bygde på den.</summary>
    private async Task AvvisAsync(Koendring op, Exception feil, string grunn)
    {
        TaUt(op.Id);
        _avviste.Add(op);
        if (op.MidlertidigId is { } t)
        {
            // Hendelsen finnes ikke hos Google, så endringene av den kan heller ikke sendes
            _avviste.AddRange(_ko.Where(o => !o.Slett && o.Gjelder?.Id == t));
            _ko.RemoveAll(o => o.Gjelder?.Id == t);
            _alle.Remove(t);
        }
        else if (!op.Slett)
        {
            // Det som ble vist med en gang, stemmer ikke
            var e = op.Utkast!.Eksisterende!;
            if (op.VistId != e.Id) _alle.Remove(op.VistId!);
            _alle[e.Id] = e;
            _nyligLagret.Remove(e.Id);
        }
        else _nyligSlettet.Clear();
        LagreKo();
        VisVentende();
        Bygg();
        MeldFeil(_avviste.Count == 1 ? "En endring i kalenderen kunne ikke lagres: " + grunn : $"{_avviste.Count} endringer i kalenderen kunne ikke lagres. Den siste, «{(op.Slett ? op.Hendelse!.Tittel : op.Utkast!.Tittel)}»: {grunn}",
            feil, sted: "kalender-ko", detaljer: ("slett", op.Slett ? "ja" : "nei"));
        await HentPaaNyttAsync();
    }

    /// <summary>False når endringen må vente på at kalenderlista kommer tilbake.</summary>
    private async Task<bool> SendEnAsync(Koendring op)
    {
        bool Usikker(string kalender) => !_kalendereHentet || TrengerInnlogging.Contains(Konto(kalender));
        if (op.Slett)
        {
            if (Kalender(op.Hendelse!.KalenderNokkel) == null && Usikker(op.Hendelse.KalenderNokkel)) return false;
            await SlettNettAsync(op.Hendelse, op.Omfang, op.Send);
            return true;
        }
        if (Kalender(op.TilKalender) is not { } til)
            return Usikker(op.TilKalender) ? false : throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke kalenderen endringen skulle til.");
        if (op.Utkast!.Eksisterende is { } e && Kalender(e.KalenderNokkel) == null && Usikker(e.KalenderNokkel)) return false;
        string klientId = op.KlientId ?? GoogleKalender.KlientId(op.Id);
        // Skrives før forsøket: lukkes appen midt i, vet neste oppstart at den kan ha kommet fram
        if (!op.Forsokt) Bytt(op.Id, o => o with { Forsokt = true });
        int foer = _skrevet, epoke = _epoke;
        EkteId? ekte;
        try { ekte = await LagreNettAsync(op.Utkast, til, op.Omfang, op.Send, klientId, op); }
        catch (GoogleFeil f) when (f.Type == GoogleFeiltype.LagretUlest)
        {
            // Lagret; bare svaret var uleselig. Hent det som faktisk ligger der
            string id = til.Id + "|" + (op.Utkast.Eksisterende?.HendelseId ?? klientId);
            ekte = op.MidlertidigId != null && op.Utkast.Gjentakelse != null ? Forekomst(til.Id, klientId, op.Utkast.Start, op.Utkast.HeleDagen) : new(id, op.Utkast.Eksisterende?.SerieId);
            _serieHentesFor = op.Id;
            try { await HentPaaNyttAsync(); } finally { _serieHentesFor = null; }
        }
        catch (GoogleFeil f) when (!op.Forsokt && f.AldriSendt && _skrevet == foer)
        {
            Bytt(op.Id, o => o with { Forsokt = false });
            throw;
        }
        if (epoke == _epoke) EtterSendt(op, ekte);
        return true;
    }

    /// <summary>
    /// Bytter id-en skjermen brukte med den ekte, også i endringer som kom etterpå. Innholdet deres røres ikke. Så legges de
    /// oppå det Google svarte.
    /// </summary>
    private void EtterSendt(Koendring op, EkteId? ekte)
    {
        var u = op.Utkast!;
        var e = u.Eksisterende;
        if (ekte != null)
        {
            // Bare klokkeslettet i id-en er nytt når en hel serie flyttes. Den gamle id-en kan da bety en annen forekomst
            bool varig = e?.SerieId == null || ekte.Serie != e.SerieId || !ekte.Id.StartsWith(e.KalenderNokkel + "|", StringComparison.Ordinal);
            foreach (string fra in new[] { op.VistId, e?.Id }.OfType<string>().Distinct().Where(f => f != ekte.Id))
            {
                if (varig) Husk(fra, ekte);
                _alle.Remove(fra);
                Pek(op.Id, h => h.Id == fra ? ekte : null, op.MidlertidigId != null && ekte.Serie != null);
            }
        }
        // Resten av den gamle serien heter noe nytt etter «denne og senere» og når hele serien er flyttet
        if (e?.SerieId is { } serie && op.Omfang != Omfang.DenneBare && ekte is { Serie: { } ny })
        {
            string kalender = ekte.Id[..ekte.Id.LastIndexOf('|')];
            Pek(op.Id, h => h.SerieId != serie || h.KalenderNokkel != e.KalenderNokkel || h.Id == ekte.Id || (op.Omfang == Omfang.DenneOgSenere && h.OpprinneligStart < e.OpprinneligStart) ? null
                : Forekomst(kalender, ny, FlyttSerie(h.OpprinneligStart, e.Start, u.Start), u.HeleDagen), false);
        }
        LagreKo();
        VisVentende(op.Id);
        Bygg();
    }

    private void Pek(Guid sendt, Func<Hendelse, EkteId?> ny, bool heleSerien)
    {
        for (int i = 0; i < _ko.Count; i++)
        {
            var o = _ko[i];
            if (o.Id == sendt || o.Gjelder is not { } h || ny(h) is not { } til || til.Id == h.Id) continue;
            var med = MedId(h, til);
            if (o.Slett)
            {
                _ko[i] = o with { Hendelse = med, Omfang = heleSerien ? Omfang.Alle : o.Omfang };
                foreach (var x in _alle.Values.Where(x => x.Id == med.Id || (heleSerien && x.SerieId == til.Serie && x.KalenderNokkel == med.KalenderNokkel)).ToList()) { _alle.Remove(x.Id); MerkSlettet(x.Id); }
                continue;
            }
            if (o.VistId is { } v) _alle.Remove(v);
            // Skulle den til samme kalender som før, følger den med dit hendelsen er nå
            string kal = o.TilKalender == h.KalenderNokkel ? med.KalenderNokkel : o.TilKalender;
            _ko[i] = o with { Utkast = o.Utkast! with { Eksisterende = med }, TilKalender = kal, VistId = kal + "|" + med.HendelseId };
        }
    }

    // ---- Det Google avviste ----

    /// <summary>Forkaster de avviste endringene. Kan angres i bobla.</summary>
    public void ForkastAvviste()
    {
        var bort = _avviste.ToList();
        if (bort.Count == 0) return;
        _avviste.Clear();
        LagreKo();
        Meldinger.Feil = null;
        Endret?.Invoke();
        VisBoble(Norsk.Antall(bort.Count, "endring", "endringer") + " er forkastet", () => { _avviste.AddRange(bort); LagreKo(); Endret?.Invoke(); });
    }
}
