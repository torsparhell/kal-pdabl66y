using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Et hurtigvalg for én kategori. Det setter beløpet, også nedover; bare valgene for hele måneden øker alltid.</summary>
public sealed record Hurtigvalg(string Tittel, long Belop)
{
    public static IReadOnlyList<Hurtigvalg> Liste(BudsjettKategori k)
    {
        var v = new List<Hurtigvalg>();
        void Legg(string navn, long belop) => v.Add(new($"{navn} ({Fmt.Kolonne(belop)})", belop));
        if (k.MalBehov is { } b and > 50) Legg("Fyll målet", k.Fordelt + b);
        if (k.Snitt12 is { } s and > 50 && Math.Abs(s - k.Fordelt) > 50) Legg("Snitt siste 12 mnd", s);
        if (k.Tilgjengelig < -50) Legg("Dekk overforbruket", k.Fordelt - k.Tilgjengelig);
        if (k.Aktivitet < -50 && Math.Abs(-k.Aktivitet - k.Fordelt) > 50) Legg("Brukt denne måneden", -k.Aktivitet);
        if (Math.Abs(k.Fordelt) > 50) v.Add(new("Nullstill", 0));
        return v;
    }
}

/// <summary>
/// Feltet i Fordelt-kolonnen. «+500» legger til det som står. Et urørt felt lagres aldri, så øre som ikke vises, ikke går tapt.
/// Byttes måneden mens Tor skriver, lagres beløpet i måneden han skrev det i, og feltet er låst til tallene for den nye er hentet.
/// </summary>
public sealed class FordeltFelt : Observerbar, IApentSkjema
{
    private readonly Lager _lager;
    private BudsjettKategori _kategori;
    private string _vist = "";
    private DateOnly _vistManed;
    private long _vistBelop;
    /// <summary>Feltet har fokus, men tallene er fra en annen måned. Det som står, kan ikke lagres.</summary>
    private bool _venter;

    internal FordeltFelt(Lager lager, BudsjettKategori kategori)
    {
        _lager = lager;
        _kategori = kategori;
        _tekst = Fmt.Kolonne(kategori.Fordelt);
    }

    private string _tekst;
    public string Tekst { get => _tekst; set => Sett(ref _tekst, value); }
    public bool HarFokus { get; private set; }
    /// <summary>Tallene for måneden er ikke hentet ennå: det kan ikke skrives i feltet.</summary>
    public bool Laast => !_lager.TallForManeden;

    public void FaaFokus()
    {
        if (HarFokus) return;
        HarFokus = true;
        _venter = Laast;
        if (_venter) return;
        Husk();
        if (Tekst == "0") Tekst = "";
        _lager.Registrer(this);
    }

    /// <summary>Tallene eller måneden er endret. Har feltet ventet på tallene, er det klart nå.</summary>
    internal void Sjekk()
    {
        Meld(nameof(Laast));
        if (!HarFokus || !_venter || Laast) return;
        _venter = false;
        Vis();
        _lager.Registrer(this);
    }

    /// <summary>Tor gikk ut av feltet.</summary>
    public Task MistFokusAsync()
    {
        if (!HarFokus) return Task.CompletedTask;
        HarFokus = false;
        _lager.Avregistrer(this);
        return LagreAsync();
    }

    /// <summary>Enter: lagrer og blir stående i feltet.</summary>
    public Task EnterAsync() => LagreAsync();

    /// <summary>Esc: legger tilbake det som sto.</summary>
    public void Forkast() => Vis();

    private void Husk()
    {
        _vist = Tekst;
        _vistManed = _lager.Maned;
        _vistBelop = _kategori.Fordelt;
    }

    private void Vis()
    {
        Tekst = Fmt.Kolonne(_kategori.Fordelt);
        Husk();
    }

    internal void Oppdater(BudsjettKategori k)
    {
        _kategori = k;
        if (!HarFokus) Tekst = Fmt.Kolonne(k.Fordelt);
    }

    internal void ManedByttet()
    {
        if (!HarFokus) return;
        if (!_venter) _lager.Start(LagreAsync);
        _venter = true;
        _lager.Avregistrer(this);
    }

    private async Task LagreAsync()
    {
        if (Les() is not { } ny) return;
        await _lager.FordelAsync(_kategori.Id, ny.Belop, ny.Maned);
    }

    void IApentSkjema.LagreVedAvslutning()
    {
        if (Les() is { } ny)
            _lager.SkrivNa("fordel", new JsonObject { ["kategori_id"] = _kategori.Id, ["maned"] = Dato.Iso(ny.Maned), ["belop"] = Json.Kr(ny.Belop) });
    }

    /// <summary>Det nye beløpet, eller null når ingenting skal lagres.</summary>
    private (long Belop, DateOnly Maned)? Les()
    {
        if (_venter || _vistManed == default)
        {
            Tekst = Fmt.Kolonne(_kategori.Fordelt);
            return null;
        }
        var maned = _vistManed;
        var basis = maned == _kategori.Maned ? _kategori.Fordelt : _vistBelop;
        var t = Tekst.Trim();
        // Det som ikke er et beløp, lagres ikke. Si fra, så det ikke ser ut som det ble det
        if (t.Length > 0 && t != _vist.Trim() && Tolk.Belop(t, basis) == null) _lager.UgyldigBelop(t);
        if (t == _vist.Trim() || (t.Length == 0 && _vist == "0") || Tolk.Belop(t, basis) is not { } v)
        {
            Tekst = Fmt.Kolonne(_kategori.Fordelt);
            return null;
        }
        Tekst = Fmt.Kolonne(v);
        _vist = Tekst;   // Enter og så tap av fokus skal ikke lagre det avrundede tallet en gang til
        return v == basis ? null : (v, maned);
    }
}

/// <summary>En kategori i budsjettet. Raden er den samme gjennom hele økta, så fokus og markering ikke forsvinner ved ny henting.</summary>
public sealed class Kategorirad : Observerbar
{
    internal Kategorirad(Lager lager, BudsjettKategori k)
    {
        Kategori = k;
        Felt = new FordeltFelt(lager, k);
    }

    public BudsjettKategori Kategori { get; private set; }
    public FordeltFelt Felt { get; }
    public string Id => Kategori.Id;
    public string Navn => Kategori.Navn;
    public string Brukt => Fmt.Kolonne(Kategori.Aktivitet);
    public string Tilgjengelig => Fmt.Kolonne(Kategori.Tilgjengelig);
    public Fargetone Farge => Kategori.Farge;
    public double? Fremdrift => Kategori.MalFremdrift;
    public Fargetone FremdriftFarge => Fremdrift >= 1 ? Fargetone.Gronn : Fargetone.Gul;
    public IReadOnlyList<Hurtigvalg> Hurtigvalg => Core.Hurtigvalg.Liste(Kategori);

    internal void Oppdater(BudsjettKategori k)
    {
        if (k == Kategori) return;
        Kategori = k;
        Felt.Oppdater(k);
        Meld();
    }
}

public sealed class Grupperad : Observerbar
{
    internal Grupperad(string id, string nokkel, IReadOnlyList<Kategorirad> kategorier, bool utvidet)
    {
        Id = id;
        Nokkel = nokkel;
        Kategorier = kategorier;
        _utvidet = utvidet;
    }

    public string Id { get; }
    /// <summary>Navnet fra serveren, som foldingen huskes under.</summary>
    internal string Nokkel { get; }
    public string Navn => Nokkel == BudsjettSide.Kortgruppe ? "Kredittkort" : Nokkel;
    public IReadOnlyList<Kategorirad> Kategorier { get; }
    public string Fordelt => Fmt.Kolonne(Kategorier.Sum(k => k.Kategori.Fordelt));
    public string Brukt => Fmt.Kolonne(Kategorier.Sum(k => k.Kategori.Aktivitet));
    public string Tilgjengelig => Fmt.Kolonne(Kategorier.Sum(k => k.Kategori.Tilgjengelig));

    private bool _utvidet;
    public bool Utvidet { get => _utvidet; internal set => Sett(ref _utvidet, value); }
    internal void MeldTall() => Meld();
}

/// <summary>Budsjettet for måneden.</summary>
public sealed class BudsjettSide : Side
{
    internal const string Kortgruppe = "Kredittkortbetalinger";

    private readonly Dictionary<string, Kategorirad> _kategorirader = new();
    private string _statusFor = "";

    public BudsjettSide(Lager lager) : base(lager) => Tegn();

    private IReadOnlyList<Grupperad> _rader = Array.Empty<Grupperad>();
    /// <summary>Gruppene. Lista byttes bare når grupper eller kategorier er lagt til, fjernet eller flyttet.</summary>
    public IReadOnlyList<Grupperad> Rader { get => _rader; private set => Sett(ref _rader, value); }

    // ---- Klar til fordeling ----

    private long Klar => Lager.Oversikt?.KlarTilFordeling ?? 0;
    public string KlarTittel => Klar < -50 ? "Fordelt for mye" : Klar > 50 || Lager.Oversikt == null ? "Klar til fordeling" : "Alle kronene har en jobb";
    /// <summary>Null til de første tallene er hentet.</summary>
    public string? KlarBelop => Lager.Oversikt == null ? null : Fmt.Belop(Klar);
    public Fargetone KlarFarge => Klar < -50 ? Fargetone.Oransje : Klar > 50 ? Fargetone.Gronn : Fargetone.Dempet;
    public string? UtenKategoriTekst => Lager.Oversikt?.Ukategorisert is { } n and > 0 ? $"{n} uten kategori" : null;
    public string? InntektTekst => Lager.Oversikt is { } o ? "Inntekt denne måneden: " + Fmt.Belop(o.InntektManed ?? 0) : null;
    public TilGode? TilGode => Lager.Oversikt?.TilGode;
    public TilGode? SkylderBuffer => Lager.Oversikt?.SkylderBuffer;

    private Inntektstatus? _inntektStatus;
    /// <summary>Linja om lønna. Null til den er hentet; da står det «Inntekter».</summary>
    public Inntektstatus? InntektStatus { get => _inntektStatus; private set => Sett(ref _inntektStatus, value); }

    // ---- Framtidige måneder ----

    private bool _vanlig;
    /// <summary>Bryteren «Vanlig budsjett», som bare vises når måneden er framtid.</summary>
    public bool VanligBudsjett { get => _vanlig; set { if (Sett(ref _vanlig, value)) Meld(nameof(VisPrognose)); } }
    /// <summary>Vis <see cref="PrognoseSide"/> i stedet for tabellen.</summary>
    public bool VisPrognose => Lager.ErFramtid && !_vanlig;

    public void Veksle(Grupperad g)
    {
        g.Utvidet = !g.Utvidet;
        var s = Lager.Innstillinger.Sammenslatte;
        s.RemoveAll(n => n == g.Nokkel);
        if (!g.Utvidet) s.Add(g.Nokkel);
        Lager.LagreInnstillinger();
    }

    public override async Task LastAsync()
    {
        await Lager.LastAsync();
        await HentStatusAsync();
    }

    protected override void VedEndring() { }   // Lager henter selv
    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Maned))
        {
            VanligBudsjett = false;
            foreach (var r in _kategorirader.Values) r.Felt.ManedByttet();
            Meld(nameof(VisPrognose));
        }
        if (navn is nameof(Core.Lager.Oversikt) or nameof(Core.Lager.Maned)) Tegn();
        if (navn is nameof(Core.Lager.Oversikt) or nameof(Core.Lager.Maned) or nameof(Core.Lager.TallForManeden) or nameof(Core.Lager.ManedFeilet))
        {
            foreach (var r in _kategorirader.Values) r.Felt.Sjekk();
            Meld(nameof(HenterManeden));
        }
    }

    /// <summary>Tallene på skjermen er fra en annen måned enn den i tittelen. Vis at de hentes; ingenting kan endres så lenge.</summary>
    public bool HenterManeden => Lager.Oversikt != null && !Lager.TallForManeden;

    private void Tegn()
    {
        var grupper = (Lager.Oversikt?.Grupper ?? Array.Empty<Gruppe>()).Where(g => g.Kategorier.Count > 0)
            .OrderBy(g => g.Navn == Kortgruppe).ThenBy(g => g.Sortering).ToList();
        foreach (var k in grupper.SelectMany(g => g.Kategorier))
        {
            if (_kategorirader.TryGetValue(k.Id, out var rad)) rad.Oppdater(k);
            else _kategorirader[k.Id] = new Kategorirad(Lager, k);
        }
        var likt = grupper.Count == Rader.Count && grupper.Zip(Rader).All(p =>
            p.First.Id == p.Second.Id && p.First.Navn == p.Second.Nokkel && p.First.Kategorier.Select(k => k.Id).SequenceEqual(p.Second.Kategorier.Select(k => k.Id)));
        if (likt) foreach (var r in Rader) r.MeldTall();
        else
            Rader = grupper.Select(g => new Grupperad(g.Id, g.Navn, g.Kategorier.Select(k => _kategorirader[k.Id]).ToList(),
                !Lager.Innstillinger.Sammenslatte.Contains(g.Navn))).ToList();
        foreach (var navn in new[] { nameof(KlarTittel), nameof(KlarBelop), nameof(KlarFarge), nameof(UtenKategoriTekst), nameof(InntektTekst), nameof(TilGode), nameof(SkylderBuffer) })
            Meld(navn);
        if (Lager.Oversikt != null) Lager.Start(HentStatusAsync);
    }

    /// <summary>Hentes når måneden eller inntekten er endret. Stille ved feil: linja er bare til opplysning.</summary>
    private async Task HentStatusAsync()
    {
        var nokkel = Lager.ManedIso + Lager.Oversikt?.InntektManed;
        if (nokkel == _statusFor || !Lager.Innlogget) return;
        _statusFor = nokkel;
        var body = new JsonObject { ["maned"] = Lager.ManedIso };
        InntektStatus = Lager.Api.Lagret("inntekter", body) is { } l ? Inntekter.Les(l.Data).Status(Lager.Naa) : null;
        try
        {
            var svar = await Lager.Api.KallAsync("inntekter", body);
            if (nokkel == _statusFor) InntektStatus = Inntekter.Les(svar.Data).Status(Lager.Naa);
        }
        catch (BudsjettFeil) { if (nokkel == _statusFor) _statusFor = ""; }
    }
}

/// <summary>Kontoene i én del av sidemenyen.</summary>
public sealed record Kontoseksjon(string Tittel, IReadOnlyList<Konto> Kontoer)
{
    public string Sum => Fmt.Kolonne(Kontoer.Sum(k => k.Saldo));
}

public sealed record Bankvarsel(Kobling Kobling, string Tekst);

/// <summary>Det som står i sidemenyen ved siden av de faste valgene.</summary>
public sealed class Sidemeny : Side
{
    public Sidemeny(Lager lager) : base(lager) { }

    private IReadOnlyList<Konto> Kontoer => Lager.Kontoer;
    public int TilGjennomgang => Lager.Oversikt?.TilGjennomgang ?? 0;
    public string? Nettoformue => Lager.Oversikt == null ? null : Fmt.Belop(Kontoer.Sum(k => k.Saldo));
    public string? SkjulteTekst => Lager.SkjulteKontoer.Count switch
    {
        0 => null, 1 => "Uten 1 skjult konto", var n => $"Uten {n} skjulte kontoer",
    };
    public string? Pengealder => Lager.Oversikt?.Pengealder is { } p ? $"Pengealder {p} dager" : null;

    /// <summary>Seksjoner uten kontoer er ikke med.</summary>
    public IReadOnlyList<Kontoseksjon> Seksjoner => new[]
    {
        new Kontoseksjon("I budsjettet", Kontoer.Where(k => k.PaBudsjett && k.Type != "kredittkort").ToList()),
        new Kontoseksjon("Kredittkort", Kontoer.Where(k => k.PaBudsjett && k.Type == "kredittkort").ToList()),
        new Kontoseksjon("Utenfor budsjettet", Kontoer.Where(k => !k.PaBudsjett).ToList()),
    }.Where(s => s.Kontoer.Count > 0).ToList();

    public static Fargetone SaldoFarge(Konto k) => k.Saldo < -50 ? Fargetone.Oransje : Fargetone.Dempet;

    /// <summary>Banker der tilgangen er gått ut eller går ut innen sju dager.</summary>
    public IReadOnlyList<Bankvarsel> Bankvarsler => (Lager.Oversikt?.Koblinger ?? Array.Empty<Kobling>())
        .Where(k => k.MaFornyes(Lager.Naa) && !Lager.ErSlettet(k.Id)).Select(k => new Bankvarsel(k, k.FornyTekst(Lager.Naa))).ToList();

    /// <summary>Oppstart: tallene, det som har forfalt og de skjulte kontoene.</summary>
    public override async Task LastAsync()
    {
        await Lager.LastAsync();
        if (Lager.Innlogget) await Lager.Planlagte.KjorForfalteAsync();
        if (Lager.Innlogget) await Lager.HentSkjulteKontoerAsync();
    }

    protected override void VedEndring() { }
    protected override void VedSkjult() => Meld();
    protected override void VedLager(string navn)
    {
        if (navn is nameof(Core.Lager.Oversikt) or nameof(Core.Lager.SkjulteKontoer)) Meld();
    }
}
