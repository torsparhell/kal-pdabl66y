using System.Text.Json.Nodes;

namespace Almanakk.Core;

public sealed partial class Kalenderlager
{
    // ---- Skjul og flytt, med angreboble ----

    /// <param name="utenAngre">Kjøres når det ikke ble angret.</param>
    private void VisBoble(string tekst, Action angre, Action? utenAngre = null)
    {
        bool angret = false;
        var b = new Angreboble(tekst, () => { angret = true; Meldinger.Boble = null; angre(); });
        Meldinger.Boble = b;
        Bak(async () =>
        {
            await _vent(Boblefrist, CancellationToken.None);
            await VentPaaMikrofonAsync(b);
            if (ReferenceEquals(Meldinger.Boble, b)) Meldinger.Boble = null;
            if (!angret) utenAngre?.Invoke();
        });
    }

    /// <summary>Tar hendelsen bort bare fra Tors visning. Ingenting endres hos Google, og ingen får beskjed.</summary>
    public void Skjul(Hendelse h, bool serie)
    {
        string nokkel = serie ? h.SerieId ?? h.HendelseId : h.HendelseId;
        _inn.Endre(i => i.SkjulteHendelser.Add(nokkel));
        VisBoble($"«{h.Tittel}» er skjult", () => _inn.Endre(i => i.SkjulteHendelser.Remove(nokkel)));
    }

    public void VisAlleSkjulte() => _inn.Endre(i => i.SkjulteHendelser.Clear());

    /// <summary>Utfører valget fra <see cref="SlettValg"/>.</summary>
    public void Utfoer(Hendelse h, Slettehandling valg)
    {
        if (valg is Slettehandling.Skjul s) Skjul(h, s.HeleSerien);
        else if (valg is Slettehandling.Slett d) SlettIBakgrunnen(h, d.Omfang, SlettValg.SenderAvlysning(h));
    }

    /// <summary>En hendelse med deltakere som er dratt til en ny tid, og venter på at Tor velger om de skal få beskjed.</summary>
    public sealed record Flytting(Hendelse Hendelse, DateTimeOffset Start, DateTimeOffset Slutt)
    {
        public static readonly IReadOnlyList<Knappevalg<bool>> Valg = [new("Flytt og send oppdatering til deltakerne", true), new("Flytt uten å sende", false)];
    }

    /// <summary>
    /// Dra og slipp. Uten deltakere flyttes den med en gang, med angreboble. Med deltakere gis valget tilbake, og ingenting
    /// er endret før <see cref="Flytt(Flytting, bool)"/>.
    /// </summary>
    public Flytting? Flytt(Hendelse h, DateTimeOffset start)
    {
        if (!KanEndres(h) || (start - h.Start).Duration() < TimeSpan.FromMinutes(1)) return null;
        // Heldags regnes i dager, så overgangen til vintertid (25 timer) ikke kutter en dag. Slutt er siste dag, som i skjemaet.
        var f = h.HeleDagen
            ? new Flytting(h, Tid.DagStart(start), Tid.LeggTilDager(Tid.DagStart(start), Math.Max(1, Tid.DagerMellom(h.Start, h.Slutt)) - 1))
            : new Flytting(h, start, start + (h.Slutt - h.Start));
        if (h.HarGjester) return f;
        Flytt(f, false);
        return null;
    }

    public void Flytt(Flytting f, bool send)
    {
        if (!KanEndres(f.Hendelse) || Kalender(f.Hendelse.KalenderNokkel) is not { } k) return;
        var u = Utkast.Rediger(f.Hendelse);
        var (fra, fraSlutt) = (u.Start, u.Slutt);
        (u.Start, u.Slutt) = (f.Start, f.Slutt);
        string id = LagreIBakgrunnen(u, k, Omfang.DenneBare, send);
        if (send) return;   // har deltakerne fått beskjed, må de få en ny: det gjøres i skjemaet
        VisBoble("Flyttet til " + Norsk.Dato(f.Start, "EEEE d. MMMM"), () =>
        {
            var h = Hendelse(Oversett(id)) ?? Gjeldende(f.Hendelse) with { Start = f.Start, Slutt = f.Hendelse.HeleDagen ? Tid.LeggTilDager(f.Slutt, 1) : f.Slutt };
            if (Kalender(h.KalenderNokkel) is not { } kal) return;
            var tilbake = Utkast.Rediger(h);
            (tilbake.Start, tilbake.Slutt) = (fra, fraSlutt);
            LagreIBakgrunnen(tilbake, kal, Omfang.DenneBare, false);
        });
    }

    /// <summary>«Flytt til dagen etter» i menyen.</summary>
    public Flytting? FlyttTilDagenEtter(Hendelse h) => Flytt(h, Tid.LeggTilDager(h.Start, 1));

    // ---- Svar på invitasjoner ----

    public bool KanSvare(Hendelse h) => !ErLokal(h.Id) && h.MegSomGjest() != null && KanEndres(h);

    /// <summary>
    /// Ja, Kanskje eller Nei. Vises med en gang og tas tilbake når det ikke ble lagret. Arrangøren ser svaret, men ingen får
    /// e-post. Deltakerlista hentes fersk først, så andres svar ikke skrives over.
    /// </summary>
    public async Task SvarAsync(Hendelse h, Motesvar svar)
    {
        h = Gjeldende(h);
        if (!KanSvare(h) || Kalender(h.KalenderNokkel) is not { } k) return;
        if (!SendingErLov) { MeldFeil("Svaret ble ikke lagret: du er ikke logget inn.", sted: "svar-paa-mote"); return; }
        string? foer = h.MegSomGjest()!.Status;
        void Sett(string? status)
        {
            var naa = Hendelse(h.Id) ?? h;
            _alle[h.Id] = naa with { Deltakere = naa.Deltakere.Select(d => d.Meg ? d with { Status = status } : d).TilListe() };
        }
        Sett(svar.Kode());
        MerkLagret(h.Id);
        Bygg();
        try
        {
            // Lista sendes slik Google har den nå, med alt som står der. Bare svaret i Tors egen linje er nytt
            var liste = (await _google.HentRaaAsync(k, h.HendelseId))["attendees"]?.DeepClone() as JsonArray;
            if (liste?.OfType<JsonObject>().FirstOrDefault(d => d.Bool("self") == true) is not { } meg)
                throw new GoogleFeil(GoogleFeiltype.Server, "Du står ikke lenger på deltakerlista.");
            meg["responseStatus"] = svar.Kode();
            var ny = await _google.EndreAsync(k, h.HendelseId, new JsonObject { ["attendees"] = liste }, false);
            SettLagret(ny);
            VisVentende();
            Bygg();
        }
        catch (GoogleFeil f) when (f.Type == GoogleFeiltype.LagretUlest) { await HentPaaNyttAsync(); }
        catch (GoogleFeil f)
        {
            _nyligLagret.Remove(h.Id);
            Sett(foer);
            Bygg();
            MeldFeil("Svaret ble ikke lagret: " + Beskriv(f), f, sted: "svar-paa-mote");
        }
    }

    // ---- Hva Tor kan endre, og møterom ----

    private bool ErMoterom(Kalender? k) => k != null && Heter(k, "møterom");

    /// <summary>Kollegaers jobbkalendere vises, men kan aldri endres herfra.</summary>
    public bool ErAndresJobbkalender(string nokkel)
    {
        if (Kalender(nokkel) is not { } k) return false;
        string id = k.KalenderId.ToLowerInvariant();
        return id.EndsWith("@oslo.lokmann.no") && !id.Contains("kasserer") && !ErMoterom(k);
    }

    public bool KanEndres(Hendelse h) => !h.ErForslag && !ErAndresJobbkalender(h.KalenderNokkel) && Kalender(h.KalenderNokkel)?.KanSkrive != false;

    /// <summary>Rommene som kan bookes. Finnes samme rom på flere kontoer, brukes kasserer-kontoens.</summary>
    public IReadOnlyList<Kalender> Moterom
    {
        get
        {
            var kasserer = Kassererkalender?.KontoId;
            return Kalendere.Where(k => ErMoterom(k) && k.KalenderId.Contains('@')).GroupBy(k => k.KalenderId)
                .Select(g => g.FirstOrDefault(k => k.KontoId == kasserer) ?? g.First()).ToList();
        }
    }

    /// <summary>
    /// Er et møterom valgt som kalender for en ny hendelse, legges møtet i kasserer-kalenderen med rommet som gjest. Ellers blir
    /// rommets egen adresse avsender. Endrer utkastet og gir nøkkelen til kalenderen som skal brukes.
    /// </summary>
    public string MoteromTilKasserer(Utkast u, string nokkel)
    {
        if (u.Eksisterende != null || Kalender(nokkel) is not { } rom || !ErMoterom(rom) || Kassererkalender is not { } k) return nokkel;
        Romstatus.Book(u, rom, [rom]);
        return k.Id;
    }

    /// <summary>
    /// Sjekker om rommene er ledige i tiden utkastet har. Rommet Tor alt har booket for denne hendelsen, teller ikke som opptatt.
    /// Skjermen kaller den på nytt når tiden endres; den venter litt først.
    /// </summary>
    public async Task<IReadOnlyList<Romstatus>> SjekkRomAsync(Utkast u, CancellationToken avbryt = default)
    {
        var rom = Moterom;
        if (u.HeleDagen || u.Slutt <= u.Start || Kassererkalender is not { } k) return rom.Select(r => new Romstatus(r, null, false)).ToList();
        await _vent(TimeSpan.FromMilliseconds(400), avbryt);
        avbryt.ThrowIfCancellationRequested();
        var (fra, til, egen) = (u.Start, u.Slutt, u.Eksisterende);
        return await Task.WhenAll(rom.Select(async r =>
        {
            try
            {
                var opptatt = await _google.OpptattAsync(k.KontoId, r.KalenderId, fra, til, avbryt);
                return new Romstatus(r, opptatt.Where(t => egen == null || t.Start != egen.Start || t.Slutt != egen.Slutt).TilListe(), false);
            }
            catch (GoogleFeil) { return new Romstatus(r, null, true); }
        }));
    }

    // ---- Digitale møter ----

    private bool _merker;

    /// <summary>
    /// Setter «(digitalt)» i tittelen på kommende digitale møter i Tors egne kalendere. Høyst 15 om gangen, uten beskjed til
    /// deltakerne, og aldri to ganger på samme hendelse.
    /// </summary>
    internal async Task MerkDigitaleAsync()
    {
        if (_merker) return;
        _merker = true;
        try
        {
            var egne = Kalendere.Where(k => k.KanSkrive && k.Eier == true).Select(k => k.Id).ToHashSet();
            var naa = _naa();
            var forsokt = Innstillinger.DigitaltForsokt;
            var vanlig = new Dictionary<string, string>();
            var kandidater = new Dictionary<string, (string Kalender, string Id, string Tittel)>();
            foreach (var h in _alle.Values)
            {
                if (!egne.Contains(h.KalenderNokkel) || h.HeleDagen || h.Slutt <= naa || ErLokal(h.HendelseId)
                    || (Digitalt.ErMerket(h.Tittel) && !Digitalt.HarGammeltMerke(h.Tittel)) || !Digitalt.ErDigital(h)) continue;
                string id = h.SerieId ?? h.HendelseId;
                if (h.SerieId is { } serie)
                {
                    // Serien endres én gang med den vanligste tittelen; en forekomst med egen tittel endres for seg
                    string sn = h.KalenderNokkel + "|" + serie;
                    if (!vanlig.TryGetValue(sn, out string? t))
                        vanlig[sn] = t = _alle.Values.Where(f => f.KalenderNokkel == h.KalenderNokkel && f.SerieId == serie).GroupBy(f => f.Tittel)
                            .OrderByDescending(g => g.Count()).ThenBy(g => g.Key, StringComparer.Ordinal).First().Key;
                    if (h.Tittel != t) id = h.HendelseId;
                }
                string nokkel = h.KalenderNokkel + "|" + id;
                if (!forsokt.Contains(nokkel)) kandidater.TryAdd(nokkel, (h.KalenderNokkel, id, h.Tittel));
            }
            var ferdige = new List<string>();
            bool endret = false;
            foreach (var (nokkel, (kalender, id, tittel)) in kandidater.Take(15))
            {
                if (Kalender(kalender) is not { } k) continue;
                string ny = Digitalt.Tittel(tittel, true);
                try { await _google.EndreAsync(k, id, new() { ["summary"] = ny }, false); }
                catch (GoogleFeil f) when (f.BliIKoen) { continue; }
                catch (GoogleFeil f) when (f.Type != GoogleFeiltype.LagretUlest) { ferdige.Add(nokkel); Logg("digitalt", Beskriv(f), f); continue; }
                ferdige.Add(nokkel);
                foreach (var h in _alle.Values.Where(h => h.KalenderNokkel == kalender && (h.HendelseId == id || h.SerieId == id) && h.Tittel == tittel).ToList())
                    SettLagret(h with { Tittel = ny });
                endret = true;
            }
            if (ferdige.Count > 0)
                _inn.Endre(i => i.DigitaltForsokt = i.DigitaltForsokt.Concat(ferdige).TakeLast(2000).ToHashSet(), synkes: false);
            if (endret) Bygg();
        }
        finally { _merker = false; }
    }

    // ---- Vedlegg ----

    /// <summary>Lagrer vedleggene på hendelsen uten å sende noe til deltakerne.</summary>
    public string? SettVedlegg(Hendelse h, IEnumerable<Vedlegg> vedlegg)
    {
        if (!KanEndres(h) || Kalender(h.KalenderNokkel) is not { } k) return null;
        var u = Utkast.Rediger(h);
        u.Vedlegg = vedlegg.TilListe();
        return LagreIBakgrunnen(u, k, Omfang.DenneBare, false);
    }

    /// <summary>
    /// Legger til eller tar bort et vedlegg på hendelsen slik den er nå. Brukes når noe tok tid (opplasting): det Tor la til
    /// imens, blir stående.
    /// </summary>
    public string? EndreVedlegg(Hendelse h, Func<IReadOnlyList<Vedlegg>, IEnumerable<Vedlegg>> endring)
    {
        var naa = Hendelse(Oversett(h.Id)) ?? Gjeldende(h);
        return SettVedlegg(naa, endring(naa.Vedlegg ?? Liste<Vedlegg>.Tom));
    }

    // ---- Folk ----

    private (int Versjon, IReadOnlyList<Person> Liste)? _folk;

    /// <summary>Alle Tor har hatt møter med, til forslagene i deltakerfeltet.</summary>
    public IReadOnlyList<Person> Folk
    {
        get
        {
            if (_folk is { } f && f.Versjon == Versjon) return f.Liste;
            var liste = _alle.Values.SelectMany(h => h.Deltakere).Where(d => !d.Meg).GroupBy(d => d.Id)
                .Select(g => new Person(g.Select(d => d.Navn).FirstOrDefault(n => !string.IsNullOrEmpty(n)) ?? "", g.First().Epost))
                .OrderBy(p => p.Adresse.ToLowerInvariant(), StringComparer.Ordinal).ToList();
            _folk = (Versjon, liste);
            return liste;
        }
    }

    /// <summary>Forslag mens Tor skriver: minst to tegn, treff i navn eller adresse, og ikke dem som alt er med.</summary>
    public IReadOnlyList<Person> Personforslag(string tekst, IEnumerable<Deltaker> med, int maks = 5)
    {
        string t = tekst.Trim();
        if (t.Length < 2) return [];
        var tatt = med.Select(d => d.Id).ToHashSet();
        return Folk.Where(p => !tatt.Contains(p.Adresse.ToLowerInvariant())
            && (p.Adresse.Contains(t, StringComparison.OrdinalIgnoreCase) || p.Navn.Contains(t, StringComparison.OrdinalIgnoreCase))).Take(maks).ToList();
    }

    // ---- Endret i TPO ----

    /// <summary>
    /// Kalles når «Avvis» ikke lenger kan angres: <see cref="TpoKlare"/> kan sendes. Serveren lager et gjøremål og sender et
    /// varsel, og ingenting rydder opp etterpå, så den kan ikke få beskjed før.
    /// </summary>
    public Action? VedTpoKlar { get; set; }
    private readonly HashSet<Guid> _tpoHoldt = [];
    /// <summary>De avviste vaktene serveren skal få beskjed om. Etter en omstart er alle klare.</summary>
    public IReadOnlyList<Tpopost> TpoKlare => LesKo() && SendingErLov ? _kolager.Alt.Tpo.Where(t => !_tpoHoldt.Contains(t.Id)).ToList() : [];
    public void TpoSendt(Guid id) { if (_kolager.Alt.Tpo.RemoveAll(t => t.Id == id) > 0) LagreKo(); }

    /// <summary>Vaktene som venter på Godta eller Avvis, tidligste først.</summary>
    public IReadOnlyList<Hendelse> EndredeVakter
    {
        get
        {
            var fra = _naa().AddDays(-1);
            return _alle.Values.Where(h => h.Slutt > fra && JobbNotat.HarForslag(h.Notat) && JobbNotat.ErJobb(Kalender(h.KalenderNokkel)?.Navn)).OrderBy(h => h.Start).ToList();
        }
    }

    /// <summary>«1 vakt endret i TPO», eller null.</summary>
    public string? EndredeVakterTekst => EndredeVakter.Count is > 0 and var n ? Norsk.Antall(n, "vakt", "vakter") + " endret i TPO" : null;

    /// <summary>Det kortet viser etter Godta eller Avvis.</summary>
    /// <param name="NyId">Hendelsen kortet skal følge, eller null når vakta ble slettet.</param>
    /// <param name="KanAngres">Usant når serveren har fått beskjed.</param>
    public sealed record TpoResultat(string Tekst, string? NyId, Action Angre, Func<bool> KanAngres);

    public TpoResultat? GodtaTpo(Hendelse h, TpoForslag f)
    {
        if (!KanEndres(h)) return null;
        if (f.Slett) { SlettIBakgrunnen(h, Omfang.DenneBare, false); return null; }   // angrebobla gjelder
        if (f.Start is not { } s || f.Slutt is not { } e) return null;
        return LagreTpo(h, u =>
        {
            u.Tittel = f.Navn ?? "Vakt";
            (u.Start, u.Slutt) = (s, e);
            u.Notat = JobbNotat.EtterGodta(h.Notat ?? "", f);
        }, "Godtatt – vakta er endret");
    }

    public TpoResultat? AvvisTpo(Hendelse h, TpoForslag f)
    {
        if (!KanEndres(h)) return null;
        if (LagreTpo(h, u => u.Notat = JobbNotat.EtterAvvis(h.Notat ?? "", f, _naa()), "Avvist – gjøremål om e-post til Tjenestekontoret") is not { } r) return null;
        var post = new Tpopost(Guid.NewGuid(), f.Tekst);
        // På disken med en gang: lukkes appen, sendes den neste gang
        if (_kolager.Alt.Tpo.All(t => t.Tekst != f.Tekst)) _kolager.Alt.Tpo.Add(post);
        _tpoHoldt.Add(post.Id);
        LagreKo();
        void Angre()
        {
            if (!_tpoHoldt.Remove(post.Id)) return;
            _kolager.Alt.Tpo.RemoveAll(t => t.Id == post.Id);
            LagreKo();
            r.Angre();
        }
        VisBoble("Avvist. Du får et gjøremål om e-post til Tjenestekontoret", Angre, () => { if (_tpoHoldt.Remove(post.Id)) { VedTpoKlar?.Invoke(); Endret?.Invoke(); } });
        return r with { Angre = () => { Meldinger.Boble = null; Angre(); }, KanAngres = () => _tpoHoldt.Contains(post.Id) };
    }

    private TpoResultat? LagreTpo(Hendelse h, Action<Utkast> endre, string tekst)
    {
        if (Kalender(h.KalenderNokkel) is not { } k) return null;
        Utkast foer = Utkast.Rediger(h), u = Utkast.Rediger(h);
        endre(u);
        string id = LagreIBakgrunnen(u, k, Omfang.DenneBare, false);
        return new(tekst, id, () =>
        {
            // Bare det som ble endret, tas tilbake
            var naa = Hendelse(Oversett(id)) ?? Gjeldende(h);
            LagreIBakgrunnen(Anvend(Utkast.Rediger(naa), foer, u), Kalender(naa.KalenderNokkel) ?? k, Omfang.DenneBare, false);
        }, () => true);
    }

    // ---- Forslag fra Gjøreliste ----

    /// <summary>Tidspunktet Gjøreliste foreslår for et gjøremål. Vises i kalenderen, men lagres aldri.</summary>
    public Gjoremalsforslag? Forslag { get; private set; }

    public void VisForslag(Gjoremalsforslag f) { Forslag = f; Versjon++; Endret?.Invoke(); }

    /// <param name="utenom">Forslaget beholdes når det er på denne dagen.</param>
    public void GlemForslag(DateTimeOffset? utenom = null)
    {
        if (Forslag == null || (utenom is { } d && Tid.SammeDag(d, Forslag.Start))) return;
        Forslag = null;
        Versjon++;
        Endret?.Invoke();
    }

    // ---- Varsler ----

    private CancellationTokenSource? _varseljobb;

    /// <summary>Det som skal varsles de neste sju dagene, i rekkefølge. Skallet legger dem i Windows sin varselkø.</summary>
    public IReadOnlyList<Varsel> Varsler { get; private set; } = [];
    /// <summary>Lista er endret: bytt ut alle varslene i Windows med <see cref="Varsler"/>.</summary>
    public event Action? VarslerEndret;

    private void PlanleggVarsler()
    {
        _varseljobb?.Cancel();
        var ct = (_varseljobb = new()).Token;
        Bak(async () =>
        {
            await _vent(TimeSpan.FromSeconds(2), ct);
            ct.ThrowIfCancellationRequested();
            var nye = Varselplan.Lag(_alle.Values.Where(h => !ErSkjult(h) && IVisning(h)), Innstillinger, _naa());
            if (nye.SequenceEqual(Varsler)) return;
            Varsler = nye;
            VarslerEndret?.Invoke();
        });
    }

    /// <summary>Slår «Varsle» på eller av for når Tor må dra. Gir varselet som ble satt.</summary>
    public Reisevarsel? VeksleReisevarsel(Hendelse h, int minutter)
    {
        if (Innstillinger.Reisevarsler.ContainsKey(h.Id)) { FjernReisevarsel(h.Id); return null; }
        var v = Reisetid.Varsel(h, minutter, _naa());
        _inn.Endre(i => i.Reisevarsler[h.Id] = v, synkes: false);
        return v;
    }

    private void FjernReisevarsel(string id)
    {
        if (Innstillinger.Reisevarsler.ContainsKey(id)) _inn.Endre(i => i.Reisevarsler.Remove(id), synkes: false);
    }

    /// <summary>Er hendelsen flyttet, gjelder ikke varselet lenger.</summary>
    private void FlyttetReisevarsel(string id, DateTimeOffset nyStart)
    {
        if (Innstillinger.Reisevarsler.TryGetValue(id, out var v) && (v.Start - nyStart).Duration() > TimeSpan.FromSeconds(30)) FjernReisevarsel(id);
    }
}

/// <summary>En person til deltakerforslagene.</summary>
public sealed record Person(string Navn, string Adresse)
{
    public string Visningsnavn => Navn == "" ? Adresse : Navn;
}
