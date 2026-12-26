namespace Almanakk.Core;

public enum Visning { Dag, Uke, Maaned, Liste }

/// <summary>Hvor i kalenderen Tor er. Skjermen tegner den, og knapper, hurtigtaster og tale endrer den.</summary>
public sealed class Navigasjon
{
    private readonly Innstillingslager _inn;
    private readonly Func<DateTimeOffset> _naa;
    private string? _valgt;
    private DateTimeOffset? _synlig;

    public Navigasjon(Innstillingslager inn, Func<DateTimeOffset>? klokke = null)
    {
        (_inn, _naa) = (inn, klokke ?? (() => DateTimeOffset.Now));
        Dato = Tid.DagStart(_naa());
    }

    public event Action? Endret;

    public Visning Visning
    {
        get => _inn.Verdi.Visning;
        set { if (value == Visning) return; _inn.Endre(i => i.Visning = value, synkes: false); SynligMaaned = null; Endret?.Invoke(); }
    }

    /// <summary>Dagen som er valgt.</summary>
    public DateTimeOffset Dato { get; private set; }
    /// <summary>Teller opp når Tor ber om å gå til en dag, så lista ruller dit også når dagen er den samme.</summary>
    public int Hopp { get; private set; }
    /// <summary>Måneden som fyller mest mens Tor ruller i måned og liste. Skjermen setter den.</summary>
    public DateTimeOffset? SynligMaaned { get => _synlig; set { if (_synlig == value) return; _synlig = value; Endret?.Invoke(); } }
    /// <summary>Hendelsen i panelet til høyre.</summary>
    public string? Valgt { get => _valgt; set { if (_valgt == value) return; _valgt = value; Endret?.Invoke(); } }

    public void VelgDag(DateTimeOffset dag) { Dato = Tid.DagStart(dag); _valgt = null; Endret?.Invoke(); }

    public void Velg(Hendelse h, DateTimeOffset? dag = null)
    {
        _valgt = h.Id;
        Dato = Tid.DagStart(dag ?? h.Start);
        if (!_inn.Verdi.VisPanel) _inn.Endre(i => i.VisPanel = true, synkes: false);
        Endret?.Invoke();
    }

    public void GaaTil(DateTimeOffset dag) { Dato = Tid.DagStart(dag); _synlig = null; Hopp++; Endret?.Invoke(); }
    public void IDag() => GaaTil(_naa());

    /// <summary>Pilene: én dag, uke eller måned. I måned og liste fra måneden Tor ser på.</summary>
    public void Bla(int retning) => GaaTil(Visning switch
    {
        Visning.Dag => Tid.LeggTilDager(Dato, retning),
        Visning.Uke => Tid.LeggTilDager(Dato, 7 * retning),
        Visning.Maaned => Tid.LeggTilMaaneder(_synlig is { } s && !Tid.SammeMaaned(s, Dato) ? s : Dato, retning),
        _ => Tid.LeggTilMaaneder(Tid.MaanedStart(_synlig ?? Dato), retning),
    });

    public string Tittel
    {
        get
        {
            if (Visning == Visning.Dag) return Norsk.StorForst(Norsk.Dato(Dato, "EEEE d. MMMM yyyy"));
            if (Visning != Visning.Uke) return Norsk.StorForst(Norsk.Dato(_synlig ?? Dato, "MMMM yyyy"));
            DateTimeOffset man = Tid.Mandag(Dato), son = Tid.LeggTilDager(man, 6);
            return $"Uke {Tid.Ukenummer(Dato)} · " + (Tid.SammeMaaned(man, son) ? Norsk.Dato(man, "MMMM yyyy") : Norsk.Dato(man, "MMM") + "–" + Norsk.Dato(son, "MMM yyyy"));
        }
    }
}
