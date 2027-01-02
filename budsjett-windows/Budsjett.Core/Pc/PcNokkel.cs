namespace Budsjett.Core.Pc;

/// <summary>PC-programmet er låst, borte eller kunne ikke brukes. Meldingen vises i banneret.</summary>
public sealed class PcFeil : Exception
{
    public PcFeil(string melding, string kode, bool ikkeSendt = true, Exception? indre = null) : base(melding, indre)
    {
        Kode = "Budsjett på PC-en · " + kode;
        IkkeSendt = ikkeSendt;
    }

    public string Kode { get; }
    /// <summary>Kallet er ikke utført, så det er trygt å sende det igjen.</summary>
    public bool IkkeSendt { get; }
}

/// <summary>
/// Gir hemmeligheten som låser opp. Den lagres aldri, og den som ber om den, nuller den etter bruk.
/// Den ekte utgaven er <see cref="PasskeyNokkel"/>; testene gir sin egen.
/// </summary>
public interface IPcNokkel
{
    /// <summary>Kaster <see cref="OperationCanceledException"/> når Tor avbryter.</summary>
    Task<byte[]> HentAsync(CancellationToken avbryt = default);

    /// <summary>PC-en sa at nøkkelen ikke passer.</summary>
    void Avvist() { }
}
