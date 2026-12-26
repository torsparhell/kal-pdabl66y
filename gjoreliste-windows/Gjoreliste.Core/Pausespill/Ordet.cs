namespace Gjoreliste.Core.Pausespill;

public enum Bokstavfarge { Ukjent, Ikke, AnnetSted, Riktig }

public sealed record Ordspill(string Ord, IReadOnlyList<string> Gjetninger, string Dag, bool Dagens, int VunnetPaaRad, string Utkast);

/// <summary>Ordet: fem bokstaver, seks forsøk. Dagens ord er det samme på alle enhetene.</summary>
public sealed class Ordet : Spill<Ordspill>
{
    private static readonly Lazy<string[]> Rekkefolge = new(() =>
    {
        // Svarlista stokket med fast frø, helt likt Swift-koden, så alle får samme ord
        string[] l = Ordlister.Svar.ToArray();
        ulong s = unchecked(7919UL + 0x9E3779B97F4A7C15UL);
        for (int i = l.Length - 1; i > 0; i--)
        {
            int j = (int)(Neste(ref s) % (ulong)(i + 1));
            (l[i], l[j]) = (l[j], l[i]);
        }
        return l;
    });
    private readonly Tid _tid;

    public Ordet(Tid tid, Lokalt? lager = null, Random? tilfeldig = null) : base(lager, "ordet", tilfeldig)
    {
        _tid = tid;
        Tilstand = LesLagret(t => t.Ord.Length == 5 && t.Gjetninger.All(g => g.Length == 5) && t.Utkast != null && t.Dag != null) ?? Dagens(0);
        NyDag();
    }

    internal static ulong Neste(ref ulong s)
    {
        unchecked
        {
            s += 0x9E3779B97F4A7C15UL;
            ulong z = s;
            z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return z ^ (z >> 31);
        }
    }

    internal static string DagensOrd(DateOnly dag) => Rekkefolge.Value[Math.Max(0, dag.DayNumber - new DateOnly(2026, 1, 1).DayNumber) % Rekkefolge.Value.Length];

    private Ordspill Dagens(int paaRad) => new(DagensOrd(_tid.Dag(_tid.IDag)), Array.Empty<string>(), _tid.IDag, true, paaRad, "");

    public IReadOnlyList<string> Gjetninger => Tilstand.Gjetninger;
    /// <summary>Bokstavene i raden som skrives nå.</summary>
    public string Utkast => Tilstand.Utkast;
    /// <summary>«Dagens ord» eller «Fritt ord».</summary>
    public bool ErDagens => Tilstand.Dagens;
    public bool Vunnet => Gjetninger.Count > 0 && Gjetninger[^1] == Tilstand.Ord;
    public bool Ferdig => Vunnet || Gjetninger.Count >= 6;
    /// <summary>Svaret, når spillet er ferdig.</summary>
    public string? Svar => Ferdig ? Tilstand.Ord : null;
    public int VunnetPaaRad => Tilstand.VunnetPaaRad;
    public string? Beskjed { get; private set; }

    /// <summary>Kalles når spillet vises. Ny dag gir nytt dagens ord, men et fritt ord i gang får stå.</summary>
    public void NyDag()
    {
        if (Tilstand.Dag == _tid.IDag || !(Tilstand.Dagens || Ferdig)) return;
        Beskjed = null;
        Bytt(Dagens(VunnetPaaRad), angres: false);
    }

    /// <summary>Fargene til en rad som er gjettet.</summary>
    public IReadOnlyList<Bokstavfarge> Farger(int rad) => Vurder(Gjetninger[rad], Tilstand.Ord);

    /// <summary>Beste farge bokstaven har fått, til tastaturet.</summary>
    public Bokstavfarge Tastfarge(char bokstav)
    {
        var best = Bokstavfarge.Ukjent;
        foreach (string g in Gjetninger)
        {
            Bokstavfarge[] f = Vurder(g, Tilstand.Ord);
            for (int i = 0; i < 5; i++) if (g[i] == bokstav && f[i] > best) best = f[i];
        }
        return best;
    }

    internal static Bokstavfarge[] Vurder(string gjett, string svar)
    {
        var r = new Bokstavfarge[5];
        var igjen = new Dictionary<char, int>();
        for (int i = 0; i < 5; i++)
        {
            r[i] = gjett[i] == svar[i] ? Bokstavfarge.Riktig : Bokstavfarge.Ikke;
            if (r[i] != Bokstavfarge.Riktig) igjen[svar[i]] = igjen.GetValueOrDefault(svar[i]) + 1;
        }
        for (int i = 0; i < 5; i++)
        {
            if (r[i] == Bokstavfarge.Riktig || igjen.GetValueOrDefault(gjett[i]) == 0) continue;
            r[i] = Bokstavfarge.AnnetSted;
            igjen[gjett[i]]--;
        }
        return r;
    }

    public void Skriv(char bokstav)
    {
        char b = char.ToLowerInvariant(bokstav);
        if (Ferdig || Utkast.Length >= 5 || !(b is >= 'a' and <= 'z' or 'æ' or 'ø' or 'å')) return;
        Beskjed = null;
        Tilstand = Tilstand with { Utkast = Utkast + b };
        Lagre();
    }

    public void TaBort()
    {
        if (Ferdig || Utkast.Length == 0) return;
        Beskjed = null;
        Tilstand = Tilstand with { Utkast = Utkast[..^1] };
        Lagre();
    }

    /// <summary>Gjetter ordet i utkastet. Falsk når det ikke godtas; da kan raden riste.</summary>
    public bool Gjett()
    {
        if (Ferdig) return false;
        string ord = Utkast;
        Beskjed = ord.Length < 5 ? "For kort – ordet har fem bokstaver"
            : Ordlister.Gjett.Contains(ord) ? null : "Finner ikke «" + ord.ToUpperInvariant() + "» i ordlista";
        if (Beskjed == null)
        {
            Tilstand = Tilstand with { Gjetninger = Gjetninger.Append(ord).ToList(), Utkast = "" };
            if (Vunnet) Tilstand = Tilstand with { VunnetPaaRad = VunnetPaaRad + 1 };
            else if (Ferdig) Tilstand = Tilstand with { VunnetPaaRad = 0 };
        }
        Lagre();
        return Beskjed == null;
    }

    /// <summary>«Nytt ord» når spillet er ferdig.</summary>
    public void NyttOrd()
    {
        string ny;
        do ny = Ordlister.Svar[Tilfeldig.Next(Ordlister.Svar.Count)]; while (ny == Tilstand.Ord);
        Beskjed = null;
        Bytt(new Ordspill(ny, Array.Empty<string>(), _tid.IDag, false, VunnetPaaRad, ""), angres: false);
    }
}
