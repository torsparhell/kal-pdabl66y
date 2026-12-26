namespace Gjoreliste.Core.Pausespill;

public sealed record Minebrett(IReadOnlyList<int> Miner, IReadOnlyList<int> Apnet, IReadOnlyList<int> Flagg, bool Tapt, bool Startet, int VunnetIRad);

/// <summary>Minesveiper: 9 × 9 ruter og 10 miner. Rutene er nummerert 0–80, rad for rad.</summary>
public sealed class Minesveiper : Spill<Minebrett>
{
    public const int N = 9;
    public const int AntallMiner = 10;
    private static readonly Minebrett Tomt = new(Array.Empty<int>(), Array.Empty<int>(), Array.Empty<int>(), false, false, 0);

    public Minesveiper(Lokalt? lager = null, Random? tilfeldig = null) : base(lager, "miner", tilfeldig) =>
        Tilstand = LesLagret(t => t.Miner.Concat(t.Apnet).Concat(t.Flagg).All(i => i is >= 0 and < N * N) && (!t.Startet || t.Miner.Count == AntallMiner)) ?? Tomt;

    internal Minesveiper(Minebrett start) : base(null, "miner", null) => Tilstand = start;

    public bool ErApnet(int i) => Tilstand.Apnet.Contains(i);
    public bool HarFlagg(int i) => Tilstand.Flagg.Contains(i);
    /// <summary>Minene vises først når spillet er tapt.</summary>
    public bool VisMine(int i) => Tilstand.Tapt && Tilstand.Miner.Contains(i);
    /// <summary>Hvor mange av naboene som er miner.</summary>
    public int Tall(int i) => Naboer(i).Count(Tilstand.Miner.Contains);
    public int FlaggIgjen => AntallMiner - Tilstand.Flagg.Count;
    public bool Startet => Tilstand.Startet;
    public bool Tapt => Tilstand.Tapt;
    public bool Vunnet => ErVunnet(Tilstand);
    public bool Ferdig => Tapt || Vunnet;
    public int VunnetIRad => Tilstand.VunnetIRad;

    private static bool ErVunnet(Minebrett t) => t.Startet && !t.Tapt && t.Apnet.Count == N * N - AntallMiner;

    internal static IEnumerable<int> Naboer(int i)
    {
        for (int r = Math.Max(0, i / N - 1); r <= Math.Min(N - 1, i / N + 1); r++)
            for (int k = Math.Max(0, i % N - 1); k <= Math.Min(N - 1, i % N + 1); k++)
                if (r * N + k != i) yield return r * N + k;
    }

    /// <summary>Åpner en rute. Første trykk gir alltid en åpning. Et flagg må tas bort først.</summary>
    public void Apne(int i)
    {
        if (Ferdig || HarFlagg(i) || ErApnet(i)) return;
        IkkeAngre();
        Minebrett t = Tilstand;
        if (!t.Startet)
        {
            HashSet<int> fri = Naboer(i).Append(i).ToHashSet();
            t = t with { Startet = true, Miner = Enumerable.Range(0, N * N).Where(x => !fri.Contains(x)).OrderBy(_ => Tilfeldig.Next()).Take(AntallMiner).ToList() };
        }
        if (t.Miner.Contains(i))
        {
            Tilstand = t with { Tapt = true, VunnetIRad = 0 };
            Lagre();
            return;
        }
        HashSet<int> miner = t.Miner.ToHashSet(), apnet = t.Apnet.ToHashSet(), flagg = t.Flagg.ToHashSet();
        var ko = new Stack<int>(new[] { i });
        while (ko.TryPop(out int j))
        {
            if (flagg.Contains(j) || !apnet.Add(j)) continue;
            if (!Naboer(j).Any(miner.Contains)) foreach (int n in Naboer(j)) if (!apnet.Contains(n)) ko.Push(n);
        }
        t = t with { Apnet = apnet.ToList() };
        Tilstand = ErVunnet(t) ? t with { VunnetIRad = t.VunnetIRad + 1 } : t;
        Lagre();
    }

    public void VeksleFlagg(int i)
    {
        if (Ferdig || ErApnet(i)) return;
        Tilstand = Tilstand with { Flagg = HarFlagg(i) ? Tilstand.Flagg.Where(x => x != i).ToList() : Tilstand.Flagg.Append(i).ToList() };
        Lagre();
    }

    public void Nytt() => Bytt(Tomt with { VunnetIRad = VunnetIRad }, angres: Startet && !Ferdig);
}
