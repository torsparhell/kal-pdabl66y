using System.Collections;
using System.Collections.Immutable;
using System.Runtime.CompilerServices;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Almanakk.Core;

public static class Liste
{
    public static Liste<T> Lag<T>(ReadOnlySpan<T> verdier) => new(verdier.ToArray());
    public static Liste<T> TilListe<T>(this IEnumerable<T> verdier) => verdier as Liste<T> ?? new(verdier.ToArray());
}

/// <summary>Uforanderlig liste som er lik en annen når innholdet er likt, så to hendelser kan sammenlignes med ==.</summary>
[CollectionBuilder(typeof(Liste), nameof(Liste.Lag))]
[JsonConverter(typeof(ListeFabrikk))]
public sealed class Liste<T> : IReadOnlyList<T>, IEquatable<Liste<T>>
{
    public static readonly Liste<T> Tom = new([]);
    private readonly ImmutableArray<T> _v;

    internal Liste(T[] v) => _v = ImmutableArray.Create(v);

    public T this[int i] => _v[i];
    public int Count => _v.Length;
    public Enumerator GetEnumerator() => new(_v);
    IEnumerator<T> IEnumerable<T>.GetEnumerator() => ((IEnumerable<T>)_v).GetEnumerator();
    IEnumerator IEnumerable.GetEnumerator() => ((IEnumerable)_v).GetEnumerator();
    public bool Equals(Liste<T>? a) => a != null && _v.AsSpan().SequenceEqual(a._v.AsSpan(), EqualityComparer<T>.Default);
    public override bool Equals(object? a) => Equals(a as Liste<T>);
    public override int GetHashCode()
    {
        var h = new HashCode();
        foreach (var v in _v) h.Add(v);
        return h.ToHashCode();
    }

    public struct Enumerator
    {
        private readonly ImmutableArray<T> _v;
        private int _i = -1;
        internal Enumerator(ImmutableArray<T> v) => _v = v;
        public readonly T Current => _v[_i];
        public bool MoveNext() => ++_i < _v.Length;
    }
}

internal sealed class ListeFabrikk : JsonConverterFactory
{
    public override bool CanConvert(Type t) => t.IsGenericType && t.GetGenericTypeDefinition() == typeof(Liste<>);
    public override JsonConverter CreateConverter(Type t, JsonSerializerOptions o) =>
        (JsonConverter)Activator.CreateInstance(typeof(Omformer<>).MakeGenericType(t.GetGenericArguments()))!;

    private sealed class Omformer<T> : JsonConverter<Liste<T>>
    {
        public override Liste<T> Read(ref Utf8JsonReader r, Type t, JsonSerializerOptions o) =>
            new(JsonSerializer.Deserialize<T[]>(ref r, o) ?? []);
        public override void Write(Utf8JsonWriter w, Liste<T> v, JsonSerializerOptions o) =>
            JsonSerializer.Serialize(w, v.ToArray(), o);
    }
}
