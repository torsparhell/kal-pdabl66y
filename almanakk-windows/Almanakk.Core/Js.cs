using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Almanakk.Core;

internal enum Filstatus { Mangler, Lest, Uleselig, Laast }

/// <summary>Leser JSON tolerant: felt som mangler eller har feil type gir null, og ukjente felt hoppes over.</summary>
internal static class Js
{
    /// <summary>Til filer på disken og kall til serveren: null utelates, og æøå skrives rett ut.</summary>
    public static readonly JsonSerializerOptions Valg = new()
    {
        DefaultIgnoreCondition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    public static JsonNode? Les(string tekst)
    {
        try { return JsonNode.Parse(tekst); }
        catch (JsonException) { return null; }
    }

    public static JsonNode? Felt(this JsonNode? n, string navn) => n is JsonObject o && o.TryGetPropertyValue(navn, out var v) ? v : null;
    public static string? Str(this JsonNode? n, string navn) => n.Felt(navn) is JsonValue v && v.TryGetValue(out string? s) ? s : null;
    public static bool? Bool(this JsonNode? n, string navn) => n.Felt(navn) is JsonValue v && v.TryGetValue(out bool b) ? b : null;
    public static double? Tall(this JsonNode? n, string navn) => n.Felt(navn) is JsonValue v && v.GetValueKind() == JsonValueKind.Number ? v.GetValue<double>() : null;
    public static int? Heltall(this JsonNode? n, string navn) => n.Tall(navn) is { } d && Math.Abs(d) < int.MaxValue ? (int)d : null;
    public static IEnumerable<JsonNode?> Rader(this JsonNode? n, string navn) => n.Felt(navn).Rader();
    public static IEnumerable<JsonNode?> Rader(this JsonNode? n) => n as JsonArray ?? Enumerable.Empty<JsonNode?>();

    public static DateTimeOffset? Tid(this JsonNode? n, string navn) => TidFra(n.Str(navn));
    public static DateTimeOffset? TidFra(string? s) =>
        DateTimeOffset.TryParse(s, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal, out var t) ? t : null;

    /// <summary>«2026-12-28T08:00:00Z», som Google og Supabase vil ha det.</summary>
    public static string Iso(DateTimeOffset d) => d.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", System.Globalization.CultureInfo.InvariantCulture);

    public static T? LesFil<T>(string fil) where T : class
    {
        try { return File.Exists(fil) ? JsonSerializer.Deserialize<T>(File.ReadAllText(fil), Valg) : null; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or NotSupportedException or ArgumentException) { return null; }
    }

    /// <summary>Skiller mellom en fil som mangler, en som er låst akkurat nå, og en som er ødelagt. Prøver tre ganger på en låst fil.</summary>
    public static (Filstatus Status, T? Verdi) LesNoye<T>(string fil) where T : class
    {
        for (int n = 0; ; n++)
        {
            try { return JsonSerializer.Deserialize<T>(File.ReadAllText(fil), Valg) is { } v ? (Filstatus.Lest, v) : (Filstatus.Uleselig, null); }
            catch (Exception e) when (e is FileNotFoundException or DirectoryNotFoundException) { return (Filstatus.Mangler, null); }
            catch (Exception e) when (e is JsonException or NotSupportedException or ArgumentException) { return (Filstatus.Uleselig, null); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { if (n == 2) return (Filstatus.Laast, null); }
            Thread.Sleep(30);
        }
    }

    /// <summary>Skriver atomisk. Gir false når det ikke gikk (disken full, fila låst).</summary>
    public static bool SkrivFil<T>(string fil, T verdi)
    {
        try { Felles.Core.Atomisk.Skriv(fil, JsonSerializer.Serialize(verdi, Valg)); return true; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    public static void SlettFil(string fil)
    {
        try { File.Delete(fil); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* ligger til neste gang */ }
    }
}
