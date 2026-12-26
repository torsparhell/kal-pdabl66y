using System.Text.Json.Nodes;

namespace Budsjett.Core;

public enum Sorteringsfelt { Dato, Belop }

/// <summary>Alle transaksjonene, eller dem på én konto.</summary>
public sealed class TransaksjonsListe : Side
{
    private IReadOnlyList<Transaksjon> _alle = Array.Empty<Transaksjon>();
    private string? _vist;
    private string _stempel;
    private CancellationTokenSource? _sokTid;

    public TransaksjonsListe(Lager lager, string? kontoId = null) : base(lager)
    {
        KontoId = kontoId;
        _stempel = Stempel;
    }

    public string? KontoId { get; }

    // ---- Kontotoppen ----

    public Konto? Konto => KontoId == null ? null : Lager.Kontoer.FirstOrDefault(k => k.Id == KontoId);
    public string Tittel => Konto?.Navn ?? "Alle transaksjoner";
    public string Undertittel => _bareManed ? Lager.ManedNavn : "Alle måneder";
    public string? Saldo => Konto is { } k ? Fmt.Belop(k.Saldo, true) : null;
    public string? IBanken => Konto?.SaldoBank is { } b ? Fmt.Belop(b, true) : null;
    public Fargetone IBankenFarge => Konto?.Avvik == true ? Fargetone.Oransje : Fargetone.Vanlig;
    public string? Oppdatert => Fmt.Siden(Konto?.SaldoTid, Lager.Naa) is { } t ? "Oppdatert " + t : null;

    // ---- Utvalget ----

    private bool _bareManed = true;
    public bool BareManed { get => _bareManed; set { if (Sett(ref _bareManed, value)) { Meld(nameof(Undertittel)); Lager.Start(LastAsync); } } }

    private string _sok = "";
    /// <summary>Søker i mottaker, tekst og notat når Tor har sluttet å skrive.</summary>
    public string Sok
    {
        get => _sok;
        set
        {
            if (!Sett(ref _sok, value?.Trim() ?? "")) return;
            _sokTid?.Cancel();
            var tid = _sokTid = new CancellationTokenSource();
            Lager.Start(async () =>
            {
                try { if (_sok.Length > 0) await Lager.Klokke.Vent(TimeSpan.FromMilliseconds(300), tid.Token); }
                catch (OperationCanceledException) { return; }
                if (!tid.IsCancellationRequested) await LastAsync();
            });
        }
    }
    public string TomTekst => _sok.Length == 0 ? "Ingen transaksjoner" : "Ingen treff";

    private Sorteringsfelt _felt = Sorteringsfelt.Dato;
    private bool _synkende = true;
    public Sorteringsfelt SorterFelt => _felt;
    public bool Synkende => _synkende;
    /// <summary>Trykk på en kolonne: samme kolonne snur rekkefølgen.</summary>
    public void Sorter(Sorteringsfelt felt)
    {
        _synkende = felt != _felt || !_synkende;
        _felt = felt;
        Tegn();
    }

    private IReadOnlyList<Transaksjon> _rader = Array.Empty<Transaksjon>();
    public IReadOnlyList<Transaksjon> Rader { get => _rader; private set => Sett(ref _rader, value); }
    /// <summary>De merkede radene. Skjermen legger til og fjerner; rader som er borte, tas ut ved ny henting.</summary>
    public HashSet<string> Valgte { get; } = new();

    private void Tegn()
    {
        var synlige = _alle.Where(t => !Lager.ErSlettet(t.Id));
        Rader = (_felt, _synkende) switch
        {
            (Sorteringsfelt.Dato, true) => synlige.OrderByDescending(t => t.Dato, StringComparer.Ordinal),
            (Sorteringsfelt.Dato, false) => synlige.OrderBy(t => t.Dato, StringComparer.Ordinal),
            (_, true) => synlige.OrderByDescending(t => t.Belop),
            _ => synlige.OrderBy(t => t.Belop),
        } is { } s ? s.ToList() : Array.Empty<Transaksjon>();
    }

    public override Task LastAsync() => HentAsync(async () =>
    {
        _stempel = Stempel;
        var f = new JsonObject();
        if (KontoId != null) f["konto_id"] = KontoId;
        if (_bareManed) f["maned"] = Lager.ManedIso;
        if (_sok.Length > 0) f["sok"] = _sok;
        var utvalg = f.ToJsonString();
        if (_vist != utvalg)
        {
            _vist = utvalg;
            var lokalt = f.DeepClone().AsObject();
            lokalt["limit"] = 1000;
            lokalt["offset"] = 0;
            _alle = Lager.LagredeTransaksjoner(lokalt) ?? Array.Empty<Transaksjon>();
            Tegn();
        }
        // Feilet hentingen, beholdes forrige liste. Er utvalget byttet imens, gjelder den nye hentingen
        if (await Lager.AlleSiderAsync(f, LastAsync) is not { } alle || _vist != utvalg) return;
        _alle = alle;
        Valgte.IntersectWith(alle.Select(t => t.Id));
        Tegn();
    });

    // ---- Handlinger ----

    /// <summary>Kategoriene i raden: forslagene først.</summary>
    public IReadOnlyList<Kategorivalg> Kategorivalg(Transaksjon? t = null) =>
        (t?.Forslag?.Alternativer ?? Array.Empty<Forslagsvalg>()).Select(a => new Kategorivalg(a.Id, a.Navn, "Forslag"))
            .Concat(Core.Kategorivalg.Liste(Lager)).ToList();

    /// <summary>Setter kategori og godkjenner. Null er «Uten kategori». Radene endres når serveren har sagt ja.</summary>
    public async Task SettKategoriAsync(IReadOnlyList<string> ider, string? kategori)
    {
        if (ider.Count == 0) return;
        if (!await Lager.SettKategoriAsync(ider, kategori)) return;
        var navn = Lager.KategoriNavn(kategori);
        Endre(ider, t => t.ErDelt ? t with { Godkjent = true }   // serveren lar delingen stå
            : t with { Godkjent = true, KategoriId = kategori, Kategori = navn, OverforingKontoId = null, OverforingKonto = null });
        await Lager.LastAsync();
    }

    public void Godkjenn(IReadOnlyList<string> ider)
    {
        ider = ider.ToList();
        if (ider.Count == 0) return;
        Lager.TilbyAngre(ider.Count == 1 ? "Godkjent" : $"{ider.Count} godkjent",
            utfor: async () =>
            {
                if (!await Lager.GodkjennAsync(ider)) return;
                Endre(ider, t => t with { Godkjent = true });
                await Lager.LastAsync();
            },
            vedAvslutning: () => Lager.SkrivNa("godkjenn", new JsonObject { ["ids"] = Json.Ider(ider) }));
    }

    /// <summary>De av radene som kan slettes. Kjøp fra banken kan ikke det.</summary>
    public IReadOnlyList<string> KanSlettes(IEnumerable<string> ider)
    {
        var sett = ider.ToHashSet();
        return _alle.Where(t => sett.Contains(t.Id) && !t.FraBank).Select(t => t.Id).ToList();
    }

    /// <summary>Gir false når ingen av radene kan slettes.</summary>
    public bool Slett(IEnumerable<string> ider)
    {
        var kan = KanSlettes(ider);
        if (kan.Count == 0) return false;
        Valgte.ExceptWith(kan);
        Lager.SlettMedAngre(kan);
        return true;
    }

    /// <summary>Teksten som står ferdig i «Avstem saldo», med øre.</summary>
    public string AvstemForslag => Konto is { } k ? Fmt.Felt(k.SaldoBank ?? k.Saldo) : "";
    public const string AvstemForklaring = "Skriv saldoen banken viser nå. Er det et avvik, legges det inn en justering.";

    public async Task<bool> AvstemAsync(string saldo)
    {
        if (Konto is not { } k) return false;
        if (Tolk.Belop(saldo) is not { } v)
        {
            Lager.UgyldigBelop(saldo);
            return false;
        }
        // Serveren regner avviket fra saldoen, så et nytt forsøk gir ikke to justeringer. Legges ikke i køen: saldoen kan ha endret seg
        try { await Lager.SendNaAsync("avstem", new JsonObject { ["konto_id"] = k.Id, ["saldo"] = Json.Kr(v) }); }
        catch (Exception e)
        {
            Lager.Vis(e, () => AvstemAsync(saldo));
            return false;
        }
        await LastAsync();
        await Lager.LastAsync();
        return true;
    }

    public TransaksjonsSkjema Ny() => new(Lager, null, KontoId);
    public TransaksjonsSkjema Rediger(Transaksjon t) => new(Lager, t);

    private void Endre(IReadOnlyList<string> ider, Func<Transaksjon, Transaksjon> f)
    {
        var sett = ider.ToHashSet();
        _alle = _alle.Select(t => sett.Contains(t.Id) ? f(t) : t).ToList();
        Tegn();
    }

    private string Stempel => (_bareManed ? Lager.ManedIso : "") + "|" + Lager.Oversikt?.IkkeGodkjent;
    protected override void VedSkjult() => Tegn();
    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Oversikt)) foreach (var n in new[] { nameof(Konto), nameof(Tittel), nameof(Saldo), nameof(IBanken), nameof(IBankenFarge), nameof(Oppdatert) }) Meld(n);
        if (navn == nameof(Core.Lager.Maned)) Meld(nameof(Undertittel));
        if (navn is nameof(Core.Lager.Oversikt) or nameof(Core.Lager.Maned) && Stempel != _stempel)
        {
            _stempel = Stempel;
            Lager.Start(LastAsync);
        }
    }

    public override void Dispose()
    {
        _sokTid?.Cancel();
        base.Dispose();
    }
}
