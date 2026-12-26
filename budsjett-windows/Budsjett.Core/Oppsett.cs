using System.Text.Json.Nodes;

namespace Budsjett.Core;

public sealed record Bankrute(Kobling Kobling, string? SistHentet, Fargetone SamtykkeFarge)
{
    public string Bank => Kobling.Bank;
}

/// <summary>«Banker» i Innstillinger.</summary>
public sealed class BankerSide : Side
{
    public BankerSide(Lager lager) : base(lager) { }

    public IReadOnlyList<Bankrute> Banker => (Lager.Oversikt?.Koblinger ?? Array.Empty<Kobling>()).Where(k => !Lager.ErSlettet(k.Id))
        .Select(k => new Bankrute(k, Fmt.Siden(k.SistSynk, Lager.Naa) is { } t ? "Sist hentet " + t : null, k.SamtykkeFarge(Lager.Naa))).ToList();

    /// <summary>Kontoene og transaksjonene blir liggende. Med angre.</summary>
    public void Fjern(Kobling k) => Lager.FjernKoblingMedAngre(k);
    public KobleBank Koble(Kobling? forny = null) => new(Lager, forny?.Bank);

    public override Task LastAsync() => Lager.LastAsync();
    protected override void VedEndring() { }
    protected override void VedSkjult() => Meld(nameof(Banker));
    protected override void VedLager(string navn)
    {
        if (navn == nameof(Core.Lager.Oversikt)) Meld(nameof(Banker));
    }
}

/// <summary>
/// Kobler til eller fornyer en bank med BankID. Appen åpner adressen fra <see cref="StartAsync"/> i nettleseren og kaller
/// <see cref="ReturAsync"/> når Windows gir den <c>budsjett://koblet</c>.
/// </summary>
public sealed class KobleBank : Side
{
    public const string Vernetekst = "Bare lesetilgang – appen kan aldri flytte penger.";
    private static readonly string[] Vanlige = { "Nordea", "Bank Norwegian", "SAS", "Coop", "SpareBank 1", "DNB", "Kredittbanken", "American Express" };
    private IReadOnlyList<Bank> _banker = Array.Empty<Bank>();

    public KobleBank(Lager lager, string? forhandsvalgt = null) : base(lager) => Forhandsvalgt = forhandsvalgt;

    /// <summary>Banken som skal fornyes. Skjermen kaller <see cref="StartAsync"/> med den når lista er hentet.</summary>
    public string? Forhandsvalgt { get; }

    private string _sok = "";
    public string Sok { get => _sok; set { if (Sett(ref _sok, value ?? "")) Meld(nameof(Banker)); } }
    /// <summary>De vanligste først, så resten etter alfabetet.</summary>
    public IReadOnlyList<Bank> Banker => _banker.Where(b => _sok.Trim().Length == 0 || b.Navn.Contains(_sok.Trim(), StringComparison.CurrentCultureIgnoreCase))
        .OrderBy(b => Array.FindIndex(Vanlige, v => b.Navn.StartsWith(v, StringComparison.OrdinalIgnoreCase)) is >= 0 and var i ? i : int.MaxValue)
        .ThenBy(b => b.Navn, OverTid.Alfabetisk).ToList();

    private string? _kobler;
    /// <summary>Banken som kobles nå. Vis «Avbryt» så lenge: appen kan ikke se at nettleseren ble lukket.</summary>
    public string? Kobler { get => _kobler; private set => Sett(ref _kobler, value); }

    /// <summary>Koblingen er fullført, og siden kan lukkes. Kommer bare når serveren sier at banken er aktiv.</summary>
    public event EventHandler? Koblet;
    /// <summary>Tor kom tilbake uten at banken ble koblet til. Teksten sier hva som gjenstår.</summary>
    public event Action<string>? IkkeKoblet;

    /// <summary>De aktive koblingene til banken da Tor gikk til BankID. Hver ny kobling eller fornyelse gir en ny.</summary>
    private string _for = "";
    private string Aktive(string bank) => string.Join(',', (Lager.Oversikt?.Koblinger ?? Array.Empty<Kobling>()).Where(k => k.Bank == bank && k.Status == "aktiv")
        .Select(k => k.Id + k.GyldigTil).Order(StringComparer.Ordinal));
    private bool ErKoblet(string bank) => Aktive(bank) is { Length: > 0 } naa && naa != _for;

    public override Task LastAsync() => HentAsync(async () =>
    {
        _banker = (await Lager.Api.KallAsync("banker")).Data.Liste("banker", Bank.Les);
        Meld(nameof(Banker));
    });
    protected override void VedEndring() { }

    /// <summary>Adressen som skal åpnes i nettleseren, eller null når det ikke gikk. Bare https slipper gjennom.</summary>
    public async Task<Uri?> StartAsync(string bank)
    {
        if (Kobler != null) return null;
        Kobler = bank;
        _for = Aktive(bank);
        try
        {
            var b = new JsonObject { ["aspsp"] = bank };
            // Samtykkelengden står i lista som alt er hentet, så serveren slipper å hente den en gang til
            if (_banker.FirstOrDefault(x => x.Navn == bank)?.MaksDager is { } d) b["maks_dager"] = d;
            var url = (await Lager.Api.KallAsync("koble", b)).Data.Tekst("url");
            if (Uri.TryCreate(url, UriKind.Absolute, out var u) && u.Scheme == Uri.UriSchemeHttps) return u;
            throw BudsjettFeil.UkjentSvar();
        }
        catch (Exception e)
        {
            Kobler = null;
            Lager.Vis(e);
            return null;
        }
    }

    /// <summary>Er dette adressen banken sender Tor tilbake med? Alt annet overses, og ingenting i adressen brukes.</summary>
    public static bool ErRetur(string? adresse) => Uri.TryCreate(adresse, UriKind.Absolute, out var u)
        && u.Scheme == "budsjett" && u.Host.Equals("koblet", StringComparison.OrdinalIgnoreCase);

    /// <summary>Tor kom tilbake fra banken. Det skjer også når han avbrøt der, så serveren må si at koblingen er aktiv.</summary>
    public async Task ReturAsync()
    {
        if (Kobler is not { } bank) return;
        var nr = Lager.FeilNr;
        await Lager.LastAsync();
        if (Kobler != bank) return;
        Kobler = null;
        if (ErKoblet(bank)) Koblet?.Invoke(this, EventArgs.Empty);
        else IkkeKoblet?.Invoke(Lager.FeilNr != nr || Lager.Frakoblet != null || !Lager.Innlogget
            ? $"Fikk ikke sjekket om {bank} ble koblet til. Se under Banker når du har nett."
            : $"{bank} ble ikke koblet til. Prøv igjen.");
    }

    /// <summary>
    /// Reserven når nettleseren ikke får åpne appen: henter tallene når vinduet får fokus mens en kobling pågår. Står banken
    /// som aktiv med nytt samtykke, er koblingen fullført.
    /// </summary>
    public async Task VinduFikkFokusAsync()
    {
        if (Kobler is not { } bank) return;
        await Lager.LastAsync();
        if (Kobler != bank || !ErKoblet(bank)) return;
        Kobler = null;
        Koblet?.Invoke(this, EventArgs.Empty);
    }

    public async Task AvbrytAsync()
    {
        if (Kobler == null) return;
        Kobler = null;
        await Lager.LastAsync();
    }
}

/// <summary>«Legg til konto for hånd».</summary>
public sealed class NyKontoSkjema : Observerbar
{
    private readonly Lager _lager;
    private bool _sendt;
    public NyKontoSkjema(Lager lager) => _lager = lager;

    private string _navn = "", _type = "brukskonto", _saldo = "", _rente = "";
    private bool _paBudsjett = true;
    public string Navn { get => _navn; set { if (Sett(ref _navn, value ?? "")) Meld(nameof(KanLagre)); } }
    /// <summary>En av <see cref="Konto.Typer"/>. Et lån står utenfor budsjettet til Tor velger noe annet.</summary>
    public string Type
    {
        get => _type;
        set
        {
            if (!Sett(ref _type, value ?? "brukskonto")) return;
            PaBudsjett = _type != "lan";
            Meld(nameof(HarRente));
        }
    }
    public string SaldoTekst { get => _saldo; set => Sett(ref _saldo, value ?? ""); }
    public string RenteTekst { get => _rente; set => Sett(ref _rente, value ?? ""); }
    public bool HarRente => _type is "lan" or "kredittkort";
    public bool PaBudsjett { get => _paBudsjett; set => Sett(ref _paBudsjett, value); }
    public bool KanLagre => _navn.Trim().Length > 0;

    /// <summary>Gir false når et tall ikke kan leses; da vises det i banneret. Ellers kan skjemaet lukkes med en gang.</summary>
    public bool LeggTil()
    {
        if (!KanLagre || _sendt) return false;
        var b = new JsonObject { ["navn"] = _navn.Trim(), ["type"] = _type, ["pa_budsjett"] = _paBudsjett };
        if (_saldo.Trim().Length > 0)
        {
            if (Tolk.Belop(_saldo) is not { } s)
            {
                _lager.UgyldigBelop(_saldo);
                return false;
            }
            b["startsaldo"] = Json.Kr(s);
        }
        if (HarRente && _rente.Trim().Length > 0)
        {
            if (Tolk.Rente(_rente) is not { } r)
            {
                _lager.UgyldigRente(_rente);
                return false;
            }
            b["rente"] = r;
        }
        _sendt = true;
        _lager.Start(() => _lager.SendNyAsync("konto_lagre", b));
        return true;
    }
}

/// <summary>De faste reglene («Mottaker inneholder» gir kategori).</summary>
public sealed class ReglerSide : Side
{
    public const string TomTittel = "Ingen regler";
    public const string TomTekst = "Slå på «Bruk alltid for» på en transaksjon, så får nye kjøp samme sted samme kategori.";
    public const string Hjelpetekst = "Lages med «Husk valget» på en transaksjon.";
    private IReadOnlyList<Regel> _alle = Array.Empty<Regel>();

    public ReglerSide(Lager lager) : base(lager) { }

    public IReadOnlyList<Regel> Regler => _alle.Where(r => !Lager.ErSlettet(r.Id)).ToList();
    private bool _lastet;
    public bool Lastet { get => _lastet; private set => Sett(ref _lastet, value); }

    public override Task LastAsync() => HentAsync(async () =>
    {
        _alle = (await Lager.Api.KallAsync("regler")).Data.Liste("regler", Regel.Les);
        Lastet = true;
        Meld(nameof(Regler));
    });
    protected override void VedSkjult() => Meld(nameof(Regler));

    public void Slett(IReadOnlyList<string> ider) =>
        Lager.SlettRader("regel_slett", ider.ToList(), ider.Count == 1 ? "Regelen er slettet" : $"{ider.Count} regler er slettet");
}

/// <summary>Et varsel som skal vises på et bestemt tidspunkt.</summary>
public sealed record Samtykkevarsel(string Id, DateTimeOffset Tid, string Tittel, string Tekst);

/// <summary>Varsler 14 og 3 dager før samtykket for en bank går ut, og samme dag, klokka 10 norsk tid.</summary>
public static class Samtykkevarsler
{
    /// <summary>De som skal planlegges nå. De gamle fjernes først: en fornyet bank skal ikke gi varsel for det gamle samtykket.</summary>
    public static IReadOnlyList<Samtykkevarsel> Lag(IEnumerable<Kobling> koblinger, DateTimeOffset naa) => koblinger
        .Where(k => k.Status == "aktiv" && Dato.LesTid(k.GyldigTil) != null)
        .SelectMany(k => new[] { 14, 3, 0 }.Select(dager => new Samtykkevarsel($"samtykke-{k.Id}-{dager}",
            Dato.Kl(Dato.Dag(Dato.LesTid(k.GyldigTil)!.Value).AddDays(-dager), 10),
            dager == 0 ? "Banktilgangen går ut i dag" : $"Banktilgangen går ut om {dager} dager",
            $"{k.Bank}: forny samtykket i Budsjett (Innstillinger → Forny ved banken), så transaksjonene fortsatt hentes.")))
        .Where(v => v.Tid > naa).OrderBy(v => v.Tid).ToList();
}

/// <summary>Tallene widgeten på iPhone viser. På Windows kan de brukes i systemkurven eller på en egen flis.</summary>
public sealed record Sammendrag(long Klar, IReadOnlyList<string> Overforbruk, int ASePa)
{
    public string KlarTittel => Klar < -50 ? "Fordelt for mye" : "Klar til fordeling";
    public string KlarTekst => Fmt.Belop(Klar);
    public string? OverforbrukTekst => Overforbruk.Count == 0 ? null : $"{Overforbruk.Count} over budsjett";
    public string? ASePaTekst => ASePa == 0 ? null : $"{ASePa} å se på";

    /// <summary>Kategoriene med størst overforbruk først.</summary>
    public static Sammendrag Lag(Oversikt o) => new(o.KlarTilFordeling,
        o.Kategorier.Where(k => k.Spesial == null && k.Tilgjengelig < -50).OrderBy(k => k.Tilgjengelig).Select(k => k.Navn).ToList(), o.TilGjennomgang);
}

/// <summary>«Slik virker budsjettet».</summary>
public static class OmMetoden
{
    public const string Tittel = "Slik virker budsjettet";
    public static readonly IReadOnlyList<(string Overskrift, string Tekst)> Regler = new[]
    {
        ("1. Gi hver krone en jobb.", "Fordel pengene i «Klar til fordeling» ut på kategoriene til det står 0 kr."),
        ("2. Ta høyde for de store, sjeldne utgiftene.", "Sett mål på kategoriene, så setter du av litt hver måned."),
        ("3. Juster underveis.", "Bruker du for mye et sted, flytter du penger fra en annen kategori."),
        ("4. La pengene eldes.", "Pengealderen viser hvor lenge pengene har ligget før de brukes. Målet er over 30 dager."),
    };
    public const string Kort = "Kortkjøp fra en kategori med dekning flytter pengene til kortets betalingskategori. Kjøp uten dekning blir oransje (ny gjeld). "
        + "Overforbruk med kontanter trekkes fra Klar til fordeling neste måned.";
}
