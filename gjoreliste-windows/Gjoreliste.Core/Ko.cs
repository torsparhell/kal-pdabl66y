using System.Text.Json.Nodes;

namespace Gjoreliste.Core;

public enum OpArt { SettInn, Oppdater, Slett }

/// <summary>En endring som ikke har nådd databasen ennå. Filformatet er det samme som i Apple-appene.</summary>
public sealed class VentendeOp
{
    public string Id { get; init; } = Guid.NewGuid().ToString();
    public OpArt Art { get; init; }
    public string Tabell { get; init; } = "";
    public string RadId { get; init; } = "";
    public JsonObject Felter { get; internal set; } = new();
    /// <summary>Om raden skal få nytt tidsstempel ved oppdatering.</summary>
    public bool Stempel { get; init; } = true;
    /// <summary>Sendt minst én gang. Kom svaret aldri tilbake, kan raden likevel finnes i databasen.</summary>
    public bool Forsokt { get; internal set; }

    public static VentendeOp SettInn(string tabell, string id, JsonObject f) => new() { Art = OpArt.SettInn, Tabell = tabell, RadId = id, Felter = f };
    public static VentendeOp Oppdater(string tabell, string id, JsonObject f, bool stempel = true) =>
        new() { Art = OpArt.Oppdater, Tabell = tabell, RadId = id, Felter = f, Stempel = stempel };
    public static VentendeOp Slett(string tabell, string id) => new() { Art = OpArt.Slett, Tabell = tabell, RadId = id };

    internal JsonObject TilJson() => Json.Objekt(
        ("id", Id), ("art", Art switch { OpArt.SettInn => "settInn", OpArt.Slett => "slett", _ => "oppdater" }), ("tabell", Tabell),
        ("radId", RadId), ("felter", Felter.DeepClone()), ("stempel", Stempel), ("forsokt", Forsokt));

    internal static VentendeOp? Les(JsonNode? n)
    {
        if (n is not JsonObject o || Json.Str(o["tabell"]) is not { Length: > 0 } tabell || Json.Str(o["radId"]) is not { Length: > 0 } rad) return null;
        OpArt? art = Json.Str(o["art"]) switch { "settInn" => OpArt.SettInn, "oppdater" => OpArt.Oppdater, "slett" => OpArt.Slett, _ => null };
        if (art == null) return null;
        return new VentendeOp
        {
            Id = Json.Str(o["id"]) ?? Guid.NewGuid().ToString(), Art = art.Value, Tabell = tabell, RadId = rad,
            Felter = (o["felter"] as JsonObject)?.DeepClone() as JsonObject ?? new JsonObject(),
            Stempel = Json.Bool(o["stempel"]) != false, Forsokt = Json.Bool(o["forsokt"]) == true,
        };
    }
}

/// <summary>Reglene for køen, og lesing og skriving av den.</summary>
public static class Ko
{
    /// <summary>
    /// Legger en endring i køen. <paramref name="sender"/>: køen sendes akkurat nå, så den første må ikke røres.
    /// En oppdatering slås sammen med en ventende oppdatering av samme rad, men aldri inn i en innsetting: har den alt nådd
    /// databasen, svelges neste forsøk som «finnes allerede», og endringen ble aldri sendt. Er noe laget og slettet uten
    /// nett, trenger databasen aldri vite om det, med mindre innsettingen alt er forsøkt sendt.
    /// </summary>
    public static void LeggTil(VentendeOp op, List<VentendeOp> ko, bool sender)
    {
        bool Samme(VentendeOp o) => o.Tabell == op.Tabell && o.RadId == op.RadId;
        if (op.Art == OpArt.Oppdater)
        {
            int i = ko.FindLastIndex(o => o.Art != OpArt.Slett && Samme(o));
            if (i >= 0 && ko[i].Art == OpArt.Oppdater && !(i == 0 && sender))
            {
                var samlet = (JsonObject)ko[i].Felter.DeepClone();
                foreach (var (k, v) in op.Felter) samlet[k] = v?.DeepClone();
                ko[i].Felter = samlet;
                return;
            }
        }
        else if (op.Art == OpArt.Slett && ko.Any(o => o.Art == OpArt.SettInn && Samme(o) && !o.Forsokt) && !(sender && ko.Count > 0 && Samme(ko[0])))
        {
            ko.RemoveAll(Samme);
            return;
        }
        ko.Add(op);
    }

    public static string Skriv(IEnumerable<VentendeOp> ko)
    {
        var a = new JsonArray();
        foreach (VentendeOp op in ko) a.Add(op.TilJson());
        return Json.Tekst(new JsonObject { ["ko"] = a });
    }

    /// <summary>Leser køen, én endring om gangen, så én skadet endring ikke tar med seg resten.</summary>
    public static List<VentendeOp> Les(string? tekst, out int tapt)
    {
        tapt = 0;
        var ut = new List<VentendeOp>();
        if (string.IsNullOrWhiteSpace(tekst)) return ut;
        if (Json.Les(tekst) is not JsonObject rot || rot["ko"] is not JsonArray a) { tapt = 1; return ut; }
        foreach (JsonNode? n in a)
        {
            if (VentendeOp.Les(n) is VentendeOp op) ut.Add(op);
            else tapt++;
        }
        return ut;
    }

    /// <summary>Opptatt eller nede et øyeblikk, eller uten nett: endringen skal ligge.</summary>
    public static bool Midlertidig(int? status, bool utenNett) => utenNett || status is 408 or 429 or >= 500;

    /// <summary>
    /// Som over, og når kallet aldri ble sendt fordi innloggingen måtte fornyes først: da har serveren ikke sett endringen, uansett
    /// hvilken kode fornyelsen fikk.
    /// </summary>
    internal static bool Midlertidig(Felles.Core.SupabaseFeil feil) => feil.IkkeSendt || feil.Status == null || Midlertidig(feil.Status, feil.UtenNett);
}
