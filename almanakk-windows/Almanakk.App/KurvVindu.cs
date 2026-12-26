using Microsoft.UI.Windowing;
using Windows.Graphics;

namespace Almanakk.Skjerm;

/// <summary>Panelet fra ikonet i systemkurven, som menylinja på Mac: hurtigfeltet og de neste sju dagene.</summary>
internal sealed class KurvVindu
{
    private readonly Skall _skall;
    private Window? _vindu;
    private StackPanel _dager = null!;
    private HurtigPanel _felt = null!;
    private bool _synlig;
    private DateTime _skjult;

    public KurvVindu(Skall skall) => _skall = skall;

    /// <summary>Innholdet. Brukes også til bildet i prøvemodus.</summary>
    internal FrameworkElement Bygg()
    {
        _felt = new(_skall, "", Skjul, iKurven: true);
        _dager = Ui.Stabel(2);
        var g = new Grid { Background = Ui.P(Ui.Bunn), RowSpacing = 0 };
        foreach (var h in new[] { GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto }) g.RowDefinitions.Add(new() { Height = h });
        var topp = new Border { Background = Ui.P(Ui.Topp), Padding = new(18, 14, 18, 16), Child = _felt };
        var rull = new ScrollViewer { Content = _dager, Padding = new(18, 4, 18, 12) };
        var bunn = new Border { BorderBrush = Ui.P(Ui.Linje), BorderThickness = new(0, 1, 0, 0), Padding = new(18, 10, 18, 12), Child = Ui.Flyt(Ui.Knapp(null, "Åpne Almanakk", () => Fram(null), Knappestil.Blaa), Ui.Knapp(null, "Innstillinger", () => Fram(_skall.Innstillinger)), _skall.Provemerke()) };
        Grid.SetRow(rull, 1); Grid.SetRow(bunn, 2);
        Ui.Fyll(g, [topp, rull, bunn]);
        g.KeyDown += (_, e) => { if (e.Key == VirtualKey.Escape) { e.Handled = true; Skjul(); } };
        TegnDager();
        return g;
    }

    private void Fram(Action? saa) { Skjul(); Appvert.HentFram(); saa?.Invoke(); }

    private void TegnDager()
    {
        _dager.Children.Clear();
        var dager = _skall.Motor.NesteDager();
        if (dager.Count == 0) _dager.Children.Add(Ui.T(_skall.Motor.ErInnlogget ? "Ingen hendelser de neste sju dagene." : "Logg inn i Almanakk for å se kalenderen.", 13, Ui.Dempet));
        var naa = _skall.Motor.Naa();
        foreach (var (tittel, hendelser) in dager)
        {
            _dager.Children.Add(Ui.Overskrift(Norsk.StorForst(tittel.ToLowerInvariant()), 15));
            foreach (var h in hendelser)
            {
                var k = _skall.Motor.Lager.Kalender(h.KalenderNokkel);
                var innhold = Ui.Ikonrad(Ui.Prikk(Ui.Hex(k?.Farge ?? "#888888"), 8), Ui.Stabel(1, Ui.T(h.Tittel, 14), Ui.T(h.TidTekst + (string.IsNullOrEmpty(h.Sted) ? "" : " · " + h.Sted), 12, Ui.Dempet)), null);
                _dager.Children.Add(new Trykkflate(new Border { Padding = new(4, 5, 4, 6), Background = Ui.P(Ui.Klar), Child = innhold }, $"{h.Tittel}, {h.TidTekst}", () => Fram(() => _skall.VisHendelse(h))));
            }
        }
    }

    /// <summary>Panelet er oppe, eller det står noe i feltet.</summary>
    public bool ErOpptatt => _synlig || _felt?.HarTekst == true;

    private UIElement? _bort;
    public void FjernFelt() { if (_vindu != null) (_bort, _vindu.Content) = (_vindu.Content, null); }
    public void Tilbake() { if (_vindu != null && _bort != null) (_vindu.Content, _bort) = (_bort, null); }

    public void Oppdater() { if (_synlig) { TegnDager(); _felt.Oppdater(); } }

    public void VisEllerSkjul()
    {
        // Klikket på ikonet tar fokus fra panelet, så det er alt skjult når klikket kommer hit
        if (_synlig || DateTime.UtcNow - _skjult < TimeSpan.FromMilliseconds(300)) { Skjul(); return; }
        if (_vindu == null)
        {
            _vindu = new Window { Title = "Almanakk: neste sju dager", Content = Bygg() };
            ((FrameworkElement)_vindu.Content).RequestedTheme = ElementTheme.Dark;
            if (_vindu.AppWindow.Presenter is OverlappedPresenter p) { p.SetBorderAndTitleBar(true, false); p.IsResizable = false; p.IsAlwaysOnTop = true; p.IsMinimizable = p.IsMaximizable = false; }
            _vindu.AppWindow.IsShownInSwitchers = false;
            _vindu.Activated += (_, e) => { if (e.WindowActivationState == WindowActivationState.Deactivated) Skjul(); };
            _vindu.AppWindow.Closing += (_, e) => { e.Cancel = true; Skjul(); };
        }
        GetCursorPos(out var mus);
        var omraade = DisplayArea.GetFromPoint(mus, DisplayAreaFallback.Nearest).WorkArea;
        double skala = Vindusplass.Skala(_vindu);
        int b = (int)(400 * skala), h = Math.Min((int)(660 * skala), omraade.Height - 24);
        _vindu.AppWindow.MoveAndResize(new RectInt32(Math.Clamp(mus.X - b / 2, omraade.X + 12, omraade.X + omraade.Width - b - 12), mus.Y < omraade.Y + omraade.Height / 2 ? omraade.Y + 12 : omraade.Y + omraade.Height - h - 12, b, h));
        _synlig = true;
        TegnDager();
        _vindu.AppWindow.Show();
        _vindu.Activate();
        SetForegroundWindow(WinRT.Interop.WindowNative.GetWindowHandle(_vindu));
        _ = Ui.Kjor("Oppdater", _skall.Motor.ForgrunnAsync);
    }

    private void Skjul()
    {
        if (!_synlig) return;
        _synlig = false;
        _skjult = DateTime.UtcNow;
        _vindu?.AppWindow.Hide();
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool GetCursorPos(out PointInt32 p);
    [System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr h);
}
