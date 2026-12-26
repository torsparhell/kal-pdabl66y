namespace Almanakk.Core;

/// <summary>Et valg i en boks uten tittel og forklaring: knappen sier hele handlingen.</summary>
public sealed record Knappevalg<T>(string Tekst, T Verdi, bool Farlig = false);

public abstract record Slettehandling
{
    public sealed record Slett(Omfang Omfang) : Slettehandling;
    /// <summary>Tar møtet bort bare fra Tors kalender. Ingen får beskjed.</summary>
    public sealed record Skjul(bool HeleSerien) : Slettehandling;
}

/// <summary>Valgboksen for Slett. Vises bare når <see cref="TrengerValg"/>; ellers slettes det med en gang, med angreboble.</summary>
public static class SlettValg
{
    public static bool TrengerValg(Hendelse h) => h.Gjentas || h.HarGjester;

    /// <summary>Deltakerne får avlysning bare når Tor er arrangør, og knappen sier det alltid.</summary>
    public static bool SenderAvlysning(Hendelse h) => h.MegSomGjest() == null && h.HarGjester;

    public static IReadOnlyList<Knappevalg<Slettehandling>> Valg(Hendelse h)
    {
        var ut = new List<Knappevalg<Slettehandling>>();
        void Slett(string t, Omfang o) => ut.Add(new(t, new Slettehandling.Slett(o), Farlig: true));
        void Skjul(string t, bool alle) => ut.Add(new(t, new Slettehandling.Skjul(alle)));
        string avlys = SenderAvlysning(h) ? " og send avlysning" : "";
        if (h.Gjentas)
        {
            Slett("Slett bare denne" + avlys, Omfang.DenneBare);
            // Arrangørens serie kan ikke kortes av av en gjest: hos Google ville kopien hans blitt ødelagt
            if (h.MegSomGjest() == null) Slett("Slett denne og alle senere" + avlys, Omfang.DenneOgSenere);
            Slett("Slett hele serien" + avlys, Omfang.Alle);
            if (h.HarGjester)
            {
                Skjul("Skjul bare denne i min kalender", false);
                Skjul("Skjul hele serien i min kalender", true);
            }
        }
        else
        {
            Slett(avlys == "" ? "Slett fra kalenderen" : "Slett og send avlysning", Omfang.DenneBare);
            if (h.HarGjester) Skjul("Skjul bare i min kalender", false);
        }
        return ut;
    }
}
