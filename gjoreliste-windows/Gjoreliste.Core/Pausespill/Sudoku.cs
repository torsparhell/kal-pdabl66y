namespace Gjoreliste.Core.Pausespill;

/// <param name="Niva">0 lett, 1 middels.</param>
/// <param name="Tid">Sekunder brukt.</param>
public sealed record Sudokubrett(int[] Losning, int[] Start, int[] Tall, int[][] Notater, int Niva, int Tid);

/// <summary>Sudoku. Rutene er nummerert 0–80. Lages i bakgrunnen: kall LagAsync når <see cref="Tomt"/> er sann.</summary>
public sealed class Sudoku : Spill<Sudokubrett>
{
    private static readonly Sudokubrett Ingen = new(Array.Empty<int>(), new int[81], new int[81], Enumerable.Range(0, 81).Select(_ => Array.Empty<int>()).ToArray(), 0, 0);

    public Sudoku(Lokalt? lager = null, Random? tilfeldig = null) : base(lager, "sudoku", tilfeldig) =>
        Tilstand = LesLagret(t => t.Losning.Length == 81 && t.Start.Length == 81 && t.Tall.Length == 81 && t.Notater.Length == 81
            && t.Notater.All(n => n != null) && t.Losning.Concat(t.Tall).Concat(t.Start).All(v => v is >= 0 and <= 9)) ?? Ingen;

    internal Sudoku(Sudokubrett start) : base(null, "sudoku", null) => Tilstand = start;

    /// <summary>Skriver små tall i stedet for svar.</summary>
    public bool Notatmodus { get; set; }
    /// <summary>Nytt brett lages. Vis det gamle dempet.</summary>
    public bool Lager { get; private set; }
    public bool Tomt => Tilstand.Losning.Length == 0;
    public int Niva => Tilstand.Niva;
    public int Tid => Tilstand.Tid;
    public string TidTekst => Tid / 60 + ":" + (Tid % 60).ToString("00");
    public bool Ferdig => !Tomt && Tilstand.Tall.SequenceEqual(Tilstand.Losning);
    private bool Paabegynt => !Tomt && !Ferdig && !Tilstand.Tall.SequenceEqual(Tilstand.Start);

    /// <summary>0 = tom.</summary>
    public int Tall(int i) => Tilstand.Tall[i];
    public bool ErFast(int i) => Tilstand.Start[i] != 0;
    public IReadOnlyList<int> Notater(int i) => Tilstand.Notater[i];
    /// <summary>Tallet står fra før i raden, kolonnen eller boksen. Vis det i oransje.</summary>
    public bool Kolliderer(int i) => Tall(i) != 0 && !ErFast(i) && Enumerable.Range(0, 81).Any(j => j != i && Sammen(i, j) && Tall(j) == Tall(i));
    /// <summary>Alle ni er satt: vis knappen dempet.</summary>
    public bool ErBrukt(int n) => Tilstand.Tall.Count(v => v == n) >= 9;

    /// <summary>Samme rad, kolonne eller boks.</summary>
    public static bool Sammen(int i, int j) => i / 9 == j / 9 || i % 9 == j % 9 || (i / 27 == j / 27 && i % 9 / 3 == j % 9 / 3);

    /// <summary>Setter et tall eller et notat. 0 = visk ut.</summary>
    public void Sett(int i, int n)
    {
        if (Tomt || Ferdig || ErFast(i) || n is < 0 or > 9) return;
        int[] tall = (int[])Tilstand.Tall.Clone();
        int[][] notater = (int[][])Tilstand.Notater.Clone();
        if (Notatmodus && n != 0)
        {
            notater[i] = tall[i] != 0 ? new[] { n } : notater[i].Contains(n) ? notater[i].Where(x => x != n).ToArray() : notater[i].Append(n).OrderBy(x => x).ToArray();
            tall[i] = 0;
        }
        else if (n == 0 && tall[i] == 0) notater[i] = Array.Empty<int>();
        else
        {
            tall[i] = n;
            if (n != 0)
            {
                notater[i] = Array.Empty<int>();
                for (int j = 0; j < 81; j++) if (Sammen(i, j) && notater[j].Contains(n)) notater[j] = notater[j].Where(x => x != n).ToArray();
            }
        }
        IkkeAngre();
        Tilstand = Tilstand with { Tall = tall, Notater = notater };
        Lagre();
    }

    /// <summary>Klokka går bare mens spillet er åpent. Kall hvert 15. sekund og når det lukkes.</summary>
    public void LeggTilTid(int sekunder)
    {
        if (Tomt || Ferdig) return;
        Tilstand = Tilstand with { Tid = Tid + Math.Max(0, sekunder) };
        Lagre();
    }

    public async Task LagAsync(int niva)
    {
        if (Lager) return;
        Lager = true;
        try
        {
            int fro = Tilfeldig.Next();
            Sudokubrett ny = await Task.Run(() => Lag(niva, new Random(fro)));
            Lager = false;
            Bytt(ny, angres: Paabegynt, behold: true);
        }
        finally { Lager = false; }
    }

    internal static Sudokubrett Lag(int niva, Random r)
    {
        var b = new int[81];
        Fyll(b, r);
        int[] losning = (int[])b.Clone();
        int maal = niva == 0 ? 38 : 30, igjen = 81;
        foreach (int c in Enumerable.Range(0, 81).OrderBy(_ => r.Next()).ToList())
        {
            if (igjen <= maal) break;
            b[c] = 0;
            if (AntallLosninger(b, 2) == 1) igjen--;
            else b[c] = losning[c];
        }
        return new Sudokubrett(losning, b, (int[])b.Clone(), Enumerable.Range(0, 81).Select(_ => Array.Empty<int>()).ToArray(), niva, 0);
    }

    internal static bool Lovlig(int[] b, int i, int v)
    {
        int r = i / 9, k = i % 9, br = r / 3 * 3, bk = k / 3 * 3;
        for (int j = 0; j < 9; j++)
            if (b[r * 9 + j] == v || b[j * 9 + k] == v || b[(br + j / 3) * 9 + bk + j % 3] == v) return false;
        return true;
    }

    /// <summary>Ruta med færrest muligheter, og tallene som kan stå der. −1 når brettet er fullt.</summary>
    private static (int I, List<int> Valg) Trangest(int[] b)
    {
        int best = -1;
        List<int> valg = new();
        for (int i = 0; i < 81; i++)
        {
            if (b[i] != 0) continue;
            List<int> v = Enumerable.Range(1, 9).Where(n => Lovlig(b, i, n)).ToList();
            if (best >= 0 && v.Count >= valg.Count) continue;
            (best, valg) = (i, v);
            if (v.Count <= 1) break;
        }
        return (best, valg);
    }

    private static bool Fyll(int[] b, Random r)
    {
        var (i, valg) = Trangest(b);
        if (i < 0) return true;
        foreach (int v in valg.OrderBy(_ => r.Next()).ToList())
        {
            b[i] = v;
            if (Fyll(b, r)) return true;
        }
        b[i] = 0;
        return false;
    }

    internal static int AntallLosninger(int[] b, int grense)
    {
        var (i, valg) = Trangest(b);
        if (i < 0) return 1;
        int n = 0;
        foreach (int v in valg)
        {
            b[i] = v;
            n += AntallLosninger(b, grense - n);
            if (n >= grense) break;
        }
        b[i] = 0;
        return n;
    }
}
