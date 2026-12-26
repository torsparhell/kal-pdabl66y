namespace Gjoreliste.Core.Pausespill;

/// <summary>En brikke. Id-en er den samme når den flytter seg, så skjermen kan la den gli.</summary>
public sealed record Tallbrikke(int Id, int Verdi, int Rad, int Kolonne);

public enum Retning { Opp, Ned, Venstre, Hoyre }

public sealed record Tallspill(IReadOnlyList<Tallbrikke> Brikker, int Poeng, int Beste, int Neste, IReadOnlyList<Tallbrikke>? Forrige, int ForrigePoeng, bool NaddMaal);

/// <summary>2048: skyv brikkene og slå sammen like tall. Ett trekk kan angres.</summary>
public sealed class Tall2048 : Spill<Tallspill>
{
    public Tall2048(Lokalt? lager = null, Random? tilfeldig = null) : base(lager, "2048", tilfeldig) =>
        Tilstand = LesLagret(t => t.Brikker.Count is > 0 and <= 16 && t.Brikker.All(b => b.Rad is >= 0 and < 4 && b.Kolonne is >= 0 and < 4)) ?? Start(0);

    internal Tall2048(Tallspill start, Random? tilfeldig = null) : base(null, "2048", tilfeldig) => Tilstand = start;

    public IReadOnlyList<Tallbrikke> Brikker => Tilstand.Brikker;
    public int Poeng => Tilstand.Poeng;
    public int Beste => Tilstand.Beste;
    /// <summary>«2048! Du kan fortsette så lenge du vil».</summary>
    public bool NaddMaal => Tilstand.NaddMaal;
    public bool KanAngreTrekk => Tilstand.Forrige != null;

    /// <summary>«Ingen flere trekk. Trykk Angre eller Nytt.»</summary>
    public bool Ferdig => Brikker.Count == 16 && !Brikker.Any(b => Brikker.Any(a => a.Verdi == b.Verdi && Math.Abs(a.Rad - b.Rad) + Math.Abs(a.Kolonne - b.Kolonne) == 1));

    private Tallspill Start(int beste) => MedNy(MedNy(new Tallspill(Array.Empty<Tallbrikke>(), 0, beste, 0, null, 0, false)));

    private Tallspill MedNy(Tallspill t)
    {
        List<int> ledige = Enumerable.Range(0, 16).Where(i => !t.Brikker.Any(b => b.Rad == i / 4 && b.Kolonne == i % 4)).ToList();
        if (ledige.Count == 0) return t;
        int p = ledige[Tilfeldig.Next(ledige.Count)];
        return t with { Brikker = t.Brikker.Append(new Tallbrikke(t.Neste, Tilfeldig.Next(10) == 0 ? 4 : 2, p / 4, p % 4)).ToList(), Neste = t.Neste + 1 };
    }

    /// <summary>Gjør et trekk. Falsk når ingenting flyttet seg.</summary>
    public bool Trekk(Retning d)
    {
        bool vannrett = d is Retning.Venstre or Retning.Hoyre, bakfra = d is Retning.Hoyre or Retning.Ned;
        var nye = new List<Tallbrikke>();
        int poeng = Poeng;
        for (int linje = 0; linje < 4; linje++)
        {
            List<Tallbrikke> l = Brikker.Where(b => (vannrett ? b.Rad : b.Kolonne) == linje).OrderBy(b => (vannrett ? b.Kolonne : b.Rad) * (bakfra ? -1 : 1)).ToList();
            for (int i = 0, pos = 0; i < l.Count; i++, pos++)
            {
                Tallbrikke b = l[i];
                if (i + 1 < l.Count && l[i + 1].Verdi == b.Verdi)
                {
                    b = b with { Verdi = b.Verdi * 2 };
                    poeng += b.Verdi;
                    i++;
                }
                int sted = bakfra ? 3 - pos : pos;
                nye.Add(vannrett ? b with { Rad = linje, Kolonne = sted } : b with { Rad = sted, Kolonne = linje });
            }
        }
        if (nye.Count == Brikker.Count && nye.All(Brikker.Contains)) return false;
        IkkeAngre();
        Tallspill t = MedNy(Tilstand with { Forrige = Brikker, ForrigePoeng = Poeng, Brikker = nye, Poeng = poeng, Beste = Math.Max(Beste, poeng) });
        Tilstand = t with { NaddMaal = t.NaddMaal || t.Brikker.Any(b => b.Verdi >= 2048) };
        Lagre();
        return true;
    }

    public void AngreTrekk()
    {
        if (Tilstand.Forrige is not { } f) return;
        Tilstand = Tilstand with { Brikker = f, Poeng = Tilstand.ForrigePoeng, Forrige = null, NaddMaal = f.Any(b => b.Verdi >= 2048) };
        Lagre();
    }

    public void Nytt() => Bytt(Start(Beste), angres: Brikker.Count > 2 && !Ferdig, behold: true);
}
