using System.Globalization;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization.Metadata;

namespace Gjoreliste.Core;

/// <summary>Små hjelpere for JSON. Alt leses tolerant: feil type gir null, aldri unntak.</summary>
public static class Json
{
    private static readonly JsonSerializerOptions Utskrift = new()
    {
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        TypeInfoResolver = new DefaultJsonTypeInfoResolver(),
    };

    public static string Tekst(JsonNode? n) => n == null ? "null" : n.ToJsonString(Utskrift);

    /// <summary>Leser JSON. Null når teksten ikke er JSON.</summary>
    public static JsonNode? Les(string? tekst)
    {
        if (string.IsNullOrWhiteSpace(tekst)) return null;
        try
        {
            using var dok = JsonDocument.Parse(tekst);
            return Fra(dok.RootElement);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    /// <summary>Bygger noder av enkle verdier, så oppslag etterpå er raske og ikke holder på hele svaret.</summary>
    public static JsonNode? Fra(JsonElement e)
    {
        switch (e.ValueKind)
        {
            case JsonValueKind.Object:
                var o = new JsonObject();
                foreach (JsonProperty p in e.EnumerateObject()) o[p.Name] = Fra(p.Value);
                return o;
            case JsonValueKind.Array:
                var a = new JsonArray();
                foreach (JsonElement v in e.EnumerateArray()) a.Add(Fra(v));
                return a;
            case JsonValueKind.String: return JsonValue.Create(e.GetString());
            case JsonValueKind.True: return JsonValue.Create(true);
            case JsonValueKind.False: return JsonValue.Create(false);
            case JsonValueKind.Number:
                return e.TryGetInt64(out long l) ? JsonValue.Create(l) : JsonValue.Create(e.GetDouble());
            default: return null;
        }
    }

    public static string? Str(JsonNode? n) => n is JsonValue v && v.TryGetValue(out string? s) ? s : null;

    public static bool? Bool(JsonNode? n) => n is JsonValue v && v.TryGetValue(out bool b) ? b : null;

    public static double? Tall(JsonNode? n)
    {
        if (n is not JsonValue v) return null;
        if (v.TryGetValue(out long l)) return l;
        if (v.TryGetValue(out int i)) return i;
        if (v.TryGetValue(out double d)) return double.IsFinite(d) ? d : null;
        if (v.TryGetValue(out string? _) || v.TryGetValue(out bool _)) return null;
        return double.TryParse(v.ToJsonString(), NumberStyles.Float, CultureInfo.InvariantCulture, out double r) ? r : null;
    }

    /// <summary>Et helt tall. 3 og 3.0 godtas, 2.5 gir null.</summary>
    public static int? Heltall(JsonNode? n) =>
        Tall(n) is double d && d == Math.Floor(d) && Math.Abs(d) < int.MaxValue ? (int)d : null;

    /// <summary>Samme innhold. Null og manglende felt er likt, og 3 er likt 3.0.</summary>
    public static bool Lik(JsonNode? a, JsonNode? b)
    {
        if (ReferenceEquals(a, b)) return true;
        if (a == null || b == null) return false;
        if (a is JsonObject oa && b is JsonObject ob)
        {
            foreach (var (k, v) in oa) if (!Lik(v, ob[k])) return false;
            foreach (var (k, v) in ob) if (v != null && !oa.ContainsKey(k)) return false;
            return true;
        }
        if (a is JsonArray la && b is JsonArray lb)
        {
            if (la.Count != lb.Count) return false;
            for (int i = 0; i < la.Count; i++) if (!Lik(la[i], lb[i])) return false;
            return true;
        }
        if (a is JsonValue && b is JsonValue)
        {
            if (Str(a) is string sa) return sa == Str(b);
            if (Bool(a) is bool ba) return ba == Bool(b);
            return Tall(a) is double da && da == Tall(b);
        }
        return false;
    }

    public static JsonObject Objekt(params (string Navn, JsonNode? Verdi)[] felt)
    {
        var o = new JsonObject();
        foreach (var (navn, verdi) in felt) o[navn] = verdi;
        return o;
    }

    public static JsonArray Liste(IEnumerable<string> verdier)
    {
        var a = new JsonArray();
        foreach (string v in verdier) a.Add(JsonValue.Create(v));
        return a;
    }

    public static JsonArray Liste(IEnumerable<Rad> rader)
    {
        var a = new JsonArray();
        foreach (Rad r in rader) a.Add(r.TilJson());
        return a;
    }
}

/// <summary>
/// En rad fra databasen, eller en del av en. Innholdet ligger som JSON, så felt appen ikke kjenner, følger med når raden
/// skrives tilbake. Rader endres aldri etter at de er laget: bruk Med(...) for å få en ny.
/// </summary>
public abstract class Rad : IEquatable<Rad>
{
    internal JsonObject J { get; private set; } = new();
    private string? _tekst;

    /// <summary>Raden som JSON.</summary>
    public string Tekst => _tekst ??= Json.Tekst(J);

    public JsonObject TilJson() => (JsonObject)J.DeepClone();

    internal static T Lag<T>(JsonObject? j = null) where T : Rad, new()
    {
        var r = new T();
        if (j != null) r.J = j.Parent == null ? j : (JsonObject)j.DeepClone();
        return r;
    }

    internal static T? LesObjekt<T>(JsonNode? n) where T : Rad, new() => n is JsonObject o ? Lag<T>(o) : null;

    internal static List<T> LesListe<T>(JsonNode? n) where T : Rad, new()
    {
        var ut = new List<T>();
        if (n is JsonArray a) foreach (JsonNode? v in a) if (LesObjekt<T>(v) is T r) ut.Add(r);
        return ut;
    }

    internal static T Kopi<T>(T fra, Action<T> endre) where T : Rad, new()
    {
        T ny = Lag<T>((JsonObject)fra.J.DeepClone());
        endre(ny);
        ny._tekst = null;
        return ny;
    }

    protected string? S(string k) => Json.Str(J[k]);
    protected int? I(string k) => Json.Heltall(J[k]);
    protected double? D(string k) => Json.Tall(J[k]);
    protected bool? B(string k) => Json.Bool(J[k]);

    protected IReadOnlyList<string> Strenger(string k)
    {
        if (J[k] is not JsonArray a || a.Count == 0) return Array.Empty<string>();
        var ut = new List<string>(a.Count);
        foreach (JsonNode? v in a) if (Json.Str(v) is string s) ut.Add(s);
        return ut;
    }

    protected IReadOnlyList<T> Rader<T>(string k) where T : Rad, new() => LesListe<T>(J[k]);

    /// <summary>Setter et felt. Null tar feltet bort.</summary>
    protected void Sett(string k, JsonNode? v)
    {
        if (v == null) J.Remove(k);
        else J[k] = v.Parent == null ? v : v.DeepClone();
        _tekst = null;
    }

    protected void SettNull(string k)
    {
        J[k] = null;
        _tekst = null;
    }

    public bool Equals(Rad? annen) =>
        ReferenceEquals(this, annen) || (annen != null && annen.GetType() == GetType() && Json.Lik(J, annen.J));

    public override bool Equals(object? obj) => Equals(obj as Rad);
    public override int GetHashCode() => S("id")?.GetHashCode() ?? 0;
    public override string ToString() => Tekst;
}
