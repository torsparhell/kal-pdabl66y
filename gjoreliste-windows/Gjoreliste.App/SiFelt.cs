namespace Gjoremal;

/// <summary>
/// «Si noe om denne»: feltet, ringen mens Claude jobber, og valgene han svarer med. Brukes både i lista og i den åpnede
/// oppgaven. Kladden huskes.
/// </summary>
internal sealed class SiFelt : UserControl
{
    private readonly Skall _s;
    private readonly string _id;
    private readonly StackPanel _flate = Ui.Kolonne(8);
    private readonly TextBox _felt;
    private readonly Grid _skriv;
    private string _sig = "";
    private bool _mer;

    public SiFelt(Skall s, string id)
    {
        (_s, _id) = (s, id);
        _felt = Ui.Skrivefelt("Si noe om denne", s.Motor.Valg.SiKladd(id));
        _felt.TextChanged += (_, _) =>
        {
            // Feltet tømmes når det sendes, men teksten ligger i kladden til Claude har svart
            if (_felt.Text.Length > 0 || s.Motor.Si(id)?.Jobber != true) s.Motor.Valg.SettSiKladd(id, _felt.Text);
        };
        _felt.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter) { e.Handled = true; Send(); } };
        _skriv = Ui.Kolonner("*a", 8, _felt, Ui.Knapp("Send", Send, "pilhoyre", Stil.Hoved, "Send til Claude (Enter)"));
        Content = _flate;
        Oppdater();
    }

    /// <summary>Det raden må tegnes på nytt for.</summary>
    public static string Sig(Motor m, string id) => m.Si(id) is { } b ? b.RundeId + b.Jobber + b.Feil + string.Join("|", b.Valg.Select(v => v.Nr + v.Tittel + v.Valgt)) : "" + m.SiFeil(id);

    public void Fokus() => _felt.Focus(FocusState.Programmatic);

    private void Send()
    {
        string tekst = _felt.Text.Trim();
        if (tekst.Length == 0) { Fokus(); return; }
        string? runde = _mer ? _s.Motor.Si(_id)?.RundeId : null;
        _mer = false;
        _felt.Text = "";
        Skall.Kjor("Si noe om denne", async () =>
        {
            if (!await _s.Motor.SiSendAsync(_id, tekst, runde) && _felt.Text.Length == 0) _felt.Text = _s.Motor.Valg.SiKladd(_id);
            Oppdater();
        });
    }

    public void Oppdater()
    {
        string sig = Sig(_s.Motor, _id) + _mer;
        if (sig == _sig && _flate.Children.Count > 0) return;
        _sig = sig;
        bool fokus = _felt.FocusState != FocusState.Unfocused;
        _flate.Children.Clear();
        SiBilde? b = _s.Motor.Si(_id);
        if (b == null || b.Feil != null)
        {
            if ((b?.Feil ?? _s.Motor.SiFeil(_id)) is string feil)
                _flate.Children.Add(Ui.Flyt(Ui.T(feil, 13, Ui.Oransje), b == null ? null : Ui.Knapp("Prøv igjen", () => Paa(b.Skrevet), "oppdater")));
            _flate.Children.Add(_skriv);
        }
        else if (b.Jobber)
        {
            // Laget på nytt mens det sendes: teksten vises i linja under, og skal ikke stå i feltet etterpå
            if (_felt.Text == b.Skrevet) _felt.Text = "";
            _flate.Children.Add(Ui.Kolonner("a*", 10, Ui.Spinner(20), Ui.Kolonne(1, Ui.T("Claude jobber med den – ta noe annet imens", 14, Ui.Topptekst), Ui.T("«" + b.Skrevet + "»", 12, Ui.Graa))));
        }
        else
        {
            bool gave = _s.NettoppKlar(_id);
            _flate.Children.Add(Ui.Rad(7, Ui.Ikon("gnist", 15, Ui.Lys), Ui.Overskrift("Claude foreslår", 15)));
            int n = 0;
            foreach (SiRad v in b.Valg)
            {
                UIElement rad = Valg(b.RundeId, v);
                _flate.Children.Add(rad);
                if (!gave) continue;
                rad.Opacity = 0;
                Bevegelse.Om(0.12 + 0.16 * n++, () => { rad.Opacity = 1; Bevegelse.Inn(rad, 14); });
            }
            if (b.Valg.Count == 0) _flate.Children.Add(Ui.T("Ingen flere valg her.", 13, Ui.Graa));
            _flate.Children.Add(Ui.Flyt(
                Ui.Knapp("Ferdig", () => _s.Motor.SiFerdig(b.RundeId), "hake", b.Valg.Any(v => v.Valgt) ? Stil.Hoved : Stil.Ramme),
                Ui.Knapp("Fortell mer", () => { _mer = !_mer; Oppdater(); if (_mer) Fokus(); }, "blyant")));
            if (_mer) _flate.Children.Add(_skriv);
        }
        if (fokus && _skriv.Parent != null) Bevegelse.Om(0.01, Fokus);
    }

    private void Paa(string tekst) => Skall.Kjor("Si noe om denne", async () => { await _s.Motor.SiSendAsync(_id, tekst); Oppdater(); });

    private UIElement Valg(string runde, SiRad v)
    {
        var knapp = new Button { HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(12, 8, 12, 9), CornerRadius = new CornerRadius(8) };
        Ui.Farg(knapp, v.Valgt ? Stil.Hoved : Stil.Topp);
        Brush f = v.Valgt ? Ui.Hvit : Ui.Lys;
        knapp.Content = Ui.Kolonner("a*a", 11, Ui.Ikon(Ui.Fra(Motor.Symbol(v.Type)), 16, f),
            Ui.Kolonne(1, Ui.T(v.Tittel, 14, v.Valgt ? Ui.Hvit : Ui.Tekst), v.Beskrivelse == null ? null : Ui.T(v.Beskrivelse, 12, v.Valgt ? Ui.Hvit : Ui.Graa)),
            v.Valgt ? Ui.Ikon("hake", 14, Ui.Hvit) : null);
        knapp.Navn(v.Tittel + (v.Valgt ? ", valgt. Trykk for å angre" : ""));
        knapp.Click += (_, _) => { if (v.Valgt) _s.Motor.SiAngreValg(runde, v.Nr); else _s.Motor.SiVelg(runde, v.Nr); };
        return Ui.Kolonner("*a", 4, knapp, Ui.Ikonknapp("lukk", "Ta bort forslaget «" + v.Tittel + "»", () => _s.Motor.SiSveip(runde, v.Nr), str: 11));
    }
}
