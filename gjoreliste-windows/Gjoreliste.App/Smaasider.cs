namespace Gjoremal;

/// <summary>«Ny oppgave». Kladden huskes til den er lagt til.</summary>
internal sealed class NySide : Side
{
    private readonly TextBox _felt;
    private readonly FrameworkElement _flate;
    private readonly Button _legg, _neste, _gjort;
    private readonly TextBlock _svar = Ui.T("", 13, Ui.Lys);

    public NySide(Skall s) : base(s)
    {
        _felt = Ui.Skrivefelt("Noe du må huske?", M.Valg.NyKladd);
        (_felt.FontSize, _felt.MinHeight, _felt.Padding, _felt.TextWrapping) = (20, 48, new Thickness(12, 9, 12, 9), TextWrapping.Wrap);
        _legg = Ui.Knapp("Legg til", () => Legg(0), "pluss", Stil.Hoved, "Enter", str: 14);
        _neste = Ui.Knapp("Neste", () => Legg(1), null, Stil.Ramme, "Legg til og skriv en til (Alt+Enter)", str: 14);
        _gjort = Ui.Knapp("Gjort med en gang", () => Legg(2), "hake", Stil.Ramme, "Legg til og kryss av (Ctrl+Enter)", str: 14);
        Button avbryt = Ui.Knapp("Avbryt", () => { M.Valg.NyKladd = _felt.Text = ""; S.Tilbake(); }, null, Stil.Ren, "Lukker uten å lagre", str: 14);
        _felt.TextChanged += (_, _) => { M.Valg.NyKladd = _felt.Text; Knapper_(); };
        _flate = Rull(Ui.Kolonne(14, Ui.Overskrift("Ny oppgave", 25), _felt, Ui.Flyt(_legg, _neste, _gjort, avbryt), _svar), 720);
        Knapper_();
    }

    public override string Navn => "Ny oppgave";
    public override FrameworkElement Innhold => _flate;
    public override void Vist()
    {
        M.KladdLagtTilbake -= Tilbake_;
        M.KladdLagtTilbake += Tilbake_;
        Bevegelse.Om(0.03, () => { _felt.Focus(FocusState.Programmatic); _felt.SelectionStart = _felt.Text.Length; });
    }
    public override void Lukket() => M.KladdLagtTilbake -= Tilbake_;
    /// <summary>Serveren tok ikke imot en oppgave som nettopp ble lagt til herfra: teksten står i feltet igjen.</summary>
    private void Tilbake_(string tekst)
    {
        _felt.Text = Motor.SlaaSammenKladd(_felt.Text, tekst);
        _felt.SelectionStart = _felt.Text.Length;
        _svar.Text = "";
    }
    private void Knapper_() => _legg.IsEnabled = _neste.IsEnabled = _gjort.IsEnabled = _felt.Text.Trim().Length > 0;

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (k != VirtualKey.Enter || !iFelt) return false;
        Legg(ctrl ? 2 : alt ? 1 : 0);
        return true;
    }

    private void Legg(int hva)
    {
        string t = _felt.Text.Trim();
        if (t.Length == 0) return;
        M.Valg.NyKladd = _felt.Text = "";
        if (hva == 2) M.NyGjort(t); else M.NyOppgave(t);
        if (hva != 1) { S.Tilbake(); return; }
        _svar.Text = "Lagt til: " + t;
        Bevegelse.Inn(_svar);
        _felt.Focus(FocusState.Programmatic);
    }
}

/// <summary>Sorteringsrunden: ett kort om gangen. Stryk, ikke nå eller behold.</summary>
internal sealed class SorteringSide : Side
{
    private readonly ScrollViewer _rull;
    private readonly StackPanel _flate = Ui.Kolonne(18);
    private readonly Stack<(Sorteringssteg Steg, Sortering Valg)> _gjort = new();
    private List<string> _runde = new();
    private int _nr;
    private int Stroket => _gjort.Count(g => g.Valg == Sortering.Stryk);
    private string _ajourFor = "";
    private bool _ferdig;

    public SorteringSide(Skall s) : base(s)
    {
        _rull = Rull(_flate, 640);
        Start();
    }

    public override string Navn => "Sortering";
    public override FrameworkElement Innhold => _rull;

    private void Start()
    {
        _runde = M.SorteringsListe().Take(Motor.Rundestorrelse).Select(t => t.Id).ToList();
        (_nr, _ferdig, _ajourFor) = (0, false, M.AjourTekst());
        _gjort.Clear();
        Tegn();
    }

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (iFelt || alt) return false;
        if (ctrl) { if (k != VirtualKey.Z || _gjort.Count == 0) return false; Angre(); return true; }
        if (_ferdig) return false;
        switch (k)
        {
            case VirtualKey.Left: Velg(Sortering.Stryk); return true;
            case VirtualKey.Down: Velg(Sortering.IkkeNaa); return true;
            case VirtualKey.Right: Velg(Sortering.Behold); return true;
        }
        return false;
    }

    private void Velg(Sortering v)
    {
        if (_nr >= _runde.Count) return;
        if (M.Sorter(_runde[_nr], v) is { } steg) { _gjort.Push((steg, v)); }
        _nr++;
        Tegn(v);
    }

    /// <summary>Er kortet gjort eller strøket på en annen enhet, går runden videre til det neste.</summary>
    public override void Oppdater()
    {
        if (!_ferdig && _nr < _runde.Count && M.Finn(_runde[_nr]) is not { Apen: true }) Tegn();
    }

    /// <summary>Ett kort tilbake. Falsk når ingen er sortert.</summary>
    public bool AngreSist()
    {
        if (_gjort.Count == 0) return false;
        Angre();
        return true;
    }

    private void Angre()
    {
        if (_gjort.Count == 0) return;
        Sorteringssteg s = _gjort.Pop().Steg;
        M.AngreSortering(s);
        _nr = Math.Max(0, _runde.IndexOf(s.Oppgave.Id));
        _ferdig = false;
        Tegn();
    }


    private void Tegn(Sortering? fra = null)
    {
        _flate.Children.Clear();
        Button angre = Ui.Knapp("Angre", Angre, "angre", Stil.Ren, "Ctrl+Z");
        angre.Visibility = _gjort.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        while (_nr < _runde.Count && M.Finn(_runde[_nr]) is not { Apen: true }) _nr++;
        if (_nr >= _runde.Count)
        {
            if (!_ferdig && _runde.Count > 0) { _ferdig = true; M.SorteringFerdig(_gjort.Count, Stroket); }
            string etter = M.AjourTekst();
            int igjen = M.SorteringsListe().Count;
            _flate.Children.Add(Ui.Overskrift(_runde.Count == 0 ? "Ingenting å sortere" : "Runden er ferdig", 28));
            if (_runde.Count > 0) _flate.Children.Add(Ui.T(_gjort.Count + " sortert · " + Stroket + " strøket", 16, Ui.Topptekst));
            if (_gjort.Count > 0 && M.Aktiv(Eksperiment.Ajour)) _flate.Children.Add(Ui.Flyt(Ui.Kapsel(_ajourFor), Ui.Ikon("pilhoyre", 14, Ui.Lys), Ui.Kapsel(etter, fylt: _ajourFor != etter)));
            _flate.Children.Add(Ui.Flyt(Ui.Knapp("Ferdig", S.Tilbake, "hake", Stil.Hoved, str: 14), igjen > 0 ? Ui.Knapp("Ta " + Math.Min(igjen, Motor.Rundestorrelse) + " til", Start, null, Stil.Ramme, str: 14) : null, angre));
            if (_gjort.Count > 0) Bevegelse.Inn(_flate, 14);
            return;
        }
        Oppgave t = M.Finn(_runde[_nr])!;
        _flate.Children.Add(Ui.Kolonner("*a", 10, Ui.T("Kort " + (_nr + 1) + " av " + _runde.Count, 13, Ui.Topptekst), angre));
        var stripe = new Stripe(6);
        stripe.Sett(_nr / (double)_runde.Count, _nr / (double)_runde.Count);
        _flate.Children.Add(stripe);
        StackPanel p = Ui.Kolonne(9, Ui.Overskrift(Tekst.UtenTody(t.Tittel).Tittel, 23));
        ((TextBlock)p.Children[0]).Foreground = Ui.Tekst;
        p.Children.Add(Ui.T(Motor.FraLinje(t) + (t.Frist != null ? " · frist " + Tekst.DagOgMaaned(t.Frist) : ""), 13, Ui.Graa));
        if (!string.IsNullOrWhiteSpace(t.Notat)) p.Children.Add(Oppgaverad.Notat(t.Notat!, 14));
        if (t.Kilder.FirstOrDefault()?.Sitat is string sitat) p.Children.Add(Ui.T("«" + sitat + "»", 13, Ui.Topptekst));
        var kort = new Border { Background = Ui.Uthevet, CornerRadius = new CornerRadius(12), Padding = new Thickness(22, 20, 22, 24), MinHeight = 170, Child = p };
        _flate.Children.Add(kort);
        if (fra != null) Bevegelse.Inn(kort, 12);
        Grid valg = Ui.Kolonner("***", 10, Stor("Stryk", "tilbake", Sortering.Stryk, "Venstre pil"), Stor("Ikke nå", "pilned", Sortering.IkkeNaa, "Pil ned"), Stor("Behold", "pilhoyre", Sortering.Behold, "Høyre pil"));
        _flate.Children.Add(valg);
    }

    private Button Stor(string tekst, string ikon, Sortering v, string tast)
    {
        Button b = Ui.Knapp(tekst, () => Velg(v), ikon, v == Sortering.Behold ? Stil.Hoved : Stil.Ramme, tast, str: 15);
        (b.HorizontalAlignment, b.MinHeight) = (HorizontalAlignment.Stretch, 44);
        return b;
    }
}
