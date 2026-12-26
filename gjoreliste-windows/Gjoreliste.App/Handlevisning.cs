namespace Gjoremal;

/// <summary>Den felles handlelista, som en side i lista.</summary>
internal sealed class Handlevisning : UserControl
{
    private readonly Skall _s;
    private readonly Dictionary<string, (string Sig, UIElement E)> _kjent = new();
    private readonly StackPanel _rader = new(), _forslag = Ui.Kolonne(0);
    private readonly TextBox _felt = Ui.Skrivefelt("Vare");
    private readonly TextBlock _svar = Ui.T("", 13, Ui.Topptekst);
    private Handleliste H => _s.Motor.Handle;

    public Handlevisning(Skall s)
    {
        _s = s;
        _felt.TextChanged += (_, _) => VisForslag();
        _felt.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter) { e.Handled = true; Legg(_felt.Text); } };
        _svar.Visibility = Visibility.Collapsed;
        AutomationProperties.SetLiveSetting(_svar, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        StackPanel topp = Ui.Kolonne(6, Ui.Kolonner("*a", 8, _felt, Ui.Knapp("Legg til", () => Legg(_felt.Text), "pluss", Stil.Hoved)), _forslag, _svar);
        Content = Ui.Kolonne(0, topp.Med(Ui.Marg, 16, Ui.Marg, 8), _rader);
        DispatcherQueueTimer t = DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromSeconds(60);
        t.Tick += (_, _) => Skall.Kjor("Handlelista", () => H.LastAsync());
        Loaded += (_, _) => { Skall.Kjor("Handlelista", () => H.LastAsync(alt: true)); t.Start(); };
        Unloaded += (_, _) => t.Stop();
    }

    private void Legg(string navn)
    {
        LagtTil r = H.LeggTil(navn);
        if (r == LagtTil.Tom) return;
        _svar.Text = r == LagtTil.Ny ? "Lagt til: " + navn.Trim() : "«" + navn.Trim() + "» står på lista fra før.";
        _svar.Visibility = Visibility.Visible;
        Bevegelse.Inn(_svar);
        _felt.Text = "";
        _felt.Focus(FocusState.Programmatic);
    }

    private void VisForslag()
    {
        _forslag.Children.Clear();
        if (_felt.Text.Trim().Length == 0) return;
        IReadOnlyList<KjentVare> f = H.Forslag(_felt.Text);
        if (f.Count == 0) return;
        _forslag.Children.Add(Ui.T("Kjøpt før", 12, Ui.Graa).Med(0, 2, 0, 4));
        _forslag.Children.Add(Ui.Flyt(f.Take(8).Select(v => (UIElement)Ui.Knapp(v.Navn, () => Legg(v.Navn), "pluss", Stil.Topp)).ToArray()));
    }

    public void Oppdater()
    {
        var b = new List<Bit>();
        if (H.Frakoblet != null || H.AntallVenter > 0 && H.Feil != null)
            b.Add(new("frakoblet", "", () => Ui.T("Lista virker som før. Det du endrer, sendes når nettet er tilbake.", 13, Ui.Topptekst).Med(Ui.Marg, 4, Ui.Marg, 8)));
        foreach (Vare v in H.Varer) b.Add(new("v:" + v.Id, v.Tekst, () => Rad(v)));
        if (H.Varer.Count == 0 && H.Lastet)
            b.Add(new("tom", "", () => Ui.Kolonne(4, Ui.Overskrift("Ingenting å handle", 19), Ui.T("Legg til varer over, eller trykk på en vare du pleier å kjøpe.", 14, Ui.Graa)).Med(Ui.Marg, 16, Ui.Marg, 10)));
        else if (!H.Lastet && H.Varer.Count == 0) b.Add(new("laster", "", () => Ui.Rad(10, Ui.Spinner(18), Ui.T("Henter handlelista", 14, Ui.Graa)).Med(Ui.Marg, 16)));
        IReadOnlyList<KjentVare> pleier = H.Pleier();
        if (pleier.Count > 0)
        {
            b.Add(new("h1", "", () => Ui.Overskrift("Pleier å kjøpe").Med(Ui.Marg, 18, Ui.Marg, 6)));
            b.Add(new("pleier", string.Join("|", pleier.Select(p => p.Navn)), () => Ui.Flyt(pleier.Select(p => (UIElement)Ui.Knapp(p.Navn, () => Legg(p.Navn), "pluss")).ToArray()).Med(Ui.Marg, 2, Ui.Marg, 6)));
        }
        IReadOnlyList<Vare> handlet = H.HandletPerVare();
        if (handlet.Count > 0)
        {
            b.Add(new("h2", "", () => Ui.Overskrift("Handlet").Med(Ui.Marg, 18, Ui.Marg, 6)));
            foreach (Vare v in handlet.Take(30)) b.Add(new("k:" + v.Id, v.Tekst, () => Handlet(v)));
        }
        Ui.Bytt(_rader, _kjent, b);
    }

    private UIElement Rad(Vare v)
    {
        var sirkel = new Button { Content = new Microsoft.UI.Xaml.Shapes.Ellipse { Width = 17, Height = 17, Stroke = Ui.Lys, StrokeThickness = 1.6 }, Padding = new Thickness(5), Margin = new Thickness(-5), CornerRadius = new CornerRadius(14), MinWidth = 0, MinHeight = 0 };
        Ui.Farg(sirkel, Stil.Ren);
        sirkel.Navn("Handlet: " + v.Navn);
        sirkel.Click += (_, _) => H.KryssAv(v.Id);
        bool annen = !string.IsNullOrEmpty(v.LagtTilAv) && v.LagtTilAv != H.Hvem;
        var innhold = Ui.Kolonner("a*aa", 11, sirkel, Ui.T(v.Navn, 15), annen ? Ui.T(v.LagtTilAv!, 12, Ui.Graa) : null, Ui.Ikonknapp("slett", "Slett «" + v.Navn + "»", () => H.Slett(v.Id), str: 14)).Med(Ui.Marg, 0, Ui.Marg);
        return Ui.Linje(innhold, luft: 6);
    }

    private UIElement Handlet(Vare v) => Ui.Linje(Ui.Kolonner("a*a", 11, Ui.Ikon("hake", 12, Ui.Lys).Med(2, 0, 2), Ui.T(v.Navn, 14, Ui.Graa), Ui.Knapp("Legg til igjen", () => Legg(v.Navn), null, Stil.Ren)).Med(Ui.Marg, 0, Ui.Marg), luft: 3);
}
