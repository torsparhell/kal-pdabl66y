namespace Gjoreliste.Core.Pausespill;

public sealed record Bokstavbrikke(int Id, string Bokstav)
{
    public int Verdi => Bokstavbrikker.Verdi.GetValueOrDefault(Bokstav);
}

public sealed record Brikkespill(IReadOnlyList<string> Pose, IReadOnlyList<Bokstavbrikke> Hylle, IReadOnlyList<Bokstavbrikke> Ord, int Poeng, int Runde, int Neste, int Beste, IReadOnlyList<string> LagdeOrd);

/// <summary>Bokstavbrikker: sju brikker, ti runder. Alle sju i ett ord gir 50 ekstra.</summary>
public sealed class Bokstavbrikker : Spill<Brikkespill>
{
    public const int Runder = 10;

    public static readonly IReadOnlyDictionary<string, int> Verdi = Tabell("a1 b4 c10 d1 e1 f2 g2 h3 i1 j4 k2 l1 m2 n1 o2 p4 r1 s1 t1 u4 v4 w8 y6 æ6 ø5 å4");
    private static readonly IReadOnlyDictionary<string, int> Antall = Tabell("a7 b3 c1 d5 e9 f4 g4 h3 i5 j2 k4 l5 m3 n6 o4 p2 r6 s6 t6 u3 v3 w1 y1 æ1 ø2 å2");

    private static Dictionary<string, int> Tabell(string s) => s.Split(' ').ToDictionary(x => x[..1], x => int.Parse(x[1..]));

    public Bokstavbrikker(Lokalt? lager = null, Random? tilfeldig = null) : base(lager, "brikker", tilfeldig) =>
        Tilstand = LesLagret(t => t.Pose != null && t.LagdeOrd != null && t.Hylle.Concat(t.Ord).All(b => Verdi.ContainsKey(b.Bokstav))) ?? Start(0);

    internal Bokstavbrikker(Brikkespill start) : base(null, "brikker", null) => Tilstand = start;

    public IReadOnlyList<Bokstavbrikke> Hylle => Tilstand.Hylle;
    public IReadOnlyList<Bokstavbrikke> Ord => Tilstand.Ord;
    public int Poeng => Tilstand.Poeng;
    public int Runde => Tilstand.Runde;
    public int Beste => Math.Max(Tilstand.Beste, Tilstand.Poeng);
    public IReadOnlyList<string> LagdeOrd => Tilstand.LagdeOrd;
    public bool Ferdig => Runde > Runder || (Hylle.Count == 0 && Ord.Count == 0);
    /// <summary>Bare når den gamle rekorden er slått.</summary>
    public bool NyRekord => Tilstand.Poeng > Tilstand.Beste;
    /// <summary>Beskjeden over brikkene.</summary>
    public string? Beskjed { get; private set; }

    internal static int PoengFor(IReadOnlyList<Bokstavbrikke> ord) => ord.Sum(b => b.Verdi) + (ord.Count >= 7 ? 50 : 0);

    private List<string> Stokket(IEnumerable<string> l) => l.OrderBy(_ => Tilfeldig.Next()).ToList();

    private Brikkespill Start(int beste) => Fyll(new Brikkespill(Stokket(Antall.SelectMany(a => Enumerable.Repeat(a.Key, a.Value))),
        Array.Empty<Bokstavbrikke>(), Array.Empty<Bokstavbrikke>(), 0, 1, 100, beste, Array.Empty<string>()));

    private static Brikkespill Fyll(Brikkespill t)
    {
        List<string> pose = t.Pose.ToList();
        List<Bokstavbrikke> hylle = t.Hylle.ToList();
        int neste = t.Neste;
        while (hylle.Count + t.Ord.Count < 7 && pose.Count > 0)
        {
            hylle.Add(new Bokstavbrikke(neste++, pose[^1]));
            pose.RemoveAt(pose.Count - 1);
        }
        return t with { Pose = pose, Hylle = hylle, Neste = neste };
    }

    /// <summary>Flytter en brikke mellom hylla og ordet.</summary>
    public void Flytt(int id)
    {
        if (Ferdig) return;
        Beskjed = null;
        if (Hylle.FirstOrDefault(b => b.Id == id) is { } h) Tilstand = Tilstand with { Hylle = Hylle.Where(b => b.Id != id).ToList(), Ord = Ord.Append(h).ToList() };
        else if (Ord.FirstOrDefault(b => b.Id == id) is { } o) Tilstand = Tilstand with { Ord = Ord.Where(b => b.Id != id).ToList(), Hylle = Hylle.Append(o).ToList() };
        else return;
        Lagre();
    }

    /// <summary>En bokstavtast.</summary>
    public void Skriv(string bokstav)
    {
        if (Hylle.FirstOrDefault(b => b.Bokstav == bokstav.ToLowerInvariant()) is { } b) Flytt(b.Id);
    }

    /// <summary>Slettetasten: siste brikke tilbake.</summary>
    public void TaTilbake()
    {
        if (Ord.Count > 0) Flytt(Ord[^1].Id);
    }

    /// <summary>«Legg ordet». Falsk når det ikke står i ordlista; da kan raden riste.</summary>
    public bool Legg()
    {
        if (Ferdig || Ord.Count < 2) return false;
        string ord = string.Concat(Ord.Select(b => b.Bokstav));
        if (!Ordlister.Ordbok.Contains(ord))
        {
            Beskjed = "Finner ikke «" + ord.ToUpperInvariant() + "» i ordlista";
            Lagre();
            return false;
        }
        int p = PoengFor(Ord);
        IkkeAngre();
        Tilstand = Fyll(Tilstand with { Poeng = Poeng + p, LagdeOrd = LagdeOrd.Append(ord).ToList(), Ord = Array.Empty<Bokstavbrikke>(), Runde = Runde + 1 });
        Beskjed = ord.ToUpperInvariant() + " ga " + p + " poeng";
        Lagre();
        return true;
    }

    public void Stokk()
    {
        Tilstand = Tilstand with { Hylle = Hylle.OrderBy(_ => Tilfeldig.Next()).ToList() };
        Lagre();
    }

    /// <summary>Sju nye brikker. Koster en runde og kan angres.</summary>
    public void ByttAlle()
    {
        if (Ferdig) return;
        Beskjed = "Nye brikker – det kostet en runde";
        Bytt(Fyll(Tilstand with
        {
            Pose = Stokket(Tilstand.Pose.Concat(Hylle.Concat(Ord).Select(b => b.Bokstav))), Hylle = Array.Empty<Bokstavbrikke>(), Ord = Array.Empty<Bokstavbrikke>(), Runde = Runde + 1,
        }), angres: true);
    }

    public void Nytt()
    {
        Beskjed = null;
        Bytt(Start(Beste), angres: false);
    }
}
