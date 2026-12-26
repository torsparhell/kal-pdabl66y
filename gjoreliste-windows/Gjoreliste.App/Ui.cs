using Microsoft.UI.Xaml.Markup;
using Microsoft.UI.Xaml.Shapes;
using Path = Microsoft.UI.Xaml.Shapes.Path;

namespace Gjoremal;

/// <summary>Hvordan en knapp ser ut.</summary>
internal enum Stil
{
    /// <summary>Grå ramme, på den mørke flaten.</summary>
    Ramme,
    /// <summary>Fylt grønn.</summary>
    Hoved,
    /// <summary>Grønn ramme, i toppen.</summary>
    Topp,
    /// <summary>Uten ramme.</summary>
    Ren,
    /// <summary>Uten ramme, grønn tekst.</summary>
    Lenke,
}

/// <summary>Fargene, skriften og de små byggeklossene fra skissen. Alle skjermene bruker disse.</summary>
internal static class Ui
{
    public static readonly SolidColorBrush Topp = P(0x04342C), Topptekst = P(0x9FE1CB), Aksent = P(0x1D9E75), Lys = P(0x5DCAA5), Spor = P(0x0B4D40),
        Felt = P(0x0B3D33), Toppramme = P(0x2B6E5E), Ramme = P(0x4A4A4D), Tekst = P(0xEDEDED), Graa = P(0xA5A5A8), Flate = P(0x1A1A1B), Skille = P(0x2A2A2C),
        Uthevet = P(0x10302A), Boble = P(0x333336), Hvit = P(0xFFFFFF), Klar = new(Colors.Transparent), Oransje = P(0xE8A54B), Kort = P(0x232325), Feiring = P(0x0F6E56),
        Over = P(0xFFFFFF, 0.08), Trykket = P(0xFFFFFF, 0.04), RadOver = P(0xFFFFFF, 0.04), RadValgt = P(0x5DCAA5, 0.10);
    public static readonly FontFamily Serif = new("Georgia");
    /// <summary>Luften til venstre og høyre i hele appen.</summary>
    public const double Marg = 22;

    public static SolidColorBrush P(uint rgb, double dekning = 1) =>
        new(ColorHelper.FromArgb(255, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb)) { Opacity = dekning };

    // ---- Tekst ----

    public static TextBlock T(string tekst, double str = 14, Brush? farge = null, bool fet = false, bool velg = false) => new()
    {
        Text = tekst, FontSize = str, Foreground = farge ?? Tekst, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = velg,
        FontWeight = fet ? FontWeights.SemiBold : FontWeights.Normal, VerticalAlignment = VerticalAlignment.Center,
    };

    /// <summary>Overskrift i serif, som «Gjøremål» i lista.</summary>
    public static TextBlock Overskrift(string tekst, double str = 17)
    {
        TextBlock t = T(tekst, str, Topptekst);
        t.FontFamily = Serif;
        AutomationProperties.SetHeadingLevel(t, Microsoft.UI.Xaml.Automation.Peers.AutomationHeadingLevel.Level2);
        return t;
    }

    public static Run Bit(string tekst, Brush? farge = null, bool fet = false)
    {
        var r = new Run { Text = tekst };
        if (farge != null) r.Foreground = farge;
        if (fet) r.FontWeight = FontWeights.SemiBold;
        return r;
    }

    // ---- Oppsett ----

    public static StackPanel Rad(double mellom, params UIElement?[] barn) => Fyll(new StackPanel { Orientation = Orientation.Horizontal, Spacing = mellom }, barn);
    public static StackPanel Kolonne(double mellom, params UIElement?[] barn) => Fyll(new StackPanel { Spacing = mellom }, barn);
    /// <summary>Etter hverandre, og ny linje når det ikke er plass.</summary>
    public static Flytpanel Flyt(params UIElement?[] barn) => Fyll(new Flytpanel { Mellomrom = 8, Linjeavstand = 8, Midtstilt = true }, barn);

    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<FrameworkElement, Grid> Verter = new();
    /// <summary>En kontroll som skal leve videre når det rundt den tegnes på nytt. Verten huskes, for «Parent» er ikke alltid satt på et løst tre.</summary>
    public static Grid Laan(FrameworkElement e)
    {
        if (Verter.TryGetValue(e, out Grid? gammel)) gammel.Children.Clear();
        (e.Parent as Panel)?.Children.Remove(e);
        var vert = new Grid();
        vert.Children.Add(e);
        Verter.AddOrUpdate(e, vert);
        return vert;
    }

    public static T Fyll<T>(T panel, params UIElement?[] barn) where T : Panel
    {
        foreach (UIElement? b in barn) if (b != null) panel.Children.Add(b);
        return panel;
    }

    /// <summary>Kolonner: «a» er så bred som innholdet, «*» tar resten.</summary>
    public static Grid Kolonner(string maal, double mellom, params UIElement?[] barn)
    {
        var g = new Grid { ColumnSpacing = mellom };
        foreach (char c in maal) g.ColumnDefinitions.Add(new ColumnDefinition { Width = c == '*' ? new GridLength(1, GridUnitType.Star) : GridLength.Auto });
        for (int i = 0; i < barn.Length; i++)
        {
            if (barn[i] is not FrameworkElement e) continue;
            Grid.SetColumn(e, i);
            g.Children.Add(e);
        }
        return g;
    }

    /// <summary>En rad i en innstilling: teksten til venstre, valget til høyre, strek under.</summary>
    public static Border Linje(UIElement innhold, bool strek = true, double luft = 9) => new()
    {
        Child = innhold, Padding = new Thickness(0, luft, 0, luft), BorderBrush = Skille, BorderThickness = new Thickness(0, 0, 0, strek ? 1 : 0),
    };

    public static T Med<T>(this T e, double v = 0, double o = 0, double h = 0, double n = 0) where T : FrameworkElement
    {
        e.Margin = new Thickness(v, o, h, n);
        return e;
    }

    public static T Navn<T>(this T e, string navn, bool hjelp = false) where T : UIElement
    {
        AutomationProperties.SetName(e, navn);
        if (hjelp) ToolTipService.SetToolTip(e, navn);
        return e;
    }

    public static T Plass<T>(this T e, HorizontalAlignment h, VerticalAlignment v = VerticalAlignment.Center) where T : FrameworkElement
    {
        (e.HorizontalAlignment, e.VerticalAlignment) = (h, v);
        return e;
    }

    // ---- Knapper ----

    public static Button Knapp(string tekst, Action? trykk, string? ikon = null, Stil stil = Stil.Ramme, string? hjelp = null, bool pil = false, double str = 13)
    {
        var b = new Button
        {
            Padding = tekst.Length == 0 ? new Thickness(7, 5, 7, 5) : new Thickness(10, 4, 10, 5), MinHeight = 28, MinWidth = 0, CornerRadius = new CornerRadius(5), FontSize = str,
            VerticalAlignment = VerticalAlignment.Center,
        };
        Farg(b, stil);
        Innhold(b, tekst, ikon, pil);
        if (tekst.Length == 0 && hjelp != null) b.Navn(hjelp, hjelp: true);
        else if (hjelp != null) ToolTipService.SetToolTip(b, hjelp);
        if (trykk != null) b.Click += (_, _) => trykk();
        return b;
    }

    /// <summary>Bytter teksten og ikonet i en knapp.</summary>
    public static void Innhold(Button b, string tekst, string? ikon = null, bool pil = false)
    {
        FrameworkElement? i = ikon == null ? null : Ikon(ikon, tekst.Length == 0 ? 15 : ikon is "pluss" or "tilbake" or "hake" ? 12 : 14, b.Foreground);
        if (tekst.Length == 0) { b.Content = i; return; }
        TextBlock t = T(tekst, b.FontSize, b.Foreground);
        UIElement? p = pil ? Ikon("ned", 9, b.Foreground).Med(0, 2) : null;
        b.Content = (i, p) switch
        {
            (null, null) => t,
            (null, _) => Kolonner("*a", 6, t, p),
            (_, null) => Kolonner("a*", 6, i, t),
            _ => Kolonner("a*a", 6, i, t, p),
        };
        b.Navn(tekst);
    }

    /// <summary>Fargene i en knapp. Kalles én gang per knapp: WinUI tåler ikke at en farge i ressursene byttes ut.</summary>
    public static void Farg(Button b, Stil stil, Brush? egenBak = null, Brush? egenOver = null, Brush? egenRamme = null)
    {
        (Brush bak, Brush over, Brush ned, Brush ramme, Brush tekst) = stil switch
        {
            Stil.Hoved => (Aksent, P(0x24AE82), P(0x198A66), Klar, Hvit),
            Stil.Topp => (Klar, (Brush)P(0x9FE1CB, 0.12), P(0x9FE1CB, 0.06), Toppramme, Topptekst),
            Stil.Ren => (Klar, Over, Trykket, Klar, Tekst),
            Stil.Lenke => (Klar, P(0x5DCAA5, 0.12), P(0x5DCAA5, 0.06), Klar, Topptekst),
            _ => (Klar, Over, Trykket, Ramme, Tekst),
        };
        (bak, over, ned, ramme) = (egenBak ?? bak, egenOver ?? egenBak ?? over, egenOver ?? egenBak ?? ned, egenRamme ?? ramme);
        (b.Background, b.Foreground, b.BorderBrush, b.BorderThickness) = (bak, tekst, ramme, new Thickness(1));
        ResourceDictionary r = b.Resources;
        r["ButtonBackground"] = bak;
        r["ButtonBackgroundPointerOver"] = over;
        r["ButtonBackgroundPressed"] = ned;
        r["ButtonBackgroundDisabled"] = stil == Stil.Hoved ? P(0x1D9E75, 0.35) : bak;
        r["ButtonBorderBrushPointerOver"] = r["ButtonBorderBrushPressed"] = r["ButtonBorderBrushDisabled"] = ramme;
        r["ButtonForegroundPointerOver"] = r["ButtonForegroundPressed"] = tekst;
    }

    /// <summary>Knapp med bare ikon og uten ramme.</summary>
    public static Button Ikonknapp(string ikon, string navn, Action? trykk, Brush? farge = null, double str = 16)
    {
        Button b = Knapp("", trykk, null, Stil.Ren, navn);
        b.Content = Ikon(ikon, str, farge ?? Graa);
        return b;
    }

    /// <summary>To eller flere likestilte valg der ett er valgt, som «Dempet Normal Hevet».</summary>
    public static StackPanel Velger<V>(IEnumerable<(V Verdi, string Navn)> valg, V valgt, Action<V> velg, string hva)
    {
        StackPanel p = Rad(8);
        foreach (var (verdi, navn) in valg)
        {
            bool paa = EqualityComparer<V>.Default.Equals(verdi, valgt);
            Button b = Knapp(navn, () => velg(verdi), null, paa ? Stil.Hoved : Stil.Ramme);
            b.Navn(hva + ": " + navn + (paa ? ", valgt" : ""));
            p.Children.Add(b);
        }
        return p;
    }

    public static ToggleSwitch Bryter(bool paa, string navn, Action<bool> bytt)
    {
        var s = new ToggleSwitch { IsOn = paa, OnContent = "", OffContent = "", MinWidth = 0, Margin = new Thickness(0, -6, -8, -6) };
        s.Navn(navn);
        s.Toggled += (_, _) => bytt(s.IsOn);
        return s;
    }

    /// <summary>Den lille grønne kapselen «+20».</summary>
    public static Border Kapsel(string tekst, bool fylt = false, Brush? farge = null) => new()
    {
        Background = fylt ? Aksent : Felt, CornerRadius = new CornerRadius(9), Padding = new Thickness(8, 1, 8, 2), VerticalAlignment = VerticalAlignment.Center,
        Child = T(tekst, 12, farge ?? (fylt ? Hvit : Topptekst)),
    };

    // ---- Skrivefelt ----

    public static TextBox Skrivefelt(string plassholder, string tekst = "", bool flere = false, bool iToppen = false)
    {
        var f = new TextBox
        {
            PlaceholderText = plassholder, Text = tekst, TextWrapping = flere ? TextWrapping.Wrap : TextWrapping.NoWrap, AcceptsReturn = flere, FontSize = 14,
            CornerRadius = new CornerRadius(5), MinHeight = 32, IsSpellCheckEnabled = !iToppen,
        };
        f.Navn(plassholder);
        Feltfarger(f, iToppen ? Felt : P(0x242427), iToppen ? Topptekst : Graa, iToppen ? Klar : P(0x3A3A3D));
        return f;
    }

    public static void Feltfarger(Control f, Brush bak, Brush plass, Brush ramme)
    {
        ResourceDictionary r = f.Resources;
        r["TextControlBackground"] = r["TextControlBackgroundPointerOver"] = r["TextControlBackgroundFocused"] = bak;
        r["TextControlBorderBrush"] = r["TextControlBorderBrushPointerOver"] = ramme;
        r["TextControlBorderBrushFocused"] = Lys;
        r["TextControlPlaceholderForeground"] = r["TextControlPlaceholderForegroundPointerOver"] = r["TextControlPlaceholderForegroundFocused"] = plass;
    }

    // ---- Menyer ----

    public static MenuFlyout Meny(FlyoutPlacementMode plass = FlyoutPlacementMode.BottomEdgeAlignedLeft) => new() { Placement = plass };

    public static MenuFlyoutItem Punkt(this IList<MenuFlyoutItemBase> m, string tekst, Action trykk, string? ikon = null, string? tast = null)
    {
        var p = new MenuFlyoutItem { Text = tekst };
        if (ikon != null && Glyf(ikon) is string g) p.Icon = new FontIcon { Glyph = g };
        if (tast != null) p.KeyboardAcceleratorTextOverride = tast;
        p.Click += (_, _) => trykk();
        m.Add(p);
        return p;
    }

    public static void Strek(this IList<MenuFlyoutItemBase> m)
    {
        if (m.Count > 0 && m[^1] is not MenuFlyoutSeparator) m.Add(new MenuFlyoutSeparator());
    }

    public static MenuFlyoutSubItem Under(this IList<MenuFlyoutItemBase> m, string tekst, string? ikon = null)
    {
        var u = new MenuFlyoutSubItem { Text = tekst };
        if (ikon != null && Glyf(ikon) is string g) u.Icon = new FontIcon { Glyph = g };
        m.Add(u);
        return u;
    }

    /// <summary>Et punkt som ikke kan trykkes: overskrift i en meny.</summary>
    public static void Tittel(this IList<MenuFlyoutItemBase> m, string tekst) => m.Add(new MenuFlyoutItem { Text = tekst, IsEnabled = false });

    // ---- Ikoner ----

    private static readonly Dictionary<string, string> Glyfer = new()
    {
        ["innstillinger"] = "\uE713", ["oppdater"] = "\uE72C", ["pluss"] = "\uE710", ["mikrofon"] = "\uE720", ["ned"] = "\uE70D", ["opp"] = "\uE70E", ["hoyre"] = "\uE76C",
        ["sok"] = "\uE721", ["hake"] = "\uE73E", ["tilbake"] = "\uE72B", ["mer"] = "\uE712", ["blyant"] = "\uE70F", ["lukk"] = "\uE711", ["slett"] = "\uE74D", ["angre"] = "\uE7A7",
        ["hus"] = "\uE80F", ["telefon"] = "\uE717", ["pilned"] = "\uE74B", ["pilopp"] = "\uE74A", ["pilhoyre"] = "\uE72A", ["lenke"] = "\uE71B", ["vedlegg"] = "\uE723",
        ["person"] = "\uE77B", ["epost"] = "\uE715", ["kalender"] = "\uE787", ["klokke"] = "\uE823", ["stjerne"] = "\uE735", ["mappe"] = "\uE8B7", ["maane"] = "\uE708",
        ["dokument"] = "\uE8A5", ["bilde"] = "\uEB9F", ["spill"] = "\uE7FC", ["liste"] = "\uEA37", ["venter"] = "\uE916", ["ferdig"] = "\uE930", ["sorter"] = "\uE8CB", ["kopier"] = "\uE8C8",
        ["del"] = "\uE8C6", ["ja"] = "\uE8E1", ["nei"] = "\uE8E0", ["gjenta"] = "\uE8EE", ["kontakt"] = "\uE8FA", ["ut"] = "\uE8A7", ["flagg"] = "\uE7C1", ["visk"] = "\uE75C", ["bland"] = "\uE8B1",
        ["enter"] = "\uE751", ["tilbaketast"] = "\uE750", ["bue"] = "\uE72D", ["logginn"] = "\uE77B", ["fly"] = "\uE709", ["kurvglyf"] = "\uE7BF",
    };

    // Strektegninger fra Tabler Icons (MIT), de samme som i skissen
    private static readonly Dictionary<string, string> Baner = new()
    {
        ["oppvask"] = "M19 3 v12 h-5 c-.023 -3.681 .184 -7.406 5 -12 z M19 15 v6 h-1 v-3 M8 4 v17 M5 4 v3 a3 3 0 1 0 6 0 v-3",
        ["klesvask"] = "M15 4 l6 2 v5 h-3 v8 a1 1 0 0 1 -1 1 h-10 a1 1 0 0 1 -1 -1 v-8 h-3 v-5 l6 -2 a3 3 0 0 0 6 0",
        ["soppel"] = "M4 7 h16 M10 11 v6 M14 11 v6 M5 7 l1 12 a2 2 0 0 0 2 2 h8 a2 2 0 0 0 2 -2 l1 -12 M9 7 v-3 a1 1 0 0 1 1 -1 h4 a1 1 0 0 1 1 1 v3",
        ["fontene"] = "M7.5 19.42 c2.6 2.1 6.4 2.1 9 0 c2.6 -2.1 3.26 -5.7 1.57 -8.54 l-4.9 -7.26 c-.42 -.63 -1.29 -.8 -1.93 -.4 a1.38 1.38 0 0 0 -.41 .4 l-4.9 7.26 c-1.7 2.84 -1.03 6.44 1.57 8.54 z",
        ["gnist"] = "M16 18 a2 2 0 0 1 2 2 a2 2 0 0 1 2 -2 a2 2 0 0 1 -2 -2 a2 2 0 0 1 -2 2 z M16 6 a2 2 0 0 1 2 2 a2 2 0 0 1 2 -2 a2 2 0 0 1 -2 -2 a2 2 0 0 1 -2 2 z M9 18 a6 6 0 0 1 6 -6 a6 6 0 0 1 -6 -6 a6 6 0 0 1 -6 6 a6 6 0 0 1 6 6 z",
        ["kurv"] = "M4 19 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0 M15 19 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0 M17 17 h-11 v-14 h-2 M6 5 l14 1 l-1 7 h-13",
        ["tog"] = "M21 13 c0 -3.87 -3.37 -7 -10 -7 h-8 M3 15 h16 a2 2 0 0 0 2 -2 M3 6 v5 h17.5 M3 11 v4 M8 11 v-5 M13 11 v-4.5 M3 19 h18",
        ["deler"] = "M6 4 h12 a2 2 0 0 1 2 2 v12 a2 2 0 0 1 -2 2 h-12 a2 2 0 0 1 -2 -2 v-12 a2 2 0 0 1 2 -2 M12 4 v16",
    };

    // Navnene motoren bruker (Apples symboler) oversatt til våre
    private static readonly Dictionary<string, string> Apple = new()
    {
        ["fork.knife"] = "oppvask", ["washer.fill"] = "klesvask", ["trash.fill"] = "soppel", ["drop.fill"] = "fontene", ["tshirt.fill"] = "klesvask", ["sparkles"] = "gnist",
        ["pencil"] = "blyant", ["square.split.2x1"] = "deler", ["moon"] = "maane", ["xmark"] = "lukk", ["checkmark"] = "hake", ["checkmark.circle"] = "ferdig",
        ["checkmark.circle.fill"] = "ferdig", ["plus.circle"] = "pluss", ["arrow.right.circle"] = "pilhoyre", ["calendar.badge.checkmark"] = "kalender", ["star.fill"] = "stjerne",
    };

    public static string Fra(string? apple) => apple != null && Apple.TryGetValue(apple, out string? n) ? n : apple != null && Glyfer.ContainsKey(apple) ? apple : "ferdig";

    public static string? Glyf(string navn) => Glyfer.GetValueOrDefault(navn switch { "kurv" => "kurvglyf", "soppel" => "slett", _ => navn });

    public static FrameworkElement Ikon(string navn, double str, Brush farge)
    {
        if (!Baner.TryGetValue(navn, out string? bane))
            return new FontIcon { Glyph = Glyfer.GetValueOrDefault(navn, "\uE930"), FontSize = str, Foreground = farge, IsTextScaleFactorEnabled = false };
        var tegning = new Path
        {
            Data = (Geometry)XamlBindingHelper.ConvertValue(typeof(Geometry), bane), Stroke = farge, StrokeThickness = 1.9, StrokeStartLineCap = PenLineCap.Round,
            StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round,
        };
        return new Viewbox { Width = str + 2, Height = str + 2, Child = new Grid { Width = 24, Height = 24, Children = { tegning } }, VerticalAlignment = VerticalAlignment.Center };
    }

    /// <summary>En spinnende grønn ring: Claude jobber.</summary>
    public static ProgressRing Spinner(double str = 16) => new() { IsActive = true, Width = str, Height = str, MinWidth = 0, MinHeight = 0, Foreground = Lys, VerticalAlignment = VerticalAlignment.Center };

    /// <summary>
    /// Bytter innholdet i et panel uten å tegne det som er likt, på nytt. Da beholder feltene fokus og teksten, og det som er i
    /// bevegelse, fortsetter. Lik nøkkel og lik signatur = samme element.
    /// </summary>
    public static void Bytt(Panel panel, Dictionary<string, (string Sig, UIElement E)> kjent, IReadOnlyList<Bit> nye)
    {
        var skal = new List<UIElement>(nye.Count);
        var behold = new HashSet<string>();
        foreach (Bit b in nye)
        {
            if (!behold.Add(b.Nokkel)) continue;
            if (!kjent.TryGetValue(b.Nokkel, out var k) || k.Sig != b.Sig)
            {
                if (k.E != null) panel.Children.Remove(k.E);
                kjent[b.Nokkel] = k = (b.Sig, b.Lag());
            }
            skal.Add(k.E);
        }
        foreach (string nokkel in kjent.Keys.Where(n => !behold.Contains(n)).ToList())
        {
            panel.Children.Remove(kjent[nokkel].E);
            kjent.Remove(nokkel);
        }
        for (int i = 0; i < skal.Count; i++)
        {
            if (i < panel.Children.Count && ReferenceEquals(panel.Children[i], skal[i])) continue;
            int fra = panel.Children.IndexOf(skal[i]);
            if (fra >= 0) panel.Children.Move((uint)fra, (uint)i);
            else panel.Children.Insert(i, skal[i]);
        }
        while (panel.Children.Count > skal.Count) panel.Children.RemoveAt(panel.Children.Count - 1);
    }
}

/// <summary>En del av en side. Tegnes bare på nytt når signaturen er endret.</summary>
internal sealed record Bit(string Nokkel, string Sig, Func<UIElement> Lag);

/// <summary>Bevegelse i kode. Er animasjoner slått av i Windows, hopper alt rett til slutten.</summary>
internal static class Bevegelse
{
    /// <summary>Slås av når prøvemodus tar bilder.</summary>
    public static bool Av { get; set; }
    public static bool Paa => !Av && Animasjon.Paa;

    /// <summary>Kaller <paramref name="sett"/> fra <paramref name="fra"/> til <paramref name="til"/>. Svaret stopper den.</summary>
    public static Action Kjor(double fra, double til, int ms, Action<double> sett, Action? ferdig = null)
    {
        if (!Paa || ms <= 0)
        {
            sett(til);
            ferdig?.Invoke();
            return () => { };
        }
        var klokke = System.Diagnostics.Stopwatch.StartNew();
        bool slutt = false;
        void Steg(object? s, object e)
        {
            double k = Math.Min(1, klokke.ElapsedMilliseconds / (double)ms), mykt = 1 - Math.Pow(1 - k, 3);
            if (k >= 1) Stopp();
            Appvert.Vern("Animasjon", () => { sett(fra + (til - fra) * mykt); if (k >= 1) ferdig?.Invoke(); });
        }
        void Stopp()
        {
            if (slutt) return;
            slutt = true;
            CompositionTarget.Rendering -= Steg;
        }
        sett(fra);
        CompositionTarget.Rendering += Steg;
        return Stopp;
    }

    /// <summary>Etter en stund, på vindustråden. Svaret avlyser.</summary>
    public static Action Om(double sekunder, Action gjor)
    {
        DispatcherQueueTimer t = DispatcherQueue.GetForCurrentThread().CreateTimer();
        t.Interval = TimeSpan.FromSeconds(sekunder);
        t.IsRepeating = false;
        t.Tick += (_, _) => Appvert.Vern("Gjøremål", gjor);
        t.Start();
        return t.Stop;
    }

    public static void Inn(UIElement e, double fraY = 8) { if (Paa) Animasjon.TonInn(e, fraY); }
    public static void Sprett(FrameworkElement e) { if (Paa) Animasjon.Sprett(e); }
}

/// <summary>Hjemme-ringen, og ringen på innboksene.</summary>
internal sealed class Ring : Grid
{
    private readonly Path _bue;
    private readonly double _r, _midt;
    private double _andel = -1;
    private Action? _stopp;
    public TextBlock Tekst { get; }

    public Ring(double str, double tykkelse, string tekst)
    {
        Width = Height = str;
        _midt = str / 2;
        _r = (str - tykkelse) / 2;
        Children.Add(new Ellipse { Stroke = Ui.Spor, StrokeThickness = tykkelse });
        Children.Add(_bue = new Path { Stroke = Ui.Lys, StrokeThickness = tykkelse, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round });
        Tekst = Ui.T(tekst, 11, Ui.Hvit).Plass(HorizontalAlignment.Center);
        Children.Add(Tekst);
    }

    public void Sett(double andel)
    {
        andel = Math.Clamp(andel, 0, 1);
        if (andel == _andel) return;
        double fra = Math.Max(0, _andel);
        _andel = andel;
        _stopp?.Invoke();
        _stopp = Bevegelse.Kjor(fra, andel, 700, Tegn);
    }

    private void Tegn(double a)
    {
        if (a <= 0) { _bue.Data = null; return; }
        if (a >= 0.999)
        {
            _bue.Data = new EllipseGeometry { Center = new(_midt, _midt), RadiusX = _r, RadiusY = _r };
            return;
        }
        double v = a * 2 * Math.PI;
        var f = new PathFigure { StartPoint = new(_midt, _midt - _r) };
        f.Segments.Add(new ArcSegment { Point = new(_midt + _r * Math.Sin(v), _midt - _r * Math.Cos(v)), Size = new(_r, _r), IsLargeArc = a > 0.5, SweepDirection = SweepDirection.Clockwise });
        _bue.Data = new PathGeometry { Figures = { f } };
    }
}

/// <summary>Stripa under det store tallet.</summary>
internal sealed class Stripe : Grid
{
    private readonly Border _fyll = new() { Background = Ui.Lys, CornerRadius = new CornerRadius(4), HorizontalAlignment = HorizontalAlignment.Left };
    private double _andel = -1, _vist;
    private Action? _stopp;

    public Stripe(double hoyde = 8)
    {
        Height = hoyde;
        Background = Ui.Spor;
        CornerRadius = new CornerRadius(hoyde / 2);
        Children.Add(_fyll);
        SizeChanged += (_, _) => Tegn(_vist);
    }

    public void Sett(double andel, double? fra = null)
    {
        andel = Math.Clamp(andel, 0, 1);
        if (andel == _andel && fra == null) return;
        double start = fra ?? Math.Max(0, _andel);
        _andel = andel;
        _stopp?.Invoke();
        _stopp = Bevegelse.Kjor(start, andel, 900, Tegn);
    }

    private void Tegn(double a)
    {
        _vist = a;
        _fyll.Width = a <= 0 ? 0 : Math.Max(Height, ActualWidth * a);
    }
}
