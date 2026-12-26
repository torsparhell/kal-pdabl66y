namespace Almanakk.Skjerm;

/// <summary>Dupliser: en stor måned der flere dager kan velges, med samme klokkeslett som før.</summary>
internal sealed class DupliserSide(Skall skall, Hendelse h) : Side(skall)
{
    private readonly Dupliser _d = new(skall.Motor.Lager, h);
    private readonly StackPanel _innhold = new() { Spacing = 12 };
    private readonly Grid _topp = new();

    public override string Navn => "Dupliser";
    public override bool ErSkjema => true;

    protected override FrameworkElement Bygg() { _d.Endret += Oppdater; return Ramme(_topp, Rull(_innhold, 720)); }
    public override void Lukket() => _d.Endret -= Oppdater;

    public override void Lagre()
    {
        if (!_d.KanLagre) { Skall.Si("Velg minst én dag først."); return; }
        if (!_d.MedDeltakere) { Lagre(false); return; }
        // Avkrysningen alene er ikke nok: stemmen kan også si «lagre»
        Skall.Velg("Deltakerne får en invitasjon på e-post. Ingenting er lagt inn ennå.", [("Legg til og send invitasjon", () => Lagre(true)), ("Legg til uten deltakerne", () => Lagre(false))]);
    }

    private void Lagre(bool send)
    {
        _d.MedDeltakere = send;
        var nye = _d.Lagre().ToList();
        Skall.Fjern(this);
        string tekst = nye.Count == 1 ? "Hendelsen er duplisert" : $"Lagt inn på {nye.Count} dager";
        // Har deltakerne fått invitasjon, må de få en avlysning: det gjøres med «Slett» i hendelsen
        if (send) Skall.Si(tekst + ", og invitasjonen sendes"); else Skall.SiMedAngre(tekst, () => nye.ForEach(M.Lager.AngreNy));
    }

    public override void Oppdater()
    {
        _ = Flate;
        var lagre = Ui.Knapp("\uE710", _d.Knapp, Lagre, Knappestil.Blaa, "Legg til på dagene som er valgt (Ctrl+S)");
        lagre.IsEnabled = _d.KanLagre;
        SettTopp(_topp, lagre);
        var c = _innhold.Children;
        c.Clear();
        c.Add(new TextBlock { Text = "Dupliser «" + _d.Hendelse.Tittel + "»", FontFamily = Ui.Serif, FontSize = 25, Foreground = Ui.P(Ui.Tekst), TextWrapping = TextWrapping.Wrap });
        c.Add(Ui.T(_d.Tidstekst, 14));
        c.Add(Ui.T(_d.Forklaring, 13, Ui.Dempet));
        c.Add(Ui.Delt(new TextBlock { Text = _d.Maanedsnavn, FontFamily = Ui.Serif, FontSize = 19, Foreground = Ui.P(Ui.Topptekst), VerticalAlignment = VerticalAlignment.Center },
            Ui.Rad(6, Ui.Knapp("\uE76B", "", () => _d.Bla(-1), hjelp: "Forrige måned"), Ui.Knapp("\uE76C", "", () => _d.Bla(1), hjelp: "Neste måned"))));
        c.Add(Tittelmeny.Minikalender(_d.Maaned, _d.ErValgt, M.Naa(), _d.Veksle, 58, d =>
        {
            int n = M.Lager.Hendelser(d).Count;
            var t = Ui.T(_d.ErOriginal(d) ? "original" : n == 0 ? "" : Norsk.Antall(n, "hendelse", "hendelser"), 10, Ui.Dempet, bryt: false);
            t.HorizontalAlignment = HorizontalAlignment.Center;
            return t;
        }));
        var l = M.Lager;
        c.Add(Ui.Felt("Kalender", Ui.Nedtrekk(l.Skrivbare.Select(k => (k.Navn + " · " + l.Epost(k), (string?)k.Id)).ToList(), _d.KalenderNokkel, v => { _d.KalenderNokkel = v; Skall.Tegn(); }, 320)));
        if (_d.HarDeltakere)
        {
            var hake = Ui.Hake(Dupliser.Deltakertekst, _d.MedDeltakere, v => { _d.MedDeltakere = v; Skall.Tegn(); });
            c.Add(hake);
            if (_d.MedDeltakere) c.Add(Ui.T("Du blir spurt en gang til før noe sendes.", 13, Ui.Oransje));
        }
    }
}
