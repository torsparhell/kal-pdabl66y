using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Documents;

namespace Almanakk.Skjerm;

/// <summary>Knappene i skissen: i toppen, blå, i innholdet, og som lenketekst.</summary>
internal enum Knappestil { Topp, Blaa, Vanlig, Lenke }

/// <summary>Farger, tekst og knapper fra skissen, ett sted.</summary>
internal static class Ui
{
    public static Color C(uint rgb, byte a = 255) => ColorHelper.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
    public static SolidColorBrush P(Color c) => new(c);

    public static readonly Color Topp = C(0x26215C), Topptekst = C(0xCECBF6), Toppkant = C(0x534AB7), Sokefelt = C(0x3C3489),
        Bunn = C(0x1A1A1B), Flate = C(0x202021), Linje = C(0x2A2A2C), Kant = C(0x4A4A4D), Tekst = C(0xEDEDED), Dempet = C(0xA5A5A8),
        Boble = C(0x333336), Lenke = C(0x85B7EB), Oransje = C(0xEF9F27), Blaa = Farger.Blaa, Klar = C(0, 0);

    // Fargene brukes før WinUI er startet, skriften kan først lages etterpå
    private static FontFamily? _serif;
    public static FontFamily Serif => _serif ??= new("Georgia");

    public static TextBlock T(string tekst, double str = 13, Color? farge = null, bool fet = false, bool bryt = true) => new()
    {
        Text = tekst, FontSize = str, Foreground = P(farge ?? Tekst), FontWeight = fet ? FontWeights.SemiBold : FontWeights.Normal,
        TextWrapping = bryt ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = bryt ? TextTrimming.None : TextTrimming.Clip,
        VerticalAlignment = VerticalAlignment.Center,
    };

    public static TextBlock Overskrift(string tekst, double str = 17) => new()
    {
        Text = tekst, FontFamily = Serif, FontSize = str, Foreground = P(Topptekst), TextWrapping = TextWrapping.Wrap, Margin = new(0, 18, 0, 8),
    };

    public static FontIcon Ikon(string glyf, double str = 14, Color? farge = null)
    {
        var i = new FontIcon { Glyph = glyf, FontSize = str, VerticalAlignment = VerticalAlignment.Center };
        if (farge is { } f) i.Foreground = P(f);
        return i;
    }

    /// <summary>Gaven på «Bursdager». Windows 10 har ikke noe slikt tegn i skriften.</summary>
    public static Viewbox Gave() => new()
    {
        Width = 14, Height = 14, VerticalAlignment = VerticalAlignment.Center,
        Child = new Microsoft.UI.Xaml.Shapes.Path
        {
            Fill = P(Topptekst), Width = 16, Height = 16,
            Data = (Geometry)Microsoft.UI.Xaml.Markup.XamlBindingHelper.ConvertValue(typeof(Geometry),
                "F0 M1,4H15V8H14V15H2V8H1Z M2.2,5.2V6.8H7.4V5.2Z M8.6,5.2V6.8H13.8V5.2Z M3.2,8V13.8H7.4V8Z M8.6,8V13.8H12.8V8Z M8,4C6,0.2 2.8,0.6 3.4,2.7C3.8,3.8 5,4 8,4Z M6.6,3C5.6,1.6 4.4,1.5 4.6,2.4C4.8,2.9 5.6,3 6.6,3Z M8,4C10,0.2 13.2,0.6 12.6,2.7C12.2,3.8 11,4 8,4Z M9.4,3C10.4,1.6 11.6,1.5 11.4,2.4C11.2,2.9 10.4,3 9.4,3Z"),
        },
    };

    /// <summary>Navnet skjermleseren sier, og hjelpen når musa holdes over.</summary>
    public static TEl Navn<TEl>(this TEl e, string navn, string? hjelp = null) where TEl : UIElement
    {
        AutomationProperties.SetName(e, navn);
        if (hjelp != null) ToolTipService.SetToolTip(e, hjelp);
        return e;
    }

    public static StackPanel Rad(double mellom, params UIElement?[] barn) => Fyll(new StackPanel { Orientation = Orientation.Horizontal, Spacing = mellom }, barn);
    public static StackPanel Stabel(double mellom, params UIElement?[] barn) => Fyll(new StackPanel { Spacing = mellom }, barn);
    public static Flytpanel Flyt(params UIElement?[] barn) => Fyll(new Flytpanel { Midtstilt = true, Mellomrom = 8, Linjeavstand = 8 }, barn);

    public static TP Fyll<TP>(TP p, IEnumerable<UIElement?> barn) where TP : Panel
    {
        foreach (var b in barn) if (b != null) p.Children.Add(b);
        return p;
    }

    /// <summary>Innhold til venstre som brytes, og knapper til høyre som alltid er hele.</summary>
    public static Grid Delt(UIElement venstre, UIElement? hoyre, double mellom = 12)
    {
        var g = new Grid { ColumnSpacing = mellom };
        g.ColumnDefinitions.Add(new() { Width = new(1, GridUnitType.Star) });
        g.Children.Add(venstre);
        // Uten knapper lages ikke kolonnen, ellers står det igjen et tomt mellomrom til høyre
        if (hoyre != null) { g.ColumnDefinitions.Add(new() { Width = GridLength.Auto }); Grid.SetColumn((FrameworkElement)hoyre, 1); g.Children.Add(hoyre); }
        return g;
    }

    /// <summary>Ikon, tekst som brytes, og eventuelt knapper til høyre.</summary>
    public static Grid Ikonrad(FrameworkElement ikon, UIElement tekst, UIElement? hoyre)
    {
        var g = Delt(tekst, hoyre);
        g.ColumnDefinitions.Insert(0, new() { Width = GridLength.Auto });
        foreach (var b in g.Children.OfType<FrameworkElement>()) Grid.SetColumn(b, Grid.GetColumn(b) + 1);
        g.Children.Add(ikon);
        return g;
    }

    public static void Stil(Control b, Color bak, Color tekst, Color kant)
    {
        Color Lys(Color c, double n) => c.A == 0 ? C(0xFFFFFF, (byte)(n * 160)) : ColorHelper.FromArgb(c.A, (byte)(c.R + (255 - c.R) * n), (byte)(c.G + (255 - c.G) * n), (byte)(c.B + (255 - c.B) * n));
        var r = b.Resources;
        foreach (string t in new[] { "Button", "ToggleButton" })
        {
            r[t + "Background"] = P(bak); r[t + "BackgroundPointerOver"] = P(Lys(bak, 0.12)); r[t + "BackgroundPressed"] = P(Lys(bak, 0.2)); r[t + "BackgroundDisabled"] = P(bak.A == 0 ? bak : C(0x3A3A3C));
            r[t + "Foreground"] = P(tekst); r[t + "ForegroundPointerOver"] = P(tekst); r[t + "ForegroundPressed"] = P(tekst); r[t + "ForegroundDisabled"] = P(bak.A == 0 ? C(0x7A7A7E) : C(0xA8A8AC));
            r[t + "BorderBrush"] = P(kant); r[t + "BorderBrushPointerOver"] = P(kant); r[t + "BorderBrushPressed"] = P(kant); r[t + "BorderBrushDisabled"] = P(C(0x3A3A3C));
        }
        b.Background = P(bak); b.Foreground = P(tekst); b.BorderBrush = P(kant);
    }

    public static Button Knapp(string? glyf, string tekst, Action trykk, Knappestil stil = Knappestil.Vanlig, string? hjelp = null, string? navn = null)
    {
        var t = new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
        var b = new Button
        {
            Content = glyf == null ? t : tekst == "" ? Ikon(glyf, 13) : Rad(6, Ikon(glyf, 13), t),
            FontSize = 13, CornerRadius = new(5), Padding = stil == Knappestil.Lenke ? new(4, 2, 4, 3) : new(11, 5, 11, 6), MinHeight = stil == Knappestil.Lenke ? 0 : 32,
            VerticalAlignment = VerticalAlignment.Center,
        };
        var (bak, fg, kant) = stil switch
        {
            Knappestil.Topp => (Klar, Topptekst, Toppkant), Knappestil.Blaa => (Blaa, C(0xFFFFFF), Blaa),
            Knappestil.Lenke => (Klar, Lenke, Klar), _ => (Klar, Tekst, Kant),
        };
        Stil(b, bak, fg, kant);
        b.Click += (_, _) => Appvert.Vern(tekst == "" ? navn ?? "Knapp" : tekst, trykk);
        return b.Navn(navn ?? (tekst == "" ? hjelp ?? "" : tekst), hjelp);
    }

    public static Button Knapp(string? glyf, string tekst, Func<Task> trykk, Knappestil stil = Knappestil.Vanlig, string? hjelp = null, string? navn = null) =>
        Knapp(glyf, tekst, () => { _ = Kjor(tekst, trykk); }, stil, hjelp, navn);

    /// <summary>Rundt ikon uten kant, som tannhjulet i toppen.</summary>
    public static Button Rund(string glyf, string navn, Action trykk, string? hjelp = null, Color? farge = null)
    {
        var b = new Button { Content = Ikon(glyf, 17), Width = 34, Height = 34, Padding = new(0), CornerRadius = new(17) };
        Stil(b, Klar, farge ?? Topptekst, Klar);
        b.Click += (_, _) => Appvert.Vern(navn, trykk);
        return b.Navn(navn, hjelp ?? navn);
    }

    /// <summary>Kjører noe asynkront. Feil havner i banneret, aldri i en stoppet app.</summary>
    public static async Task Kjor(string sted, Func<Task> gjor)
    {
        try { await gjor(); }
        catch (OperationCanceledException) { }
        catch (Exception f) { Feilbanner.Vis(sted == "" ? "Almanakk" : sted, f); }
    }

    public static Color Hex(string hex) => Farge.FraHex(hex) is var f ? ColorHelper.FromArgb(255, f.R, f.G, f.B) : Blaa;
    public static Color Lys(string hex) => Farge.TekstPaaMork(hex) is var f ? ColorHelper.FromArgb(255, f.R, f.G, f.B) : Blaa;
    public static Color Gjennom(Color c, double a) => ColorHelper.FromArgb((byte)(a * 255), c.R, c.G, c.B);

    public static Border Prikk(Color c, double str = 7) => new() { Width = str, Height = str, CornerRadius = new(str / 2), Background = P(c), VerticalAlignment = VerticalAlignment.Center };

    /// <summary>En rad med strek over, som i den åpnede hendelsen.</summary>
    public static Border Strekrad(UIElement innhold) => new() { BorderBrush = P(Linje), BorderThickness = new(0, 1, 0, 0), Padding = new(0, 9, 0, 9), Child = innhold };

    /// <summary>Et kort med egen kant, for eksempel «Endret i TPO».</summary>
    public static Border Kort(UIElement innhold, Color? kant = null) => new()
    {
        BorderBrush = P(kant ?? Kant), BorderThickness = new(1), CornerRadius = new(6), Padding = new(14, 11, 14, 12), Background = P(Flate), Child = innhold, Margin = new(0, 6, 0, 8),
    };

    /// <summary>Feltnavn over et felt.</summary>
    public static StackPanel Felt(string navn, UIElement felt)
    {
        if (AutomationProperties.GetName(felt) == "") AutomationProperties.SetName(felt, navn);
        return Stabel(4, T(navn, 12, Dempet), felt);
    }

    public static TextBox Tekstfelt(string verdi, string hint, Action<string> endret, bool flere = false)
    {
        var f = new TextBox { Text = verdi, PlaceholderText = hint, AcceptsReturn = flere, TextWrapping = flere ? TextWrapping.Wrap : TextWrapping.NoWrap, FontSize = 14 };
        if (flere) { f.MinHeight = 90; f.MaxHeight = 320; ScrollViewer.SetVerticalScrollBarVisibility(f, ScrollBarVisibility.Auto); }
        f.TextChanged += (_, _) => Appvert.Vern(hint, () => endret(f.Text.Replace("\r\n", "\n").Replace('\r', '\n')));
        return f;
    }

    /// <summary>Knapper der én er valgt (blå), som Dag, Uke, Måned og Liste.</summary>
    public static Button Valgknapp(string? glyf, string tekst, bool valgt, Action trykk, bool iToppen = false, string? hjelp = null)
    {
        var b = Knapp(glyf, tekst, trykk, valgt ? Knappestil.Blaa : iToppen ? Knappestil.Topp : Knappestil.Vanlig, hjelp);
        AutomationProperties.SetItemStatus(b, valgt ? "valgt" : "ikke valgt");
        AutomationProperties.SetName(b, tekst + (valgt ? ", valgt" : ""));
        return b;
    }

    public static CheckBox Hake(string tekst, bool paa, Action<bool> endret)
    {
        var c = new CheckBox { Content = T(tekst), IsChecked = paa, MinWidth = 0 };
        c.Click += (_, _) => Appvert.Vern(tekst, () => endret(c.IsChecked == true));
        return c.Navn(tekst);
    }

    public static ToggleSwitch Bryter(string tekst, bool paa, Action<bool> endret)
    {
        var b = new ToggleSwitch { IsOn = paa, OnContent = tekst, OffContent = tekst };
        b.Toggled += (_, _) => Appvert.Vern(tekst, () => endret(b.IsOn));
        return b.Navn(tekst);
    }

    public static ComboBox Nedtrekk<T>(IReadOnlyList<(string Tekst, T Verdi)> valg, T valgt, Action<T> endret, double bredde = 240)
    {
        var c = new ComboBox { MinWidth = bredde };
        foreach (var (t, _) in valg) c.Items.Add(t);
        c.SelectedIndex = valg.ToList().FindIndex(v => EqualityComparer<T>.Default.Equals(v.Verdi, valgt));
        c.SelectionChanged += (_, _) => { if (c.SelectedIndex >= 0) Appvert.Vern("Valg", () => endret(valg[c.SelectedIndex].Verdi)); };
        return c;
    }

    /// <summary>Tekst der adressene kan trykkes på.</summary>
    public static RichTextBlock Lenketekst(string tekst)
    {
        var r = new RichTextBlock { FontSize = 14, Foreground = P(Tekst), IsTextSelectionEnabled = true, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
        var p = new Paragraph();
        foreach (var bit in Notattekst.Biter(tekst))
        {
            if (bit.Lenke is not { } l) { p.Inlines.Add(new Run { Text = bit.Tekst }); continue; }
            var h = new Hyperlink { Foreground = P(Lenke) };
            h.Inlines.Add(new Run { Text = bit.Tekst });
            h.Click += (_, _) => Aapne(l);
            p.Inlines.Add(h);
        }
        r.Blocks.Add(p);
        return r;
    }

    private static readonly HashSet<string> Lov = ["https", "http", "mailto", "brev", "gjoreliste"];

    /// <summary>Åpner i nettleseren eller appen som eier lenken. Bare kjente adressetyper, så en invitasjon ikke kan starte noe annet.</summary>
    public static async void Aapne(string lenke)
    {
        if (!Uri.TryCreate(lenke, UriKind.Absolute, out var u) || !Lov.Contains(u.Scheme)) { Skall.Naa?.Si("Lenken kan ikke åpnes."); return; }
        if (Program.Prove) { Skall.Naa?.Si("Prøvemodus åpner ikke lenker: " + lenke); return; }
        try
        {
            if (!await Launcher.LaunchUriAsync(u))
                Skall.Naa?.Si(u.Scheme switch { "gjoreliste" => Gjoremalsforslag.MangerGjoreliste, "brev" => "Brev er ikke installert her.", _ => "Fant ikke noe program som kan åpne lenken." });
        }
        catch (Exception f) { Feilbanner.Vis("Åpne lenken", f); }
    }

    public static void Kopier(string tekst, string beskjed)
    {
        var d = new Windows.ApplicationModel.DataTransfer.DataPackage();
        d.SetText(tekst);
        Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(d);
        Skall.Naa?.Si(beskjed);
    }
}

/// <summary>Tiden slik skissen skriver den: «torsdag 14. januar · 10:00–11:30».</summary>
internal static class Naartekst
{
    public static string Lang(Hendelse h, DateTimeOffset naa)
    {
        string D(DateTimeOffset d) => Norsk.Dato(d, Tid.Lokal(d).Year == Tid.Lokal(naa).Year ? "EEEE d. MMMM" : "EEEE d. MMMM yyyy");
        if (h.HeleDagen)
        {
            var siste = Tid.LeggTilDager(h.Slutt, -1);
            return siste <= h.Start || Tid.SammeDag(siste, h.Start) ? D(h.Start) + " · hele dagen" : $"{D(h.Start)} – {D(siste)} · hele dagen";
        }
        return Tid.SammeDag(h.Start, h.Slutt) ? $"{D(h.Start)} · {Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}" : $"{D(h.Start)} {Norsk.Klokke(h.Start)} – {D(h.Slutt)} {Norsk.Klokke(h.Slutt)}";
    }
}

/// <summary>Noe som kan trykkes på uten at det ser ut som en knapp: en hendelse, et bånd, et dagtall. Virker med Enter og mellomrom.</summary>
internal sealed partial class Trykkflate : ContentControl
{
    public Action? Trykk { get; set; }

    public Trykkflate(UIElement innhold, string navn, Action? trykk)
    {
        Content = innhold;
        Trykk = trykk;
        IsTabStop = true;
        UseSystemFocusVisuals = true;
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        VerticalContentAlignment = VerticalAlignment.Stretch;
        AutomationProperties.SetName(this, navn);
        Tapped += (_, e) => { e.Handled = true; Kjor(); };
        DoubleTapped += (_, e) => e.Handled = true;
        KeyDown += (_, e) =>
        {
            if (e.Key is not (VirtualKey.Enter or VirtualKey.Space)) return;
            e.Handled = true;
            Kjor();
        };
    }

    public void Kjor() { if (Trykk is { } t) Appvert.Vern(AutomationProperties.GetName(this), t); }

    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private sealed partial class Peer(Trykkflate eier) : FrameworkElementAutomationPeer(eier), IInvokeProvider
    {
        protected override AutomationControlType GetAutomationControlTypeCore() => AutomationControlType.Button;
        protected override object GetPatternCore(PatternInterface p) => p == PatternInterface.Invoke ? this : base.GetPatternCore(p);
        public void Invoke() => eier.DispatcherQueue.TryEnqueue(eier.Kjor);
    }
}
