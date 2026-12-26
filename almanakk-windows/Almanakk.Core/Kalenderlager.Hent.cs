namespace Almanakk.Core;

public sealed partial class Kalenderlager
{
    /// <summary>Kontoene som ikke ga kalenderlista si sist. Månedene regnes ikke som hentet så lenge det mangler en.</summary>
    private readonly List<Guid> _utenListe = [];

    private async Task HentKalendereVedBehovAsync()
    {
        if (!_kalendereHentet) await HentKalendereAsync();
    }

    /// <summary>Kontoene fra serveren og kalenderlista fra hver av dem. Feiler én konto, beholdes kalenderne den hadde.</summary>
    public async Task HentKalendereAsync()
    {
        int runde = _hentRunde;
        bool alt = true;
        IReadOnlyList<Googlekonto> kontoer = Kontoer;
        try
        {
            kontoer = await _nokler.KontoerAsync();
            ManglerServerinnlogging = false;
        }
        catch (GoogleFeil f)
        {
            alt = false;
            ManglerServerinnlogging = f.Type == GoogleFeiltype.MaaLoggeInn;
            // Uten nett er ikke en feil Tor må se: det hentes igjen senere
            if (!f.BliIKoen) MeldFeil(Beskriv(f), f, "Kontoene", "kontoer-henting");
        }
        var trenger = TrengerInnlogging.Where(id => kontoer.Any(k => k.Id == id)).ToHashSet();
        var svar = await Task.WhenAll(kontoer.Select(async k =>
        {
            try { return (k, L: (IReadOnlyList<Kalender>?)await _google.KalendereAsync(k.Id), F: (GoogleFeil?)null); }
            catch (GoogleFeil f) { return (k, null, f); }
        }));
        if (runde != _hentRunde && Kontoer.Count == 0) return;   // tømt imens
        var ut = new List<Kalender>();
        _utenListe.Clear();
        foreach (var (k, liste, feil) in svar)
        {
            if (liste != null) { trenger.Remove(k.Id); ut.AddRange(liste); continue; }
            ut.AddRange(Kalendere.Where(x => x.KontoId == k.Id));
            if (feil!.Type is GoogleFeiltype.MaaLoggeInn or GoogleFeiltype.ManglerTilgang) { trenger.Add(k.Id); continue; }
            alt = false;
            _utenListe.Add(k.Id);
            if (!feil.BliIKoen) MeldFeil(Beskriv(feil), feil, sted: "kalender-henting");
        }
        (Kontoer, Kalendere, TrengerInnlogging, _kalendereHentet, _dobbelt) = (kontoer, ut, trenger, alt, null);
        if (alt)
        {
            var finnes = ut.Select(k => k.Id).ToHashSet();
            foreach (string id in _alle.Where(p => !finnes.Contains(p.Value.KalenderNokkel)).Select(p => p.Key).ToList()) _alle.Remove(id);
        }
        Endret?.Invoke();
    }

    /// <summary>
    /// Sørger for at månedene rundt er hentet: det som ligger på disken først, så Google. Én måned bakover og tre fram, eller
    /// omvendt når Tor blar bakover.
    /// </summary>
    /// <param name="vist">Måneden vises på skjermen, og hentes først etter en endring.</param>
    public async Task HentRundtAsync(DateTimeOffset maaned, bool vist = false)
    {
        var start = Tid.MaanedStart(maaned);
        if (vist) _vistMaaned = start;
        if (!_sender) await SendKoAsync();
        bool bakover = start < _sistMaaned;
        _sistMaaned = start;
        var mangler = Enumerable.Range(bakover ? -3 : -1, 5).Select(n => Tid.LeggTilMaaneder(start, n))
            .Where(m => !_hentet.Contains(Tid.MaanedNokkel(m)) && !_hentes.Contains(Tid.MaanedNokkel(m))).ToList();
        if (mangler.Count == 0) return;
        DateTimeOffset fra = mangler[0], til = Tid.LeggTilMaaneder(mangler[^1], 1);
        var nokler = mangler.Select(Tid.MaanedNokkel).ToList();
        foreach (string n in nokler) _hentes.Add(n);
        int runde = _hentRunde;
        try
        {
            var ukjente = nokler.Where(n => !_kjente.Contains(n)).ToList();
            if (ukjente.Count > 0)
            {
                var (hendelser, funnet) = await Task.Run(() => _disk.Les(ukjente));
                if (runde != _hentRunde) return;
                if (funnet.Count > 0)
                {
                    var borte = SlettedeIder();
                    foreach (var h in hendelser)
                        if (!borte.Contains(h.Id) && (Kalendere.Count == 0 || Kalender(h.KalenderNokkel) != null)) _alle.TryAdd(h.Id, h);
                    _kjente.UnionWith(funnet);
                    Bygg();
                }
            }

            await HentKalendereVedBehovAsync();
            if (runde != _hentRunde) return;
            Henter = true;
            Endret?.Invoke();
            var liste = Kalendere;
            var hentStart = _naa();
            var svar = await Task.WhenAll(liste.Select(async k =>
            {
                try { return (k, L: (IReadOnlyList<Hendelse>?)await _google.HendelserAsync(k, fra, til), F: (Exception?)null); }
                catch (GoogleFeil f) { return (k, null, f); }
            }));
            // En nyere henting (etter en lagring) har tatt over: dette bildet er gammelt
            if (runde != _hentRunde) return;
            var hentet = svar.Where(s => s.L != null).ToDictionary(s => s.k.Id, s => s.L!);
            foreach (var s in svar.Where(s => s.F is GoogleFeil { BliIKoen: false })) Logg("hendelser-henting", Beskriv(s.F!), s.F);
            IkkeHentet = [.. svar.Where(s => s.L == null).Select(s => s.k.Navn).Order(), .. _utenListe.Select(id => "kalenderlista til " + (Konto(id)?.Epost ?? "en konto"))];
            if (hentet.Count > 0)
            {
                var venter = VentendeIder();
                var ferske = LagretEtter(hentStart);
                // Det som venter i køen eller nettopp er lagret, skrives ikke over med Googles eldre bilde
                foreach (var h in _alle.Values.Where(h => hentet.ContainsKey(h.KalenderNokkel) && h.Slutt > fra && h.Start < til
                             && !ErLokal(h.Id) && !venter.Contains(h.Id) && !ferske.Contains(h.Id)).ToList()) _alle.Remove(h.Id);
                var slettet = SlettedeIder();
                foreach (var h in hentet.Values.SelectMany(l => l))
                    if (!slettet.Contains(h.Id) && !venter.Contains(h.Id) && !ferske.Contains(h.Id)) _alle[h.Id] = h;
            }
            if (_kalendereHentet && liste.Count > 0 && hentet.Count == liste.Count) foreach (string n in nokler) { _hentet.Add(n); _kjente.Add(n); }
            Henter = false;
            Bygg();
            if (hentet.Count > 0) Bak(MerkDigitaleAsync);
        }
        finally
        {
            // Etter en ny runde eier den nye hentingen disse
            if (runde == _hentRunde) foreach (string n in nokler) _hentes.Remove(n);
            if (Henter) { Henter = false; Endret?.Invoke(); }
        }
    }

    /// <summary>Oppdaterer alt. Det som vises, blir stående til det nye er her.</summary>
    public async Task OppdaterAsync(DateTimeOffset maaned)
    {
        var startet = _naa();
        _hentet.Clear();
        _serieregler.Clear();
        _kalendereHentet = false;
        await HentRundtAsync(maaned);
        if (_ko.Count > 0) await SendKoAsync();   // det som ventet på kalenderlista
        var m = Tid.MaanedStart(maaned);
        if (_hentet.Contains(Tid.MaanedNokkel(m))) _sistFullHentet = (startet, m);
    }

    /// <summary>Når vinduet kommer fram, og hvert femte minutt. Hopper over når det nettopp er hentet og ingenting er endret her.</summary>
    public async Task OppdaterVedForgrunnAsync(DateTimeOffset? maaned = null)
    {
        var m = Tid.MaanedStart(maaned ?? _vistMaaned ?? _naa());
        if (_sistFullHentet is { } s && s.Maaned == m && _naa() - s.Tid < TimeSpan.FromSeconds(120) && !(_egenEndring >= s.Tid))
        {
            await SendKoAsync();
            return;
        }
        await OppdaterAsync(m);
    }

    /// <summary>Nettet er tilbake: send det som venter.</summary>
    public Task NettTilbakeAsync() => SendKoAsync();

    private async Task HentPaaNyttAsync()
    {
        _hentRunde++;
        _hentet.Clear();
        _hentes.Clear();
        _serieregler.Clear();
        var sist = _sistMaaned;
        await HentRundtAsync(_vistMaaned ?? sist);
        string n = Tid.MaanedNokkel(sist);
        if (!_hentet.Contains(n) && !_hentes.Contains(n)) await HentRundtAsync(sist);
    }

    // ---- Gjentakelse ----

    private static Regel? Regel(IEnumerable<string> linjer) =>
        linjer.FirstOrDefault(ErRegel) is { } l ? Core.Regel.Les(l) : null;
    private static bool ErRegel(string l) => l.StartsWith("RRULE", StringComparison.OrdinalIgnoreCase);

    /// <summary>Regelen til serien, eller null når den ikke kan hentes eller appen ikke kjenner den.</summary>
    public async Task<Regel?> GjentakelseAsync(Hendelse h)
    {
        // En ny hendelse som ikke er sendt: regelen står i køen
        if (_ko.Find(o => o.MidlertidigId == h.Id) is { } ny) return ny.Utkast!.Gjentakelse;
        h = Gjeldende(h);
        if (h.SerieId is not { } serie || Kalender(h.KalenderNokkel) is not { } k) return null;
        string nokkel = k.Id + "|" + serie;
        if (!_serieregler.TryGetValue(nokkel, out var linjer))
        {
            int runde = _hentRunde;
            try { linjer = (await _google.HentAsync(k, serie)).Regler; }
            catch (GoogleFeil) { return null; }
            if (runde == _hentRunde) _serieregler[nokkel] = linjer;
        }
        return Regel(linjer);
    }

    // ---- Søk ----

    private static string[] Ordene(string tekst) => tekst.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).Select(Norsk.Foldet).ToArray();

    private static bool Treffer(Hendelse h, string[] ord, bool deltakere)
    {
        string t = h.Tittel + " " + h.Sted + " " + h.Notat;
        if (deltakere) t += " " + string.Join(" ", h.Deltakere.Select(d => d.Epost + " " + d.Navn));
        t = Norsk.Foldet(t);
        return ord.All(o => t.Contains(o, StringComparison.Ordinal));
    }

    /// <summary>Treff i det som alt er hentet. Vises mens Google svarer.</summary>
    public IReadOnlyList<Hendelse> LokaleTreff(string tekst)
    {
        var ord = Ordene(tekst);
        return ord.Length == 0 ? [] : _alle.Values.Where(h => ErSynlig(h) && Treffer(h, ord, false)).ToList();
    }

    /// <summary>Kalenderne som ikke svarte på siste søk. Vises over treffene, så Tor ikke tror hendelsen ikke finnes.</summary>
    public IReadOnlyList<string> SokManglet { get; private set; } = [];

    /// <summary>Søker hos Google fem år bakover og to år fram, i kalenderne som vises. Også i deltakere.</summary>
    public async Task<IReadOnlyList<Hendelse>> SokAsync(string tekst, CancellationToken avbryt = default)
    {
        var ord = Ordene(tekst);
        if (ord.Length == 0) return [];
        await HentKalendereVedBehovAsync();
        var naa = _naa();
        var liste = SynligeKalendere.Where(k => Innstillinger.Aktivt is not { } s || s.Kalendere.Contains(k.Id)).ToList();
        var svar = await Task.WhenAll(liste.Select(async k =>
        {
            try
            {
                var fram = _google.SokAsync(k, tekst, naa, Tid.LeggTilAar(naa, 2), 250, avbryt);
                var bak = _google.SokAsync(k, tekst, Tid.LeggTilAar(naa, -5), naa, 2500, avbryt);
                await Task.WhenAll(fram, bak);
                return (k, L: (IReadOnlyList<Hendelse>?)[.. await fram, .. (await bak).TakeLast(250)]);
            }
            catch (GoogleFeil) { return (k, null); }
        }));
        avbryt.ThrowIfCancellationRequested();
        SokManglet = svar.Where(s => s.L == null).Select(s => s.k.Navn).Order().ToList();
        if (liste.Count > 0 && SokManglet.Count == liste.Count) throw new GoogleFeil(GoogleFeiltype.Server, "Søket feilet. Sjekk nettforbindelsen og prøv igjen.");
        var treff = svar.SelectMany(s => s.L ?? []).Where(h => ErSynlig(h) && Treffer(h, ord, true)).DistinctBy(h => h.Id).ToList();
        var slettet = SlettedeIder();
        bool nye = false;
        foreach (var h in treff) if (!slettet.Contains(h.Id)) nye |= _alle.TryAdd(h.Id, h);
        if (nye) Bygg();
        return treff.Select(h => Hendelse(h.Id)).OfType<Hendelse>().ToList();
    }
}
