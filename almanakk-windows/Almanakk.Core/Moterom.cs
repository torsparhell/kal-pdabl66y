namespace Almanakk.Core;

/// <summary>Et møterom og om det er ledig. <see cref="Opptatt"/> er null når det ikke er sjekket.</summary>
public sealed record Romstatus(Kalender Rom, Liste<Tidsrom>? Opptatt, bool Feilet)
{
    /// <summary>«Andre rom i Møllergata».</summary>
    public const string Loopbooking = "https://sthm10.loopbooking.no/";

    public bool ErBooket(Utkast u) => Booket(u, Rom);
    private static bool Booket(Utkast u, Kalender rom) => u.Deltakere.Any(d => string.Equals(d.Epost, rom.KalenderId, StringComparison.OrdinalIgnoreCase));

    /// <summary>Linja under romnavnet, eller null for heldags.</summary>
    public string? Tekst(Utkast u) => ErBooket(u) ? "Booket"
        : u.HeleDagen ? null
        : Feilet ? "Fikk ikke sjekket om rommet er ledig"
        : Opptatt == null ? "Sjekker om rommet er ledig"
        : Opptatt.Count == 0 ? $"Ledig {Norsk.Klokke(u.Start)}–{Norsk.Klokke(u.Slutt)}"
        : "Opptatt " + string.Join(", ", Opptatt.Select(t => $"{Norsk.Klokke(t.Start)}–{Norsk.Klokke(t.Slutt)}"));

    /// <summary>Rommet blir gjest med svaret «Ja», og stedet fylles ut når det er tomt.</summary>
    public static void Book(Utkast u, Kalender rom, IReadOnlyList<Kalender> alle)
    {
        if (Booket(u, rom)) return;
        u.Deltakere = [.. u.Deltakere, new Deltaker(rom.KalenderId, rom.Navn, "accepted")];
        if (u.Sted.Trim() == "") u.Sted = rom.Navn;
        else if (!u.Sted.Contains(rom.Navn) && alle.Any(r => r.Navn == u.Sted)) u.Sted += " og " + rom.Navn;
    }

    public static void Fjern(Utkast u, Kalender rom)
    {
        u.Deltakere = u.Deltakere.Where(d => !string.Equals(d.Epost, rom.KalenderId, StringComparison.OrdinalIgnoreCase)).TilListe();
        u.Sted = u.Sted == rom.Navn ? "" : u.Sted.Replace(" og " + rom.Navn, "").Replace(rom.Navn + " og ", "");
    }
}
