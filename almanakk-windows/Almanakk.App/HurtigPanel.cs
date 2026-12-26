namespace Almanakk.Skjerm;

/// <summary>Hurtigfeltet: norsk fritekst med det tolkede under mens Tor skriver. Det samme i vinduet og i panelet fra systemkurven.</summary>
internal sealed partial class HurtigPanel : UserControl
{
    private readonly Skall _skall;
    private readonly Hurtigfelt _f;
    private readonly Action _lukk;
    private readonly TextBox _tekst = new() { PlaceholderText = "Hva skjer, og når?", FontSize = 16 };
    private readonly StackPanel _tolket = new() { Spacing = 4 };
    private readonly Flytpanel _kalendere = new() { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8 };
    private readonly Button _lagre;
    private readonly StackPanel _kvittering = new();
    private readonly bool _iKurven;

    public bool HarTekst => _tekst.Text.Trim() != "";

    public HurtigPanel(Skall skall, string tekst, Action lukk, bool iKurven = false, bool tale = false)
    {
        (_skall, _lukk, _iKurven) = (skall, lukk, iKurven);
        _f = skall.Motor.NyttHurtigfelt(tale, idag: iKurven);
        _f.Tekst = tekst;
        _tekst.Text = tekst;
        _tekst.Navn("Ny hendelse, skriv hva og når");
        _tekst.TextChanged += (_, _) => { if (HarTekst) _kvittering.Children.Clear(); _f.Tekst = _tekst.Text; };
        _tekst.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter) { e.Handled = true; _ = LagreAsync(); } else if (e.Key == VirtualKey.Escape) { e.Handled = true; _lukk(); } };
        _tekst.Loaded += (_, _) => { _tekst.Focus(FocusState.Programmatic); _tekst.SelectionStart = _tekst.Text.Length; };
        _lagre = Ui.Knapp("\uE710", "Legg til", LagreAsync, Knappestil.Blaa, "Legg til (Enter)");
        var knapper = Ui.Flyt(_lagre, Ui.Knapp(null, "Flere valg", FlereValg, hjelp: "Åpne i skjemaet, med deltakere og gjentakelse"), iKurven ? null : Ui.Knapp(null, "Avbryt", _lukk));
        Content = Ui.Stabel(12, iKurven ? null : new TextBlock { Text = "Ny hendelse", FontFamily = Ui.Serif, FontSize = 20, Foreground = Ui.P(Ui.Topptekst) }, _tekst, _kvittering, _tolket, _kalendere, knapper);
        _f.Endret += Oppdater;
        Oppdater();
    }

    public void Oppdater()
    {
        _tolket.Children.Clear();
        if (_f.Resultat is { } r)
        {
            _tolket.Children.Add(Ui.T(r.Tittel == "" ? "Skriv hva det gjelder også" : r.Tittel, 15, r.Tittel == "" ? Ui.Oransje : null, fet: true));
            _tolket.Children.Add(Ui.T(r.FantTid ? r.Naar : "Fant ingen tid i teksten. Blir hele dagen " + Norsk.Dato(r.Start, "EEEE d. MMMM") + ".", 13, r.FantTid ? Ui.Lenke : Ui.Oransje));
            if (r.Sted != "") _tolket.Children.Add(Ui.T(r.Sted, 13, Ui.Dempet));
        }
        else _tolket.Children.Add(Ui.T(Hurtigfelt.Eksempel, 13, Ui.Dempet));
        if (_f.Advarsel is { } a) _tolket.Children.Add(Ui.T(a, 13, Ui.Oransje));
        if (_f.Feil is { } feil) _tolket.Children.Add(Ui.T(feil, 13, Ui.Oransje));
        _kalendere.Children.Clear();
        var l = _skall.Motor.Lager;
        var maal = _f.Maal;
        var valg = l.Hurtigkalendere.ToList();
        if (maal != null && valg.All(k => k.Id != maal.Id)) valg.Add(maal);
        foreach (var k in valg) _kalendere.Children.Add(Ui.Valgknapp(null, l.Hurtignavn(k), k.Id == maal?.Id, () => _f.Velg(k.Id), hjelp: k.Navn));
        _lagre.IsEnabled = _f.KanLagre;
    }

    public async Task LagreAsync()
    {
        string tittel = _f.Resultat?.Tittel ?? "", naar = _f.Resultat?.Naar ?? "";
        if (await _f.LagreAsync() is not var (id, dag)) { if (!_f.KanLagre && tittel == "") _skall.Si("Skriv hva hendelsen heter først."); return; }
        _tekst.Text = "";
        if (_iKurven)
        {
            // Bobla er i hovedvinduet, som kan være skjult
            _kvittering.Children.Clear();
            _kvittering.Children.Add(Ui.Delt(Ui.T($"«{tittel}» er lagt inn: {naar}"), Ui.Knapp("\uE7A7", "Angre", () =>
            {
                _skall.Motor.Lager.AngreNy(id);
                _kvittering.Children.Clear();
                _kvittering.Children.Add(Ui.T($"«{tittel}» er tatt bort", 14));
            })));
            return;
        }
        _lukk();
        _skall.TilKalenderen();
        _skall.Motor.Navigasjon.GaaTil(dag);
        if (_skall.Motor.Lager.Hendelse(id) is { } h) _skall.Motor.Navigasjon.Velg(h);
        _skall.SiMedAngre($"«{tittel}» er lagt inn", () => _skall.Motor.Lager.AngreNy(id));
    }

    private void FlereValg()
    {
        var (u, k) = _f.FlereValg();
        _lukk();
        if (_iKurven) Appvert.HentFram();
        _skall.NyttSkjema(u, k);
    }
}
