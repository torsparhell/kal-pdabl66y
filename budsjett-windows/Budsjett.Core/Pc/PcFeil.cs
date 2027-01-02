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
