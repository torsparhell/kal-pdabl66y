namespace Gjoreliste.Core;

/// <summary>Ett steg i en husarbeidskjede.</summary>
/// <param name="Oppgavetekst">Teksten på påminnelsen hvis steget blir liggende.</param>
/// <param name="Ventetid">Minutter etter forrige steg før påminnelsen dukker opp.</param>
/// <param name="Tody">Oppgaven steget krysser av.</param>
/// <param name="Symbol">Navnet på symbolet i Apples skrift. Skjermen oversetter det til sitt eget.</param>
public sealed record Kjedesteg(string Id, string Tittel, string Oppgavetekst, string Symbol, int Poeng, int Ventetid = 0,
    string? Tody = null, bool KanVaereRen = false);

public sealed record Kjede(string Id, string Gruppe, int Bonus, params Kjedesteg[] Steg);

public sealed record Kjedegruppe(string Id, string Navn, string Symbol);

/// <summary>Knappene for oppvask, klesvask, søppel og fontene. Like på alle plattformene.</summary>
public static class Kjeder
{
    public static readonly IReadOnlyList<Kjedegruppe> Grupper = new[]
    {
        new Kjedegruppe("oppvask", "Oppvask", "fork.knife"), new Kjedegruppe("klesvask", "Klesvask", "washer.fill"),
        new Kjedegruppe("soppel", "Søppel", "trash.fill"), new Kjedegruppe("fontene", "Fontene", "drop.fill"),
    };

    public static readonly IReadOnlyList<Kjede> Alle = new[]
    {
        new Kjede("oppvask", "oppvask", 15,
            new Kjedesteg("oppvask-ut", "Ta ut", "Ta ut av oppvaskmaskinen", "tray.and.arrow.up.fill", 18),
            new Kjedesteg("oppvask-inn", "Sett inn", "Sett inn i oppvaskmaskinen", "tray.and.arrow.down.fill", 18, 15, "tody-kitchen-do-the-dishes"),
            new Kjedesteg("oppvask-benk", "Benken", "Tørk av kjøkkenbenken", "sparkles", 15, 10, "tody-kitchen-wipe-counters", true),
            new Kjedesteg("oppvask-vask", "Vasken", "Rengjør kjøkkenvasken", "drop.fill", 15, 10, null, true)),
        new Kjede("klesvask", "klesvask", 15,
            new Kjedesteg("vask-pa", "Vask på", "Sett på en klesvask", "washer.fill", 18),
            new Kjedesteg("vask-tork", "Til tørk", "Heng klesvasken til tørk eller legg den i tørketrommelen", "wind", 18, 60),
            new Kjedesteg("vask-brett", "Brettet", "Brett klærne og legg dem på plass", "tshirt.fill", 20, 120)),
        new Kjede("rest", "soppel", 5,
            new Kjedesteg("rest-ut", "Restavfall", "Ta ut restavfallet", "trash.fill", 18, 0, "tody-kitchen-take-out-garbage"),
            new Kjedesteg("rest-pose", "Ny pose", "Sett ny pose i restavfallet", "bag.fill", 15, 5)),
        new Kjede("mat", "soppel", 0, new Kjedesteg("mat-ut", "Matavfall", "Ta ut matavfallet", "leaf.fill", 18)),
        new Kjede("papp", "soppel", 0, new Kjedesteg("papp-ut", "Papp", "Ta ut pappen", "shippingbox.fill", 18)),
        // Tre uavhengige knapper. Hver krysser av den vanlige gjentakende oppgaven sin
        new Kjede("font-vann", "fontene", 0, new Kjedesteg("font-vann", "Bytt vann", "Skift vann i fontenen", "drop.fill", 18, 0, "fontvann")),
        new Kjede("font-rens", "fontene", 0, new Kjedesteg("font-rens", "Rengjør", "Rengjør fontenen", "sparkles", 18, 0, "fontrens")),
        new Kjede("font-filter", "fontene", 0, new Kjedesteg("font-filter", "Nytt filter", "Bytt filter i fontenen", "line.3.horizontal.decrease.circle.fill", 18, 0, "fontfilter")),
    };

    /// <summary>Oppgavene et kjedesteg krysser av, og som ikke teller i Hjemme-ringen. Fontenen teller.</summary>
    internal static readonly HashSet<string> TodyUtenFontene =
        Alle.Where(k => k.Gruppe != "fontene").SelectMany(k => k.Steg).Where(s => s.Tody != null).Select(s => s.Tody!).ToHashSet();

    /// <summary>Navnene på de gamle hurtigknappene, som fortsatt står i historikken.</summary>
    internal static readonly IReadOnlyDictionary<string, (string Navn, string Symbol)> GamleKnapper = new Dictionary<string, (string, string)>
    {
        ["oppvask"] = ("Oppvask", "fork.knife"), ["soppel"] = ("Søpla ut", "trash.fill"), ["vask"] = ("Klesvask satt på", "washer.fill"),
        ["tork"] = ("Hengt til tørk / tørketrommel", "wind"), ["brett"] = ("Brettet og lagt på plass", "tshirt.fill"),
    };

    public static Kjede? KjedeTil(string steg) => Alle.FirstOrDefault(k => k.Steg.Any(s => s.Id == steg));
    public static Kjedesteg? Steg(string id) => Alle.SelectMany(k => k.Steg).FirstOrDefault(s => s.Id == id);
    public static IEnumerable<Kjede> IGruppe(string gruppe) => Alle.Where(k => k.Gruppe == gruppe);

    /// <summary>Påminnelsene heter «kjede-RUNDE-STEG», der runden er de åtte første tegnene.</summary>
    public static string OppgaveId(string runde, string steg) => "kjede-" + Runde8(runde) + "-" + steg;
    internal static string Runde8(string runde) => runde.Length > 8 ? runde[..8] : runde;

    public static string? StegFraOppgave(string id)
    {
        if (!id.StartsWith("kjede-", StringComparison.Ordinal) || id.Length <= 15) return null;
        string steg = id[15..];
        return Steg(steg) == null ? null : steg;
    }
}
