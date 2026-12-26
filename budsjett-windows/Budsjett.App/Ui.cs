using System.Globalization;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Input;
using Windows.UI;

namespace Budsjett.Win
{
    /// <summary>
    /// Byggeklossene alle sidene er laget av: farger, tekst, knapper, rader og felt etter skissen (26.12.2026). Alt som ser
    /// likt ut, kommer herfra, så det blir likt.
    /// </summary>
    internal static class Ui
    {
        /// <summary>Luft på hver side av radene.</summary>
        public const double Kant = 28;

        public static readonly FontFamily Serif = new FontFamily("Georgia");
        private static readonly Dictionary<uint, SolidColorBrush> Pensler = new Dictionary<uint, SolidColorBrush>();

        // ---- Farger ----

        public static Color C(uint rgb) => ColorHelper.FromArgb(255, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);

        public static SolidColorBrush Pensel(uint rgb)
        {
            if (!Pensler.TryGetValue(rgb, out SolidColorBrush? p))
            {
                Pensler[rgb] = p = new SolidColorBrush(C(rgb));
            }
            return p;
        }

        public static Brush Hvit => Pensel(0xEDEDED);
        public static Brush Graa => Pensel(0xA5A5A8);
        public static Brush Linje => Pensel(0x2A2A2C);
        public static Brush Toppfarge => Pensel(0x042C53);
        public static Brush Topptekst => Pensel(0xB5D4F4);
        public static Brush Toppramme => Pensel(0x2B5B8C);
        public static Brush Blaa => Pensel(0x2172F2);
        public static Brush Lenke => Pensel(0x85B7EB);
        public static Brush Flate => Pensel(0x232325);
        public static Brush Bakgrunn => Pensel(0x1A1A1B);
        public static readonly Brush Gjennomsiktig = new SolidColorBrush(Colors.Transparent);

        /// <summary>Aldri rødt: det som må ses på, er oransje.</summary>
        public static Brush Farge(Fargetone t) => t switch
        {
            Fargetone.Dempet => Graa,
            Fargetone.Gronn => Pensel(0x97C459),
            Fargetone.Gul => Pensel(0xE8C268),
            Fargetone.Oransje => Pensel(0xF2A65A),
            Fargetone.Lilla => Pensel(0xC3AEF5),
            _ => Hvit,
        };

        private static (uint Bunn, uint Tekst)? Pillefarge(Fargetone t) => t switch
        {
            Fargetone.Gronn => (0x27500A, 0xEAF3DE),
            Fargetone.Gul => (0x574208, 0xFBF0CF),
            Fargetone.Oransje => (0x6E3A0A, 0xFFE9D3),
            Fargetone.Lilla => (0x43327A, 0xEDE7FF),
            _ => null,
        };

        // ---- Tekst ----

        /// <summary>Vanlig tekst. Brytes når det ikke er plass, kuttes aldri.</summary>
        public static TextBlock Tekst(string? tekst, double str = 14, Brush? farge = null, bool fet = false) => new TextBlock
        {
            Text = tekst ?? "",
            FontSize = str,
            Foreground = farge ?? Hvit,
            FontWeight = fet ? FontWeights.SemiBold : FontWeights.Normal,
            TextWrapping = TextWrapping.Wrap,
            VerticalAlignment = VerticalAlignment.Center,
        };

        public static TextBlock Liten(string? tekst, Brush? farge = null) => Tekst(tekst, 12, farge ?? Graa);

        public static TextBlock Overskrift(string tekst, double str = 25, Brush? farge = null)
        {
            TextBlock t = Tekst(tekst, str, farge);
            t.FontFamily = Serif;
            AutomationProperties.SetHeadingLevel(t, str > 20 ? Microsoft.UI.Xaml.Automation.Peers.AutomationHeadingLevel.Level1 : Microsoft.UI.Xaml.Automation.Peers.AutomationHeadingLevel.Level2);
            return t;
        }

        /// <summary>Et beløp: like brede siffer, høyrestilt, og aldri på to linjer.</summary>
        public static TextBlock Tall(string? tekst, Brush? farge = null, double str = 14, bool fet = false)
        {
            TextBlock t = Tekst(tekst, str, farge, fet);
            Tabell(t);
            return t;
        }

        public static void Tabell(TextBlock t)
        {
            t.TextWrapping = TextWrapping.NoWrap;
            t.TextAlignment = TextAlignment.Right;
            t.HorizontalAlignment = HorizontalAlignment.Right;
            Typography.SetNumeralAlignment(t, FontNumeralAlignment.Tabular);
        }

        /// <summary>
        /// Beløpet i en farget pille. Pilla stikker litt utenfor kolonnen, så sifrene står rett under tallene uten pille.
        /// </summary>
        public static FrameworkElement Pille(string tekst, Fargetone tone)
        {
            if (Pillefarge(tone) is not { } f)
            {
                return Tall(tekst, tone == Fargetone.Dempet ? Graa : Hvit);
            }
            return new Border
            {
                Background = Pensel(f.Bunn),
                CornerRadius = new CornerRadius(11),
                Padding = new Thickness(10, 1, 10, 2),
                Margin = new Thickness(0, 0, -10, 0),
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center,
                Child = Tall(tekst, Pensel(f.Tekst)),
            };
        }

        /// <summary>En liten etikett: «Skjult», «beta», «Forslag».</summary>
        public static FrameworkElement Merke(string tekst, Fargetone tone = Fargetone.Dempet)
        {
            var f = Pillefarge(tone) ?? (0x333336u, 0xD0D0D3u);
            return new Border
            {
                Background = Pensel(f.Item1),
                CornerRadius = new CornerRadius(9),
                Padding = new Thickness(8, 1, 8, 2),
                VerticalAlignment = VerticalAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Left,
                Child = Tekst(tekst, 12, Pensel(f.Item2)),
            };
        }

        // ---- Oppsett ----

        public static StackPanel Rad(double luft, params UIElement?[] barn) => Panel(Orientation.Horizontal, luft, barn);

        public static StackPanel Stabel(double luft, params UIElement?[] barn) => Panel(Orientation.Vertical, luft, barn);

        private static StackPanel Panel(Orientation retning, double luft, UIElement?[] barn)
        {
            var p = new StackPanel { Orientation = retning, Spacing = luft };
            foreach (UIElement? b in barn)
            {
                if (b != null)
                {
                    p.Children.Add(b);
                }
            }
            return p;
        }

        /// <summary>Etter hverandre, på flere linjer når det ikke er plass.</summary>
        public static Flytpanel Flyt(params UIElement?[] barn)
        {
            var p = new Flytpanel { Mellomrom = 8, Linjeavstand = 8, Midtstilt = true, VerticalAlignment = VerticalAlignment.Center };
            foreach (UIElement? b in barn)
            {
                if (b != null)
                {
                    p.Children.Add(b);
                }
            }
            return p;
        }

        /// <summary>Kolonner. Bredde under null er en andel av det som er igjen, og null er så bred som innholdet.</summary>
        public static Grid Kolonner(double luft, double[] bredder, params UIElement?[] barn)
        {
            var g = new Grid { ColumnSpacing = luft };
            foreach (double b in bredder)
            {
                g.ColumnDefinitions.Add(new ColumnDefinition
                {
                    Width = b < 0 ? new GridLength(-b, GridUnitType.Star) : b == 0 ? GridLength.Auto : new GridLength(b),
                });
            }
            for (int i = 0; i < barn.Length; i++)
            {
                if (barn[i] is FrameworkElement e)
                {
                    Grid.SetColumn(e, i);
                    g.Children.Add(e);
                }
            }
            return g;
        }

        public static T Med<T>(this T e, Action<T> gjor)
        {
            gjor(e);
            return e;
        }

        public static T Marg<T>(this T e, double v, double t, double h, double b) where T : FrameworkElement
        {
            e.Margin = new Thickness(v, t, h, b);
            return e;
        }

        /// <summary>En rad i en liste: luft, strek under og fast minstehøyde.</summary>
        public static Border Listerad(UIElement innhold, double over = 8) => new Border
        {
            BorderBrush = Linje,
            BorderThickness = new Thickness(0, 0, 0, 1),
            Padding = new Thickness(Kant, over, Kant, over),
            MinHeight = 44,
            Child = innhold,
        };

        /// <summary>
        /// En rad som åpner noe. Hele raden er knappen. <paramref name="hoyre"/> er knapper ved siden av, utenfor selve raden.
        /// </summary>
        public static Border Knapperad(UIElement innhold, string navn, Action trykk, UIElement? hoyre = null, string? hjelp = null)
        {
            var knapp = new Button
            {
                Content = innhold,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                VerticalContentAlignment = VerticalAlignment.Center,
                Background = Gjennomsiktig,
                BorderThickness = new Thickness(0),
                CornerRadius = new CornerRadius(0),
                Padding = new Thickness(Kant, 8, hoyre == null ? Kant : 12, 8),
                UseSystemFocusVisuals = true,
                FocusVisualMargin = new Thickness(2),
            };
            Navn(knapp, navn, hjelp);
            knapp.Click += (_, _) => trykk();
            FrameworkElement alt = knapp;
            if (hoyre != null)
            {
                Grid g = Kolonner(0, new double[] { -1, 0 }, knapp, hoyre);
                ((FrameworkElement)hoyre).Margin = new Thickness(0, 6, Kant, 6);
                ((FrameworkElement)hoyre).VerticalAlignment = VerticalAlignment.Center;
                alt = g;
            }
            return new Border { BorderBrush = Linje, BorderThickness = new Thickness(0, 0, 0, 1), MinHeight = 44, Child = alt };
        }

        /// <summary>Overskriften over en gruppe rader, med summen til høyre.</summary>
        public static Border Gruppe(string navn, string? hoyre = null, UIElement? knapper = null) => new Border
        {
            Padding = new Thickness(Kant, 22, Kant, 8),
            BorderBrush = Linje,
            BorderThickness = new Thickness(0, 0, 0, 1),
                        // Uten knapp er det ingen kolonne til den: ellers sto summen til venstre for beløpene under
            Child = knapper == null
                ? Kolonner(12, new double[] { -1, 0 }, Overskrift(navn, 16, Topptekst), hoyre == null ? null : Tall(hoyre))
                : Kolonner(12, new double[] { -1, 0, 0 }, Overskrift(navn, 16, Topptekst), hoyre == null ? null : Tall(hoyre), knapper),
        };

        /// <summary>Forklarende tekst med samme luft som radene.</summary>
        public static TextBlock Avsnitt(string tekst, double over = 10, double under = 10)
        {
            TextBlock t = Tekst(tekst, 13, Graa).Marg(Kant, over, Kant, under);
            t.MaxWidth = 720;
            t.HorizontalAlignment = HorizontalAlignment.Left;
            return t;
        }

        /// <summary>Tom liste: hva som mangler, og hva som skjer videre.</summary>
        public static FrameworkElement Tomt(string tittel, string? tekst = null, UIElement? knapp = null)
        {
            StackPanel s = Stabel(8, Tekst(tittel, 16), tekst == null ? null : Tekst(tekst, 13, Graa).Med(t => t.MaxWidth = 520), knapp);
            s.Margin = new Thickness(Kant, 28, Kant, 28);
            s.HorizontalAlignment = HorizontalAlignment.Left;
            return s;
        }

        /// <summary>Venter på svar, eller «Prøv igjen» når hentingen feilet.</summary>
        public static FrameworkElement Venter(Side side)
        {
            if (side.HentingFeilet)
            {
                return Tomt("Fikk ikke hentet dette", "Meldingen øverst sier hvorfor.", Knapp("Prøv igjen", () => side.Lager.Kjor(side.LastAsync)));
            }
            return new ProgressRing { IsActive = true, Width = 28, Height = 28, Foreground = Lenke, Margin = new Thickness(Kant, 32, Kant, 32), HorizontalAlignment = HorizontalAlignment.Left };
        }

        /// <summary>Tallene er fra en annen måned enn den i tittelen. Ingenting kan endres før de riktige er her.</summary>
        public static FrameworkElement HenterManeden(Lager l)
        {
            string maned = Fmt.ManedLiten(l.Maned);
            StackPanel r = l.ManedFeilet
                ? Rad(12, Tekst($"Tallene for {maned} er ikke hentet", 16, Farge(Fargetone.Oransje)), Toppknapp("Prøv igjen", () => l.Kjor(l.LastAsync), "\uE72C"))
                : Rad(12, new ProgressRing { IsActive = true, Width = 20, Height = 20, Foreground = Hvit }, Tekst($"Henter tallene for {maned}", 16, Hvit));
            r.MinHeight = 52;
            return r;
        }

        // ---- Knapper ----

        public static void Navn(FrameworkElement e, string navn, string? hjelp = null)
        {
            AutomationProperties.SetName(e, navn);
            AutomationProperties.SetAutomationId(e, navn);
            if (hjelp != null)
            {
                ToolTipService.SetToolTip(e, hjelp);
            }
        }

        private static UIElement Innhold(string? glyf, string? tekst, bool pil, bool fet) => Rad(8,
            glyf == null ? null : new FontIcon { Glyph = glyf, FontSize = 13 },
            tekst == null ? null : new TextBlock { Text = tekst, FontWeight = fet ? FontWeights.SemiBold : FontWeights.Normal, TextWrapping = TextWrapping.Wrap },
            pil ? new FontIcon { Glyph = "\uE70D", FontSize = 10, Margin = new Thickness(0, 2, 0, 0) } : null);

        /// <summary>Vanlig knapp på den mørke flaten.</summary>
        public static Button Knapp(string tekst, Action? trykk = null, string? glyf = null, bool pil = false, string? hjelp = null, bool paa = true)
        {
            var k = new Button { Content = Innhold(glyf, tekst, pil, false), IsEnabled = paa, VerticalAlignment = VerticalAlignment.Center };
            Navn(k, tekst, hjelp);
            if (trykk != null)
            {
                k.Click += (_, _) => trykk();
            }
            return k;
        }

        /// <summary>Den ene viktigste knappen på siden, i blått.</summary>
        public static Button Hovedknapp(string tekst, Action? trykk = null, string? glyf = null, bool pil = false, string? hjelp = null, bool paa = true)
        {
            Button k = Knapp(tekst, trykk, glyf, pil, hjelp, paa);
            k.Content = Innhold(glyf, tekst, pil, true);
            k.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            k.MinHeight = 34;
            return k;
        }

        /// <summary>Knapp i den blå toppen: tynn ramme, lys tekst.</summary>
        public static Button Toppknapp(string? tekst, Action? trykk = null, string? glyf = null, bool pil = false, string? hjelp = null, string? navn = null, bool paa = true)
        {
            var k = new Button
            {
                Content = Innhold(glyf, tekst, pil, false),
                Background = Gjennomsiktig,
                BorderBrush = Toppramme,
                Foreground = Topptekst,
                CornerRadius = new CornerRadius(5),
                MinHeight = 34,
                MinWidth = 38,
                IsEnabled = paa,
            };
            Navn(k, navn ?? tekst ?? hjelp ?? "", hjelp);
            if (trykk != null)
            {
                k.Click += (_, _) => trykk();
            }
            return k;
        }

        /// <summary>Bare et ikon, uten ramme.</summary>
        public static Button Ikonknapp(string glyf, string navn, Action? trykk = null, Brush? farge = null)
        {
            var k = new Button
            {
                Content = new FontIcon { Glyph = glyf, FontSize = 14 },
                Width = 34,
                Height = 32,
                Padding = new Thickness(0),
                Background = Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Foreground = farge ?? Graa,
                VerticalAlignment = VerticalAlignment.Center,
            };
            Navn(k, navn, navn);
            if (trykk != null)
            {
                k.Click += (_, _) => trykk();
            }
            return k;
        }

        /// <summary>Tekst som kan trykkes, uten ramme.</summary>
        public static Button Lenkeknapp(string tekst, Action? trykk = null, Brush? farge = null, double str = 13, string? hjelp = null)
        {
            var k = new Button
            {
                Content = Tekst(tekst, str, farge ?? Lenke),
                Background = Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(4, 2, 4, 2),
                Margin = new Thickness(-4, 0, 0, 0),
                VerticalAlignment = VerticalAlignment.Center,
            };
            Navn(k, tekst, hjelp);
            if (trykk != null)
            {
                k.Click += (_, _) => trykk();
            }
            return k;
        }

        /// <summary>Noen få valg ved siden av hverandre. Det valgte er blått.</summary>
        public static FrameworkElement Valg(string navn, IEnumerable<string> valg, int valgt, Action<int> velg)
        {
            Flytpanel p = Flyt();
            p.Mellomrom = 4;
            p.Linjeavstand = 4;
            int nr = 0;
            foreach (string v in valg)
            {
                int denne = nr++;
                var k = new ToggleButton { Content = v, IsChecked = denne == valgt, MinHeight = 32 };
                Navn(k, v);
                AutomationProperties.SetHelpText(k, navn);
                k.Click += (_, _) =>
                {
                    // Det valgte kan ikke slås av, bare byttes
                    foreach (ToggleButton b in p.Children.OfType<ToggleButton>())
                    {
                        b.IsChecked = ReferenceEquals(b, k);
                    }
                    if (denne != valgt)
                    {
                        valgt = denne;
                        velg(denne);
                    }
                };
                p.Children.Add(k);
            }
            return p;
        }

        // ---- Menyer ----

        public static MenuFlyoutItem Punkt(string tekst, Action trykk, string? glyf = null, string? tast = null, bool paa = true)
        {
            var p = new MenuFlyoutItem { Text = tekst, IsEnabled = paa };
            if (glyf != null)
            {
                p.Icon = new FontIcon { Glyph = glyf };
            }
            if (tast != null)
            {
                p.KeyboardAcceleratorTextOverride = tast;
            }
            p.Click += (_, _) => trykk();
            return p;
        }

        public static MenuFlyout Meny(params MenuFlyoutItemBase?[] punkter)
        {
            var m = new MenuFlyout { Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft };
            foreach (MenuFlyoutItemBase? p in punkter)
            {
                if (p != null)
                {
                    m.Items.Add(p);
                }
            }
            return m;
        }

        // ---- Felt ----

        /// <summary>Tekstfelt bundet til motoren. Alt som skrives, er i motoren med en gang.</summary>
        public static TextBox Felt(string navn, string verdi, Action<string> endret, string? hint = null, double bredde = double.NaN, bool overskrift = true, bool tall = false)
        {
            var b = new TextBox { Text = verdi, PlaceholderText = hint ?? "", Width = bredde, VerticalAlignment = VerticalAlignment.Center };
            if (!double.IsNaN(bredde))
            {
                b.HorizontalAlignment = HorizontalAlignment.Left;
            }
            if (overskrift)
            {
                b.Header = navn;
            }
            Navn(b, navn);
            if (tall)
            {
                Tallfelt(b);
            }
            b.TextChanged += (_, _) => endret(b.Text);
            return b;
        }

        /// <summary>Høyrestilt med like brede siffer, og uten krysset som ellers skyver tallet når feltet har fokus.</summary>
        public static void Tallfelt(TextBox b)
        {
            b.TextAlignment = TextAlignment.Right;
            Typography.SetNumeralAlignment(b, FontNumeralAlignment.Tabular);
            b.Loaded += (_, _) =>
            {
                if (Finn<Button>(b, k => k.Name == "DeleteButton") is Button kryss)
                {
                    kryss.MaxWidth = 0;
                    kryss.MinWidth = 0;
                }
            };
        }

        public static void VedEnter(TextBox b, Action gjor) => b.KeyDown += (_, e) =>
        {
            if (e.Key == Windows.System.VirtualKey.Enter)
            {
                e.Handled = true;
                gjor();
            }
        };

        public static ToggleSwitch Bryter(string navn, bool paa, Action<bool> endret, string? hjelp = null)
        {
            var b = new ToggleSwitch { IsOn = paa, OnContent = navn, OffContent = navn, MinWidth = 0 };
            Navn(b, navn, hjelp);
            b.Toggled += (_, _) => endret(b.IsOn);
            return b;
        }

        public static CheckBox Avkryssing(string? tekst, string navn, bool paa, Action<bool> endret)
        {
            var b = new CheckBox { Content = tekst, IsChecked = paa, MinWidth = 0, VerticalAlignment = VerticalAlignment.Center };
            Navn(b, navn);
            b.Click += (_, _) => endret(b.IsChecked == true);
            return b;
        }

        public static ComboBox Rullevalg(string navn, IEnumerable<(string Verdi, string Navn)> valg, string valgt, Action<string> endret, bool overskrift = true, double minst = 180)
        {
            var b = new ComboBox { MinWidth = minst, VerticalAlignment = VerticalAlignment.Center };
            if (overskrift)
            {
                b.Header = navn;
            }
            foreach ((string verdi, string vis) in valg)
            {
                var p = new ComboBoxItem { Content = vis, Tag = verdi };
                b.Items.Add(p);
                if (verdi == valgt)
                {
                    b.SelectedItem = p;
                }
            }
            Navn(b, navn);
            b.SelectionChanged += (_, _) =>
            {
                if (b.SelectedItem is ComboBoxItem { Tag: string ny })
                {
                    endret(ny);
                }
            };
            return b;
        }

        public static CalendarDatePicker Datofelt(string navn, DateOnly dato, Action<DateOnly> endret, bool paa = true)
        {
            var d = new CalendarDatePicker
            {
                Header = navn,
                Date = new DateTimeOffset(dato.ToDateTime(new TimeOnly(12, 0))),
                DateFormat = "{day.integer}. {month.full} {year.full}",
                Language = "nb-NO",
                FirstDayOfWeek = Windows.Globalization.DayOfWeek.Monday,
                IsTodayHighlighted = true,
                IsEnabled = paa,
                MinWidth = 180,
            };
            Navn(d, navn);
            d.DateChanged += (_, e) =>
            {
                if (e.NewDate is DateTimeOffset ny)
                {
                    endret(DateOnly.FromDateTime(ny.LocalDateTime));
                }
                else
                {
                    // Feltet kan ikke stå tomt
                    d.Date = e.OldDate;
                }
            };
            return d;
        }

        // ---- Treet ----

        private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<UIElement, StackPanel> Holdere = new System.Runtime.CompilerServices.ConditionalWeakTable<UIElement, StackPanel>();

        /// <summary>
        /// Et felt som skal overleve at siden tegnes på nytt. Det tas ut av forrige plass og legges i en ny. Forelderen huskes
        /// her, fordi Windows ikke alltid svarer riktig på hvem den er når siden ikke vises.
        /// </summary>
        public static StackPanel Gjenbruk(UIElement e)
        {
            if (Holdere.TryGetValue(e, out StackPanel? gammel))
            {
                gammel.Children.Remove(e);
                Holdere.Remove(e);
            }
            var ny = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            ny.Children.Add(e);
            Holdere.Add(e, ny);
            return ny;
        }

        public static T? Finn<T>(DependencyObject rot, Func<T, bool>? passer = null) where T : class
        {
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(rot); i++)
            {
                DependencyObject barn = VisualTreeHelper.GetChild(rot, i);
                if (barn is T t && passer?.Invoke(t) != false)
                {
                    return t;
                }
                if (Finn(barn, passer) is T under)
                {
                    return under;
                }
            }
            return null;
        }

        public static bool ErInni(DependencyObject? e, DependencyObject rot)
        {
            for (; e != null; e = VisualTreeHelper.GetParent(e))
            {
                if (ReferenceEquals(e, rot))
                {
                    return true;
                }
            }
            return false;
        }

        /// <summary>Kjører en handling fra skjermen. Motoren viser sine egne feil; det uventede havner i banneret.</summary>
        public static async void Kjor(this Lager _, Func<Task> gjor)
        {
            try
            {
                await gjor();
            }
            catch (OperationCanceledException)
            {
                // Avbrutt med vilje
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Budsjett", feil);
            }
        }
    }

    /// <summary>To deler på samme linje, den ene til høyre. Er det ikke plass, kommer den andre under.</summary>
    internal sealed class Todelt : Panel
    {
        public double Luft { get; set; } = 16;

        /// <summary>Midtstilt i høyden når begge står på samme linje.</summary>
        private bool _under;

        public Todelt(UIElement venstre, UIElement hoyre)
        {
            Children.Add(venstre);
            Children.Add(hoyre);
        }

        protected override Windows.Foundation.Size MeasureOverride(Windows.Foundation.Size plass)
        {
            var fritt = new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity);
            UIElement v = Children[0], h = Children[1];
            v.Measure(fritt);
            h.Measure(fritt);
            double hb = h.DesiredSize.Width;
            _under = hb > 0 && v.DesiredSize.Width + (v.DesiredSize.Width > 0 ? Luft : 0) + hb > plass.Width;
            if (!_under)
            {
                return new Windows.Foundation.Size(double.IsInfinity(plass.Width) ? v.DesiredSize.Width + Luft + hb : plass.Width,
                    Math.Max(v.DesiredSize.Height, h.DesiredSize.Height));
            }
            var linje = new Windows.Foundation.Size(plass.Width, double.PositiveInfinity);
            v.Measure(linje);
            h.Measure(linje);
            return new Windows.Foundation.Size(plass.Width, v.DesiredSize.Height + (v.DesiredSize.Height > 0 ? 8 : 0) + h.DesiredSize.Height);
        }

        protected override Windows.Foundation.Size ArrangeOverride(Windows.Foundation.Size s)
        {
            UIElement v = Children[0], h = Children[1];
            Windows.Foundation.Size vs = v.DesiredSize, hs = h.DesiredSize;
            if (_under)
            {
                v.Arrange(new Windows.Foundation.Rect(0, 0, s.Width, vs.Height));
                h.Arrange(new Windows.Foundation.Rect(0, vs.Height + (vs.Height > 0 ? 8 : 0), Math.Min(s.Width, hs.Width), hs.Height));
            }
            else
            {
                v.Arrange(new Windows.Foundation.Rect(0, (s.Height - vs.Height) / 2, vs.Width, vs.Height));
                h.Arrange(new Windows.Foundation.Rect(s.Width - hs.Width, (s.Height - hs.Height) / 2, hs.Width, hs.Height));
            }
            return s;
        }
    }
}
