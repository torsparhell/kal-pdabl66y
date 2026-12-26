using System.Text.Json;
using System.Text.Json.Nodes;

namespace Brev.Core;

/// <summary>En VIP-avsender som er lagt til eller tatt bort her, og ikke er sendt til serveren ennå.</summary>
public sealed record VipEndring(string Adresse, bool Paa);

/// <summary>VIP-lista er felles for iPhone, Mac, varslene og PC-en (brev_vip_demp_synk). Demping brukes ikke på Windows.</summary>
public static class VipSynk
{
    /// <summary>Argumentene til brev_vip_demp_synk: endringene i den rekkefølgen de ble gjort.</summary>
    public static JsonObject Argumenter(IEnumerable<VipEndring> endringer)
    {
        var liste = new JsonArray();
        foreach (var e in endringer)
            liste.Add(new JsonObject { ["slag"] = "vip", ["verdier"] = new JsonArray(e.Adresse), ["pa"] = e.Paa });
        return new JsonObject { ["p_endringer"] = liste };
    }

    /// <summary>VIP-lista i svaret fra serveren, eller null når svaret ikke har noen.</summary>
    public static IReadOnlyList<string>? Les(string svar)
    {
        using var json = JsonDocument.Parse(svar);
        if (json.RootElement.ValueKind != JsonValueKind.Object || !json.RootElement.TryGetProperty("vip", out var vip) || vip.ValueKind != JsonValueKind.Array)
            return null;
        return vip.EnumerateArray().Where(v => v.ValueKind == JsonValueKind.String)
            .Select(v => v.GetString()!.Trim().ToLowerInvariant()).Where(v => v.Length > 0).Distinct(StringComparer.Ordinal).ToList();
    }
}
