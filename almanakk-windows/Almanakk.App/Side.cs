namespace Almanakk.Skjerm;

/// <summary>Noe som fyller vinduet. Den siste som ble åpnet vises, og tilbake går til den forrige slik den sto.</summary>
internal abstract class Side(Skall skall)
{
    protected Skall Skall { get; } = skall;
    protected Motor M => Skall.Motor;

    /// <summary>Teksten på tilbakeknappen til siden som åpnes over denne.</summary>
    public abstract string Navn { get; }
    /// <summary>Lages når siden vises første gang.</summary>
    public FrameworkElement Flate => _flate ??= Bygg();
    private FrameworkElement? _flate;
    public Stemmeknapp? Mikrofon { get; protected set; }

    protected abstract FrameworkElement Bygg();
    /// <summary>Hendelsen stemmestyringen og hurtigtastene gjelder.</summary>
    public virtual Hendelse? Valgt => null;
    /// <summary>Et skjema er åpent: hurtigtastene for kalenderen gjelder ikke.</summary>
    public virtual bool ErSkjema => false;
    /// <summary>Noe i motoren er endret.</summary>
    public virtual void Oppdater() { }
    public virtual void Vist() { }
    public virtual void Lukket() { }
    /// <summary>Esc og tilbakeknappen. Sant når siden tok seg av det selv.</summary>
    public virtual bool Tilbake() => false;
    public virtual bool Tast(VirtualKey tast, bool ctrl, bool skift) => false;
    public virtual void Lagre() => Skall.Si("Det er ikke noe å lagre her.");

    /// <summary>Toppen på en åpnet side: tilbake og handlingene til venstre, mikrofonen til høyre.</summary>
    protected Border Topp(params UIElement?[] knapper)
    {
        Mikrofon = Skall.NyMikrofon();
        var venstre = _venstre = Ui.Flyt([Ui.Knapp("\uE72B", Skall.NavnBak(this), () => Skall.Tilbake(), Knappestil.Topp, "Tilbake (Esc)", "Tilbake til " + Skall.NavnBak(this)), .. knapper]);
        return new() { Background = Ui.P(Ui.Topp), Padding = new(28, 6, 24, 12), Child = Ui.Delt(venstre, Ui.Rad(10, Skall.Provemerke(), Mikrofon)) };
    }

    private Flytpanel? _venstre;
    /// <summary>
    /// Toppen på en side som tegnes på nytt når noe endres. Bare knappene til venstre byttes: mikrofonknappen må stå, ellers ble den
    /// borte mens Tor snakket.
    /// </summary>
    protected void SettTopp(Grid topp, params UIElement?[] knapper)
    {
        if (_venstre == null) { topp.Children.Add(Topp(knapper)); return; }
        while (_venstre.Children.Count > 1) _venstre.Children.RemoveAt(1);
        foreach (var k in knapper) if (k != null) _venstre.Children.Add(k);
    }

    /// <summary>Topp og rullbart innhold.</summary>
    protected static Grid Ramme(UIElement topp, FrameworkElement innhold)
    {
        var g = new Grid { Background = Ui.P(Ui.Bunn) };
        g.RowDefinitions.Add(new() { Height = GridLength.Auto });
        g.RowDefinitions.Add(new() { Height = new(1, GridUnitType.Star) });
        g.Children.Add(topp);
        Grid.SetRow(innhold, 1);
        g.Children.Add(innhold);
        return g;
    }

    protected static ScrollViewer Rull(FrameworkElement innhold, double maks = 860)
    {
        innhold.MaxWidth = maks;
        innhold.HorizontalAlignment = HorizontalAlignment.Left;
        innhold.Margin = new(28, 18, 28, 90);
        // Uten denne blir en kort side smalere enn plassen
        var s = new ScrollViewer { Content = innhold, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, HorizontalScrollMode = ScrollMode.Disabled };
        s.SizeChanged += (_, e) => innhold.Width = Math.Max(200, Math.Min(maks, e.NewSize.Width - 56));
        return s;
    }
}
