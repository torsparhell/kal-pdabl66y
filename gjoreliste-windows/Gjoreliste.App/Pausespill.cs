using Gjoreliste.Core.Pausespill;

namespace Gjoremal;

/// <summary>Menyen med de fem spillene.</summary>
internal sealed class PausespillSide : Side
{
    private readonly FrameworkElement _flate;

    public PausespillSide(Skall s) : base(s)
    {
        StackPanel p = Ui.Kolonne(10, Ui.Overskrift("Pausespill", 25).Med(0, 0, 0, 6),
            Spill("Ordet", "Gjett dagens ord på seks forsøk", "A", Ui.P(0x1D9E75), () => new OrdetSide(S)),
            Spill("Sudoku", "Fyll rutene med 1 til 9", "9", Ui.P(0x3F7FB5), () => new SudokuSide(S)),
            Spill("Bokstavbrikker", "Lag ord av sju brikker", "Æ", Ui.P(0xB98A3A), () => new BrikkeSide(S)),
            Spill("2048", "Skyv og slå sammen like tall", "2", Ui.P(0x8A63B8), () => new Side2048(S)),
            Spill("Minesveiper", "Finn alle rutene uten miner", "", Ui.P(0xB9683A), () => new MineSide(S)),
            Ui.T("Alt lagres med en gang, så du kan gå fra et spill og fortsette der du slapp.", 13, Ui.Graa).Med(0, 10),
            Ui.T("Ordlistene er laget fra wordfreq av Robyn Speer m.fl., CC BY-SA 4.0.", 12, Ui.Graa));
        _flate = Rull(p, 640);
    }

    public override string Navn => "Pausespill";
    public override FrameworkElement Innhold => _flate;

    private Button Spill(string navn, string tekst, string tegn, Brush farge, Func<Side> lag)
    {
        FrameworkElement i = tegn.Length > 0 ? Ui.T(tegn, 22, Ui.Hvit, fet: true) : Ui.Ikon("flagg", 20, Ui.Hvit);
        var merke = new Border { Width = 44, Height = 44, CornerRadius = new CornerRadius(9), Background = farge, Child = i.Plass(HorizontalAlignment.Center) };
        var b = new Button { HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(12, 10, 14, 10), CornerRadius = new CornerRadius(10) };
        Ui.Farg(b, Stil.Ramme);
        b.Content = Ui.Kolonner("a*a", 14, merke, Ui.Kolonne(1, Ui.T(navn, 16, fet: true), Ui.T(tekst, 13, Ui.Graa)), Ui.Ikon("hoyre", 12, Ui.Graa));
        b.Navn(navn + ". " + tekst);
        b.Click += (_, _) => S.Aapne(lag());
        return b;
    }
}

/// <summary>Felles for spillene: overskrift, et brett som følger vindusstørrelsen, og angre på «Nytt».</summary>
internal abstract class Spillside : Side
{
    private readonly ScrollViewer _rull;
    protected readonly StackPanel Flate = Ui.Kolonne(12);
    private readonly Border _angre = new() { HorizontalAlignment = HorizontalAlignment.Center };
    private Action? _glem;
    private Func<bool>? _kanAngre;
    private Action? _angreNytt, _glemNytt;
    private string _angretekst = "";

    protected Spillside(Skall s) : base(s)
    {
        Flate.HorizontalAlignment = HorizontalAlignment.Center;
        _rull = Rull(Ui.Kolonne(12, Flate, _angre), 760);
    }

    public override FrameworkElement Innhold => _rull;
    /// <summary>Plassen brettet kan bruke.</summary>
    protected double Plass(double maks, double andre) => Math.Clamp(Math.Min((S.ActualWidth > 0 ? S.ActualWidth : 900) - 60, (S.ActualHeight > 0 ? S.ActualHeight : 700) - andre), 260, maks);

    protected void Angrer(string tekst, Func<bool> kan, Action angre, Action glem) => (_angretekst, _kanAngre, _angreNytt, _glemNytt) = (tekst, kan, angre, glem);

    protected void VisAngre()
    {
        if (_kanAngre?.Invoke() != true) { _angre.Child = null; _glem?.Invoke(); _glem = null; return; }
        if (_angre.Child != null) return;
        _angre.Child = Ui.Knapp(_angretekst, () => _angreNytt!(), "angre", Stil.Lenke);
        _glem = Bevegelse.Om(6, () => { _glemNytt!(); VisAngre(); });
    }

    public override void Vist() => Tegn();
    public override void Oppdater() { }
    protected abstract void Tegn();
    protected static UIElement Boks(string navn, string verdi) => new Border
    {
        Background = Ui.Felt, CornerRadius = new CornerRadius(8), Padding = new Thickness(16, 5, 16, 7), MinWidth = 84,
        Child = Ui.Kolonne(0, Ui.T(navn, 11, Ui.Topptekst).Plass(HorizontalAlignment.Center), Ui.T(verdi, 18, Ui.Hvit, fet: true).Plass(HorizontalAlignment.Center)),
    };
    protected static TextBlock Midt(string t, double str, Brush f, bool fet = false) { TextBlock x = Ui.T(t, str, f, fet).Plass(HorizontalAlignment.Center); x.TextAlignment = TextAlignment.Center; return x; }

    protected static Button Rute(double str, Brush bak, UIElement? innhold, string navn, Action trykk, double hjorne = 4, Brush? ramme = null)
    {
        var b = new Button { Width = str, Height = str, MinWidth = 0, MinHeight = 0, Padding = new Thickness(0), CornerRadius = new CornerRadius(hjorne), Content = innhold };
        Ui.Farg(b, Stil.Ren, bak, egenRamme: ramme);
        b.Navn(navn);
        b.Click += (_, _) => trykk();
        return b;
    }
}

// ---- 2048 ----

internal sealed class Side2048 : Spillside
{
    private readonly Tall2048 _g;
    private readonly Dictionary<int, (FrameworkElement E, int Verdi)> _brikker = new();
    private readonly Canvas _brett = new();
    private readonly Border _ramme;
    private double _rute;
    private readonly StackPanel _topp = Ui.Kolonne(0);
    private readonly TextBlock _tekst = Midt("", 13, Ui.Graa);

    public Side2048(Skall s) : base(s)
    {
        _g = new Tall2048(M.Spillager);
        Angrer("Angre nytt spill", () => _g.KanAngreNytt, _g.AngreNytt, _g.GlemForrige);
        _g.Endret += Tegn;
        _ramme = new Border { Background = Ui.P(0x242427), CornerRadius = new CornerRadius(10), Child = _brett, ManipulationMode = ManipulationModes.TranslateX | ManipulationModes.TranslateY, HorizontalAlignment = HorizontalAlignment.Center };
        _ramme.Navn("Brettet");
        _ramme.ManipulationCompleted += (_, e) =>
        {
            var d = e.Cumulative.Translation;
            if (Math.Max(Math.Abs(d.X), Math.Abs(d.Y)) < 25) return;
            _g.Trekk(Math.Abs(d.X) > Math.Abs(d.Y) ? (d.X > 0 ? Retning.Hoyre : Retning.Venstre) : d.Y > 0 ? Retning.Ned : Retning.Opp);
        };
        Ui.Fyll(Flate, Ui.Overskrift("2048", 25), _topp, _ramme, _tekst);
    }

    public override string Navn => "2048";

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (ctrl && k == VirtualKey.Z) { _g.AngreTrekk(); return true; }
        if (ctrl || alt) return false;
        Retning? r = k switch { VirtualKey.Left => Retning.Venstre, VirtualKey.Right => Retning.Hoyre, VirtualKey.Up => Retning.Opp, VirtualKey.Down => Retning.Ned, _ => null };
        if (r is not Retning ret) return false;
        _g.Trekk(ret);
        return true;
    }

    protected override void Tegn()
    {
        double b = Plass(440, 300);
        double rute = (b - 8 * 5) / 4;
        if (rute != _rute)
        {
            _rute = rute;
            _brett.Children.Clear();
            _brikker.Clear();
            _brett.Width = _brett.Height = b;
            for (int i = 0; i < 16; i++) Sett(new Border { Width = rute, Height = rute, CornerRadius = new CornerRadius(7), Background = Ui.P(0x333337) }, i / 4, i % 4);
        }
        _topp.Children.Clear();
        Button angre = Ui.Knapp("Angre", _g.AngreTrekk, "angre", Stil.Ramme, "Ctrl+Z");
        angre.IsEnabled = _g.KanAngreTrekk;
        _topp.Children.Add(Ui.Flyt(Boks("Poeng", _g.Poeng.ToString()), Boks("Beste", _g.Beste.ToString()), angre, Ui.Knapp("Nytt", _g.Nytt, "pluss", Stil.Hoved)));
        foreach (int id in _brikker.Keys.Where(id => _g.Brikker.All(x => x.Id != id)).ToList()) { _brett.Children.Remove(_brikker[id].E); _brikker.Remove(id); }
        foreach (Tallbrikke t in _g.Brikker)
        {
            if (_brikker.TryGetValue(t.Id, out var k) && k.Verdi == t.Verdi) { Flytt(k.E, t); continue; }
            double x = -1, y = -1;
            if (k.E != null) { (x, y) = (Canvas.GetLeft(k.E), Canvas.GetTop(k.E)); _brett.Children.Remove(k.E); }
            double styrke = Math.Min(0.95, 0.22 + 0.07 * (Math.Log2(t.Verdi) - 1));
            var e = new Grid { Width = _rute, Height = _rute, CornerRadius = new CornerRadius(7), Background = new SolidColorBrush(ColorHelper.FromArgb(255, B(0x33, 0x5D), B(0x33, 0xCA), B(0x37, 0xA5))) };
            byte B(int fra, int til) => (byte)(fra + (til - fra) * styrke);
            e.Children.Add(Midt(t.Verdi.ToString(), _rute * (t.Verdi < 100 ? 0.4 : t.Verdi < 1000 ? 0.33 : 0.27), styrke > 0.6 ? Ui.P(0x06251E) : Ui.Hvit, fet: true));
            _brett.Children.Add(e);
            _brikker[t.Id] = (e, t.Verdi);
            if (x >= 0) { Canvas.SetLeft(e, x); Canvas.SetTop(e, y); Flytt(e, t); Bevegelse.Sprett(e); }
            else { Sett(e, t.Rad, t.Kolonne, false); if (Bevegelse.Paa) Bevegelse.Kjor(0, 1, 160, v => e.Opacity = v); }
        }
        _tekst.Text = _g.Ferdig ? "Ingen flere trekk. Trykk Angre eller Nytt." : _g.NaddMaal ? "2048! Du kan fortsette så lenge du vil" : "Bruk piltastene, eller dra over brettet";
        _tekst.Foreground = _g.Ferdig || _g.NaddMaal ? Ui.Lys : Ui.Graa;
        VisAngre();
    }

    private double P(int i) => 8 + i * (_rute + 8);
    private void Sett(FrameworkElement e, int rad, int kol, bool legg = true) { Canvas.SetLeft(e, P(kol)); Canvas.SetTop(e, P(rad)); if (legg) _brett.Children.Add(e); }
    private void Flytt(FrameworkElement e, Tallbrikke t)
    {
        double fx = Canvas.GetLeft(e), fy = Canvas.GetTop(e), tx = P(t.Kolonne), ty = P(t.Rad);
        if (fx == tx && fy == ty) return;
        Bevegelse.Kjor(0, 1, 110, k => { Canvas.SetLeft(e, fx + (tx - fx) * k); Canvas.SetTop(e, fy + (ty - fy) * k); });
    }
}

// ---- Minesveiper ----

internal sealed class MineSide : Spillside
{
    private readonly Minesveiper _g;
    private readonly StackPanel _topp = Ui.Kolonne(0), _brett = Ui.Kolonne(4);
    private readonly TextBlock _tekst = Midt("", 13, Ui.Graa);
    private bool _flagg;
    private int _valgt;

    public MineSide(Skall s) : base(s)
    {
        _g = new Minesveiper(M.Spillager);
        Angrer("Angre nytt brett", () => _g.KanAngreNytt, _g.AngreNytt, _g.GlemForrige);
        _g.Endret += Tegn;
        _brett.HorizontalAlignment = HorizontalAlignment.Center;
        Ui.Fyll(Flate, Ui.Overskrift("Minesveiper", 25), _topp, _brett, _tekst);
    }

    public override string Navn => "Minesveiper";

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (ctrl || alt) return false;
        int n = Minesveiper.N, r = _valgt / n, c = _valgt % n;
        switch (k)
        {
            case VirtualKey.Left: c = Math.Max(0, c - 1); break;
            case VirtualKey.Right: c = Math.Min(n - 1, c + 1); break;
            case VirtualKey.Up: r = Math.Max(0, r - 1); break;
            case VirtualKey.Down: r = Math.Min(n - 1, r + 1); break;
            case VirtualKey.F: _g.VeksleFlagg(_valgt); return true;
            default: return false;
        }
        _valgt = r * n + c;
        ((Control)((Panel)_brett.Children[r]).Children[c]).Focus(FocusState.Keyboard);
        return true;
    }

    private void Trykk(int i) { _valgt = i; if (_flagg) _g.VeksleFlagg(i); else _g.Apne(i); }

    protected override void Tegn()
    {
        bool fokus = _brett.Children.Count > 0 && FocusManager.GetFocusedElement(S.XamlRoot) is Button { Parent: StackPanel sp } && _brett.Children.Contains(sp);
        double rute = Math.Floor((Plass(450, 320) - 32) / 9);
        _topp.Children.Clear();
        _topp.Children.Add(Ui.Flyt(Boks("Miner igjen", _g.FlaggIgjen.ToString()), Boks("På rad", _g.VunnetIRad.ToString()),
            Ui.Velger(new[] { (false, "Åpne"), (true, "Flagg") }, _flagg, v => { _flagg = v; Tegn(); }, "Klikk"), Ui.Knapp("Nytt brett", _g.Nytt, "pluss", _g.Ferdig ? Stil.Hoved : Stil.Ramme)));
        _brett.Children.Clear();
        for (int r = 0; r < Minesveiper.N; r++)
        {
            StackPanel rad = Ui.Rad(4);
            for (int c = 0; c < Minesveiper.N; c++)
            {
                int i = r * Minesveiper.N + c, tall = _g.Tall(i);
                bool apen = _g.ErApnet(i), mine = _g.VisMine(i), flagg = _g.HarFlagg(i);
                UIElement? inni = mine ? Midt("●", rute * 0.45, _g.Vunnet ? Ui.Graa : Ui.Oransje) : flagg ? Ui.Ikon("flagg", rute * 0.42, _g.Vunnet ? Ui.Graa : Ui.Oransje)
                    : apen && tall > 0 ? Midt(tall.ToString(), rute * 0.48, tall switch { 1 => Ui.Lys, 2 => Ui.P(0x6FB3F2), 3 => Ui.P(0xC39BEA), _ => Ui.Oransje }, fet: true) : null;
                string hva = mine ? "mine" : flagg ? "flagg" : !apen ? "lukket" : tall == 0 ? "tom" : tall.ToString();
                Button b = Rute(rute, apen || mine ? Ui.P(0x2A2A2D) : Ui.P(0x1C4A3D), inni, "Rad " + (r + 1) + ", kolonne " + (c + 1) + ": " + hva, () => Trykk(i));
                b.RightTapped += (_, e) => { e.Handled = true; _valgt = i; _g.VeksleFlagg(i); };
                b.GotFocus += (_, _) => _valgt = i;
                rad.Children.Add(b);
            }
            _brett.Children.Add(rad);
        }
        _tekst.Text = _g.Vunnet ? "Alle rutene er funnet!" : _g.Tapt ? "Det var en mine. Prøv et nytt brett." : "Høyreklikk eller F setter flagg. Piltastene flytter, Enter åpner.";
        _tekst.Foreground = _g.Ferdig ? Ui.Lys : Ui.Graa;
        if (fokus) ((Control)((Panel)_brett.Children[_valgt / 9]).Children[_valgt % 9]).Focus(FocusState.Keyboard);
        VisAngre();
    }
}

// ---- Sudoku ----

internal sealed class SudokuSide : Spillside
{
    private readonly Sudoku _g;
    private readonly StackPanel _topp = Ui.Kolonne(0), _taster = Ui.Kolonne(8);
    private readonly Grid _brett = new() { HorizontalAlignment = HorizontalAlignment.Center };
    private readonly TextBlock _klokke = Ui.T("", 14, Ui.Topptekst), _tekst = Midt("", 15, Ui.Lys, fet: true);
    private DispatcherQueueTimer? _tid;
    private int _valgt = 40, _sekunder;

    public SudokuSide(Skall s) : base(s)
    {
        _g = new Sudoku(M.Spillager);
        Angrer("Angre nytt brett", () => _g.KanAngreNytt, _g.AngreNytt, _g.GlemForrige);
        _g.Endret += Tegn;
        Ui.Fyll(Flate, Ui.Overskrift("Sudoku", 25), _topp, _brett, _tekst, _taster);
        if (_g.Tomt && !_g.Lager) Nytt(0);
    }

    private void Nytt(int niva) => Skall.Kjor("Sudoku", () => _g.LagAsync(niva));

    public override string Navn => "Sudoku";

    public override void Vist()
    {
        base.Vist();
        if (_tid != null) return;
        _tid = S.DispatcherQueue.CreateTimer();
        _tid.Interval = TimeSpan.FromSeconds(1);
        // Klokka går bare mens brettet er framme
        _tid.Tick += (_, _) =>
        {
            if (_g.Tomt || _g.Ferdig || !ReferenceEquals(S.Oppe, this) || !Appvert.Vindu!.Visible) return;
            if (++_sekunder >= 15) { _sekunder = 0; _g.LeggTilTid(15); }
            VisTid();
        };
        _tid.Start();
    }

    public override void Lukket()
    {
        _tid?.Stop();
        if (_sekunder > 0 && !_g.Ferdig) _g.LeggTilTid(_sekunder);
        _sekunder = 0;
    }

    private void VisTid() { int t = _g.Tid + _sekunder; _klokke.Text = t / 60 + ":" + (t % 60).ToString("00"); }

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (ctrl || alt) return false;
        int r = _valgt / 9, c = _valgt % 9;
        switch (k)
        {
            case VirtualKey.Left: c = Math.Max(0, c - 1); break;
            case VirtualKey.Right: c = Math.Min(8, c + 1); break;
            case VirtualKey.Up: r = Math.Max(0, r - 1); break;
            case VirtualKey.Down: r = Math.Min(8, r + 1); break;
            case VirtualKey.N: _g.Notatmodus = !_g.Notatmodus; Tegn(); return true;
            case VirtualKey.Delete or VirtualKey.Back or VirtualKey.Number0 or VirtualKey.NumberPad0: _g.Sett(_valgt, 0); return true;
            case >= VirtualKey.Number1 and <= VirtualKey.Number9: _g.Sett(_valgt, k - VirtualKey.Number0); return true;
            case >= VirtualKey.NumberPad1 and <= VirtualKey.NumberPad9: _g.Sett(_valgt, k - VirtualKey.NumberPad0); return true;
            default: return false;
        }
        _valgt = r * 9 + c;
        Tegn();
        return true;
    }

    protected override void Tegn()
    {
        _topp.Children.Clear();
        VisTid();
        Button ny = Ui.Knapp("Nytt", null, "pluss", _g.Ferdig ? Stil.Hoved : Stil.Ramme, pil: true);
        ny.Flyout = Menyer.Sen(m => { m.Punkt("Lett", () => Nytt(0)); m.Punkt("Middels", () => Nytt(1)); });
        _topp.Children.Add(Ui.Flyt(Ui.Kapsel(_g.Niva == 0 ? "Lett" : "Middels"), Ui.Laan(_klokke), ny));
        _brett.Children.Clear();
        _taster.Children.Clear();
        if (_g.Lager || _g.Tomt)
        {
            _brett.Children.Add(Ui.Rad(10, Ui.Spinner(20), Ui.T("Lager et brett", 14, Ui.Graa)).Med(40, 60, 40, 60));
            return;
        }
        double rute = Math.Floor((Plass(500, 380) - 12) / 9);
        int valgtTall = _g.Tall(_valgt);
        StackPanel rader = Ui.Kolonne(0);
        for (int r = 0; r < 9; r++)
        {
            StackPanel rad = Ui.Rad(0);
            for (int c = 0; c < 9; c++)
            {
                int i = r * 9 + c, tall = _g.Tall(i);
                bool valgt = i == _valgt;
                Brush bak = valgt ? Ui.P(0x1D6E55) : tall != 0 && tall == valgtTall ? Ui.P(0x24473D) : Sudoku.Sammen(i, _valgt) ? Ui.P(0x262C2B) : Ui.P(0x1F1F21);
                UIElement? inni = tall != 0 ? Midt(tall.ToString(), rute * 0.5, _g.Kolliderer(i) ? Ui.Oransje : _g.ErFast(i) ? Ui.Hvit : Ui.Lys, fet: _g.ErFast(i)) : Notatene(i, rute);
                Button b = Rute(rute, bak, inni, "Rad " + (r + 1) + ", kolonne " + (c + 1) + ": " + (tall == 0 ? "tom" : tall + (_g.Kolliderer(i) ? ", kolliderer" : "")), () => { _valgt = i; Tegn(); }, 0, Ui.P(0x55555A));
                b.IsTabStop = valgt;
                b.BorderThickness = new Thickness(c == 0 ? 2 : c % 3 == 0 ? 2 : 0.6, r == 0 ? 2 : r % 3 == 0 ? 2 : 0.6, c == 8 ? 2 : 0, r == 8 ? 2 : 0);
                rad.Children.Add(b);
            }
            rader.Children.Add(rad);
        }
        _brett.Children.Add(rader);
        _tekst.Text = _g.Ferdig ? "Løst på " + _g.TidTekst : "";
        _tekst.Visibility = _g.Ferdig ? Visibility.Visible : Visibility.Collapsed;
        if (!_g.Ferdig)
        {
            StackPanel tall = Ui.Rad(5);
            for (int n = 1; n <= 9; n++)
            {
                int m = n;
                Button b = Rute(Math.Min(46, rute), Ui.P(0x2C2C30), Midt(n.ToString(), 18, _g.ErBrukt(n) ? Ui.Ramme : Ui.Hvit), "Sett inn " + n, () => _g.Sett(_valgt, m), 6);
                b.IsEnabled = !_g.ErBrukt(n);
                tall.Children.Add(b);
            }
            tall.HorizontalAlignment = HorizontalAlignment.Center;
            StackPanel under = Ui.Rad(8, Ui.Knapp("Notater", () => { _g.Notatmodus = !_g.Notatmodus; Tegn(); }, "blyant", _g.Notatmodus ? Stil.Hoved : Stil.Ramme, "Små tall i ruta (N)"), Ui.Knapp("Visk ut", () => _g.Sett(_valgt, 0), "visk", Stil.Ramme, "Delete"));
            under.HorizontalAlignment = HorizontalAlignment.Center;
            Ui.Fyll(_taster, tall, under);
        }
        VisAngre();
    }

    private UIElement? Notatene(int i, double rute)
    {
        IReadOnlyList<int> n = _g.Notater(i);
        if (n.Count == 0) return null;
        StackPanel p = Ui.Kolonne(0);
        for (int r = 0; r < 3; r++) p.Children.Add(Midt(string.Join(" ", Enumerable.Range(r * 3 + 1, 3).Select(t => n.Contains(t) ? t.ToString() : "\u2007")), rute * 0.2, Ui.Topptekst));
        return p;
    }
}

// ---- Bokstavbrikker ----

internal sealed class BrikkeSide : Spillside
{
    private readonly Bokstavbrikker _g;

    public BrikkeSide(Skall s) : base(s)
    {
        _g = new Bokstavbrikker(M.Spillager);
        Angrer("Angre bytte", () => _g.KanAngreNytt, _g.AngreNytt, _g.GlemForrige);
        _g.Endret += Tegn;
        Flate.MinWidth = 420;
    }

    public override string Navn => "Bokstavbrikker";

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (ctrl || alt || _g.Ferdig) return false;
        if (k == VirtualKey.Enter) { _g.Legg(); return true; }
        if (k == VirtualKey.Back) { _g.TaTilbake(); return true; }
        if (Bokstav(k) is not char c) return false;
        _g.Skriv(c.ToString());
        return true;
    }

    /// <summary>Bokstaven på en norsk tast.</summary>
    public static char? Bokstav(VirtualKey k) => k switch
    {
        >= VirtualKey.A and <= VirtualKey.Z => (char)('a' + (k - VirtualKey.A)),
        (VirtualKey)192 => 'ø', (VirtualKey)222 => 'æ', (VirtualKey)221 => 'å', _ => null,
    };

    protected override void Tegn()
    {
        Flate.Children.Clear();
        double str = Math.Min(58, (Plass(500, 200) - 50) / 7);
        Ui.Fyll(Flate, Ui.Overskrift("Bokstavbrikker", 25),
            Ui.Flyt(Boks("Poeng", _g.Poeng.ToString()), Boks("Beste", _g.Beste.ToString()), _g.Ferdig ? null : Ui.T("Runde " + Math.Min(_g.Runde, Bokstavbrikker.Runder) + " av " + Bokstavbrikker.Runder, 14, Ui.Topptekst)));
        if (_g.Ferdig)
        {
            Flate.Children.Add(Ui.Overskrift(_g.NyRekord ? "Ny rekord: " + _g.Poeng + " poeng" : _g.Poeng + " poeng", 24).Med(0, 16));
            Flate.Children.Add(Ui.Knapp("Nytt spill", _g.Nytt, "pluss", Stil.Hoved, str: 14).Plass(HorizontalAlignment.Left));
        }
        else
        {
            StackPanel ord = Ui.Rad(6);
            ord.MinHeight = str;
            foreach (Bokstavbrikke b in _g.Ord) ord.Children.Add(Brikke(b, str, "Ta tilbake "));
            Flate.Children.Add(new Border { Background = Ui.P(0x222225), CornerRadius = new CornerRadius(10), Padding = new Thickness(10), MinWidth = 7 * str + 56, Child = _g.Ord.Count == 0 ? Midt("Trykk på brikkene for å lage et ord", 14, Ui.Graa) : ord, MinHeight = str + 20 });
            TextBlock svar = Midt(_g.Beskjed ?? " ", 14, Ui.Lys, fet: true);
            AutomationProperties.SetLiveSetting(svar, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
            Flate.Children.Add(svar);
            StackPanel hylle = Ui.Rad(6);
            foreach (Bokstavbrikke b in _g.Hylle) hylle.Children.Add(Brikke(b, str, "Bruk "));
            hylle.MinHeight = str;
            Flate.Children.Add(hylle.Med(10));
            Button legg = Ui.Knapp("Legg ordet", () => _g.Legg(), "hake", Stil.Hoved, "Enter", str: 14);
            legg.IsEnabled = _g.Ord.Count > 1;
            Flate.Children.Add(Ui.Flyt(legg, Ui.Knapp("Stokk", _g.Stokk, "bland", str: 14), Ui.Knapp("Bytt alle", _g.ByttAlle, "oppdater", Stil.Ramme, "Nye sju brikker – koster en runde", str: 14)).Med(10, 8));
        }
        if (_g.LagdeOrd.Count > 0) Flate.Children.Add(Ui.Flyt(_g.LagdeOrd.Select(o => (UIElement)Ui.Kapsel(o)).ToArray()).Med(10, 10));
        VisAngre();
    }

    private Button Brikke(Bokstavbrikke b, double str, string hva)
    {
        Brush tekst = Ui.P(0x40331F);
        var g = new Grid { Width = str, Height = str };
        g.Children.Add(Midt(b.Bokstav.ToUpperInvariant(), str * 0.46, tekst, fet: true));
        g.Children.Add(Ui.T(b.Verdi.ToString(), str * 0.2, tekst).Plass(HorizontalAlignment.Right, VerticalAlignment.Bottom).Med(0, 0, 5, 2));
        Button k = Rute(str, Ui.P(0xF5E3B8), g, hva + b.Bokstav.ToUpperInvariant() + ", " + b.Verdi + " poeng", () => _g.Flytt(b.Id), 7, Ui.P(0xCCAD73));
        k.BorderThickness = new Thickness(1.5);
        return k;
    }
}

// ---- Ordet ----

internal sealed class OrdetSide : Spillside
{
    private readonly Ordet _g;
    private int _snudd = -1;

    public OrdetSide(Skall s) : base(s)
    {
        _g = new Ordet(M.Tid, M.Spillager);
        Angrer("Angre nytt ord", () => _g.KanAngreNytt, _g.AngreNytt, _g.GlemForrige);
        _g.Endret += Tegn;
        _snudd = _g.Gjetninger.Count;
    }

    public override string Navn => "Ordet";
    public override void Vist() { _g.NyDag(); base.Vist(); }

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (ctrl || alt || _g.Ferdig) return false;
        if (k == VirtualKey.Enter) { _g.Gjett(); return true; }
        if (k == VirtualKey.Back) { _g.TaBort(); return true; }
        if (BrikkeSide.Bokstav(k) is not char c) return false;
        _g.Skriv(c);
        return true;
    }

    private static Brush Farge(Bokstavfarge f) => f switch { Bokstavfarge.Riktig => Ui.Aksent, Bokstavfarge.AnnetSted => Ui.P(0xB8912E), Bokstavfarge.Ikke => Ui.P(0x3A3A3E), _ => Ui.P(0x242427) };

    protected override void Tegn()
    {
        Flate.Children.Clear();
        double str = Math.Clamp((Plass(560, 400) - 25) / 6, 34, 52);
        Button nytt = Ui.Knapp("Nytt ord", _g.NyttOrd, "pluss", _g.Ferdig ? Stil.Hoved : Stil.Ramme);
        Ui.Fyll(Flate, Ui.Overskrift("Ordet", 25), Ui.Flyt(Ui.Kapsel(_g.ErDagens ? "Dagens ord" : "Fritt ord"), _g.VunnetPaaRad > 0 ? Ui.T(_g.VunnetPaaRad + " på rad", 13, Ui.Topptekst) : null, nytt));
        int n = _g.Gjetninger.Count;
        string linje = _g.Vunnet ? (n == 1 ? "Første forsøk!" : "Riktig på " + n + " forsøk") : _g.Ferdig ? "Ordet var " + _g.Svar!.ToUpperInvariant() : _g.Beskjed ?? " ";
        TextBlock beskjed = Midt(linje, 15, _g.Vunnet ? Ui.Lys : Ui.Tekst, fet: true);
        AutomationProperties.SetLiveSetting(beskjed, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        Flate.Children.Add(beskjed);
        StackPanel brett = Ui.Kolonne(5);
        brett.HorizontalAlignment = HorizontalAlignment.Center;
        for (int r = 0; r < 6; r++)
        {
            StackPanel rad = Ui.Rad(5);
            string ord = r < n ? _g.Gjetninger[r] : r == n && !_g.Ferdig ? _g.Utkast : "";
            IReadOnlyList<Bokstavfarge>? f = r < n ? _g.Farger(r) : null;
            for (int c = 0; c < 5; c++)
            {
                var felt = new Border
                {
                    Width = str, Height = str, CornerRadius = new CornerRadius(5), Background = f == null ? Ui.Klar : Farge(f[c]), BorderThickness = new Thickness(f == null ? 1.5 : 0),
                    BorderBrush = c < ord.Length ? Ui.Graa : Ui.Ramme, Child = Midt(c < ord.Length ? ord[c].ToString().ToUpperInvariant() : "", str * 0.5, Ui.Hvit, fet: true),
                };
                rad.Children.Add(felt);
                if (f != null && r >= _snudd) { felt.Opacity = Bevegelse.Paa ? 0 : 1; Bevegelse.Om(0.12 * c, () => { felt.Opacity = 1; Bevegelse.Sprett(felt); }); }
            }
            rad.Navn(ord.Length == 0 ? "Forsøk " + (r + 1) + ", tomt" : "Forsøk " + (r + 1) + ": " + ord + (f == null ? "" : ". " + string.Join(", ", f.Select((x, i) => ord[i] + " " + (x switch { Bokstavfarge.Riktig => "riktig", Bokstavfarge.AnnetSted => "annet sted", _ => "ikke med" })))));
            brett.Children.Add(rad);
        }
        _snudd = n;
        Flate.Children.Add(brett);
        double t = Math.Min(44, (Plass(560, 0) - 50) / 11);
        StackPanel taster = Ui.Kolonne(5).Med(0, 8);
        foreach (string linja in new[] { "qwertyuiopå", "asdfghjkløæ", ">zxcvbnm<" })
        {
            StackPanel rad = Ui.Rad(5);
            rad.HorizontalAlignment = HorizontalAlignment.Center;
            foreach (char c in linja)
            {
                if (c == '>') rad.Children.Add(Bred(Ui.Knapp("", () => _g.Gjett(), "enter", Stil.Hoved, "Gjett (Enter)"), t));
                else if (c == '<') rad.Children.Add(Bred(Ui.Knapp("", _g.TaBort, "tilbaketast", Stil.Ramme, "Ta bort (Tilbake)"), t));
                else rad.Children.Add(Rute(t, _g.Tastfarge(c) == Bokstavfarge.Ukjent ? Ui.P(0x4A4A4F) : Farge(_g.Tastfarge(c)), Midt(c.ToString().ToUpperInvariant(), 15, _g.Tastfarge(c) == Bokstavfarge.Ikke ? Ui.Graa : Ui.Hvit), c.ToString().ToUpperInvariant(), () => _g.Skriv(c), 5));
            }
            taster.Children.Add(rad);
        }
        if (!_g.Ferdig) Flate.Children.Add(taster);
        VisAngre();
    }

    private static Button Bred(Button b, double t) { (b.Width, b.Height) = (t * 1.5, t); return b; }
}
