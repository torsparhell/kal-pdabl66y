using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>En del i skjemaet. Teksten står slik den skrives; en urørt del beholder beløpet sitt.</summary>
public sealed class Delfelt : Observerbar
{
    private readonly TransaksjonsSkjema _skjema;
    private readonly string _vist;
    private readonly long _opprinnelig;
    private readonly bool _varUt;

    internal Delfelt(TransaksjonsSkjema skjema, Del del)
    {
        _skjema = skjema;
        _opprinnelig = del.Belop;
        _varUt = skjema.Utgift;
        _vist = _tekst = Fmt.DelFelt(del.Belop);
        _kategori = del.KategoriId ?? "";
        _notat = del.Notat ?? "";
    }

    private string _kategori, _tekst, _notat;
    /// <summary>Kategoriens id, eller tom.</summary>
    public string Kategori { get => _kategori; set { if (Sett(ref _kategori, value ?? "")) _skjema.DelEndret(); } }
    public string BelopTekst { get => _tekst; set { if (Sett(ref _tekst, value)) _skjema.DelEndret(); } }
    public string Notat { get => _notat; set { if (Sett(ref _notat, value)) _skjema.DelEndret(); } }

    internal long Belop => _tekst == _vist ? _varUt == _skjema.Utgift ? _opprinnelig : -_opprinnelig
        : Math.Abs(Tolk.Belop(_tekst) ?? 0) * (_skjema.Utgift ? -1 : 1);
    /// <summary>Det står noe i feltet som ikke er et beløp.</summary>
    internal bool Uleselig => _tekst.Trim().Length > 0 && Tolk.Belop(_tekst) == null;
    internal bool ManglerKategori => _kategori.Length == 0 && Belop != 0;
    internal string Tilstand => $"{_kategori}:{Belop}:{_notat}";
}

/// <summary>
/// Ny eller endret transaksjon. En ny legges til med <see cref="LeggTilAsync"/>. En som finnes, lagres av seg selv når
/// skjemaet lukkes (<see cref="LukkAsync"/>) eller appen avsluttes.
/// </summary>
public sealed class TransaksjonsSkjema : Observerbar, IApentSkjema
{
    private readonly Lager _lager;
    private readonly string _nyId = Json.NyId();
    private string _lagret = "";
    private bool _ferdig;

    public TransaksjonsSkjema(Lager lager, Transaksjon? eksisterende, string? kontoId = null)
    {
        _lager = lager;
        Eksisterende = eksisterende;
        _dato = Dato.Dag(lager.Naa);
        Deler = Array.Empty<Delfelt>();
        if (eksisterende is { } t)
        {
            _konto = t.KontoId;
            _dato = Dato.Les(t.Dato) ?? _dato;
            _ut = t.Belop < 0;
            _belop = Fmt.Felt(Math.Abs(t.Belop));
            _mottaker = t.Motpart ?? "";
            _notat = t.Notat ?? "";
            _valg = t.OverforingKontoId is { } o ? Kategorivalg.OverforingTil(o) : t.KategoriId ?? "";
            if (t.ErDelt)
            {
                _delt = true;
                Deler = t.Deler.Select(d => new Delfelt(this, d)).ToList();
            }
        }
        else _konto = kontoId ?? (lager.Kontoer.FirstOrDefault(k => k.PaBudsjett) ?? lager.Kontoer.FirstOrDefault())?.Id ?? "";
        _lagret = Tilstand;
        lager.Registrer(this);
    }

    public Transaksjon? Eksisterende { get; }
    public bool ErNy => Eksisterende == null;
    /// <summary>Konto, dato, retning og beløp er bankens tall og kan ikke endres.</summary>
    public bool FraBank => Eksisterende?.FraBank == true;
    public bool KanSlettes => Eksisterende is { FraBank: false };
    public string? Banktekst => Eksisterende?.Tekst is { Length: > 0 } t && t != _mottaker ? t : null;

    // ---- Feltene ----

    private string _konto, _belop = "", _mottaker = "", _notat = "", _valg = "";
    private DateOnly _dato;
    private bool _ut = true, _delt, _husk;

    public string Konto { get => _konto; set { if (!FraBank && Sett(ref _konto, value ?? "")) Endret(); } }
    public DateOnly Dag { get => _dato; set { if (!FraBank && Sett(ref _dato, value)) Endret(); } }
    /// <summary>Utgift, ellers inntekt. Delene bytter fortegn med summen.</summary>
    public bool Utgift { get => _ut; set { if (!FraBank && Sett(ref _ut, value)) Endret(); } }
    public string BelopTekst { get => _belop; set { if (!FraBank && Sett(ref _belop, value)) Endret(); } }
    public string Mottaker { get => _mottaker; set { if (Sett(ref _mottaker, (value ?? "").ReplaceLineEndings(" "))) Endret(); } }
    public string Notat { get => _notat; set { if (Sett(ref _notat, value ?? "")) Endret(); } }
    /// <summary>Nøkkelen fra <see cref="Kategorivalg"/>: en kategori, en overføring eller tom.</summary>
    public string Valg { get => _valg; set { if (Sett(ref _valg, value ?? "")) Endret(); } }

    public IReadOnlyList<Konto> Kontoer => _lager.Kontoer;
    public IReadOnlyList<Kategorivalg> Valgliste => MedValgte(Kategorivalg.Liste(_lager, "Ingen"), new[] { _valg })
        .Concat(_lager.Kontoer.Where(k => k.Id != _konto).Select(k =>
            new Kategorivalg(Kategorivalg.OverforingTil(k.Id), $"Overføring {(_ut ? "til" : "fra")} {k.Navn}", "Overføring"))).ToList();
    public IReadOnlyList<Kategorivalg> Delvalg => MedValgte(Kategorivalg.Liste(_lager, "Velg kategori", inntekt: false), Deler.Select(d => d.Kategori)).ToList();

    /// <summary>En kategori som er skjult etterpå, må fortsatt stå i lista. Ellers viste feltet ingenting.</summary>
    private IEnumerable<Kategorivalg> MedValgte(List<Kategorivalg> liste, IEnumerable<string> valgte) => liste.Concat(valgte.Distinct()
        .Where(v => Kategorivalg.Kategori(v) != null && liste.All(l => l.Nokkel != v)).Select(v => new Kategorivalg(v, _lager.KategoriNavn(v) ?? "Ukjent", "Skjult")));

    /// <summary>«Bruk alltid for» mottakeren: lager en fast regel for mottakeren.</summary>
    public bool Husk { get => _husk; set { if (Sett(ref _husk, value)) Endret(); } }
    public string? HuskTekst => !_delt && Kategorivalg.Kategori(_valg) != null && _mottaker.Trim().Length > 0 ? $"Bruk alltid for «{_mottaker.Trim()}»" : null;

    // ---- Oppdeling ----

    public IReadOnlyList<Delfelt> Deler { get; private set; }

    /// <summary>«Del opp på flere kategorier». Den første delen får hele beløpet og kategorien som var valgt.</summary>
    public bool Delt
    {
        get => _delt;
        set
        {
            if (!Sett(ref _delt, value)) return;
            if (value && Deler.Count == 0)
                Deler = new[] { new Del { KategoriId = Kategorivalg.Kategori(_valg), Belop = Belop ?? 0 }, new Del() }.Select(d => new Delfelt(this, d)).ToList();
            Meld(nameof(Deler));
            Endret();
        }
    }

    /// <summary>Den nye delen får det som er igjen.</summary>
    public void LeggTilDel()
    {
        Deler = Deler.Append(new Delfelt(this, new Del { Belop = Rest })).ToList();
        Meld(nameof(Deler));
        Endret();
    }

    public void FjernDel(Delfelt d)
    {
        Deler = Deler.Where(x => x != d).ToList();
        Meld(nameof(Deler));
        Endret();
    }

    private long Rest => (Belop ?? 0) - Deler.Sum(d => d.Belop);
    public string IgjenTekst => "Igjen: " + Fmt.Belop(Rest, true);
    public Fargetone IgjenFarge => Rest != 0 ? Fargetone.Oransje : Fargetone.Dempet;

    // ---- Lagring ----

    /// <summary>Beløpet med fortegn, eller null når det ikke kan leses.</summary>
    public long? Belop => FraBank ? Eksisterende!.Belop : Tolk.Belop(_belop) is { } b ? _ut ? -Math.Abs(b) : Math.Abs(b) : null;
    public bool Gyldig => Belop != null && _konto.Length > 0 && (!_delt || (Rest == 0 && !Deler.Any(d => d.ManglerKategori || d.Uleselig)));

    /// <summary>Hvorfor det ikke kan lagres, eller null.</summary>
    public string? Mangel => !HarEndring ? null : Belop == null ? _belop.Trim().Length == 0 && ErNy ? null : "Skriv et beløp, så kan det lagres."
        : _konto.Length == 0 ? "Velg konto, så kan det lagres."
        : !_delt ? null : Deler.Any(d => d.Uleselig) || Rest != 0 ? "Beløpet må gå opp før endringen kan lagres."
        : Deler.Any(d => d.ManglerKategori) ? "Velg kategori på alle delene, så kan de lagres." : null;

    public bool HarEndring => Tilstand != _lagret;
    /// <summary>Skjemaet kan lukkes uten at noe går tapt.</summary>
    public bool KanLukkes => ErNy || !HarEndring || Gyldig;

    private string Tilstand => string.Join('|', _konto, Dato.Iso(_dato), _ut, _belop, _mottaker, _notat, _valg, _delt, _husk,
        _delt ? string.Join(',', Deler.Select(d => d.Tilstand)) : "");

    internal void DelEndret() => Endret();
    private void Endret()
    {
        foreach (var n in new[] { nameof(Gyldig), nameof(Mangel), nameof(KanLukkes), nameof(HarEndring), nameof(HuskTekst), nameof(IgjenTekst), nameof(IgjenFarge), nameof(Valgliste), nameof(Banktekst) }) Meld(n);
    }

    internal JsonObject? Felter()
    {
        if (Belop is not { } b) return null;
        static string? Tom(string s) => s.Trim().Length == 0 ? null : s.Trim();
        var f = new JsonObject
        {
            ["konto_id"] = _konto, ["dato"] = Dato.Iso(_dato), ["belop"] = Json.Kr(b), ["motpart"] = Tom(_mottaker), ["notat"] = Tom(_notat),
            // Serveren skriver hele raden. Det som ikke kan endres her, sendes med så det ikke blir tømt
            ["tekst"] = Eksisterende?.Tekst, ["flagg"] = Eksisterende?.Flagg,
            ["kategori_id"] = _delt ? null : Kategorivalg.Kategori(_valg), ["overforing_konto_id"] = _delt ? null : Kategorivalg.Konto(_valg),
            ["deler"] = new JsonArray(!_delt ? Array.Empty<JsonNode?>() : Deler.Where(d => d.Belop != 0).Select(d =>
                (JsonNode?)new JsonObject { ["kategori_id"] = d.Kategori.Length == 0 ? null : d.Kategori, ["belop"] = Json.Kr(d.Belop), ["notat"] = Tom(d.Notat) }).ToArray()),
        };
        if (Eksisterende is { } t) f["id"] = t.Id; else f["ny_id"] = _nyId;
        return f;
    }

    private bool _lagrer;
    public bool Lagrer { get => _lagrer; private set => Sett(ref _lagrer, value); }

    /// <summary>Lagrer en ny. Gir false når serveren sa nei; da blir skjemaet stående, og et nytt forsøk lager ikke to.</summary>
    public async Task<bool> LeggTilAsync()
    {
        if (!ErNy || !Gyldig || Lagrer || _ferdig) return false;
        Lagrer = true;
        try
        {
            if (!await LagreAsync()) return false;
            Slutt();
            return true;
        }
        finally { Lagrer = false; }
    }

    private async Task<bool> LagreAsync()
    {
        if (Felter() is not { } f) return false;
        var (id, kategori, husk) = (Eksisterende?.Id ?? _nyId, Kategorivalg.Kategori(_valg), _husk && HuskTekst != null ? _mottaker.Trim() : null);
        // Lukkes appen før raden er lagret, må regelen også med
        var regel = husk != null && kategori != null ? new Ventende(_lager, id, kategori, husk) : null;
        if (!await _lager.LagreTransaksjonAsync(f))
        {
            regel?.Ferdig();
            return false;
        }
        _lager.Start(async () =>
        {
            // De andre hos samme sted får kategorien på serveren: listene hentes igjen etterpå
            if (regel?.Ferdig() == true && await _lager.SettKategoriAsync(new[] { id }, kategori, husk)) _lager.MeldEndret();
            if (Eksisterende is { Godkjent: false }) await _lager.GodkjennAsync(new[] { id });
            await _lager.LastAsync();
        });
        return true;
    }

    /// <summary>
    /// Lukker skjemaet. En endret transaksjon lagres. Gir false når noe er endret og ikke kan lagres; da skal skjemaet stå, og
    /// <see cref="Mangel"/> sier hvorfor.
    /// </summary>
    public async Task<bool> LukkAsync()
    {
        if (_ferdig) return true;
        if (!KanLukkes) return false;
        var lagre = !ErNy && HarEndring;
        Slutt();
        if (lagre) await LagreAsync();
        return true;
    }

    /// <summary>«Avbryt» på en ny, eller «Forkast» på en som finnes.</summary>
    public void Forkast() => Slutt();

    public void Slett()
    {
        if (!KanSlettes || _ferdig) return;
        Slutt();
        _lager.SlettMedAngre(new[] { Eksisterende!.Id });
    }

    private void Slutt()
    {
        _ferdig = true;
        _lager.Avregistrer(this);
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (_ferdig || ErNy || !HarEndring || !Gyldig) return;
        _lagret = Tilstand;   // skjemaet lever videre når en avlogging blir avbrutt
        _lager.SkrivNa("transaksjon_lagre", Felter()!);
        if (_husk && HuskTekst != null)
            _lager.SkrivNa("sett_kategori", new JsonObject
            {
                ["ids"] = Json.Ider(new[] { Eksisterende!.Id }), ["kategori_id"] = Kategorivalg.Kategori(_valg), ["husk"] = true, ["motpart"] = _mottaker.Trim(),
            });
    }

    /// <summary>«Bruk alltid for» som venter på at transaksjonen er lagret.</summary>
    private sealed class Ventende : IApentSkjema
    {
        private readonly Lager _lager;
        private readonly string _id, _kategori, _motpart;
        private bool _ferdig;

        public Ventende(Lager lager, string id, string kategori, string motpart)
        {
            (_lager, _id, _kategori, _motpart) = (lager, id, kategori, motpart);
            lager.Registrer(this);
        }

        /// <summary>Gir false når den alt er lagt i køen.</summary>
        public bool Ferdig()
        {
            if (_ferdig) return false;
            _lager.Avregistrer(this);
            return _ferdig = true;
        }

        void IApentSkjema.LagreVedAvslutning()
        {
            if (Ferdig()) _lager.SkrivNa("sett_kategori", new JsonObject { ["ids"] = Json.Ider(new[] { _id }), ["kategori_id"] = _kategori, ["husk"] = true, ["motpart"] = _motpart });
        }
    }
}
