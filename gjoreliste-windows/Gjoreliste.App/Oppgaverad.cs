using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Shapes;

namespace Gjoremal;

/// <summary>En oppgave i lista. Er den et kort («Klar til å trykke»), har den grønn bunn, forslagsknapper og kan foldes ut.</summary>
internal sealed class Oppgaverad : UserControl
{
    private readonly Skall _s;
    private readonly bool _kort;
    private readonly Border _bunn;

    public string Id { get; }

    /// <summary>Alt raden viser. Er dette likt, tegnes den ikke på nytt.</summary>
    public static string Sig(Skall s, Oppgave t, bool kort, bool stor)
    {
        Motor m = s.Motor;
        return string.Join('\u001f', t.Tekst, kort, stor, m.Poeng(t), m.PrioritetTil(t), s.ErHaket(t.Id), m.ErApnet(t.Id), SiFelt.Sig(m, t.Id), m.LagtBortTekst(t), m.IkkeFor(t), m.IDag,
            m.Valg.Ukevisning, m.KanKlar(t), t.KjedeId == null ? "" : string.Join(",", m.KjedeSteg(t).Select(k => k.Tittel + k.Apen)), m.ErApnet(t.Id) && m.Uke(t) is { } u ? Ukevisning.Sig(u) : "");
    }

    public Oppgaverad(Skall s, Oppgave t, bool kort, bool stor, SiFelt? si)
    {
        (_s, Id, _kort) = (s, t.Id, kort);
        Motor m = s.Motor;
        var (tittel, tody) = Tekst.UtenTody(t.Tittel);
        bool haket = s.ErHaket(t.Id), apen = m.ErApnet(t.Id);
        SiBilde? sier = m.Si(t.Id);
        IReadOnlyList<Forslag> forslag = kort ? m.Handlinger(t) : Array.Empty<Forslag>();
        IsTabStop = true;
        UseSystemFocusVisuals = true;
        FocusVisualMargin = new Thickness(2);

        // Teksten
        var linje = new TextBlock { TextWrapping = TextWrapping.Wrap, FontSize = stor ? 18 : 14, Foreground = haket ? Ui.Graa : Ui.Tekst, VerticalAlignment = VerticalAlignment.Center };
        if (haket) linje.TextDecorations = Windows.UI.Text.TextDecorations.Strikethrough;
        string[] deler = tody ? tittel.Split(" · ", 2) : new[] { tittel };
        linje.Inlines.Add(Ui.Bit(deler[0]));
        if (deler.Length > 1) linje.Inlines.Add(Ui.Bit(" · " + deler[1], Ui.Graa));
        if (t.Frist is string frist && t.Apen) linje.Inlines.Add(Ui.Bit(" · frist " + Tekst.DagOgMaaned(frist), Ui.Graa));
        StackPanel tekst = Ui.Kolonne(1);
        tekst.VerticalAlignment = VerticalAlignment.Center;
        if (stor) tekst.Children.Add(Ui.T("Neste", 12, Ui.Lys));
        var merker = Ui.Rad(6);
        if (t.Viktighet >= 5 && t.Stjerne != null) merker.Children.Add(Ui.Ikon("stjerne", 12, Ui.Lys).Navn("Viktig"));
        if (t.Ring) merker.Children.Add(Ui.Ikon("telefon", 13, Ui.Lys).Navn("Ringer deg når du drar hjemmefra"));
        if (!kort && m.KanKlar(t)) merker.Children.Add(Ui.Ikon("gnist", 14, Ui.Lys).Navn("Claude har noe klart"));
        tekst.Children.Add(merker.Children.Count > 0 ? Ui.Kolonner("a*", 7, merker, linje) : linje);
        string? under = Under(m, t, kort, forslag);
        if (under != null) tekst.Children.Add(Ui.T(under, 12, Ui.Graa));
        if (SiMerke(m, t, sier) is UIElement merke) tekst.Children.Add(merke);

        // Til høyre
        StackPanel hoyre = Ui.Rad(11);
        bool toKnapper = forslag.Count > 1;
        if (forslag.Count == 1) hoyre.Children.Add(Forslagsknapp(s, t, forslag[0]));
        if (t.Apen) hoyre.Children.Add(Poengkapsel(s, t));
        if (t.Apen && m.LagtBortTil(t) != null) hoyre.Children.Add(Ui.Knapp("Hent tilbake", () => m.HentTilbake(t.Id)));
        else if (t.Apen)
        {
            Button ikke = Ui.Knapp("Ikke nå", null);
            ikke.Flyout = Menyer.Sen(x => x.IkkeNaa(s, t, ikke), FlyoutPlacementMode.BottomEdgeAlignedRight);
            hoyre.Children.Add(ikke);
        }

        StackPanel alt = Ui.Kolonne(9, Ui.Kolonner("a*a", 11, Sirkel(s, t, tittel, haket, sier?.Jobber == true, tody), tekst, hoyre));
        if (toKnapper) alt.Children.Add(Ui.Flyt(forslag.Select(f => (UIElement)Forslagsknapp(s, t, f)).ToArray()).Med(28));
        if (apen) alt.Children.Add(Utfoldet(t, forslag, si).Med(28, 2, 0, 6));

        _bunn = new Border { Child = alt, Padding = new Thickness(Ui.Marg, 9, Ui.Marg, 9), BorderBrush = Ui.Skille, BorderThickness = new Thickness(0, 0, 0, 1), Background = kort ? Ui.Uthevet : Ui.Klar };
        Content = _bunn;
        AutomationProperties.SetName(this, tittel + (t.Frist != null ? ", frist " + Tekst.DagOgMaaned(t.Frist) : "") + ", " + m.Poeng(t) + " poeng" + (kort ? ", klar til å trykke" : ""));

        PointerEntered += (_, _) => { if (!_valgt && !_kort) _bunn.Background = Ui.RadOver; };
        PointerExited += (_, _) => Farg();
        Tapped += (_, e) =>
        {
            if (IKontroll(e.OriginalSource as DependencyObject)) return;
            s.Liste.VelgId(Id);
            if (_kort || apen) m.VeksleApen(Id); else s.AapneOppgave(Id);
        };
        GotFocus += (_, e) => { if (ReferenceEquals(e.OriginalSource, this)) s.Liste.VelgId(Id); };
        ContextFlyout = Menyer.Sen(x => x.Kontekst(s, m.Finn(Id) ?? t, this), FlyoutPlacementMode.Auto);
    }

    private bool _valgt;
    public bool ErValgt { get => _valgt; set { if (_valgt != value) { _valgt = value; Farg(); } } }
    private void Farg() => _bunn.Background = _valgt ? (_kort ? Ui.P(0x173F37) : Ui.P(0x22302C)) : _kort ? Ui.Uthevet : Ui.Klar;

    private bool IKontroll(DependencyObject? e)
    {
        for (; e != null && !ReferenceEquals(e, this); e = VisualTreeHelper.GetParent(e))
            if (e is ButtonBase or TextBox or SiFelt or ToggleSwitch) return true;
        return false;
    }

    /// <summary>«Fra e-post». Datoen og sitatet står i kilden når oppgaven er åpnet.</summary>
    public static string Fra(Oppgave t) => t.Kilder.LastOrDefault()?.Hvem != null || Motor.KildeKort(t) is not string kort ? Motor.FraLinje(t).Split(" · ")[0]
        : "Fra " + (kort is "E-post" or "Dokument" or "Deg" ? kort.ToLowerInvariant() : kort);

    private static string? Under(Motor m, Oppgave t, bool kort, IReadOnlyList<Forslag> forslag)
    {
        if (kort)
        {
            if (t.StegAv != null) return "Steg " + t.Steg + " av " + t.StegAv + " · " + m.KlarKontekst(t);
            return forslag.Any(f => f.Type == "epost" && f.Utkast != null) ? "Utkastet er skrevet · " + Tekst.LitenForst(Fra(t)) : "Klar til å trykke · " + m.KlarKontekst(t);
        }
        if (m.LagtBortTekst(t) is string bort) return bort;
        if (m.IkkeFor(t) is DateTimeOffset kl) return "kl. " + m.Tid.Kl(kl);
        return t.Avtale != null && m.Valg.Ukevisning != "oppgaven" ? m.AvtaleLinje(t) : null;
    }

    private UIElement? SiMerke(Motor m, Oppgave t, SiBilde? b)
    {
        if (m.ErApnet(t.Id)) return null;
        if (b == null && m.SiFeil(t.Id) == null)
        {
            // En avtale: uka kan foldes ut rett i lista
            return t.Avtale != null && !_kort && m.Valg.Ukevisning != "oppgaven" && t.Apen ? Liten("Vis uka", "kalender", Stil.Topp) : null;
        }
        if (b?.Jobber == true) return Ui.T("Claude jobber med den", 12, Ui.Lys);
        if (b == null || b.Feil != null) return Liten("Claude fikk det ikke til · Prøv igjen", null, Stil.Ren, Ui.Oransje);
        Border gave = Liten(Tekst.Antall(b.Valg.Count, "valg klart", "valg klare"), "gnist", Stil.Hoved);
        if (_s.NettoppKlar(t.Id)) gave.Loaded += (_, _) => Bevegelse.Sprett(gave);
        return gave;
    }

    private Border Liten(string tekst, string? ikon, Stil stil, Brush? farge = null)
    {
        Button b = Ui.Knapp(tekst, () => _s.Motor.VeksleApen(Id), ikon, stil, str: 12);
        (b.MinHeight, b.Height, b.Padding, b.CornerRadius) = (22, 24, new Thickness(9, 1, 10, 2), new CornerRadius(11));
        b.HorizontalAlignment = HorizontalAlignment.Left;
        if (stil == Stil.Ren) b.Margin = new Thickness(-10, 0, 0, 0);
        if (farge != null && b.Content is TextBlock t) t.Foreground = farge;
        return new Border { Child = b, Padding = new Thickness(0, 4, 0, 2) };
    }

    private static UIElement Sirkel(Skall s, Oppgave t, string tittel, bool haket, bool jobber, bool hus)
    {
        var ring = new Grid { Width = 17, Height = 17 };
        ring.Children.Add(new Ellipse { Stroke = Ui.Lys, StrokeThickness = 1.6, Fill = haket || t.Gjort ? Ui.Aksent : Ui.Klar });
        if (haket || t.Gjort) ring.Children.Add(Ui.Ikon("hake", 10, Ui.Hvit).Plass(HorizontalAlignment.Center));
        if (jobber) ring.Children.Add(Ui.Spinner(25).Plass(HorizontalAlignment.Center).Med(-4, -4, -4, -4));
        var b = new Button { Content = ring, Padding = new Thickness(5), Margin = new Thickness(-5, -5, -5, -5), CornerRadius = new CornerRadius(14), VerticalAlignment = VerticalAlignment.Center, MinWidth = 0, MinHeight = 0 };
        Ui.Farg(b, Stil.Ren);
        b.Navn(t.Apen ? "Gjort: " + tittel : "Sett tilbake: " + tittel);
        ToolTipService.SetToolTip(b, t.Apen ? "Gjort" : "Sett tilbake");
        b.Click += (_, _) => { if (t.Apen) { s.Kryss(t.Id); } else s.Motor.SettTilbake(t.Id); };
        if (haket) ring.Loaded += (_, _) => Bevegelse.Sprett(ring);
        return b;
    }

    /// <summary>Kapselen med poeng. Klikk hever eller demper oppgaven.</summary>
    private static Button Poengkapsel(Skall s, Oppgave t)
    {
        Prioritet p = s.Motor.PrioritetTil(t);
        var b = new Button { Padding = new Thickness(8, 0, 8, 1), MinHeight = 19, MinWidth = 0, CornerRadius = new CornerRadius(10), VerticalAlignment = VerticalAlignment.Center };
        if (p == Prioritet.Hevet) Ui.Farg(b, Stil.Hoved); else Ui.Farg(b, Stil.Topp, Ui.Felt, Ui.Spor);
        b.BorderThickness = new Thickness(0);
        TextBlock tall = Ui.T("+" + s.Motor.Poeng(t), 12, p == Prioritet.Hevet ? Ui.Hvit : Ui.Topptekst);
        b.Content = p == Prioritet.Normal ? tall : Ui.Rad(4, Ui.Ikon(p == Prioritet.Hevet ? "pilopp" : "pilned", 9, tall.Foreground), tall);
        if (p == Prioritet.Dempet) b.Opacity = 0.65;
        b.Navn(s.Motor.Poeng(t) + " poeng, " + p.ToString().ToLowerInvariant() + ". Endre prioritet");
        ToolTipService.SetToolTip(b, "Hev eller demp");
        b.Flyout = Menyer.Sen(m => m.Prioriteter(s, t), FlyoutPlacementMode.BottomEdgeAlignedRight);
        return b;
    }

    public static Button Forslagsknapp(Skall s, Oppgave t, Forslag f) =>
        Ui.Knapp(Motor.Forslagsknapp(f), () => s.AapneUt(s.Motor.UtforForslag(t.Id, f).Apne), f.Type switch { "ring" => "telefon", _ => null }, Stil.Hoved, f.Hvorfor);

    /// <summary>Det som vises når kortet er åpnet: stegene, notatet, hvorfor, «Si noe» og veien til hele oppgaven.</summary>
    private StackPanel Utfoldet(Oppgave t, IReadOnlyList<Forslag> forslag, SiFelt? si)
    {
        Motor m = _s.Motor;
        StackPanel p = Ui.Kolonne(9);
        IReadOnlyList<Oppgave> steg = m.KjedeSteg(t);
        if (steg.Count > 1)
        {
            StackPanel liste = Ui.Kolonne(4);
            foreach (Oppgave k in steg)
            {
                bool na = k.Id == t.Id;
                liste.Children.Add(Ui.Kolonner("a*", 8, k.Gjort ? Ui.Ikon("hake", 12, Ui.Lys) : Ui.T((k.Steg ?? 0) + ".", 13, na ? Ui.Lys : Ui.Graa), Ui.T(k.Tittel, 13, na ? Ui.Tekst : Ui.Graa, fet: na)));
            }
            p.Children.Add(liste);
        }
        if (!string.IsNullOrWhiteSpace(t.Notat)) p.Children.Add(Notat(t.Notat!, 13));
        foreach (string h in forslag.Select(f => f.Hvorfor ?? "").Where(h => h.Trim().Length > 0).Distinct()) p.Children.Add(Ui.T(h, 13, Ui.Topptekst));
        if (t.Avtale is { } a && m.Valg.Ukevisning != "oppgaven") p.Children.Add(new Ukevisning(_s, t.Id));
        if (!_kort && Motor.RaskeHandlinger(t) is { Count: > 0 } raske) p.Children.Add(Ui.Flyt(raske.Select(f => (UIElement)Forslagsknapp(_s, t, f)).ToArray()));
        if (si != null)
        {
            si.Oppdater();
            p.Children.Add(Ui.Laan(si));
        }
        Button flere = Ui.Knapp("", null, "mer", Stil.Ramme, "Flere valg");
        flere.Flyout = Menyer.Sen(x => x.Flere(_s, m.Finn(Id) ?? t));
        p.Children.Add(Ui.Flyt(Ui.Knapp("Åpne oppgaven", () => _s.AapneOppgave(Id), "ut"), flere, Ui.Knapp("Lukk", () => m.VeksleApen(Id), "opp", Stil.Ren)));
        return p;
    }

    /// <summary>Et notat der linjer som starter med strek eller prikk, blir punkter.</summary>
    public static StackPanel Notat(string tekst, double str)
    {
        StackPanel p = Ui.Kolonne(4);
        foreach (string l in tekst.Replace("\r", "").Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0))
        {
            if (l.Length > 2 && l[0] is '-' or '•' or '*' && l.Length > 2 && l[1] == ' ') p.Children.Add(Ui.Kolonner("a*", 8, Ui.T("•", str, Ui.Lys).Plass(HorizontalAlignment.Left, VerticalAlignment.Top), Ui.T(l[2..], str)));
            else p.Children.Add(Ui.T(l, str));
        }
        return p;
    }

    protected override AutomationPeer OnCreateAutomationPeer() => new Radpeer(this);

    /// <summary>Skjermleseren kan åpne raden.</summary>
    private sealed class Radpeer(Oppgaverad rad) : FrameworkElementAutomationPeer(rad), Microsoft.UI.Xaml.Automation.Provider.IInvokeProvider
    {
        protected override AutomationControlType GetAutomationControlTypeCore() => AutomationControlType.ListItem;
        protected override object? GetPatternCore(PatternInterface p) => p == PatternInterface.Invoke ? this : base.GetPatternCore(p);
        public void Invoke() => rad._s.AapneOppgave(rad.Id);
    }
}
