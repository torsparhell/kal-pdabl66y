namespace Almanakk.Core;

/// <summary>Det som skal på papiret. Skallet tegner det svart på hvitt på én side.</summary>
/// <param name="Uker">Én rad per uke, én dag når <see cref="Visning"/> er Dag.</param>
public sealed record Utskrift(string Tittel, string Settnavn, Visning Visning, IReadOnlyList<IReadOnlyList<Utskrift.Dag>> Uker)
{
    /// <param name="Tid">«09:00–10:00», «fra 22:00», «til 06:00» eller null.</param>
    /// <param name="Sted">Vises ikke i måneden.</param>
    public sealed record Linje(string? Tid, string Tittel, string? Sted, string Farge, bool Heldags);
    public sealed record Dag(DateTimeOffset Dato, IReadOnlyList<Linje> Linjer, bool IPerioden)
    {
        public string Tekst => Tid.Dagtall(Dato) == 1 ? Norsk.Dato(Dato, "d. MMM") : Tid.Dagtall(Dato).ToString();
    }

    public bool Liggende => Visning != Visning.Dag;
    public double Bredde => Visning == Visning.Dag ? 620 : 1040;

    public static Utskrift Lag(Navigasjon n, Kalenderlager lager)
    {
        Dag D(DateTimeOffset d, bool med = true) => LagDag(d, med, lager);
        IReadOnlyList<Dag> Uke(DateTimeOffset man, Func<DateTimeOffset, bool>? med = null) => Enumerable.Range(0, 7).Select(i => Tid.LeggTilDager(man, i)).Select(d => D(d, med?.Invoke(d) ?? true)).ToList();
        var visning = n.Visning == Visning.Liste ? Visning.Maaned : n.Visning;
        List<IReadOnlyList<Dag>> uker = [];
        if (visning == Visning.Dag) uker.Add([D(n.Dato)]);
        else if (visning == Visning.Uke) uker.Add(Uke(Tid.Mandag(n.Dato)));
        else
        {
            var start = Tid.MaanedStart(n.SynligMaaned ?? n.Dato);
            var neste = Tid.LeggTilMaaneder(start, 1);
            for (var man = Tid.Mandag(start); man < neste; man = Tid.LeggTilDager(man, 7)) uker.Add(Uke(man, d => Tid.SammeMaaned(d, start)));
        }
        return new(n.Tittel, lager.Innstillinger.AktivtNavn, visning, uker);
    }

    private static Dag LagDag(DateTimeOffset dato, bool med, Kalenderlager lager)
    {
        DateTimeOffset start = Core.Tid.DagStart(dato), slutt = Core.Tid.LeggTilDager(start, 1);
        string? Klokke(Hendelse h) => (h.HeleDagen, h.Start >= start, h.Slutt <= slutt) switch
        {
            (true, _, _) or (_, false, false) => null,
            (_, true, true) => $"{Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}",
            (_, true, _) => "fra " + Norsk.Klokke(h.Start),
            _ => "til " + Norsk.Klokke(h.Slutt),
        };
        return new(start, lager.Hendelser(start).OrderBy(h => h.HeleDagen ? 0 : 1).ThenBy(h => h.Start).ThenBy(h => h.Tittel, StringComparer.Ordinal)
            .Select(h => new Linje(Klokke(h), h.Tittel == "" ? "Uten tittel" : h.Tittel, string.IsNullOrEmpty(h.Sted) ? null : h.Sted, lager.Kalender(h.KalenderNokkel)?.Farge ?? "#808080", h.HeleDagen)).ToList(), med);
    }
}
