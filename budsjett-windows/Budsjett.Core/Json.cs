using System.Globalization;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Budsjett.Core;

/// <summary>
/// Tolerant lesing av svarene fra serveren. Appen er fryst mens serveren utvikler seg: et felt som mangler, er null eller
/// har feil type, skal gi en standardverdi, og én ødelagt rad skal aldri velte hele lista.
/// </summary>
internal static class Json
{
    public static readonly JsonSerializerOptions Valg = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    public static JsonElement? Felt(this JsonElement e, string navn) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(navn, out var v) && v.ValueKind is not (JsonValueKind.Null or JsonValueKind.Undefined) ? v : null;

    public static string? Tekst(this JsonElement e, string navn) => e.Felt(navn) switch
    {
        { ValueKind: JsonValueKind.String } v => v.GetString(),
        { ValueKind: JsonValueKind.Number or JsonValueKind.True or JsonValueKind.False } v => v.GetRawText(),
        _ => null,
    };

    public static decimal? Desimal(this JsonElement e, string navn)
    {
        if (e.Felt(navn) is not { } v) return null;
        if (v.ValueKind == JsonValueKind.Number)
            return v.TryGetDecimal(out var d) ? d : v.TryGetDouble(out var f) && Math.Abs(f) < 1e20 ? (decimal)f : null;
        return v.ValueKind == JsonValueKind.String && decimal.TryParse(v.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var s) ? s : null;
    }

    /// <summary>Kroner fra serveren, i øre.</summary>
    public static long? Ore(this JsonElement e, string navn) => e.Desimal(navn) is { } kr ? Penger.FraKroner(kr) : null;

    public static int? Heltall(this JsonElement e, string navn) =>
        e.Desimal(navn) is { } d && Math.Abs(d) < int.MaxValue ? (int)Math.Round(d) : null;

    public static bool? JaNei(this JsonElement e, string navn) => e.Felt(navn) switch
    {
        { ValueKind: JsonValueKind.True } => true,
        { ValueKind: JsonValueKind.False } => false,
        { ValueKind: JsonValueKind.Number } v => v.TryGetDouble(out var d) && d != 0,
        { ValueKind: JsonValueKind.String } v => v.GetString() is "true" or "t" or "1",
        _ => null,
    };

    /// <summary>Lista i feltet. Rader som ikke kan leses (<paramref name="les"/> gir null), hoppes over.</summary>
    public static IReadOnlyList<T> Liste<T>(this JsonElement e, string navn, Func<JsonElement, T?> les) where T : class
    {
        if (e.Felt(navn) is not { ValueKind: JsonValueKind.Array } v) return Array.Empty<T>();
        var ut = new List<T>(v.GetArrayLength());
        foreach (var rad in v.EnumerateArray())
            if (rad.ValueKind == JsonValueKind.Object && les(rad) is { } t) ut.Add(t);
        return ut;
    }

    /// <summary>
    /// Feltene på raden som denne utgaven av appen ikke kjenner. Rader som lagres i sin helhet, sender dem tilbake uendret,
    /// så et nytt felt fra en nyere iPhone-utgave ikke blir tømt når raden endres her.
    /// </summary>
    public static IReadOnlyDictionary<string, JsonElement>? Ukjente(this JsonElement e, params string[] kjente)
    {
        Dictionary<string, JsonElement>? ut = null;
        foreach (var f in e.EnumerateObject())
            if (!kjente.Contains(f.Name)) (ut ??= new())[f.Name] = f.Value.Clone();
        return ut;
    }

    public static JsonObject MedUkjente(this JsonObject o, IReadOnlyDictionary<string, JsonElement>? ukjente)
    {
        if (ukjente == null) return o;
        foreach (var (navn, verdi) in ukjente)
            if (!o.ContainsKey(navn)) o[navn] = JsonNode.Parse(verdi.GetRawText());
        return o;
    }

    /// <summary>Beløp til serveren, i kroner.</summary>
    public static JsonNode? Kr(long? ore) => ore is { } o ? JsonValue.Create(Penger.Kroner(o)) : null;

    public static JsonArray Ider(IEnumerable<string> ider) => new(ider.Select(i => (JsonNode?)JsonValue.Create(i)).ToArray());

    public static string NyId() => Guid.NewGuid().ToString("D");
}
