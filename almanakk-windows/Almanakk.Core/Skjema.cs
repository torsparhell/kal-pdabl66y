namespace Almanakk.Core;

/// <summary>Hva som må til før hendelsen er lagret.</summary>
public abstract record Lagresteg
{
    /// <summary>Hendelsen gjentas: hvilke skal endres?</summary>
    public sealed record VelgOmfang(IReadOnlyList<Knappevalg<Omfang>> Valg) : Lagresteg;
    /// <summary>Hendelsen har deltakere: skal de få beskjed? Ingenting sendes uten dette valget.</summary>
    /// <param name="Gjester">Hvem det gjelder, og hvilken konto det sendes fra.</param>
    public sealed record VelgSending(IReadOnlyList<Knappevalg<bool>> Valg, string Gjester) : Lagresteg;
    /// <summary>Møtet har deltakere og flyttes til en kalender på en annen konto: teksten sier hva det betyr for dem.</summary>
    public sealed record BekreftFlytting(string Tekst, string Knapp) : Lagresteg;
    public sealed record Lagret(string Id) : Lagresteg;
    /// <summary>Teksten vises ved feltet.</summary>
    public sealed record Stoppet(string Tekst) : Lagresteg;
}

/// <summary>Skjemaet for en ny eller eksisterende hendelse. Skjermen setter feltene her og tegner på nytt ved <see cref="Endret"/>.</summary>
public sealed class Skjema
{
    private readonly Kalenderlager _lager;
    private readonly Kladdlager _kladder;
    private readonly Func<DateTimeOffset> _naa;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly Utkast _apnet;
    private readonly TittelTolkning _tolkning;
    private Utkast _u;
    private Regel? _opprinneligRegel;
    private bool _egendefinert, _ferdig;
    private CancellationTokenSource? _kladdjobb, _romjobb;

    public Skjema(Kalenderlager lager, Kladdlager kladder, Utkast apnet, string? kalender = null, Func<DateTimeOffset>? klokke = null, Func<TimeSpan, CancellationToken, Task>? vent = null)
    {
        (_lager, _kladder, _naa, _vent) = (lager, kladder, klokke ?? (() => DateTimeOffset.Now), vent ?? Task.Delay);
        _apnet = apnet with { };
        var kladd = kladder.Hent(apnet);
        FraKladd = kladd != null;
        _u = kladd?.Utkast ?? apnet with { };
        KalenderNokkel = kladd?.Kalender ?? kalender ?? apnet.Eksisterende?.KalenderNokkel ?? "";
        _tolkning = new(apnet with { });
        _opprinneligRegel = apnet.Gjentakelse;
        RegelHentet = apnet.Gjentakelse != null || apnet.Eksisterende is not { } e || (!e.Gjentas && !Kalenderlager.ErLokal(e.Id));
    }

    public event Action? Endret;

    /// <summary>Feltene slik de er nå. Endres bare gjennom metodene.</summary>
    public Utkast U => _u;
    public bool ErNy => _u.Eksisterende == null;
    public bool FraKladd { get; }
    public string KalenderNokkel { get; private set; }
    public string Lagreknapp => ErNy ? "Legg til" : "Lagre";
    /// <summary>Tittel er ikke påkrevd, som på Mac.</summary>
    public bool KanLagre => !_ferdig && RegelHentet && _lager.Kalender(KalenderNokkel) != null;
    public Guid? Konto => _lager.Kalender(KalenderNokkel)?.KontoId;

    /// <summary>Kalles når skjemaet åpnes: finner kalenderen og henter gjentakelsen.</summary>
    public async Task StartAsync()
    {
        if (_lager.Kalendere.Count == 0) await _lager.HentKalendereAsync();
        if (KalenderNokkel == "") KalenderNokkel = _lager.Standard?.Id ?? "";
        KalenderNokkel = _lager.MoteromTilKasserer(_u, KalenderNokkel);
        if (!RegelHentet && _u.Eksisterende is { } e)
        {
            var r = await _lager.GjentakelseAsync(e);
            // «Aldri» lagres bare når regelen faktisk ble hentet
            (_u.Gjentakelse, _u.GjentakelseHentet, _opprinneligRegel, RegelHentet) = (r, r != null, r, true);
        }
        Meld();
        if (VisRom) await SjekkRomAsync();
    }

    private void Meld()
    {
        Endret?.Invoke();
        if (_ferdig) return;
        _kladdjobb?.Cancel();
        var ct = (_kladdjobb = new()).Token;
        _ = Lagre();
        async Task Lagre()
        {
            try { await _vent(TimeSpan.FromSeconds(0.7), ct); } catch (OperationCanceledException) { return; }
            if (!ct.IsCancellationRequested) LagreKladd();
        }
    }

    /// <summary>Kalles også når vinduet lukkes uten «Avbryt».</summary>
    public void LagreKladd() { if (!_ferdig) _kladder.Lagre(_u, _apnet, KalenderNokkel); }

    /// <summary>«Avbryt»: kladden glemmes.</summary>
    public void Avbryt() { _ferdig = true; _kladdjobb?.Cancel(); _romjobb?.Cancel(); _kladder.Glem(_u); }

    // ---- Feltene ----

    /// <summary>«Styremøte fredag kl 18» fyller ut tiden også, men bare for nye hendelser.</summary>
    public void SettTittel(string t)
    {
        if (t == _u.Tittel) return;
        _u.Tittel = t;
        var foer = (_u.Start, _u.Slutt);
        if (ErNy && _tolkning.Oppdater(_u, _lager.Skrivbare, _naa()) is { } k) KalenderNokkel = _lager.MoteromTilKasserer(_u, k);
        if (foer != (_u.Start, _u.Slutt)) TidEndret();
        Meld();
    }

    /// <summary>Vises under tittelen mens Tor skriver, når noe ble tolket. Ellers null.</summary>
    public string? Tolket => ErNy && _tolkning.Sist is { FantTid: true } r ? r.Naar : null;
    public Hurtigtolk.Resultat? Tolkning => _tolkning.Sist;

    public void SettSted(string s) { _u.Sted = s; Meld(); }
    /// <summary>Det som sto i <see cref="Notattekst.Redigerbar"/>, etter at Tor har skrevet.</summary>
    public void SettNotat(string s) { _u.Notat = Notattekst.FraFeltet(s, _apnet.Notat); Meld(); }
    public void SettVarsel(int? m) { _u.Varsel = m; Meld(); }
    public void SettVedlegg(IEnumerable<Vedlegg> v) { _u.Vedlegg = v.TilListe(); Meld(); }

    /// <summary>Slutt følger med, så varigheten er den samme.</summary>
    public void SettStart(DateTimeOffset s)
    {
        if (s == _u.Start) return;
        _u.Slutt = _u.HeleDagen ? Tid.LeggTilDager(_u.Slutt, Tid.DagerMellom(_u.Start, s)) : _u.Slutt + (s - _u.Start);
        _u.Start = s;
        TidEndret();
        Meld();
    }

    public void SettSlutt(DateTimeOffset s) { _u.Slutt = Tid.Maks(s, _u.Start); TidEndret(); Meld(); }

    public void SettHeleDagen(bool paa)
    {
        if (paa == _u.HeleDagen) return;
        _u.HeleDagen = paa;
        // Uten dette ble det 00:00–00:00 når «Hele dagen» slås av
        if (!paa && _u.TiderUtenHeleDagen() is { } t) (_u.Start, _u.Slutt) = t;
        TidEndret();
        Meld();
    }

    /// <summary>«1 t 30 min», eller null for heldags.</summary>
    public string? Varighet => _u.HeleDagen ? null : Reisetid.Varighet((int)(_u.Slutt - _u.Start).TotalMinutes);

    public void VelgKalender(string nokkel)
    {
        KalenderNokkel = _lager.MoteromTilKasserer(_u, nokkel);
        Meld();
        if (VisRom) _ = SjekkRomAsync();
    }

    // ---- Gjentakelse ----

    /// <summary>Usant mens regelen hentes («Henter gjentakelse»).</summary>
    public bool RegelHentet { get; private set; }
    public Gjentas Gjentas => GjentakelseValg.Finn(_u.Gjentakelse, _egendefinert);
    public void SettGjentas(Gjentas v) { _egendefinert = v == Gjentas.Egendefinert; _u.Gjentakelse = GjentakelseValg.Lag(v, _u.Gjentakelse); Meld(); }
    /// <summary>Endrer intervall, dager eller slutt.</summary>
    public void EndreRegel(Func<Regel, Regel> f) { if (_u.Gjentakelse is { } r) { _u.Gjentakelse = f(r); Meld(); } }

    // ---- Deltakere ----

    private string _nyDeltaker = "";
    public string NyDeltaker { get => _nyDeltaker; set { _nyDeltaker = value; Deltakerfeil = null; Endret?.Invoke(); } }
    public string? Deltakerfeil { get; private set; }
    public IReadOnlyList<Person> Personforslag => _lager.Personforslag(_nyDeltaker, _u.Deltakere);

    public bool LeggTilDeltaker(string tekst, string? navn = null)
    {
        if (Deltaker.HelAdresse(tekst) is not { } e) { Deltakerfeil = Deltaker.UgyldigTekst(tekst); Endret?.Invoke(); return false; }
        if (_u.Deltakere.All(d => d.Id != e.ToLowerInvariant())) _u.Deltakere = [.. _u.Deltakere, new Deltaker(e, string.IsNullOrEmpty(navn) || navn == e ? null : navn)];
        (_nyDeltaker, Deltakerfeil) = ("", null);
        Meld();
        return true;
    }

    public void FjernDeltaker(Deltaker d) { _u.Deltakere = _u.Deltakere.Where(x => x.Id != d.Id).TilListe(); Meld(); }

    // ---- Møterom ----

    /// <summary>Rommene vises bare når møtet ligger i kasserer-kalenderen.</summary>
    public bool VisRom => KalenderNokkel != "" && KalenderNokkel == _lager.Kassererkalender?.Id && _lager.Moterom.Count > 0;
    public IReadOnlyList<Romstatus> Rom { get; private set; } = [];

    private void TidEndret() { if (VisRom) _ = SjekkRomAsync(); }

    internal async Task SjekkRomAsync()
    {
        _romjobb?.Cancel();
        var ct = (_romjobb = new()).Token;
        Rom = _lager.Moterom.Select(r => new Romstatus(r, null, false)).ToList();
        Endret?.Invoke();
        try
        {
            var svar = await _lager.SjekkRomAsync(_u, ct);
            if (ct.IsCancellationRequested) return;
            Rom = svar;
            Endret?.Invoke();
        }
        catch (OperationCanceledException) { }
    }

    public void VeksleRom(Romstatus r)
    {
        if (r.ErBooket(_u)) Romstatus.Fjern(_u, r.Rom); else Romstatus.Book(_u, r.Rom, _lager.Moterom);
        Meld();
    }

    // ---- Lagre ----

    /// <summary>
    /// Kalles uten valg først, og så med svarene Tor gir. Hendelsen er ikke lagret før svaret er <see cref="Lagresteg.Lagret"/>.
    /// </summary>
    /// <param name="flytt">Tor har svart ja på <see cref="Lagresteg.BekreftFlytting"/>.</param>
    public Lagresteg Lagre(Omfang? omfang = null, bool? send = null, bool flytt = false)
    {
        bool gjest = _u.Eksisterende?.MegSomGjest() != null;
        if (NyDeltaker.Trim() != "" && !LeggTilDeltaker(NyDeltaker)) return new Lagresteg.Stoppet(Deltakerfeil!);
        if (!KanLagre || _lager.Kalender(KalenderNokkel) is not { } til) return new Lagresteg.Stoppet(RegelHentet ? "Velg en kalender først." : "Henter gjentakelsen. Prøv igjen om litt.");
        bool serie = _u.Eksisterende?.Gjentas == true, nyRegel = _u.Gjentakelse != _opprinneligRegel;
        if (serie && (omfang == null || (omfang == Omfang.DenneBare && nyRegel)))
        {
            List<Knappevalg<Omfang>> valg = [new("Endre denne og alle senere", Omfang.DenneOgSenere), new("Endre hele serien", Omfang.Alle)];
            if (gjest) valg.RemoveAt(0);   // serien er arrangørens
            // En ny gjentakelse kan ikke gjelde bare én dag
            if (!nyRegel) valg.Insert(0, new("Endre bare denne", Omfang.DenneBare));
            return new Lagresteg.VelgOmfang(valg);
        }
        if (gjest && omfang == Omfang.DenneOgSenere) return new Lagresteg.Stoppet("Du er invitert til møtet. Velg bare denne eller hele serien.");
        var gjester = _u.Gjester.ToList();
        if (!serie && _u.Eksisterende is { } gammel && gammel.KontoId != til.KontoId)
        {
            if (gjest) return new Lagresteg.Stoppet("Du er invitert til møtet, så det kan ikke flyttes til en kalender på en annen konto.");
            if (gjester.Count > 0 && !flytt)
                return new Lagresteg.BekreftFlytting($"Møtet flyttes til {_lager.Konto(til.KontoId)?.Epost ?? "en annen konto"}. Hos deltakerne byttes møtet ut med et nytt fra den adressen.", "Flytt møtet");
        }
        if (gjester.Count > 0 && send == null)
            return new Lagresteg.VelgSending([new(ErNy ? "Lagre og send invitasjon" : "Lagre og send oppdatering", true), new("Lagre uten å sende", false)],
                string.Join(", ", gjester.Select(d => d.Visningsnavn)) + "\nSendes fra " + (_lager.Konto(til.KontoId)?.Epost ?? "Google-kontoen"));
        var u = _u with { Tittel = (ErNy ? _tolkning.FerdigTittel(_u.Tittel) : _u.Tittel).Trim() };
        // Er regelen ikke rørt, beholdes den hos Google slik den er nå. «10 ganger» fra da skjemaet ble åpnet, kan være delt siden
        if (!ErNy && !nyRegel) (u.Gjentakelse, u.GjentakelseHentet) = (null, false);
        string id = _lager.LagreIBakgrunnen(u, til, serie ? omfang!.Value : Omfang.Alle, gjester.Count > 0 && send == true);
        Avbryt();
        return new Lagresteg.Lagret(id);
    }
}

/// <summary>Klokka slik Tor skriver den i et felt: «930», «9.30», «9» og «09:30».</summary>
public static partial class Klokkefelt
{
    [System.Text.RegularExpressions.GeneratedRegex(@"^\s*(\d{1,2})\s*(?:[:.,]?\s*(\d{2}))?\s*$")] private static partial System.Text.RegularExpressions.Regex Klokke();
    /// <summary>Null når det ikke er et klokkeslett.</summary>
    public static (int Time, int Minutt)? Tolk(string? t) =>
        Klokke().Match(t ?? "") is { Success: true } m && int.Parse(m.Groups[1].Value) is < 24 and var h && (m.Groups[2].Success ? int.Parse(m.Groups[2].Value) : 0) is < 60 and var min ? (h, min) : null;
    public static string Ugyldig(string t) => $"«{t.Trim()}» er ikke et klokkeslett. Skriv for eksempel 09:30.";
}

/// <summary>Hurtigfeltet: «Styremøte fredag kl 18–20 på Folkets hus /jobb».</summary>
public sealed class Hurtigfelt(Kalenderlager lager, Func<DateTimeOffset?>? dag = null, Func<DateTimeOffset>? klokke = null)
{
    public const string Eksempel = "F.eks. «Styremøte fredag kl 18–20 på Folkets hus /jobb»";
    private readonly Func<DateTimeOffset> _naa = klokke ?? (() => DateTimeOffset.Now);
    private string _tekst = "";
    private string? _valgt;
    private bool _lagrer;

    public event Action? Endret;
    public string? Feil { get; private set; }

    public string Tekst
    {
        get => _tekst;
        set
        {
            string? foer = Resultat?.Kalenderhint;
            _tekst = value;
            Feil = null;
            // En ny «/kalender» går foran den som var valgt med knappen
            if (Resultat?.Kalenderhint is { } h && h != foer) _valgt = null;
            Endret?.Invoke();
        }
    }

    /// <summary>Teksten er sagt, så «klokka to» er midt på dagen, og <see cref="Advarsel"/> sier hva som er usikkert.</summary>
    public bool Tale { get; init; }
    public Hurtigtolk.Resultat? Resultat => _tekst.Trim() == "" ? null : Hurtigtolk.Tolk(_tekst, _naa(), dag?.Invoke(), Tale);
    public void Velg(string? kalender) { _valgt = kalender; Endret?.Invoke(); }
    public Kalender? Maal => lager.Kalender(_valgt) ?? Hurtigtolk.FinnKalender(Resultat?.Kalenderhint, lager.Skrivbare) ?? lager.Standard;
    /// <summary>«fredag 8. januar» som er en torsdag. Null når alt stemmer.</summary>
    public string? Advarsel => _tekst == "" ? null : Tale ? Resultat?.Usikker : Datosjekk.Finn(_tekst, _naa(), _naa()).FirstOrDefault()?.Advarsel;
    public bool KanLagre => !_lagrer && Resultat is { Tittel: not "" };

    /// <summary>Gir id-en og dagen, eller null (se <see cref="Feil"/>).</summary>
    public async Task<(string Id, DateTimeOffset Dag)?> LagreAsync()
    {
        if (!KanLagre) return null;
        var r = Resultat!;
        _lagrer = true;
        Endret?.Invoke();
        try
        {
            if (lager.Kalendere.Count == 0) await lager.HentKalendereAsync();
            if (Maal is not { } k) { Feil = "Fant ingen kalender å legge den i."; return null; }
            string id = lager.LagreIBakgrunnen(r.TilUtkast(), k, Omfang.Alle, send: false);
            (_tekst, _valgt) = ("", null);
            return (id, Tid.DagStart(r.Start));
        }
        finally { _lagrer = false; Endret?.Invoke(); }
    }

    /// <summary>«Flere valg»: det tolkede åpnes i skjemaet.</summary>
    public (Utkast Utkast, string? Kalender) FlereValg() => (Resultat?.TilUtkast() ?? Utkast.Paa(dag?.Invoke() ?? _naa()), Maal?.Id);
}

/// <summary>Søket: treff på PC-en med en gang, og så hele kalenderen hos Google.</summary>
public sealed class Kalendersok(Kalenderlager lager, Func<DateTimeOffset>? klokke = null, Func<TimeSpan, CancellationToken, Task>? vent = null)
{
    private readonly Func<DateTimeOffset> _naa = klokke ?? (() => DateTimeOffset.Now);
    private readonly Func<TimeSpan, CancellationToken, Task> _vent = vent ?? Task.Delay;
    private CancellationTokenSource? _jobb;
    private IReadOnlyList<Hendelse> _treff = [];

    public event Action? Endret;
    public string Tekst { get; private set; } = "";
    public bool Soker { get; private set; }
    public string? Feil { get; private set; }
    /// <summary>Første først.</summary>
    public IReadOnlyList<Hendelse> Kommende => lager.Ferske(_treff).Where(h => h.Slutt > _naa()).OrderBy(h => h.Start).ToList();
    /// <summary>Siste først.</summary>
    public IReadOnlyList<Hendelse> Tidligere => lager.Ferske(_treff).Where(h => h.Slutt <= _naa()).OrderByDescending(h => h.Start).ToList();
    /// <summary>«Fikk ikke søkt i Felles, Jobb.», eller null.</summary>
    public string? Mangler => lager.SokManglet.Count > 0 && Tekst != "" && !Soker ? "Fikk ikke søkt i " + string.Join(", ", lager.SokManglet) + "." : null;

    public async Task SettAsync(string tekst)
    {
        _jobb?.Cancel();
        var ct = (_jobb = new()).Token;
        (Tekst, Feil) = (tekst.Trim(), null);
        if (Tekst == "") { (_treff, Soker) = ([], false); Endret?.Invoke(); return; }
        try
        {
            await _vent(TimeSpan.FromMilliseconds(150), ct);
            _treff = lager.LokaleTreff(Tekst);
            Soker = true;
            Endret?.Invoke();
            await _vent(TimeSpan.FromMilliseconds(200), ct);
            var alle = await lager.SokAsync(Tekst, ct);
            if (ct.IsCancellationRequested) return;
            _treff = [.. alle, .. _treff.ExceptBy(alle.Select(h => h.Id), h => h.Id)];
        }
        catch (OperationCanceledException) { return; }
        catch (GoogleFeil) when (!ct.IsCancellationRequested) { Feil = "Søket feilet"; }
        catch (GoogleFeil) { return; }
        Soker = false;
        Endret?.Invoke();
    }
}
