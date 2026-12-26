using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>Fargen et tall eller en rad skal ha. Rødt finnes ikke med vilje: advarsler er oransje (budsjett-ios/DESIGN.md).</summary>
public enum Fargetone { Vanlig, Dempet, Gronn, Gul, Oransje, Lilla }

/// <summary>Budsjettet for én måned, slik serveren regner det ut.</summary>
public sealed record Oversikt
{
    /// <summary>Måneden tallene gjelder, som dag 1.</summary>
    public DateOnly Maned { get; init; }
    public long KlarTilFordeling { get; init; }
    public long? InntektManed { get; init; }
    public int? Ukategorisert { get; init; }
    public int? IkkeGodkjent { get; init; }
    /// <summary>Radene i «Til gjennomgang», hver talt én gang. Eldre svar mangler tallet.</summary>
    public int? TilGjennomgangTall { get; init; }
    public IReadOnlyList<Gruppe> Grupper { get; init; } = Array.Empty<Gruppe>();
    public IReadOnlyList<Konto> Kontoer { get; init; } = Array.Empty<Konto>();
    public int? Pengealder { get; init; }
    public IReadOnlyList<Kobling> Koblinger { get; init; } = Array.Empty<Kobling>();
    /// <summary>Penger noen i husholdningen skylder felles.</summary>
    public TilGode? TilGode { get; init; }
    /// <summary>Det felles skylder bufferen.</summary>
    public TilGode? SkylderBuffer { get; init; }
    /// <summary>Anslagene fra «Framover» som gjelder måneden, med forklaring (Tor 26.12.2026).</summary>
    public IReadOnlyList<Anslag> Anslag { get; init; } = Array.Empty<Anslag>();

    /// <summary>Tallet på innboksen.</summary>
    public int TilGjennomgang => TilGjennomgangTall ?? (IkkeGodkjent ?? 0) + (Ukategorisert ?? 0);
    public IEnumerable<BudsjettKategori> Kategorier => Grupper.SelectMany(g => g.Kategorier);
    public BudsjettKategori? Kategori(string? id) => id == null ? null : Kategorier.FirstOrDefault(k => k.Id == id);

    internal static Oversikt? Les(JsonElement e) => Dato.Les(e.Tekst("maned")) is not { } maned ? null : new()
    {
        Maned = Dato.ForsteIManed(maned),
        KlarTilFordeling = e.Ore("klar_til_fordeling") ?? 0,
        InntektManed = e.Ore("inntekt_maned"),
        Ukategorisert = e.Heltall("ukategorisert"),
        IkkeGodkjent = e.Heltall("ikke_godkjent"),
        TilGjennomgangTall = e.Heltall("til_gjennomgang"),
        Grupper = e.Liste("grupper", Gruppe.Les).Select(g => g with
        {
            Kategorier = g.Kategorier.Select(k => k with { Maned = Dato.ForsteIManed(maned) }).ToList(),
        }).ToList(),
        Kontoer = e.Liste("kontoer", Konto.Les),
        Pengealder = e.Heltall("pengealder"),
        Koblinger = e.Liste("koblinger", Kobling.Les),
        Anslag = e.Liste("anslag", Core.Anslag.Les),
        TilGode = e.Felt("til_gode") is { } t ? Core.TilGode.Les(t) : null,
        SkylderBuffer = e.Felt("skylder_buffer") is { } s ? Core.TilGode.Les(s) : null,
    };
}

/// <summary>«Til gode for felles» eller «Felles skylder Buffer». Navnet og kategorien kommer fra serveren.</summary>
public sealed record Anslag(string KategoriId, long Belop, string Grunn)
{
    internal static Anslag? Les(JsonElement e) => e.Tekst("id") is { } id && e.Tekst("grunn") is { } g ? new(id, e.Ore("belop") ?? 0, g) : null;
}

public sealed record TilGode(string Navn, string KategoriId, long Belop, long Betalt, long? Fast)
{
    public string Tekst => Navn + " " + Fmt.Belop(Belop);

    internal static TilGode? Les(JsonElement e) =>
        e.Tekst("navn") is { } navn && e.Tekst("kategori_id") is { } id ? new(navn, id, e.Ore("belop") ?? 0, e.Ore("betalt") ?? 0, e.Ore("fast")) : null;
}

public sealed record Gruppe
{
    public required string Id { get; init; }
    public required string Navn { get; init; }
    public int Sortering { get; init; }
    public IReadOnlyList<BudsjettKategori> Kategorier { get; init; } = Array.Empty<BudsjettKategori>();

    internal static Gruppe? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", Sortering = e.Heltall("sortering") ?? 0,
        Kategorier = e.Liste("kategorier", BudsjettKategori.Les),
    };
}

public enum Kategoristatus { Negativ, Kreditt, Underfinansiert, Ok, Null }

/// <summary>En kategori med tallene for måneden.</summary>
public sealed record BudsjettKategori
{
    public required string Id { get; init; }
    public required string Navn { get; init; }
    /// <summary>Måneden tallene gjelder. Et beløp regnet ut fra dem skal aldri lagres i en annen.</summary>
    public DateOnly Maned { get; init; }
    public string? Spesial { get; init; }
    public string? KortKontoId { get; init; }
    public long Fordelt { get; init; }
    public long Aktivitet { get; init; }
    public long Tilgjengelig { get; init; }
    public long? KredittOver { get; init; }
    public string? MalType { get; init; }
    public long? MalBelop { get; init; }
    public string? MalDato { get; init; }
    public long? MalBehov { get; init; }
    /// <summary>Snitt brukt per måned de siste 12 månedene, før denne måneden.</summary>
    public long? Snitt12 { get; init; }
    public string? Notat { get; init; }

    public bool HarMal => MalType != null && MalBelop > 0;

    /// <summary>Hvor langt målet er nådd denne måneden (0–1), eller null uten mål.</summary>
    public double? MalFremdrift => HarMal
        ? Math.Clamp((MalType == "manedlig" ? Fordelt : Tilgjengelig) / (double)MalBelop!.Value, 0, 1) : null;

    public Kategoristatus Status =>
        Tilgjengelig < 0 ? KredittOver > 0 && Spesial == null ? Kategoristatus.Kreditt : Kategoristatus.Negativ
        : MalBehov > 50 ? Kategoristatus.Underfinansiert
        : Tilgjengelig > 0 ? Kategoristatus.Ok : Kategoristatus.Null;

    public Fargetone Farge => Status switch
    {
        Kategoristatus.Negativ or Kategoristatus.Kreditt => Fargetone.Oransje,
        Kategoristatus.Underfinansiert => Fargetone.Gul,
        Kategoristatus.Ok => Fargetone.Gronn,
        _ => Fargetone.Dempet,
    };

    internal static BudsjettKategori? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", Spesial = e.Tekst("spesial"), KortKontoId = e.Tekst("kort_konto_id"),
        Fordelt = e.Ore("fordelt") ?? 0, Aktivitet = e.Ore("aktivitet") ?? 0, Tilgjengelig = e.Ore("tilgjengelig") ?? 0,
        KredittOver = e.Ore("kreditt_over"), MalType = e.Tekst("mal_type"), MalBelop = e.Ore("mal_belop"), MalDato = e.Tekst("mal_dato"),
        MalBehov = e.Ore("mal_behov"), Snitt12 = e.Ore("snitt12"), Notat = e.Tekst("notat"),
    };
}

public sealed record Konto
{
    public required string Id { get; init; }
    public required string Navn { get; init; }
    public string Type { get; init; } = "annet";
    public bool PaBudsjett { get; init; }
    public string? Bank { get; init; }
    public long Saldo { get; init; }
    public long? SaldoBank { get; init; }
    public string? SaldoTid { get; init; }
    public bool? Koblet { get; init; }
    public string? KoblingGyldigTil { get; init; }

    public string TypeNavn => Navnet(Type);
    /// <summary>Banken og Budsjett er uenige med mer enn 50 øre.</summary>
    public bool Avvik => SaldoBank is { } b && Math.Abs(b - Saldo) > 50;

    /// <summary>Kontotypene i den rekkefølgen de velges.</summary>
    public static readonly IReadOnlyList<string> Typer = new[] { "brukskonto", "sparekonto", "kredittkort", "kontanter", "lan", "annet" };

    public static string Navnet(string type) => type switch
    {
        "kredittkort" => "Kredittkort", "sparekonto" => "Sparekonto", "lan" => "Lån", "kontanter" => "Kontanter",
        "brukskonto" => "Brukskonto", _ => "Annet",
    };

    internal static Konto? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", Type = e.Tekst("type") ?? "annet", PaBudsjett = e.JaNei("pa_budsjett") ?? false,
        Bank = e.Tekst("bank"), Saldo = e.Ore("saldo") ?? 0, SaldoBank = e.Ore("saldo_bank"), SaldoTid = e.Tekst("saldo_tid"),
        Koblet = e.JaNei("koblet"), KoblingGyldigTil = e.Tekst("kobling_gyldig_til"),
    };
}

/// <summary>Tilgangen til én bank.</summary>
public sealed record Kobling
{
    public required string Id { get; init; }
    public required string Bank { get; init; }
    public string Status { get; init; } = "";
    public string? GyldigTil { get; init; }
    public string? SistSynk { get; init; }
    public string? Feil { get; init; }

    public bool MaFornyes(DateTimeOffset naa) =>
        Status == "utlopt" || (Dato.LesTid(GyldigTil) is { } t && t - naa < TimeSpan.FromDays(7));

    /// <summary>«Banken: tilgangen går ut om 5 dager», de samme ordene som i varselet.</summary>
    public string FornyTekst(DateTimeOffset naa)
    {
        if (Status == "utlopt" || Dato.LesTid(GyldigTil) is not { } slutt || slutt <= naa) return $"{Bank}: tilgangen har gått ut";
        var dager = Dato.Dag(slutt).DayNumber - Dato.Dag(naa).DayNumber;
        return dager <= 0 ? $"{Bank}: tilgangen går ut i dag" : $"{Bank}: tilgangen går ut om {dager} {(dager == 1 ? "dag" : "dager")}";
    }

    public string StatusTekst => Status switch
    {
        "aktiv" => "Aktiv", "utlopt" => "Må fornyes", "venter" => "Ikke fullført", "feil" => "Feilet", _ => Status,
    };
    public Fargetone StatusFarge => Status == "aktiv" ? Fargetone.Gronn : Fargetone.Oransje;

    /// <summary>Feilen fra siste henting på norsk, aldri rå tekst fra banken.</summary>
    public string? FeilTekst
    {
        get
        {
            var f = Feil?.Trim();
            if (string.IsNullOrEmpty(f)) return null;
            if (Status == "utlopt" || f.StartsWith("Enable Banking 401", StringComparison.Ordinal) || f.StartsWith("Enable Banking 403", StringComparison.Ordinal))
                return "Banken krever ny innlogging. Forny med BankID.";
            return Status == "feil" ? "Koblingen ble avbrutt. Prøv igjen." : "Siste henting fra banken feilet. Det prøves igjen ved neste henting.";
        }
    }

    /// <summary>«Samtykket gjelder til 29. januar 2027»</summary>
    public string? SamtykkeTekst => Dato.LesTid(GyldigTil) is { } t ? "Samtykket gjelder til " + Fmt.LangDato(Dato.Dag(t)) : null;
    public Fargetone SamtykkeFarge(DateTimeOffset naa) =>
        Dato.LesTid(GyldigTil) is { } t && t - naa < TimeSpan.FromDays(14) ? Fargetone.Oransje : Fargetone.Dempet;

    internal static Kobling? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Bank = e.Tekst("aspsp") ?? "Ukjent bank", Status = e.Tekst("status") ?? "", GyldigTil = e.Tekst("gyldig_til"),
        SistSynk = e.Tekst("sist_synk"), Feil = e.Tekst("feil"),
    };
}

/// <summary>Én del av et oppdelt kjøp.</summary>
public sealed record Del
{
    public string? Id { get; init; }
    public string? KategoriId { get; init; }
    public long Belop { get; init; }
    public string? Notat { get; init; }

    /// <summary>En del uten kategori teller ingen steder i budsjettet.</summary>
    public bool ManglerKategori => KategoriId == null && Belop != 0;

    internal static Del? Les(JsonElement e) =>
        new() { Id = e.Tekst("id"), KategoriId = e.Tekst("kategori_id"), Belop = e.Ore("belop") ?? 0, Notat = e.Tekst("notat") };
    internal JsonObject Json() => new() { ["id"] = Id, ["kategori_id"] = KategoriId, ["belop"] = Core.Json.Kr(Belop), ["notat"] = Notat };
}

public sealed record Forslagsvalg(string Id, string Navn);

public sealed record Forslag
{
    public string? Kilde { get; init; }
    public string? NyKategori { get; init; }
    public IReadOnlyList<Forslagsvalg> Alternativer { get; init; } = Array.Empty<Forslagsvalg>();

    internal static Forslag Les(JsonElement e) => new()
    {
        Kilde = e.Tekst("kilde"), NyKategori = e.Tekst("ny_kategori"),
        Alternativer = e.Liste("alternativer", a => a.Tekst("id") is { } id && a.Tekst("navn") is { } navn ? new Forslagsvalg(id, navn) : null),
    };
    internal JsonObject Json() => new()
    {
        ["kilde"] = Kilde, ["ny_kategori"] = NyKategori,
        ["alternativer"] = new JsonArray(Alternativer.Select(a => (JsonNode?)new JsonObject { ["id"] = a.Id, ["navn"] = a.Navn }).ToArray()),
    };
}

public enum Transaksjonsstatus { IkkeSendt, Forslag, TrengerKategori, IkkeGodkjent, Godkjent }

public sealed record Transaksjon
{
    public required string Id { get; init; }
    public required string KontoId { get; init; }
    public string? Konto { get; init; }
    /// <summary>yyyy-MM-dd</summary>
    public required string Dato { get; init; }
    public long Belop { get; init; }
    public string? Motpart { get; init; }
    public string? Tekst { get; init; }
    public string? Notat { get; init; }
    public string? KategoriId { get; init; }
    public string? Kategori { get; init; }
    public string? OverforingKontoId { get; init; }
    public string? OverforingKonto { get; init; }
    public bool Godkjent { get; init; }
    public bool? Avstemt { get; init; }
    public string? Flagg { get; init; }
    public string Kilde { get; init; } = "";
    public IReadOnlyList<Del> Deler { get; init; } = Array.Empty<Del>();
    public Forslag? Forslag { get; init; }
    public string? Detalj { get; init; }
    /// <summary>Ført midlertidig på antatte kategorier til fakturaen er gjennomgått.</summary>
    public bool VenterFaktura { get; init; }
    /// <summary>Ført her, men ligger fortsatt i køen på PC-en.</summary>
    public bool IkkeSendt { get; init; }

    public bool ErForslag => !Godkjent && Forslag != null && KategoriId != null;
    public bool ErDelt => Deler.Count > 0;
    /// <summary>Kjøp fra banken kan ikke slettes, og konto, dato og beløp kan ikke endres.</summary>
    public bool FraBank => Kilde == "bank";
    public string Tittel => Motpart ?? Tekst ?? "Uten navn";
    public bool DelUtenKategori => Deler.Any(d => d.ManglerKategori);
    public bool TrengerKategori => KategoriId == null && OverforingKontoId == null && Kilde != "startsaldo" && (!ErDelt || DelUtenKategori);

    /// <summary>Det av beløpet som hører til kategorien: hele, eller delene som står på den.</summary>
    public long BelopI(string kategori) => ErDelt ? Deler.Where(d => d.KategoriId == kategori).Sum(d => d.Belop) : Belop;

    public string KategoriTekst =>
        OverforingKonto != null ? (Belop < 0 ? "Til " : "Fra ") + OverforingKonto
        : OverforingKontoId != null ? "Overføring"
        : DelUtenKategori ? "Del uten kategori"
        : ErDelt ? $"Splittet ({Deler.Count})"
        : Kilde == "startsaldo" && Kategori == null ? "Startsaldo"
        : Kategori ?? "Trenger kategori";

    public Transaksjonsstatus Status =>
        IkkeSendt ? Transaksjonsstatus.IkkeSendt : ErForslag ? Transaksjonsstatus.Forslag : TrengerKategori ? Transaksjonsstatus.TrengerKategori
        : Godkjent ? Transaksjonsstatus.Godkjent : Transaksjonsstatus.IkkeGodkjent;

    public string StatusTekst => Status switch
    {
        Transaksjonsstatus.IkkeSendt => "Ikke sendt ennå", Transaksjonsstatus.Forslag => "Forslag, ikke godkjent", Transaksjonsstatus.TrengerKategori => "Trenger kategori",
        Transaksjonsstatus.IkkeGodkjent => "Ikke godkjent", _ => "Godkjent",
    };

    public Fargetone KategoriFarge => TrengerKategori ? Fargetone.Oransje : ErForslag ? Fargetone.Lilla : Fargetone.Vanlig;
    public Fargetone BelopFarge => Belop > 0 ? Fargetone.Gronn : Fargetone.Vanlig;

    /// <summary>Kategorien kan byttes rett i lista. Overføringer, oppdelte kjøp og startsaldo endres i skjemaet.</summary>
    public bool KanBytteKategori => OverforingKontoId == null && !ErDelt && Kilde != "startsaldo";

    internal static Transaksjon? Les(JsonElement e) =>
        e.Tekst("id") is not { } id || e.Tekst("dato") is not { Length: >= 10 } dato ? null : new()
        {
            Id = id, KontoId = e.Tekst("konto_id") ?? "", Konto = e.Tekst("konto"), Dato = dato[..10], Belop = e.Ore("belop") ?? 0,
            Motpart = e.Tekst("motpart"), Tekst = e.Tekst("tekst"), Notat = e.Tekst("notat"), KategoriId = e.Tekst("kategori_id"),
            Kategori = e.Tekst("kategori"), OverforingKontoId = e.Tekst("overforing_konto_id"), OverforingKonto = e.Tekst("overforing_konto"),
            Godkjent = e.JaNei("godkjent") ?? false, Avstemt = e.JaNei("avstemt"), Flagg = e.Tekst("flagg"), Kilde = e.Tekst("kilde") ?? "",
            Deler = e.Liste("deler", Del.Les), Forslag = e.Felt("forslag") is { ValueKind: JsonValueKind.Object } f ? Core.Forslag.Les(f) : null,
            Detalj = e.Tekst("detalj"), VenterFaktura = e.JaNei("venter_faktura") ?? false,
        };

    internal JsonObject Json() => new()
    {
        ["id"] = Id, ["konto_id"] = KontoId, ["konto"] = Konto, ["dato"] = Dato, ["belop"] = Core.Json.Kr(Belop), ["motpart"] = Motpart,
        ["tekst"] = Tekst, ["notat"] = Notat, ["kategori_id"] = KategoriId, ["kategori"] = Kategori, ["overforing_konto_id"] = OverforingKontoId,
        ["overforing_konto"] = OverforingKonto, ["godkjent"] = Godkjent, ["avstemt"] = Avstemt, ["flagg"] = Flagg, ["kilde"] = Kilde,
        ["deler"] = new JsonArray(Deler.Select(d => (JsonNode?)d.Json()).ToArray()), ["forslag"] = Forslag?.Json(), ["detalj"] = Detalj,
        ["venter_faktura"] = VenterFaktura,
    };
}

/// <summary>Kategorien slik den er satt opp (navn, mål, skjult), uten månedens tall.</summary>
public sealed record KategoriInfo
{
    /// <summary>Høyeste antall tegn i et kategorinavn, så det aldri må kuttes på telefonen.</summary>
    public const int MaksNavn = 24;

    public required string Id { get; init; }
    public required string Navn { get; init; }
    public string? GruppeId { get; init; }
    public string? Gruppe { get; init; }
    public string? Spesial { get; init; }
    public bool Skjult { get; init; }
    public string? MalType { get; init; }
    public long? MalBelop { get; init; }
    public string? MalDato { get; init; }
    public string? Notat { get; init; }
    public int? Sortering { get; init; }
    internal IReadOnlyDictionary<string, JsonElement>? Ukjent { get; init; }

    internal static KategoriInfo? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", GruppeId = e.Tekst("gruppe_id"), Gruppe = e.Tekst("gruppe"), Spesial = e.Tekst("spesial"),
        Skjult = e.JaNei("skjult") ?? false, MalType = e.Tekst("mal_type"), MalBelop = e.Ore("mal_belop"), MalDato = e.Tekst("mal_dato"),
        Notat = e.Tekst("notat"), Sortering = e.Heltall("sortering"),
        Ukjent = e.Ukjente("id", "navn", "gruppe_id", "gruppe", "spesial", "skjult", "mal_type", "mal_belop", "mal_dato", "notat", "sortering"),
    };

    /// <summary>Hele raden. «kategori_lagre» skriver alle feltene, så det som ikke sendes, ville blitt tømt.</summary>
    internal JsonObject Json() => new JsonObject
    {
        ["id"] = Id, ["navn"] = Navn, ["gruppe_id"] = GruppeId, ["skjult"] = Skjult, ["sortering"] = Sortering ?? 0, ["notat"] = Notat,
        ["mal_type"] = MalType, ["mal_belop"] = Core.Json.Kr(MalBelop), ["mal_dato"] = MalDato,
    }.MedUkjente(Ukjent);
}

public sealed record GruppeInfo
{
    public required string Id { get; init; }
    public required string Navn { get; init; }
    public int Sortering { get; init; }
    public bool Skjult { get; init; }

    internal static GruppeInfo? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new()
    {
        Id = id, Navn = e.Tekst("navn") ?? "Uten navn", Sortering = e.Heltall("sortering") ?? 0, Skjult = e.JaNei("skjult") ?? false,
    };
}

/// <summary>En gruppe med kategoriene Tor kan velge på en transaksjon.</summary>
public sealed record Valggruppe(GruppeInfo Gruppe, IReadOnlyList<KategoriInfo> Kategorier);

public sealed record SkjultKonto(string Id, string Navn, string Type, bool PaBudsjett, string? Bank)
{
    internal static SkjultKonto? Les(JsonElement e) => e.Tekst("id") is not { } id ? null
        : new(id, e.Tekst("navn") ?? "Uten navn", e.Tekst("type") ?? "annet", e.JaNei("pa_budsjett") ?? false, e.Tekst("bank"));
}

public sealed record Regel(string Id, string Monster, string? Kategori)
{
    internal static Regel? Les(JsonElement e) => e.Tekst("id") is not { } id ? null : new(id, e.Tekst("monster") ?? "", e.Tekst("kategori"));
}

public sealed record Bank(string Navn, bool Beta, int? MaksDager)
{
    internal static Bank? Les(JsonElement e) => e.Tekst("navn") is not { } navn ? null : new(navn, e.JaNei("beta") ?? false, e.Heltall("maks_dager"));
}

public sealed record Undergruppe(string Detalj, int Antall, long Sum, long? SnittMnd)
{
    public string Tekst => $"{Antall} stk" + (SnittMnd is { } s ? $" · ca. {Fmt.Belop(s)} i måneden" : "");
    internal static Undergruppe? Les(JsonElement e) =>
        e.Tekst("detalj") is not { } d ? null : new(d, e.Heltall("antall") ?? 0, e.Ore("sum") ?? 0, e.Ore("snitt_mnd"));
}
