using System.Text.Json.Nodes;

namespace Almanakk.Core;

public sealed partial class Kalenderlager
{
    private static DateTimeOffset RettFoer(Hendelse h) =>
        h.HeleDagen ? Tid.LeggTilDager(Tid.DagStart(h.OpprinneligStart), -1) : h.OpprinneligStart.AddSeconds(-1);

    private static bool ErFoerste(Hendelse forekomst, Hendelse serie) => (forekomst.OpprinneligStart - serie.Start).Duration() < TimeSpan.FromMinutes(1);
    private static JsonArray Linjer(IEnumerable<string> l) => new(l.Select(x => (JsonNode?)x).ToArray());

    /// <summary>Teller skrivingene som kom fram, så et forsøk som stoppet midtveis ikke regnes som aldri sendt.</summary>
    private async Task<T> Skriv<T>(Task<T> kall) { var svar = await kall; _skrevet++; return svar; }
    private async Task Skriv(Task kall) { await kall; _skrevet++; }

    /// <summary>Lager hendelsen som første av flere skritt. Null når den er laget, men svaret var uleselig: de neste skrittene må gjøres likevel.</summary>
    private async Task<Hendelse?> OpprettFoerstAsync(Kalender til, JsonObject felt, bool send, string klientId)
    {
        try { return await Skriv(_google.OpprettAsync(til, felt, send, klientId)); }
        catch (GoogleFeil f) when (f.Type == GoogleFeiltype.LagretUlest) { _skrevet++; return null; }
    }

    /// <summary>Lagrer hos Google. Gir id-en hendelsen i skjemaet har etterpå (for en serie: forekomsten).</summary>
    private async Task<EkteId?> LagreNettAsync(Utkast u, Kalender til, Omfang omfang, bool send, string klientId, Koendring? op = null)
    {
        var regel = u.Gjentakelse;
        // «Slutter på dato» gjelder hele dagen, ellers faller siste forekomst bort
        if (!u.HeleDagen && regel?.Til is { } slutter) regel = regel with { Til = Tid.FraLokal(Tid.Lokal(slutter).Date.AddDays(1).AddSeconds(-1)) };
        if (StoppGjest(u.Eksisterende, omfang) is { } nei) throw new GoogleFeil(GoogleFeiltype.Server, nei);
        var felt = GoogleKalender.Felt(u);
        if (regel != null) felt["recurrence"] = Linjer([regel.Skriv(u.HeleDagen)]);

        if (u.Eksisterende is not { } gammel)
        {
            if (u.KopiAv is { } kopi) await BevarFraAsync(felt, Oversett(kopi));
            var laget = await Skriv(_google.OpprettAsync(til, felt, send, klientId));
            if (regel != null)
            {
                _serieHentesFor = op?.Id;
                try { await HentPaaNyttAsync(); } finally { _serieHentesFor = null; }
                return Forekomst(til.Id, laget.HendelseId, u.Start, u.HeleDagen);
            }
            SettLagret(laget);
            Bygg();
            return new(laget.Id, null);
        }
        var kilde = Kalender(gammel.KalenderNokkel) ?? throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke kalenderen hendelsen ligger i.");
        void FjernGammel()
        {
            _alle.Remove(gammel.Id);
            if (op?.VistId is { } v) _alle.Remove(v);
        }

        // Enkelt hendelse
        if (gammel.SerieId is not { } serieId)
        {
            var kal = kilde;
            if (kilde.Id != til.Id)
            {
                if (kilde.KontoId == til.KontoId)
                {
                    try { await Skriv(_google.FlyttAsync(kilde, til, gammel.HendelseId, false)); }
                    catch (GoogleFeil f) when (f.FinnesIkke) { await _google.HentAsync(til, gammel.HendelseId); }   // flyttet alt i et forsøk uten svar?
                    kal = til;
                }
                else
                {
                    // En kopi av andres møte følger ikke møtet videre, og slettingen av originalen er et nei
                    if (gammel.MegSomGjest() != null)
                        throw new GoogleFeil(GoogleFeiltype.Server, "Du er invitert til møtet, så det kan ikke flyttes til en kalender på en annen konto.");
                    try
                    {
                        var raa = await _google.HentRaaAsync(kilde, gammel.HendelseId);
                        GoogleKalender.Bevar(felt, raa);
                        felt["attendees"] = GoogleKalender.Deltakere(u.Deltakere, raa.Rader("attendees"), ny: true);
                    }
                    catch (GoogleFeil f) when (f.FinnesIkke) { }   // forrige forsøk kom fram
                    var laget = await OpprettFoerstAsync(til, felt, send, klientId);
                    await Skriv(_google.SlettAsync(kilde, gammel.HendelseId, false));
                    FjernGammel();
                    if (laget != null) { SettLagret(laget); Bygg(); } else await HentPaaNyttAsync();
                    return new(til.Id + "|" + klientId, null);
                }
            }
            var bare = await BareEndretAsync(felt, u, gammel, kal);
            var ny = bare.Count == 0 ? (await _google.HentAsync(kal, gammel.HendelseId)).Hendelse : await Skriv(_google.EndreAsync(kal, gammel.HendelseId, bare, send));
            FjernGammel();
            if (regel != null)
            {
                _serieHentesFor = op?.Id;
                try { await HentPaaNyttAsync(); } finally { _serieHentesFor = null; }
                return Forekomst(kal.Id, gammel.HendelseId, u.Start, u.HeleDagen);
            }
            SettLagret(ny);
            Bygg();
            return new(ny.Id, null);
        }

        if (omfang == Omfang.DenneBare)
        {
            felt.Remove("recurrence");
            var ny = await Skriv(_google.EndreAsync(kilde, gammel.HendelseId, await BareEndretAsync(felt, u, gammel, kilde), send));
            FjernGammel();
            SettLagret(ny);
            Bygg();
            if (kilde.Id != til.Id)
                MeldFeil("Google Kalender kan ikke flytte én hendelse i en serie til en annen kalender. Resten av endringen er lagret. Velg «Endre hele serien» for å flytte alle.", sted: "kalender-flytt");
            return new(ny.Id, ny.SerieId);
        }

        // Hele serien, eller denne og alle senere
        bool sammeKonto = kilde.KontoId == til.KontoId, flyttet = false;
        (Hendelse Hendelse, IReadOnlyList<string> Regler) serie;
        try { serie = await _google.HentAsync(kilde, serieId); }
        catch (GoogleFeil f) when (f.FinnesIkke && kilde.Id != til.Id && sammeKonto) { serie = await _google.HentAsync(til, serieId); flyttet = true; }
        var gammelRegel = Regel(serie.Regler);
        var andreLinjer = serie.Regler.Where(l => !ErRegel(l)).ToList();   // EXDATE: dager som er tatt bort, skal ikke komme tilbake
        bool aldri = u.GjentakelseHentet && u.Gjentakelse == null;
        // Flyttes serien til en annen dag, følger ukedagen i regelen med, men bare når Tor ikke selv valgte dager
        Regel? MedDag(Regel? r) => r == null || r.Dager != gammelRegel?.Dager && !r.Dager.Equals(gammelRegel?.Dager) || r.Hyppighet != gammelRegel?.Hyppighet
            ? r : r.Flyttet(gammel.Start, u.Start);

        EkteId? ekte;
        (string Kalender, string Serie) nyForekomst;
        if (omfang == Omfang.Alle || ErFoerste(gammel, serie.Hendelse))
        {
            var kal = kilde;
            if (kilde.Id != til.Id && sammeKonto)
            {
                if (!flyttet) await Skriv(_google.FlyttAsync(kilde, til, serieId, false));
                kal = til;
            }
            var start = aldri ? u.Start : FlyttSerie(serie.Hendelse.Start, gammel.Start, u.Start);
            var slutt = u.HeleDagen ? Tid.LeggTilDager(start, Tid.DagerMellom(u.Start, u.Slutt)) : start + (u.Slutt - u.Start);
            var f = GoogleKalender.Felt(u, start, slutt);
            f["attendees"] = GoogleKalender.Deltakere(Flett(u.Deltakere, gammel.Deltakere, serie.Hendelse.Deltakere), (await _google.HentRaaAsync(kal, serieId)).Rader("attendees"));
            var nyRegel = MedDag(regel ?? gammelRegel);
            f["recurrence"] = Linjer(aldri ? [] : nyRegel != null && (regel != null || nyRegel != gammelRegel) ? [nyRegel.Skriv(u.HeleDagen), .. andreLinjer] : serie.Regler);
            await Skriv(_google.EndreAsync(kal, serieId, f, send));
            ekte = aldri ? new(kal.Id + "|" + serieId, null) : null;
            nyForekomst = (kal.Id, serieId);
            if (!sammeKonto)
                MeldFeil("Google Kalender kan ikke flytte en serie til en kalender på en annen konto. Resten av endringen er lagret.", sted: "kalender-flytt");
        }
        else
        {
            if (gammelRegel == null) throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke gjentakelsen til serien.");
            // Telles før den gamle serien kortes av. «10 ganger» delt ved nr. 6 blir 5 + 5
            int foer = gammelRegel.Antall != null ? await _google.ForekomsterFoerAsync(kilde, serieId, gammel) : 0;
            var nyRegel = aldri ? null : MedDag(regel ?? gammelRegel);
            if (gammelRegel.Antall != null && nyRegel is { Til: null, Antall: { } n }) nyRegel = nyRegel with { Antall = Math.Max(1, n - foer) };
            felt.Remove("recurrence");
            if (nyRegel != null) felt["recurrence"] = Linjer([nyRegel.Skriv(u.HeleDagen)]);
            // Den nye lages FØR den gamle kortes av: faller nettet imellom, mangler ingenting, og samme id gir ikke en til
            var raa = await _google.HentRaaAsync(kilde, serieId);
            GoogleKalender.Bevar(felt, raa);
            felt["attendees"] = GoogleKalender.Deltakere(u.Deltakere, raa.Rader("attendees"), ny: true);
            await OpprettFoerstAsync(til, felt, send, klientId);
            ekte = nyRegel == null ? new(til.Id + "|" + klientId, null) : null;
            nyForekomst = (til.Id, klientId);
            await KortAvAsync(kilde, serieId, gammelRegel, andreLinjer, gammel, send);
        }
        _serieHentesFor = op?.Id;
        try
        {
            FjernGammel();
            await HentPaaNyttAsync();
        }
        finally { _serieHentesFor = null; }
        return ekte ?? Forekomst(nyForekomst.Kalender, nyForekomst.Serie, u.Start, u.HeleDagen);
    }

    /// <summary>«Dupliser»: videolenke, farge og synlighet følger med. Er originalen borte, lages kopien uten.</summary>
    private async Task BevarFraAsync(JsonObject felt, string id)
    {
        int i = id.LastIndexOf('|');
        if (ErLokal(id) || Kalender(id[..i]) is not { } k) return;
        try { GoogleKalender.Bevar(felt, await _google.HentRaaAsync(k, id[(i + 1)..])); }
        catch (GoogleFeil f) when (f.Type is not (GoogleFeiltype.UtenNett or GoogleFeiltype.Travel)) { Logg("dupliser", Beskriv(f), f); }
    }

    private Task KortAvAsync(Kalender k, string serieId, Regel regel, IEnumerable<string> andre, Hendelse fra, bool send) =>
        Skriv(_google.EndreAsync(k, serieId, new() { ["recurrence"] = Linjer([(regel with { Antall = null, Til = RettFoer(fra) }).Skriv(fra.HeleDagen), .. andre]) }, send));

    /// <summary>Regnes i dager og klokkeslett, ikke sekunder: over sommertid ble serien ellers en time feil.</summary>
    internal static DateTimeOffset FlyttSerie(DateTimeOffset start, DateTimeOffset fra, DateTimeOffset til)
    {
        static int Minutt(DateTimeOffset d) => (int)Tid.Lokal(d).TimeOfDay.TotalMinutes;
        int m = Minutt(start) + Minutt(til) - Minutt(fra);
        return m is < 0 or >= 1440 ? start + (til - fra) : Tid.Klokkeslett(m, Tid.LeggTilDager(Tid.DagStart(start), Tid.DagerMellom(fra, til)));
    }

    /// <summary>Bare feltene Tor har endret, så en endring gjort et annet sted i mellomtiden ikke tas tilbake.</summary>
    private async Task<JsonObject> BareEndretAsync(JsonObject f, Utkast u, Hendelse e, Kalender k)
    {
        var foer = Utkast.Rediger(e);
        if (f.Str("summary") == e.Tittel) f.Remove("summary");
        if (u.Sted == foer.Sted) f.Remove("location");
        if (u.Notat == foer.Notat) f.Remove("description");
        if (u.HeleDagen == foer.HeleDagen && u.Start == foer.Start && u.Slutt == foer.Slutt) { f.Remove("start"); f.Remove("end"); }
        if (u.Varsel == foer.Varsel) f.Remove("reminders");
        bool vedlegg = u.Vedlegg != null && !Equals(u.Vedlegg, foer.Vedlegg), deltakere = !u.Deltakere.Equals(foer.Deltakere);
        if (!vedlegg) f.Remove("attachments");
        if (!deltakere) f.Remove("attendees");
        if (!vedlegg && !deltakere) return f;
        try
        {
            // Listene bygges på det som ligger der nå, så det andre har lagt til imens, og felt appen ikke kjenner, blir med
            var raa = await _google.HentRaaAsync(k, e.HendelseId);
            if (deltakere) f["attendees"] = GoogleKalender.Deltakere(Flett(u.Deltakere, e.Deltakere, GoogleKalender.LesHendelse(raa, k)?.Deltakere ?? e.Deltakere), raa.Rader("attendees"));
            if (vedlegg)
            {
                var (hadde, har) = ((foer.Vedlegg ?? Liste<Vedlegg>.Tom).Select(v => v.Url).ToHashSet(), u.Vedlegg!.Select(v => v.Url).ToHashSet());
                var der = raa.Rader("attachments").OfType<JsonObject>().Where(o => o.Str("fileUrl") is { } url && !(hadde.Contains(url) && !har.Contains(url))).Select(o => (JsonNode?)o.DeepClone()).ToList();
                var finnes = der.Select(o => o.Str("fileUrl")).ToHashSet();
                f["attachments"] = new JsonArray([.. der, .. GoogleKalender.Vedleggsliste(u.Vedlegg!.Where(v => !finnes.Contains(v.Url))).Select(o => o?.DeepClone())]);
            }
        }
        catch (GoogleFeil feil) when (!feil.BliIKoen) { /* kunne ikke leses: lista fra skjemaet sendes */ }
        return f;
    }

    /// <summary>Lista fra skjemaet med ferske svar fra Google, og med dem andre har lagt til i mellomtiden.</summary>
    internal static List<Deltaker> Flett(IReadOnlyList<Deltaker> valgt, IReadOnlyList<Deltaker> foer, IReadOnlyList<Deltaker> ferske)
    {
        var gamle = foer.DistinctBy(d => d.Id).ToDictionary(d => d.Id);
        var nye = ferske.DistinctBy(d => d.Id).ToDictionary(d => d.Id);
        var ut = valgt.Select(d => gamle.TryGetValue(d.Id, out var g) && g.Status == d.Status && nye.TryGetValue(d.Id, out var n) ? d with { Status = n.Status } : d).ToList();
        var med = valgt.Select(d => d.Id).ToHashSet();
        ut.AddRange(ferske.Where(d => !med.Contains(d.Id) && !gamle.ContainsKey(d.Id)));
        return ut;
    }

    private async Task SlettNettAsync(Hendelse h, Omfang omfang, bool send)
    {
        if (StoppGjest(h, omfang) is { } nei) throw new GoogleFeil(GoogleFeiltype.Server, nei);
        var k = Kalender(h.KalenderNokkel) ?? throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke kalenderen hendelsen ligger i.");
        if (h.SerieId is not { } serieId || omfang == Omfang.DenneBare)
        {
            await _google.SlettAsync(k, h.HendelseId, send);
            MerkSlettet(h.Id);
            _alle.Remove(h.Id);
            Bygg();
            return;
        }
        (Hendelse Hendelse, IReadOnlyList<string> Regler) serie;
        try { serie = await _google.HentAsync(k, serieId); }
        catch (GoogleFeil f) when (f.FinnesIkke) { await HentPaaNyttAsync(); return; }   // forrige forsøk kom fram
        if (omfang == Omfang.Alle || ErFoerste(h, serie.Hendelse)) await _google.SlettAsync(k, serieId, send);
        else
            await KortAvAsync(k, serieId, Regel(serie.Regler) ?? throw new GoogleFeil(GoogleFeiltype.Server, "Fant ikke gjentakelsen til serien."),
                serie.Regler.Where(l => !ErRegel(l)), h, send);
        await HentPaaNyttAsync();
    }
}
