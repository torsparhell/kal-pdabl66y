using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Transaksjoner med samme forslag, som kan godtas samlet.</summary>
public sealed record Gjennomgangsgruppe(string Id, string Kategori, string? Detalj, IReadOnlyList<Transaksjon> Transaksjoner)
{
    public string Tittel => string.IsNullOrEmpty(Detalj) || Detalj == Kategori ? Kategori : $"{Kategori} · {Detalj}";
    public string Undertekst => $"{Transaksjoner.Count} stk · {Fmt.Belop(Transaksjoner.Sum(t => t.Belop))}";
    public bool KanGodtas => Transaksjoner.Any(Gjennomgang.KanGodtas);
}

public sealed record Antattdel(string Kategori, string Prosent, string Belop);

/// <summary>Et kortkjøp som er ført midlertidig til fakturaen er gjennomgått.</summary>
public sealed record Ventendefaktura(Transaksjon Transaksjon, string Tittel, IReadOnlyList<Antattdel> Deler)
{
    public string Belop => Fmt.Belop(Transaksjon.Belop, true);
    public const string Forklaring = "Antatt ut fra tidligere fakturaer. Send lista i chatten når den kommer.";
}

/// <summary>«Til gjennomgang»: nye transaksjoner med forslag, og dem som mangler kategori.</summary>
public sealed class Gjennomgang : Side
{
    private readonly List<string> _rekkefolge = new();
    private IReadOnlyList<Transaksjon> _liste = Array.Empty<Transaksjon>(), _venter = Array.Empty<Transaksjon>();
    private string _stempel;

    public Gjennomgang(Lager lager) : base(lager) => _stempel = Stempel;

    public static bool KanGodtas(Transaksjon t) => !t.TrengerKategori && !t.Godkjent;

    private IReadOnlyList<Gjennomgangsgruppe> _grupper = Array.Empty<Gjennomgangsgruppe>();
    /// <summary>Gruppene står der de sto første gang, så lista ikke hopper når antallet endres.</summary>
    public IReadOnlyList<Gjennomgangsgruppe> Grupper { get => _grupper; private set => Sett(ref _grupper, value); }
    public string Undertittel => _grupper.Sum(g => g.Transaksjoner.Count) is var n && n == 1 ? "1 transaksjon" : $"{n} transaksjoner";
    private bool _lastet;
    public bool Lastet { get => _lastet; private set { if (Sett(ref _lastet, value)) Meld(nameof(AltErGjort)); } }
    public bool AltErGjort => _lastet && _grupper.Count == 0 && _venter.Count == 0;
    public const string FerdigTittel = "Alt er gjennomgått";
    public const string FerdigTekst = "Nye transaksjoner fra banken dukker opp her med forslag til kategori.";

    /// <summary>De merkede radene. Rader som er borte, tas ut ved ny henting.</summary>
    public HashSet<string> Valgte { get; } = new();

    private bool _husk;
    /// <summary>«Husk valget»: kategorien blir en fast regel for samme mottaker.</summary>
    public bool Husk { get => _husk; set => Sett(ref _husk, value); }

    // ---- Venter på faktura ----

    /// <summary>Appen kan gi mottakeren et annet navn. Uten den vises navnet fra banken.</summary>
    public Func<Transaksjon, string>? Visningsnavn { get; set; }

    public IReadOnlyList<Ventendefaktura> VenterPaFaktura => _venter.Select(t => new Ventendefaktura(t,
        $"{Visningsnavn?.Invoke(t) ?? t.Tittel} · {Fmt.KortDato(t.Dato, Lager.Naa)}",
        t.Deler.OrderByDescending(d => Math.Abs(d.Belop)).Select(d => new Antattdel(Lager.KategoriNavn(d.KategoriId) ?? "Uten kategori",
            Math.Round(Math.Abs(d.Belop) * 100m / Math.Max(Math.Abs(t.Belop), 1), MidpointRounding.AwayFromZero) + " %", Fmt.Belop(d.Belop, true))).ToList())).ToList();

    // ---- Lista ----

    public override Task LastAsync() => HentAsync(async () =>
    {
        _stempel = Stempel;
        if (await Lager.AlleSiderAsync(new JsonObject { ["ikke_godkjent"] = true }, LastAsync) is not { } alle) return;
        if (await Lager.TransaksjonerAsync(new JsonObject { ["ukategorisert"] = true, ["limit"] = 500 }, LastAsync) is not { } uten) return;
        _liste = alle.Concat(uten).DistinctBy(t => t.Id).ToList();
        if (await Lager.TransaksjonerAsync(new JsonObject { ["venter_faktura"] = true, ["limit"] = 50 }, LastAsync) is { } v)
        {
            _venter = v;
            Meld(nameof(VenterPaFaktura));
        }
        Valgte.IntersectWith(_liste.Select(t => t.Id));
        Tegn();
        Lastet = true;
    });

    private static (string Id, string Kategori, string? Detalj) Nokkel(Transaksjon t)
    {
        if (t.TrengerKategori) return ("-|" + t.Detalj, "Trenger kategori", t.Detalj);
        if (t.OverforingKontoId != null) return ("overforing", "Overføringer", "Mellom egne kontoer");
        if (t.ErDelt) return ("splittet", "Splittet", null);
        return ($"{t.KategoriId}|{t.Detalj}", t.Kategori ?? "Uten navn", t.Detalj);
    }

    private void Tegn()
    {
        var grupper = _liste.Where(t => !Lager.ErGodtatt(t.Id) && !Lager.ErSlettet(t.Id)).GroupBy(t => Nokkel(t).Id)
            .Select(g => new Gjennomgangsgruppe(g.Key, Nokkel(g.First()).Kategori, Nokkel(g.First()).Detalj,
                g.OrderByDescending(t => t.Dato, StringComparer.Ordinal).ToList()))
            .OrderBy(g => _rekkefolge.IndexOf(g.Id) is >= 0 and var i ? i : int.MaxValue)
            .ThenBy(g => !g.Transaksjoner[0].TrengerKategori).ThenByDescending(g => g.Transaksjoner.Count).ThenBy(g => g.Id, StringComparer.Ordinal).ToList();
        _rekkefolge.AddRange(grupper.Select(g => g.Id).Where(i => !_rekkefolge.Contains(i)));
        Grupper = grupper;
        Meld(nameof(Undertittel));
        Meld(nameof(AltErGjort));
    }

    // ---- Handlinger ----

    /// <summary>Godtar forslagene, med angre. Rader uten kategori hoppes over.</summary>
    public void Godta(IEnumerable<string> ider)
    {
        var sett = ider.ToHashSet();
        Lager.GodtaMedAngre(_liste.Where(t => sett.Contains(t.Id) && KanGodtas(t) && !Lager.ErGodtatt(t.Id)).Select(t => t.Id).ToList());
    }
    public void GodtaValgte() => Godta(Valgte.ToList());
    public void Godta(Gjennomgangsgruppe g) => Godta(g.Transaksjoner.Select(t => t.Id));
    /// <summary>Alt som har kategori. Brukes av «godta alle» med stemmen.</summary>
    public void GodtaAlle() => Godta(_liste.Select(t => t.Id));

    /// <summary>Valgene under «Endre»: andre forslag først.</summary>
    public IReadOnlyList<Kategorivalg> Kategorivalg(Transaksjon t) => (t.Forslag?.Alternativer ?? Array.Empty<Forslagsvalg>())
        .Select(a => new Kategorivalg(a.Id, a.Navn, "Andre forslag")).Concat(Core.Kategorivalg.Liste(Lager)).ToList();
    public IReadOnlyList<Konto> Overforingsvalg(Transaksjon t) => Lager.Kontoer.Where(k => k.Id != t.KontoId).ToList();

    /// <summary>Setter kategorien og godtar. Regelen fra «Husk valget» lages bare for én rad om gangen.</summary>
    public async Task SettKategoriAsync(IReadOnlyList<string> ider, string? kategori)
    {
        if (ider.Count == 0) return;
        var motpart = Husk && ider.Count == 1 ? _liste.FirstOrDefault(t => t.Id == ider[0])?.Motpart : null;
        // Sier serveren nei, blir radene stående
        if (!await Lager.SettKategoriAsync(ider, kategori, motpart)) return;
        // Uten kategori hører de fortsatt hjemme her
        if (kategori != null) Fjern(ider.Where(i => _liste.FirstOrDefault(t => t.Id == i)?.ErDelt != true).ToList());
        if (motpart != null) Lager.MeldEndret();
        await Lager.LastAsync();
    }

    public async Task SettOverforingAsync(Transaksjon t, string konto)
    {
        var ok = await Lager.LagreTransaksjonAsync(new JsonObject
        {
            ["id"] = t.Id, ["konto_id"] = t.KontoId, ["dato"] = t.Dato, ["belop"] = Json.Kr(t.Belop), ["motpart"] = t.Motpart, ["tekst"] = t.Tekst,
            ["notat"] = t.Notat, ["flagg"] = t.Flagg, ["kategori_id"] = null, ["overforing_konto_id"] = konto, ["deler"] = new JsonArray(),
        });
        if (!ok) return;
        Fjern(new[] { t.Id });
        await Lager.GodkjennAsync(new[] { t.Id });
        await Lager.LastAsync();
    }

    /// <summary>«Gjør X til egen kategori», når forslaget har et navn.</summary>
    public static string? SkillUtTekst(Transaksjon t) => t.Forslag?.NyKategori is { Length: > 0 } n ? $"Gjør «{n}» til egen kategori" : null;
    public Task<bool> SkillUtAsync(Transaksjon t) =>
        t.Forslag?.NyKategori is { Length: > 0 } n ? Lager.SkillUtAsync(t.Detalj ?? n, n) : Task.FromResult(false);

    /// <summary>Gruppene en ny kategori kan lages i herfra.</summary>
    public IReadOnlyList<GruppeInfo> NyKategoriGrupper => new[] { "Variable kostnader", "Faste kostnader" }
        .Select(n => Lager.Grupper.FirstOrDefault(g => g.Navn == n && !g.Skjult)).OfType<GruppeInfo>().ToList();

    /// <summary>Lager kategorien og flytter transaksjonen dit.</summary>
    public async Task<bool> NyKategoriAsync(Transaksjon t, string navn, GruppeInfo gruppe)
    {
        if (!KategorierSide.GyldigNavn(navn) || await Lager.NyKategoriAsync(gruppe.Id, navn.Trim(), 99) is not { } id) return false;
        await SettKategoriAsync(new[] { t.Id }, id);
        return true;
    }

    public TransaksjonsSkjema Rediger(Transaksjon t) => new(Lager, t);

    private void Fjern(IReadOnlyList<string> ider)
    {
        _liste = _liste.Where(t => !ider.Contains(t.Id)).ToList();
        Valgte.ExceptWith(ider);
        Tegn();
    }

    private string Stempel => $"{Lager.Oversikt?.IkkeGodkjent}|{Lager.Oversikt?.Ukategorisert}";
    protected override void VedSkjult() => Tegn();
    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Kategorier)) Meld(nameof(VenterPaFaktura));
        if (navn != nameof(Core.Lager.Oversikt) || Stempel == _stempel) return;
        _stempel = Stempel;
        Lager.Start(LastAsync);
    }
}
