namespace Budsjett.Core.Pc;

/// <summary>Tekstene om tallene på PC-en.</summary>
public static class PcTekst
{
    /// <summary>Så gamle kan tallene være før det sies fra (Tor 1.1.2027).</summary>
    public static readonly TimeSpan Gammel = TimeSpan.FromHours(6);

    /// <summary>«Hentet i dag kl. 14:10», og om tallene er så gamle at linja skal være oransje.</summary>
    public static (string Tekst, bool Gammel) Hentet(DateTimeOffset? sist, DateTimeOffset naa)
    {
        if (sist is not { } t) return ("Ikke hentet ennå", false);
        var gammel = naa - t > Gammel;
        return ("Hentet " + Fmt.Tidspunkt(t, naa) + (gammel ? " · over 6 timer gamle tall" : ""), gammel);
    }
}
