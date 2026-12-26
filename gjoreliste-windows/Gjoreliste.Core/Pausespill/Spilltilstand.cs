using System.Text.Json;

namespace Gjoreliste.Core.Pausespill;

/// <summary>
/// Et spill som lagres av seg selv på denne PC-en. Skjermen lytter på <see cref="Endret"/> og tegner på nytt.
/// «Nytt» kan angres i seks sekunder; da viser skjermen en knapp så lenge <see cref="KanAngreNytt"/> er sann.
/// </summary>
public abstract class Spill<T> where T : class
{
    private readonly Lokalt? _lager;
    private readonly string _navn;
    private protected readonly Random Tilfeldig;
    private T? _forrige;

    private protected Spill(Lokalt? lager, string navn, Random? tilfeldig)
    {
        _lager = lager;
        _navn = "pausespill." + navn;
        Tilfeldig = tilfeldig ?? Random.Shared;
    }

    public event Action? Endret;

    private protected T Tilstand { get; set; } = null!;

    public bool KanAngreNytt => _forrige != null;

    public void AngreNytt()
    {
        if (_forrige == null) return;
        Tilstand = _forrige;
        _forrige = null;
        Lagre();
    }

    /// <summary>Seks sekunder er gått.</summary>
    public void GlemForrige()
    {
        _forrige = null;
        Endret?.Invoke();
    }

    /// <param name="behold">Et trykk til på «Nytt» tar ikke bort angringen av det første.</param>
    private protected void Bytt(T ny, bool angres, bool behold = false)
    {
        _forrige = angres ? Tilstand : behold ? _forrige : null;
        Tilstand = ny;
        Lagre();
    }

    private protected void IkkeAngre() => _forrige = null;

    /// <summary>Det lagrede spillet, eller null når det ikke finnes eller ikke kan brukes.</summary>
    private protected T? LesLagret(Func<T, bool> gyldig)
    {
        try
        {
            return _lager?.Node(_navn) is { } n && JsonSerializer.Deserialize<T>(n.ToJsonString()) is T t && gyldig(t) ? t : null;
        }
        catch (Exception feil) when (feil is JsonException or NotSupportedException or NullReferenceException or ArgumentException) { return null; }
    }

    private protected void Lagre()
    {
        _lager?.Sett(_navn, JsonSerializer.SerializeToNode(Tilstand));
        Endret?.Invoke();
    }
}
