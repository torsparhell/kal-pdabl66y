using System.Text.Json;
using System.Text.Json.Nodes;

namespace Brev.Core;

/// <summary>Feltet en betingelse ser på (samme navn som iPhone: RuleField).</summary>
public static class RegelFelt
{
    public const string Fra = "from", Til = "to", Emne = "subject", HvorSomHelst = "anywhere";
    public static readonly string[] Alle = { Fra, Til, Emne, HvorSomHelst };

    public static string Tittel(string felt) => felt switch
    {
        Fra => "Fra",
        Til => "Til/kopi",
        Emne => "Emne",
        HvorSomHelst => "Hvor som helst",
        _ => felt,
    };
}

/// <summary>Hvordan betingelsen sammenligner (samme navn som iPhone: RuleOperator).</summary>
public static class RegelOperator
{
    public const string Inneholder = "contains", InneholderIkke = "notContains", ErNoyaktig = "equals",
        BegynnerMed = "startsWith", SlutterMed = "endsWith";
    public static readonly string[] Alle = { Inneholder, InneholderIkke, ErNoyaktig, BegynnerMed, SlutterMed };

    public static string Tittel(string op) => op switch
    {
        Inneholder => "inneholder",
        InneholderIkke => "inneholder ikke",
        ErNoyaktig => "er nøyaktig",
        BegynnerMed => "begynner med",
        SlutterMed => "slutter med",
        _ => op,
    };
}

/// <summary>Handlingene en regel kan gjøre (samme navn som iPhone: RuleAction).</summary>
public static class RegelHandling
{
    public const string MerkLest = "markRead", Fest = "flag", Arkiver = "archive", Slett = "trash", Flytt = "move",
        Videresend = "forward", IkkeVarsle = "silence";
    public static readonly string[] Alle = { Arkiver, MerkLest, IkkeVarsle, Fest, Slett, Flytt, Videresend };

    public static string Tittel(string h) => h switch
    {
        MerkLest => "Merk som lest",
        Fest => "Fest",
        Arkiver => "Arkiver",
        Slett => "Slett",
        Flytt => "Flytt til mappe",
        Videresend => "Videresend til",
        IkkeVarsle => "Ikke varsle meg",
        _ => h,
    };

    /// <summary>Tar e-posten ut av innboksen (bare én av disse kan gjelde).</summary>
    public static bool TarUt(string h) => h is Arkiver or Slett or Flytt;
}

/// <summary>
/// Én betingelse i en regel. Bygd rundt JSON-objektet fra serveren, så felt Windows ikke kjenner, blir med uendret.
/// </summary>
public sealed class RegelBetingelse
{
    public JsonObject Raw { get; }

    public RegelBetingelse(JsonObject raw) { Raw = raw; }

    public static RegelBetingelse Ny() => new(new JsonObject
    {
        ["id"] = Guid.NewGuid().ToString("D").ToUpperInvariant(),
        ["field"] = RegelFelt.Fra,
        ["op"] = RegelOperator.Inneholder,
        ["value"] = "",
    });

    public string Felt { get => Regel.Tekst(Raw, "field") ?? RegelFelt.Fra; set => Raw["field"] = value; }
    public string Operator { get => Regel.Tekst(Raw, "op") ?? RegelOperator.Inneholder; set => Raw["op"] = value; }
    public string Verdi { get => Regel.Tekst(Raw, "value") ?? ""; set => Raw["value"] = value; }

    /// <summary>Betingelsen har en verdi (tomme betingelser teller ikke).</summary>
    public bool Aktiv => !string.IsNullOrWhiteSpace(Verdi);

    /// <summary>Samme sammenligning som iPhone (RuleCondition.matches).</summary>
    public bool Passer(MessageSummary e)
    {
        var nal = Verdi.Trim().ToLowerInvariant();
        if (nal.Length == 0) return false;
        var hoystakker = Tekster(e).Select(t => (t ?? "").ToLowerInvariant()).ToList();
        switch (Operator)
        {
            case RegelOperator.Inneholder: return hoystakker.Any(h => h.Contains(nal, StringComparison.Ordinal));
            case RegelOperator.InneholderIkke:
                // Teksten er ikke hentet: vent i stedet for å gjette (som iPhone)
                if (Felt == RegelFelt.HvorSomHelst && string.IsNullOrEmpty(e.Preview)) return false;
                return !hoystakker.Any(h => h.Contains(nal, StringComparison.Ordinal));
            case RegelOperator.ErNoyaktig: return hoystakker.Any(h => h == nal);
            case RegelOperator.BegynnerMed: return hoystakker.Any(h => h.StartsWith(nal, StringComparison.Ordinal));
            case RegelOperator.SlutterMed: return hoystakker.Any(h => h.EndsWith(nal, StringComparison.Ordinal));
            default: return false;
        }
    }

    private IEnumerable<string> Tekster(MessageSummary e)
    {
        var mottakere = e.To.Concat(e.Cc).SelectMany(a => new[] { a.Address, a.Name });
        return Felt switch
        {
            RegelFelt.Fra => new[] { e.FromName, e.FromAddress },
            RegelFelt.Til => mottakere,
            RegelFelt.Emne => new[] { e.Subject },
            _ => new[] { e.FromName, e.FromAddress, e.Subject, e.Preview }.Concat(mottakere),
        };
    }
}

/// <summary>
/// En regel slik den ligger i brev_push_oppsett.regler (samme JSON som MailRule på iPhone og Mac).
/// Endringer skrives rett i JSON-objektet, så felt Windows ikke kjenner (treffteller, pakke, notat …) blir med.
/// </summary>
public sealed class Regel
{
    public JsonObject Raw { get; }

    public Regel(JsonObject raw) { Raw = raw; }

    /// <summary>
    /// Ny, tom regel: AV til du slår den på, alle kontoer, «Fra inneholder …» → Arkiver. Regelen lagres mens du
    /// skriver, så en som var på fra start, kunne arkivere e-post på et halvskrevet ord (25.12.2026).
    /// </summary>
    public static Regel Ny() => new(new JsonObject
    {
        ["id"] = Guid.NewGuid().ToString("D").ToUpperInvariant(),
        ["name"] = "",
        ["enabled"] = false,
        ["match"] = "all",
        ["conditions"] = new JsonArray(RegelBetingelse.Ny().Raw),
        ["action"] = RegelHandling.Arkiver,
        ["actions"] = new JsonArray(RegelHandling.Arkiver),
        ["folder"] = "",
    });

    public static string? Tekst(JsonObject o, string navn) =>
        o.TryGetPropertyValue(navn, out var v) && v is JsonValue jv && jv.TryGetValue<string>(out var s) ? s : null;

    private bool? Bool(string navn) =>
        Raw.TryGetPropertyValue(navn, out var v) && v is JsonValue jv && jv.TryGetValue<bool>(out var b) ? b : null;

    public string Id => Tekst(Raw, "id") ?? "";
    public string Navn { get => Tekst(Raw, "name") ?? ""; set => Raw["name"] = value; }
    public bool PaSlatt { get => Bool("enabled") ?? true; set => Raw["enabled"] = value; }

    /// <summary>Null = alle kontoer.</summary>
    public Guid? KontoId
    {
        get => Guid.TryParse(Tekst(Raw, "accountID"), out var g) ? g : null;
        set { if (value is Guid g) Raw["accountID"] = g.ToString("D").ToUpperInvariant(); else Raw.Remove("accountID"); }
    }

    /// <summary>«all» = alle betingelsene må stemme, «any» = minst én.</summary>
    public bool AlleMaStemme { get => Tekst(Raw, "match") != "any"; set => Raw["match"] = value ? "all" : "any"; }

    public string Mappe { get => Tekst(Raw, "folder") ?? ""; set => Raw["folder"] = value; }
    public string? VideresendTil { get => Tekst(Raw, "forwardTo"); set { if (string.IsNullOrWhiteSpace(value)) Raw.Remove("forwardTo"); else Raw["forwardTo"] = value; } }
    public bool BareMedVedlegg => Bool("hasAttachment") == true;
    /// <summary>Regelpakken regelen hører til (f.eks. «Gamle Gmail-filtre»), ellers null.</summary>
    public string? Pakke => Tekst(Raw, "pakke");
    public string? Gruppe => Tekst(Raw, "gruppe");

    public IReadOnlyList<RegelBetingelse> Betingelser =>
        Raw["conditions"] is JsonArray a ? a.OfType<JsonObject>().Select(o => new RegelBetingelse(o)).ToList() : new List<RegelBetingelse>();

    public RegelBetingelse LeggTilBetingelse()
    {
        if (Raw["conditions"] is not JsonArray a) { a = new JsonArray(); Raw["conditions"] = a; }
        var ny = RegelBetingelse.Ny();
        a.Add(ny.Raw);
        return ny;
    }

    public void FjernBetingelse(RegelBetingelse b)
    {
        if (Raw["conditions"] is JsonArray a) a.Remove(b.Raw);
    }

    /// <summary>Handlingene som gjelder (som effectiveActions på iPhone).</summary>
    public IReadOnlyList<string> Handlinger
    {
        get
        {
            var liste = Raw["actions"] is JsonArray a
                ? a.Select(n => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : null).Where(s => s != null).Select(s => s!).ToList()
                : new List<string>();
            if (liste.Count == 0) liste.Add(Tekst(Raw, "action") ?? RegelHandling.Arkiver);
            return liste;
        }
    }

    /// <summary>Slår en handling av eller på. Bare én av Arkiver/Slett/Flytt kan gjelde, og minst én handling står alltid.</summary>
    public void SettHandling(string handling, bool pa)
    {
        var liste = Handlinger.ToList();
        if (pa)
        {
            if (RegelHandling.TarUt(handling)) liste.RemoveAll(h => RegelHandling.TarUt(h) && h != handling);
            if (!liste.Contains(handling)) liste.Add(handling);
        }
        else
        {
            // Den siste handlingen blir stående: en regel uten handling betyr «Arkiver» både her, på iPhone og på
            // serveren, så å krysse av «Fest» gjorde om regelen til en som arkiverer (25.12.2026)
            if (liste.All(h => h == handling)) return;
            liste.Remove(handling);
        }
        Raw["actions"] = new JsonArray(liste.Select(h => (JsonNode)JsonValue.Create(h)!).ToArray());
        // Første handling i «action» – eldre versjoner og push-serveren leser den
        Raw["action"] = liste.FirstOrDefault(RegelHandling.TarUt) ?? liste.FirstOrDefault() ?? RegelHandling.Arkiver;
    }

    /// <summary>Kortversjonen som står under navnet i lista (som summary på iPhone).</summary>
    public string Sammendrag
    {
        get
        {
            var bet = Betingelser.Where(b => b.Aktiv)
                .Select(b => $"{RegelFelt.Tittel(b.Felt)} {RegelOperator.Tittel(b.Operator)} «{b.Verdi}»").ToList();
            if (BareMedVedlegg) bet.Add("har vedlegg");
            var hand = string.Join(", ", Handlinger.Select(h => h switch
            {
                RegelHandling.Flytt => "Flytt til " + Mappe,
                RegelHandling.Videresend => "Videresend til " + (VideresendTil ?? ""),
                _ => RegelHandling.Tittel(h),
            }));
            return bet.Count == 0 ? hand : string.Join(AlleMaStemme ? " og " : " eller ", bet) + " → " + hand;
        }
    }

    /// <summary>Navnet, eller sammendraget når regelen ikke har navn.</summary>
    public string Visningsnavn => string.IsNullOrWhiteSpace(Navn) ? Sammendrag : Navn;

    /// <summary>
    /// Regelen trenger teksten i e-posten eller vedleggene, som serveren ikke ser – den kjøres da av appene
    /// (iPhone, Mac og Windows). Andre regler kjører serveren selv hvert minutt.
    /// </summary>
    public bool TrengerAppen => BareMedVedlegg || Betingelser.Any(b => b.Aktiv && b.Felt == RegelFelt.HvorSomHelst);

    /// <summary>Samme sjekk som applies(to:) på iPhone.</summary>
    public bool GjelderFor(MessageSummary e)
    {
        var hand = Handlinger;
        if (!PaSlatt) return false;
        var aktive = Betingelser.Where(b => b.Aktiv).ToList();
        if (aktive.Count == 0) return false;
        if (hand.Contains(RegelHandling.Flytt) && string.IsNullOrWhiteSpace(Mappe)) return false;
        if (hand.Contains(RegelHandling.Videresend) && !(VideresendTil ?? "").Contains('@')) return false;
        if (BareMedVedlegg && !e.HasAttachments) return false;
        if (KontoId is Guid k && e.AccountId != k) return false;
        return AlleMaStemme ? aktive.All(b => b.Passer(e)) : aktive.Any(b => b.Passer(e));
    }

    // ---- Lista ----

    public static List<Regel> LesListe(JsonNode? node) =>
        node is JsonArray a ? a.OfType<JsonObject>().Select(o => new Regel((JsonObject)o.DeepClone())).ToList() : new List<Regel>();

    public static JsonArray TilJson(IEnumerable<Regel> regler) =>
        new(regler.Select(r => (JsonNode)r.Raw.DeepClone()).ToArray());

    /// <summary>Den første regelen som gjelder (ovenfra og ned, som iPhone), eller null.</summary>
    public static Regel? Forste(IEnumerable<Regel> regler, MessageSummary e) => regler.FirstOrDefault(r => r.GjelderFor(e));
}

/// <summary>
/// Smarte filtre (SmartFilter på iPhone/Mac): egne postkasser som henter fra alle innboksene, f.eks. «Foreningen».
/// Lagres på serveren i brev_push_oppsett.filtre og deles med iPhone og Mac. Et filter bruker samme JSON som en
/// regel for navn, konto, match og betingelser, så det pakkes i <see cref="Regel"/>; i tillegg onlyUnread/onlyFlagged.
/// </summary>
public static class Filtre
{
    public static Regel Ny() => new(new JsonObject
    {
        ["id"] = Guid.NewGuid().ToString("D").ToUpperInvariant(),
        ["name"] = "",
        ["icon"] = "line.3.horizontal.decrease.circle",
        ["match"] = "all",
        ["conditions"] = new JsonArray(RegelBetingelse.Ny().Raw),
        ["onlyUnread"] = false,
        ["onlyFlagged"] = false,
    });

    public static bool BareUleste(Regel f) => f.Raw["onlyUnread"] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
    public static bool BareFestede(Regel f) => f.Raw["onlyFlagged"] is JsonValue v && v.TryGetValue<bool>(out var b) && b;

    /// <summary>Hører e-posten til filteret? Som SmartFilter.includes på iPhone.</summary>
    public static bool Passer(Regel f, MessageSummary e)
    {
        if (BareUleste(f) && e.IsRead) return false;
        if (BareFestede(f) && !e.IsFlagged) return false;
        if (f.KontoId is Guid k && e.AccountId != k) return false;
        var aktive = f.Betingelser.Where(b => b.Aktiv).ToList();
        if (aktive.Count == 0) return BareUleste(f) || BareFestede(f);
        return f.AlleMaStemme ? aktive.All(b => b.Passer(e)) : aktive.Any(b => b.Passer(e));
    }
}
