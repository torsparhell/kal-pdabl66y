namespace Almanakk.Core;

/// <summary>«Dupliser»: velg én eller flere dager i kalenderen.</summary>
public sealed class Dupliser
{
    private readonly Kalenderlager _lager;
    private readonly HashSet<DateTimeOffset> _valgte = [];

    public Dupliser(Kalenderlager lager, Hendelse h)
    {
        (_lager, Hendelse, Maaned) = (lager, h, Tid.MaanedStart(h.Start));
        KalenderNokkel = lager.Kalender(h.KalenderNokkel) is { KanSkrive: true } k ? k.Id : lager.Standard?.Id;
    }

    public event Action? Endret;
    public Hendelse Hendelse { get; }
    public DateTimeOffset Maaned { get; private set; }
    public string? KalenderNokkel { get; set; }
    /// <summary>Av som standard: ingen får invitasjon uten at Tor velger det.</summary>
    public bool MedDeltakere { get; set; }
    public bool HarDeltakere => Hendelse.HarGjester;
    public const string Deltakertekst = "Ta med deltakerne (de får invitasjon)";

    public void Bla(int n) { Maaned = Tid.LeggTilMaaneder(Maaned, n); Endret?.Invoke(); }
    public string Maanedsnavn => Norsk.StorForst(Norsk.Dato(Maaned, "MMMM yyyy"));

    /// <summary>Hele uker, mandag til søndag.</summary>
    public IReadOnlyList<DateTimeOffset> Dager
    {
        get
        {
            var (ut, neste) = (new List<DateTimeOffset>(), Tid.LeggTilMaaneder(Maaned, 1));
            for (var d = Tid.Mandag(Maaned); d < neste || ut.Count % 7 != 0; d = Tid.LeggTilDager(d, 1)) ut.Add(d);
            return ut;
        }
    }

    public bool ErValgt(DateTimeOffset dag) => _valgte.Contains(Tid.DagStart(dag));
    public bool ErOriginal(DateTimeOffset dag) => Tid.SammeDag(dag, Hendelse.Start);
    public void Veksle(DateTimeOffset dag) { var d = Tid.DagStart(dag); if (!_valgte.Remove(d)) _valgte.Add(d); Endret?.Invoke(); }

    public bool KanLagre => _valgte.Count > 0 && _lager.Kalender(KalenderNokkel) != null;
    public string Knapp => _valgte.Count > 1 ? "Legg til " + _valgte.Count : "Legg til";
    public string Tidstekst => (Hendelse.HeleDagen ? "Hele dagen" : $"{Norsk.Klokke(Hendelse.Start)}–{Norsk.Klokke(Hendelse.Slutt)}") + " (som før)";

    public string Forklaring
    {
        get
        {
            if (_valgte.Count == 0) return "Velg én eller flere dager. Tittel, sted, notater og vedlegg kopieres.";
            var dager = _valgte.Order().Select(d => Norsk.Dato(d, "EEEE d. MMMM")).ToList();
            string rest = dager.Count > 4 ? $" og {dager.Count - 4} til" : "";
            return $"Lager en kopi {string.Join(", ", dager.Take(4))}{rest}. Tittel, sted, notater og vedlegg kopieres.";
        }
    }

    public IReadOnlyList<string> Lagre()
    {
        if (_lager.Kalender(KalenderNokkel) is not { } k) return [];
        return _valgte.Order().Select(d => _lager.LagreIBakgrunnen(Kopi(Hendelse, d, MedDeltakere), k, Omfang.Alle, send: MedDeltakere && Hendelse.HarGjester)).ToList();
    }

    internal static Utkast Kopi(Hendelse h, DateTimeOffset dag, bool medDeltakere)
    {
        var u = Utkast.Rediger(h);
        int dager = Tid.DagerMellom(h.Start, dag);
        return u with
        {
            Id = Guid.NewGuid(), Eksisterende = null, KopiAv = h.Id, Gjentakelse = null, GjentakelseHentet = false,
            Start = Tid.LeggTilDager(u.Start, dager), Slutt = Tid.LeggTilDager(u.Slutt, dager),
            Deltakere = medDeltakere ? h.Deltakere.Select(d => d with { Status = d.Meg ? d.Status : null, Arrangor = false }).TilListe() : Liste<Deltaker>.Tom,
        };
    }
}
