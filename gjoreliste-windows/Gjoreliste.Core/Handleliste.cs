using System.Globalization;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Én vare på handlelista (en rad i hjem_liste).</summary>
public sealed class Vare : Rad
{
    internal static Vare? Les(JsonNode? n) =>
        LesObjekt<Vare>(n) is Vare v && v.S("id") is { Length: > 0 } && v.S("tekst") != null ? v : null;
    internal static Vare Ny(string id, string navn, string hvem, string tid) =>
        Lag<Vare>(Json.Objekt(("id", id), ("tekst", navn), ("done", false), ("laget_av", hvem), ("created_at", tid)));
    internal Vare Med(bool handlet, string? tid) => Kopi(this, v => { v.Sett("done", handlet); v.Sett("done_at", tid); });

    public string Id => S("id") ?? "";
    public string Navn => S("tekst") ?? "";
    public bool Handlet => B("done") == true;
    public string? HandletTid => S("done_at");
    public string? LagtTilAv => S("laget_av");
    public string Laget => S("created_at") ?? "";
}

/// <summary>En vare som er kjøpt før, og hvor mange ganger.</summary>
public sealed class KjentVare : Rad
{
    public string Navn => S("tekst") ?? "";
    public int Ganger => I("ganger") ?? 0;
    internal string Nokkel => Navn.ToLowerInvariant();
}

public enum LagtTil { Ny, Fantes, Tom }

/// <summary>Det som står i angre-boblen. Slettet = false betyr handlet.</summary>
public sealed record HandleAngre(Vare Vare, bool Slettet);

/// <summary>Feilen i banneret. Avviste endringer legges i køen igjen med «Prøv igjen».</summary>
public sealed record HandleFeil(string Tjeneste, string Kode, string Melding)
{
    internal IReadOnlyList<VentendeOp> Avvist { get; init; } = Array.Empty<VentendeOp>();
    internal IReadOnlyList<string> Varer { get; init; } = Array.Empty<string>();
}

/// <summary>
/// Den delte handlelista (tabellen hjem_liste med liste = handle), med sin egen kø. Samme regler som i Handle, Hjem og
/// Gjøreliste. Poengene gis av databasen når siste vare krysses av, uansett app.
/// </summary>
public sealed class Handleliste
{
    /// <summary>Poengene raden «Handle N ting» viser.</summary>
    public const int Poeng = 15;

    private const string Tabell = "hjem_liste";
    private const string Fil = "handle.json";
    private const string Felt = "id,tekst,done,done_at,laget_av,created_at";

    private readonly Api _api;
    private readonly Disk _disk;
    private readonly IKlokke _klokke;
    private readonly Func<TimeSpan, CancellationToken, Task> _vent;
    private readonly Action<string, string, Exception?>? _logg;
    private readonly List<VentendeOp> _ko = new();
    private readonly Dictionary<string, string> _navnPaaRad = new();
    private List<Vare> _varer = new();
    private List<KjentVare> _kjente = new();
    private List<Vare> _handlet = new();
    private DateTimeOffset? _sistAlt;
    private int _endringsNr;
    private readonly EnOmGangen _sending = new();

    internal Handleliste(Api api, Disk disk, IKlokke klokke, Func<TimeSpan, CancellationToken, Task> vent, Action<string, string, Exception?>? logg)
    {
        (_api, _disk, _klokke, _vent, _logg) = (api, disk, klokke, vent, logg);
        string? tekst = disk.Les(Fil);
        if (tekst == null) return;
        _ko = Ko.Les(tekst, out int tapt);
        if (tapt > 0)
        {
            disk.TaVarePaa(Fil);
            _logg?.Invoke("handle-lager", "Handlelista på PC-en kunne ikke leses helt.", null);
        }
        if (Json.Les(tekst) is not JsonObject rot) return;
        _varer = LesVarer(rot["varer"]);
        _handlet = LesVarer(rot["handlet"]);
        _kjente = Rad.LesListe<KjentVare>(rot["kjente"]);
        Lastet = Json.Bool(rot["lastet"]) == true;
        // En sletting som sto i angre-boblen da appen ble lukket, gjelder
        if (Json.Str(rot["slettes"]) is string id) Ko.LeggTil(VentendeOp.Slett(Tabell, id), _ko, false);
    }

    public event Action? Endret;

    /// <summary>Alt som står på lista nå, eldste først.</summary>
    public IReadOnlyList<Vare> Varer => _varer;
    public IReadOnlyList<KjentVare> Kjente => _kjente;
    public bool Lastet { get; private set; }
    /// <summary>«Uten nett» når siste forsøk ikke nådde serveren.</summary>
    public string? Frakoblet { get; private set; }
    public HandleFeil? Feil { get; private set; }
    public HandleAngre? Angre { get; private set; }
    public int AntallVenter => _ko.Count + (Angre?.Slettet == true ? 1 : 0);
    public string VentendeTekst => _ko.Count == 1 ? "1 endring sendes når nettet er tilbake." : _ko.Count + " endringer sendes når nettet er tilbake.";
    /// <summary>Hvem som bruker PC-en. Følger med nye varer.</summary>
    public string Hvem { get; set; } = "Tor";
    internal IReadOnlyList<VentendeOp> Koen => _ko;

    /// <summary>«Handle 3 ting», eller null når lista er tom.</summary>
    public string? Tittel => _varer.Count == 0 ? null : "Handle " + _varer.Count + " ting";
    public string Undertekst => Varetekst(_varer.Select(v => v.Navn).ToList());

    /// <summary>«Pleier å kjøpe»: de vanligste varene som ikke står på lista.</summary>
    public IReadOnlyList<KjentVare> Pleier(int antall = 3) => Ledige().Take(antall).ToList();

    /// <summary>«Handlet» med én rad per vare.</summary>
    public IReadOnlyList<Vare> HandletPerVare()
    {
        var sett = new HashSet<string>();
        return _handlet.Where(v => sett.Add(v.Navn.ToLowerInvariant())).ToList();
    }

    /// <summary>Forslag mens du skriver, høyst seks.</summary>
    public IReadOnlyList<KjentVare> Forslag(string sok)
    {
        string s = sok.Trim().ToLowerInvariant();
        List<KjentVare> ledige = Ledige().ToList();
        if (s.Length == 0) return ledige.Take(6).ToList();
        return ledige.Where(k => k.Nokkel.StartsWith(s, StringComparison.Ordinal))
            .Concat(ledige.Where(k => !k.Nokkel.StartsWith(s, StringComparison.Ordinal) && k.Nokkel.Contains(s)))
            .Where(k => k.Nokkel != s).Take(6).ToList();
    }

    /// <summary>«Melk, egg, kaffe og kattemat». Mange varer: de fem første «og 7 til».</summary>
    public static string Varetekst(IReadOnlyList<string> navn)
    {
        if (navn.Count == 0) return "";
        List<string> deler = navn.Select((n, i) => i == 0 ? n : MidtISetning(n)).ToList();
        if (deler.Count > 6) deler = deler.Take(5).Append((deler.Count - 5) + " til").ToList();
        return Tekst.Oppramsing(deler);
    }

    /// <summary>Liten forbokstav, men forkortelser beholdes («OLW-chips», «C-vitamin»).</summary>
    internal static string MidtISetning(string navn)
    {
        string resten = string.Concat(navn.TakeWhile(c => !char.IsWhiteSpace(c)).Skip(1));
        return resten.StartsWith('-') || resten.Any(char.IsUpper) ? navn : Tekst.LitenForst(navn);
    }

    // ---- Endringer ----

    /// <summary>Legger en vare på lista. Står den der fra før, legges den ikke inn to ganger.</summary>
    public LagtTil LeggTil(string navn)
    {
        string t = navn.Trim();
        if (t.Length == 0) return LagtTil.Tom;
        if (_varer.Any(v => Samme(v.Navn, t))) return LagtTil.Fantes;
        string id = Guid.NewGuid().ToString();
        _varer = _varer.Append(Vare.Ny(id, t, Hvem, Iso(_klokke.Naa))).ToList();
        IKo(VentendeOp.SettInn(Tabell, id, Json.Objekt(("id", id), ("liste", "handle"), ("tekst", t), ("laget_av", Hvem))));
        return LagtTil.Ny;
    }

    public void KryssAv(string id)
    {
        if (_varer.FirstOrDefault(v => v.Id == id) is not Vare v) return;
        FullforAngre();
        _navnPaaRad[id] = v.Navn;
        string naa = Iso(_klokke.Naa);
        Vare ferdig = v.Med(true, naa);
        _varer = _varer.Where(x => x.Id != id).ToList();
        _handlet = _handlet.Prepend(ferdig).ToList();
        Angre = new HandleAngre(ferdig, false);
        IKo(VentendeOp.Oppdater(Tabell, id, Json.Objekt(("done", true), ("done_at", naa), ("updated_at", naa))));
        SkjulAngreOmLitt();
    }

    /// <summary>Sletter en vare. Slettingen sendes først når angre-boblen er borte.</summary>
    public void Slett(string id)
    {
        if (_varer.FirstOrDefault(v => v.Id == id) is not Vare v) return;
        FullforAngre();
        _navnPaaRad[id] = v.Navn;
        _endringsNr++;
        _varer = _varer.Where(x => x.Id != id).ToList();
        Angre = new HandleAngre(v, true);
        Lagre();
        Endret?.Invoke();
        SkjulAngreOmLitt();
    }

    /// <summary>Boblen står så lenge dette er sant (mikrofonen er i bruk).</summary>
    internal Func<bool>? HoldAngre { get; set; }

    /// <summary>Tar bort varer som nettopp ble lagt på.</summary>
    internal void Fjern(IEnumerable<string> ider)
    {
        foreach (string id in ider)
        {
            if (_varer.FirstOrDefault(v => v.Id == id) is not Vare v) continue;
            _navnPaaRad[id] = v.Navn;
            _varer = _varer.Where(x => x.Id != id).ToList();
            IKo(VentendeOp.Slett(Tabell, id));
        }
    }

    /// <summary>Falsk når det ikke var noe å angre.</summary>
    public bool AngreSiste()
    {
        if (Angre is not HandleAngre a) return false;
        Vare v = a.Vare.Med(false, null);
        Angre = null;
        _handlet = _handlet.Where(x => x.Id != v.Id).ToList();
        if (_varer.All(x => x.Id != v.Id)) _varer = _varer.Append(v).OrderBy(x => x.Laget, StringComparer.Ordinal).ToList();
        if (a.Slettet)
        {
            _endringsNr++;
            Lagre();
            Endret?.Invoke();
        }
        else
        {
            IKo(VentendeOp.Oppdater(Tabell, v.Id, Json.Objekt(("done", false), ("done_at", null), ("updated_at", Iso(_klokke.Naa)))));
        }
        return true;
    }

    /// <summary>Gjør ferdig det som står i angre-boblen. Kalles også når vinduet lukkes.</summary>
    public void FullforAngre()
    {
        if (Angre is not HandleAngre a) return;
        Angre = null;
        if (a.Slettet) IKo(VentendeOp.Slett(Tabell, a.Vare.Id));
        else Endret?.Invoke();
    }

    public void LukkFeil()
    {
        Feil = null;
        Endret?.Invoke();
    }

    private async void SkjulAngreOmLitt()
    {
        HandleAngre? denne = Angre;
        await _vent(TimeSpan.FromSeconds(6), CancellationToken.None);
        while (ReferenceEquals(Angre, denne) && HoldAngre?.Invoke() == true) await _vent(TimeSpan.FromSeconds(1), CancellationToken.None);
        if (ReferenceEquals(Angre, denne)) FullforAngre();
    }

    private void IKo(VentendeOp op)
    {
        _endringsNr++;
        GlemAvvist(op);
        Ko.LeggTil(op, _ko, _sending.Paagaar);
        Lagre();
        Endret?.Invoke();
        _ = SendAsync();
    }

    // ---- Nett ----

    /// <summary>Sender det som venter, i rekkefølge. Stopper ved første feil som skyldes nett.</summary>
    internal Task SendAsync() => _sending.Kjor(SendAlleAsync);

    private async Task SendAlleAsync()
    {
        while (_ko.Count > 0)
        {
            VentendeOp op = _ko[0];
            op.Forsokt = true;
            Lagre();
            try
            {
                switch (op.Art)
                {
                    case OpArt.SettInn: await _api.SettInnAsync(Tabell, op.Felter, ignorer: true); break;
                    case OpArt.Oppdater: await _api.OppdaterAsync(Tabell, op.RadId, op.Felter); break;
                    default: await _api.SlettAsync(Tabell, op.RadId); break;
                }
                _ko.Remove(op);
                // En henting som gikk samtidig, kan ha lest lista før endringen: da brukes ikke svaret
                _endringsNr++;
                SettFrakoblet(null);
                Lagre();
            }
            catch (SupabaseFeil feil) when (feil.Status == 401)
            {
                return; // Innloggingen vises av Motor. Endringen ligger
            }
            catch (SupabaseFeil feil) when (Ko.Midlertidig(feil))
            {
                SettFrakoblet(feil.Status == null ? "Uten nett" : "Får ikke kontakt med serveren");
                return;
            }
            catch (SupabaseFeil feil) when (feil.Status != null)
            {
                // Serveren har avvist selve endringen: ta den ut, så køen ikke låser seg
                _ko.Remove(op);
                Lagre();
                VisAvvist(op, feil);
            }
            catch (Exception feil)
            {
                _logg?.Invoke("handle-sending", "Handlelista kunne ikke sendes.", feil);
                SettFrakoblet("Får ikke kontakt");
                return;
            }
        }
    }

    /// <summary>
    /// Henter lista. <paramref name="alt"/>: hent også «Handlet» og tidligere kjøp nå, ellers høyst hvert tiende minutt.
    /// </summary>
    public async Task LastAsync(bool alt = false)
    {
        if (!_api.Supabase.ErInnlogget) return;
        await SendAsync();
        int nr = _endringsNr;
        bool medAlt = alt || _sistAlt is not DateTimeOffset s || _klokke.Naa - s > TimeSpan.FromMinutes(10);
        try
        {
            List<Vare> aapne = LesVarer(await _api.VelgAsync(Tabell, ("select", Felt), ("liste", "eq.handle"), ("done", "eq.false"), ("order", "created_at")));
            List<Vare>? ferdige = null;
            List<KjentVare>? kjente = null;
            if (medAlt)
            {
                ferdige = LesVarer(await _api.VelgAsync(Tabell, ("select", Felt), ("liste", "eq.handle"), ("done", "eq.true"),
                    ("done_at", "gte." + Iso(_klokke.Naa.AddDays(-30))), ("order", "done_at.desc"), ("limit", "100")));
                kjente = Rad.LesListe<KjentVare>(await _api.RpcAsync("handle_varer", Json.Objekt(("antall", 200)))).Where(k => k.Navn.Length > 0).ToList();
            }
            Frakoblet = null;
            if (nr == _endringsNr && _ko.Count == 0)
            {
                _varer = Angre is { Slettet: true } a ? aapne.Where(v => v.Id != a.Vare.Id).ToList() : aapne;
                if (ferdige != null) _handlet = ferdige;
                if (kjente != null) _kjente = kjente;
                if (medAlt) _sistAlt = _klokke.Naa;
                Lastet = true;
                Lagre();
            }
            Endret?.Invoke();
        }
        catch (SupabaseFeil feil) when (feil.Status == 401)
        {
            // Vises av Motor
        }
        catch (SupabaseFeil feil) when (feil.UtenNett && feil.Status == null)
        {
            SettFrakoblet("Uten nett");
        }
        catch (Exception feil)
        {
            _logg?.Invoke("handle-henting", "Henting av handlelista feilet.", feil);
            if (!Lastet) Feil = new HandleFeil("Henting av handlelista", Feiltekst.Kode(feil), "Lista kunne ikke hentes.");
            SettFrakoblet("Får ikke kontakt med serveren");
        }
    }

    /// <summary>Sender alt, også en sletting i angre-boblen. Sant når køen ble tom.</summary>
    internal async Task<bool> SendForUtloggingAsync()
    {
        FullforAngre();
        while (_sending.Paagaar) await _sending.Vent();
        await SendAsync();
        return _ko.Count == 0;
    }

    internal void TomAlt()
    {
        _endringsNr++;
        _varer = new();
        _kjente = new();
        _handlet = new();
        _ko.Clear();
        (_sistAlt, Lastet, Angre, Feil, Frakoblet) = (null, false, null, null, null);
        _disk.Slett(Fil);
        Endret?.Invoke();
    }

    /// <summary>Det serveren avviste, legges i køen igjen, og lista hentes på nytt.</summary>
    public async Task ProvIgjenAsync()
    {
        FullforAngre();
        IReadOnlyList<VentendeOp> avvist = Feil?.Avvist ?? Array.Empty<VentendeOp>();
        Feil = null;
        foreach (VentendeOp op in avvist)
        {
            // Er varen lagt inn på nytt i mellomtiden, skal den ikke stå to ganger
            if (op.Art == OpArt.SettInn && Varenavn(op) is string n && _varer.Any(v => v.Id != op.RadId && Samme(v.Navn, n))) continue;
            op.Forsokt = false;
            _endringsNr++;
            Ko.LeggTil(op, _ko, _sending.Paagaar);
            if (op.Art == OpArt.SettInn && _handlet.FirstOrDefault(v => v.Id == op.RadId)?.HandletTid is string naar)
                Ko.LeggTil(VentendeOp.Oppdater(Tabell, op.RadId, Json.Objekt(("done", true), ("done_at", naar), ("updated_at", naar))), _ko, _sending.Paagaar);
        }
        if (avvist.Count > 0) Lagre();
        Endret?.Invoke();
        await LastAsync(alt: true);
    }

    /// <summary>Har han gjort noe nytt med varen etterpå, gjelder ikke den avviste endringen lenger.</summary>
    private static bool Foreldet(VentendeOp gammel, VentendeOp ny) =>
        gammel.RadId == ny.RadId && (ny.Art == OpArt.Slett || (ny.Art == OpArt.Oppdater && gammel.Art == OpArt.Oppdater));

    private void GlemAvvist(VentendeOp ny)
    {
        if (Feil is not HandleFeil f || !f.Avvist.Any(o => Foreldet(o, ny))) return;
        List<VentendeOp> rest = f.Avvist.Where(o => !Foreldet(o, ny)).ToList();
        List<string> navn = rest.Select(Varenavn).Where(n => n != null).Select(n => n!).Distinct().ToList();
        Feil = rest.Count == 0 ? null : f with { Avvist = rest, Varer = navn, Melding = AvvistTekst(navn) };
    }

    private static string AvvistTekst(IReadOnlyList<string> navn) => navn.Count == 0
        ? "En endring i handlelista ble avvist."
        : "Serveren avviste endringen av " + string.Join(", ", navn.Select(n => "«" + n + "»")) + ".";

    private void VisAvvist(VentendeOp op, SupabaseFeil feil)
    {
        if (_ko.Any(o => Foreldet(op, o))) return; // erstattet mens den ble sendt
        List<string> navn = (Feil?.Varer ?? Array.Empty<string>()).ToList();
        if (Varenavn(op) is string n && !navn.Contains(n)) navn.Add(n);
        string tekst = AvvistTekst(navn);
        Feil = new HandleFeil("Lagring på serveren", Feiltekst.Kode(feil), tekst)
        {
            Avvist = (Feil?.Avvist ?? Array.Empty<VentendeOp>()).Append(op).ToList(), Varer = navn,
        };
        _logg?.Invoke("handle-sending", tekst, feil);
        Endret?.Invoke();
    }

    private string? Varenavn(VentendeOp op) =>
        Json.Str(op.Felter["tekst"]) ?? _varer.Concat(_handlet).FirstOrDefault(v => v.Id == op.RadId)?.Navn ?? _navnPaaRad.GetValueOrDefault(op.RadId);

    private void SettFrakoblet(string? tekst)
    {
        if (Frakoblet == tekst) return;
        Frakoblet = tekst;
        Endret?.Invoke();
    }

    private IEnumerable<KjentVare> Ledige()
    {
        HashSet<string> paa = _varer.Select(v => v.Navn.ToLowerInvariant()).ToHashSet();
        return _kjente.Where(k => !paa.Contains(k.Nokkel));
    }

    private static List<Vare> LesVarer(JsonNode? n) =>
        n is JsonArray a ? a.Select(Vare.Les).Where(v => v != null).Select(v => v!).ToList() : new();

    private void Lagre()
    {
        var rot = (JsonObject)Json.Les(Ko.Skriv(_ko))!;
        rot["varer"] = Json.Liste(_varer);
        rot["handlet"] = Json.Liste(_handlet);
        rot["kjente"] = Json.Liste(_kjente);
        rot["lastet"] = Lastet;
        if (Angre is { Slettet: true } a) rot["slettes"] = a.Vare.Id;
        _disk.Skriv(Fil, Json.Tekst(rot));
    }

    private static bool Samme(string a, string b) => a.ToLowerInvariant() == b.ToLowerInvariant();

    private static string Iso(DateTimeOffset t) => t.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);
}
