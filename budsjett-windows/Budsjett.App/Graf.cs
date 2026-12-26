using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;
using Windows.System;

namespace Budsjett.Win
{
    internal sealed record Grafserie(string Navn, uint Farge, IReadOnlyList<decimal?> Verdier);

    internal enum Graftype { Linjer, Stablet, VedSiden, Flate }

    /// <summary>Alt en graf trenger for å tegnes. Tegnes i appen selv, uten nett og uten egne pakker.</summary>
    internal sealed class Grafdata
    {
        public required string Navn { get; init; }
        public required IReadOnlyList<DateOnly> Maneder { get; init; }
        public required IReadOnlyList<Grafserie> Serier { get; init; }
        public Graftype Type { get; init; }
        /// <summary>Glidende snitt, stiplet.</summary>
        public Grafserie? Trend { get; init; }
        /// <summary>En vannrett linje med tekst: snittet eller målet.</summary>
        public decimal? Strek { get; init; }
        public string? Strektekst { get; init; }
        public Func<decimal, string> Akse { get; init; } = v => v == 0 ? "0" : Math.Abs(v) >= 1000 && v % 1000 == 0 ? OverTid.Aksetekst(v) : Fmt.KolonneKr(v);
        public Func<decimal, string> Verdi { get; init; } = v => Fmt.BelopKr(v);
    }

    /// <summary>
    /// Graf over måneder: rolige hjelpelinjer, tynne linjer eller søyler, og tallene for måneden ved peking. Piltastene flytter
    /// pekingen, og «Vis tallene» gir de samme tallene som tabell, så ingenting er bare i farger.
    /// </summary>
    internal sealed partial class Graf : UserControl
    {
        /// <summary>Kontrollert for fargeblindhet og kontrast mot den mørke flaten, i denne rekkefølgen.</summary>
        public static readonly uint[] Farger = { 0x3987E5, 0xD95926, 0x199E70, 0x9085E9, 0xC98500 };
        public const uint Ovrige = 0x85858A;
        private const double Venstre = 52, Hoyre = 12, Topp = 12, Bunn = 26;

        private readonly Grafdata _d;
        private readonly Canvas _c = new Canvas { Background = Ui.Gjennomsiktig };
        private readonly Canvas _pek = new Canvas { IsHitTestVisible = false };
        private readonly StackPanel _alt = new StackPanel { Spacing = 10 };
        private int _nr = -1;
        private decimal _min, _maks, _steg;
        private UIElement? _tabell;

        public Graf(Grafdata d, double hoyde = 280)
        {
            _d = d;
            IsTabStop = true;
            UseSystemFocusVisuals = true;
            HorizontalAlignment = HorizontalAlignment.Stretch;
            HorizontalContentAlignment = HorizontalAlignment.Stretch;
            AutomationProperties.SetName(this, d.Navn + ". " + d.Strektekst + ". Pil venstre og høyre leser månedene");
            AutomationProperties.SetAutomationId(this, d.Navn);
            Regn();
            if (d.Serier.Count > 1 || d.Trend != null)
            {
                Flytpanel forklaring = Ui.Flyt(d.Serier.Select(s => Forklaring(s.Navn, s.Farge, false)).Append(d.Trend == null ? null : Forklaring(d.Trend.Navn, d.Trend.Farge, true)).ToArray());
                forklaring.Mellomrom = 18;
                _alt.Children.Add(forklaring);
            }
            var g = new Grid { Height = hoyde };
            g.Children.Add(_c);
            g.Children.Add(_pek);
            _alt.Children.Add(g);
            Button vis = Ui.Lenkeknapp("Vis tallene");
            vis.HorizontalAlignment = HorizontalAlignment.Left;
            vis.Click += (_, _) =>
            {
                if (_tabell != null)
                {
                    _alt.Children.Remove(_tabell);
                    _tabell = null;
                }
                else
                {
                    _alt.Children.Add(_tabell = Tabell());
                }
                vis.Content = Ui.Tekst(_tabell == null ? "Vis tallene" : "Skjul tallene", 13, Ui.Lenke);
            };
            _alt.Children.Add(vis);
            Content = _alt;
            _c.SizeChanged += (_, _) => Tegn();
            _c.PointerMoved += (_, e) => Pek(Naermest(e.GetCurrentPoint(_c).Position.X));
            _c.PointerPressed += (_, e) => Pek(Naermest(e.GetCurrentPoint(_c).Position.X));
            _c.PointerExited += (_, _) => Pek(-1);
            LostFocus += (_, _) => Pek(-1);
        }

        private static UIElement Forklaring(string navn, uint farge, bool stiplet) => Ui.Rad(6,
            stiplet
                ? new Line { X1 = 0, X2 = 18, Y1 = 7, Y2 = 7, Stroke = Ui.Pensel(farge), StrokeThickness = 2, StrokeDashArray = new DoubleCollection { 2, 2 }, Height = 14 }
                : new Border { Width = 12, Height = 12, CornerRadius = new CornerRadius(3), Background = Ui.Pensel(farge), VerticalAlignment = VerticalAlignment.Center },
            Ui.Tekst(navn, 13, Ui.Graa));

        // ---- Regning ----

        private decimal? Verdi(Grafserie s, int n) => n < s.Verdier.Count ? s.Verdier[n] : null;

        private void Regn()
        {
            var alle = new List<decimal> { 0 };
            for (int n = 0; n < _d.Maneder.Count; n++)
            {
                List<decimal> v = _d.Serier.Select(s => Verdi(s, n) ?? 0).ToList();
                if (_d.Type == Graftype.Stablet)
                {
                    alle.Add(v.Where(x => x > 0).Sum());
                    alle.Add(v.Where(x => x < 0).Sum());
                }
                else
                {
                    alle.AddRange(v);
                }
                if (_d.Trend != null && Verdi(_d.Trend, n) is decimal t)
                {
                    alle.Add(t);
                }
            }
            if (_d.Strek is decimal strek)
            {
                alle.Add(strek);
            }
            decimal min = alle.Min(), maks = alle.Max();
            decimal spenn = Math.Max(maks - min, 1);
            decimal steg = 1;
            while (steg * 5 < spenn)
            {
                steg *= 10;
            }
            // 1, 2 eller 5 ganger en tierpotens, så det blir tre til seks linjer
            foreach (decimal kandidat in new[] { steg / 10, steg / 5, steg / 2, steg })
            {
                if (kandidat >= 1 && spenn / kandidat <= 5)
                {
                    steg = kandidat;
                    break;
                }
            }
            _steg = steg;
            _min = Math.Floor(min / steg) * steg;
            _maks = Math.Max(Math.Ceiling(maks / steg) * steg, _min + steg);
        }

        private double Bredde => Math.Max(1, _c.ActualWidth - Venstre - Hoyre);
        private double Hoyde => Math.Max(1, _c.ActualHeight - Topp - Bunn);
        private double Y(decimal v) => Topp + Hoyde * (double)((_maks - v) / (_maks - _min));
        private double Bas => Bredde / Math.Max(1, _d.Maneder.Count);
        private double X(int n) => Venstre + Bas * (n + 0.5);
        private int Naermest(double x) => _d.Maneder.Count == 0 ? -1 : Math.Clamp((int)((x - Venstre) / Bas), 0, _d.Maneder.Count - 1);

        // ---- Tegning ----

        private void Tegn()
        {
            _c.Children.Clear();
            if (_c.ActualWidth < 80)
            {
                return;
            }
            for (decimal v = _min; v <= _maks; v += _steg)
            {
                Strek(Venstre, Y(v), Venstre + Bredde, Y(v), v == 0 ? 0x5A5A5Eu : 0x303033u, 1);
                Tekst(_d.Akse(v), Venstre - 8, Y(v) - 8, hoyre: true);
            }
            // Så mange månedsnavn som får plass, og alltid i fast takt
            int takt = 1;
            while (Bas * takt < 48)
            {
                takt++;
            }
            for (int n = (_d.Maneder.Count - 1) % takt; n < _d.Maneder.Count; n += takt)
            {
                DateOnly m = _d.Maneder[n];
                Tekst(m.Month == 1 || n < takt ? Kort(m) + " " + m.ToString("yy") : Kort(m), X(n), Topp + Hoyde + 6, midt: true);
            }

            switch (_d.Type)
            {
                case Graftype.Stablet:
                case Graftype.VedSiden:
                    Soyler();
                    break;
                default:
                    foreach (Grafserie s in _d.Serier)
                    {
                        Linje(s, false, _d.Type == Graftype.Flate);
                    }
                    break;
            }
            if (_d.Trend != null)
            {
                Linje(_d.Trend, true, false);
            }
            if (_d.Strek is decimal strek)
            {
                _c.Children.Add(new Line { X1 = Venstre, X2 = Venstre + Bredde, Y1 = Y(strek), Y2 = Y(strek), Stroke = Ui.Pensel(0xA5A5A8), StrokeThickness = 1, StrokeDashArray = new DoubleCollection { 6, 4 } });
            }
            Pek(_nr);
        }

        internal static string Kort(DateOnly m) => Fmt.BareManed(m)[..3];

        private void Strek(double x1, double y1, double x2, double y2, uint farge, double tykk) =>
            _c.Children.Add(new Line { X1 = x1, Y1 = Math.Round(y1) + 0.5, X2 = x2, Y2 = Math.Round(y2) + 0.5, Stroke = Ui.Pensel(farge), StrokeThickness = tykk });

        private void Tekst(string tekst, double x, double y, bool hoyre = false, bool midt = false)
        {
            TextBlock t = Ui.Tekst(tekst, 12, Ui.Graa);
            Ui.Tabell(t);
            t.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
            Canvas.SetLeft(t, hoyre ? x - t.DesiredSize.Width : midt ? Math.Min(x - t.DesiredSize.Width / 2, _c.ActualWidth - t.DesiredSize.Width) : x);
            Canvas.SetTop(t, y);
            _c.Children.Add(t);
        }

        private void Linje(Grafserie s, bool stiplet, bool flate)
        {
            var linje = new Polyline { Stroke = Ui.Pensel(s.Farge), StrokeThickness = 2, StrokeLineJoin = PenLineJoin.Round };
            if (stiplet)
            {
                linje.StrokeDashArray = new DoubleCollection { 2, 2 };
            }
            for (int n = 0; n < _d.Maneder.Count; n++)
            {
                if (Verdi(s, n) is decimal v)
                {
                    linje.Points.Add(new Point(X(n), Y(v)));
                }
            }
            if (linje.Points.Count == 0)
            {
                return;
            }
            if (flate)
            {
                var f = new Polygon { Fill = Ui.Pensel(s.Farge), Opacity = 0.18 };
                f.Points.Add(new Point(linje.Points[0].X, Y(0)));
                foreach (Point p in linje.Points)
                {
                    f.Points.Add(p);
                }
                f.Points.Add(new Point(linje.Points[^1].X, Y(0)));
                _c.Children.Add(f);
            }
            _c.Children.Add(linje);
            if (linje.Points.Count == 1)
            {
                Prikk(_c, linje.Points[0], s.Farge);
            }
        }

        private void Soyler()
        {
            bool stablet = _d.Type == Graftype.Stablet;
            int antall = stablet ? 1 : _d.Serier.Count;
            double bredde = Math.Clamp((Bas * 0.7 - 2 * (antall - 1)) / antall, 2, 26);
            double samlet = bredde * antall + 2 * (antall - 1);
            for (int n = 0; n < _d.Maneder.Count; n++)
            {
                decimal over = 0, under = 0;
                for (int i = 0; i < _d.Serier.Count; i++)
                {
                    if (Verdi(_d.Serier[i], n) is not decimal v || v == 0)
                    {
                        continue;
                    }
                    decimal fra = !stablet ? 0 : v > 0 ? over : under;
                    decimal til = fra + v;
                    if (stablet && v > 0)
                    {
                        over = til;
                    }
                    else if (stablet)
                    {
                        under = til;
                    }
                    double y1 = Y(Math.Max(fra, til)), y2 = Y(Math.Min(fra, til));
                    bool ytterst = !stablet || Enumerable.Range(i + 1, _d.Serier.Count - i - 1).All(j => (Verdi(_d.Serier[j], n) ?? 0) * v <= 0);
                    double hoyde = y2 - y1 - (stablet && fra != 0 ? 2 : 0);
                    if (hoyde < 0.5)
                    {
                        continue;
                    }
                    double r = ytterst ? Math.Min(4, Math.Min(bredde / 2, hoyde)) : 0;
                    var b = new Border { Width = bredde, Height = hoyde, Background = Ui.Pensel(_d.Serier[i].Farge), CornerRadius = v > 0 ? new CornerRadius(r, r, 0, 0) : new CornerRadius(0, 0, r, r) };
                    Canvas.SetLeft(b, X(n) - samlet / 2 + (stablet ? 0 : i * (bredde + 2)));
                    Canvas.SetTop(b, v > 0 ? y1 : y1 + (y2 - y1 - hoyde));
                    _c.Children.Add(b);
                }
            }
        }

        private static void Prikk(Canvas c, Point p, uint farge)
        {
            var e = new Ellipse { Width = 10, Height = 10, Fill = Ui.Pensel(farge), Stroke = Ui.Bakgrunn, StrokeThickness = 2 };
            Canvas.SetLeft(e, p.X - 5);
            Canvas.SetTop(e, p.Y - 5);
            c.Children.Add(e);
        }

        // ---- Peking ----

        /// <summary>Viser tallene for måneden. −1 skjuler dem.</summary>
        internal void Pek(int nr)
        {
            _nr = nr;
            _pek.Children.Clear();
            if (nr < 0 || nr >= _d.Maneder.Count || _c.ActualWidth < 80)
            {
                return;
            }
            _pek.Children.Add(new Line { X1 = X(nr), X2 = X(nr), Y1 = Topp, Y2 = Topp + Hoyde, Stroke = Ui.Pensel(0x8A8A8E), StrokeThickness = 1 });
            StackPanel s = Ui.Stabel(3, Ui.Tekst(Fmt.Maned(_d.Maneder[nr]), 13, fet: true));
            var lest = new List<string> { Fmt.Maned(_d.Maneder[nr]) };
            void Linje(string navn, uint farge, decimal v)
            {
                s.Children.Add(Ui.Kolonner(8, new double[] { 10, -1, 0 }, new Border { Width = 10, Height = 10, CornerRadius = new CornerRadius(3), Background = Ui.Pensel(farge), VerticalAlignment = VerticalAlignment.Center },
                    Ui.Tekst(navn, 13, Ui.Topptekst), Ui.Tall(_d.Verdi(v), str: 13)));
                lest.Add(navn + " " + _d.Verdi(v));
            }
            int antall = 0;
            foreach (Grafserie serie in _d.Serier)
            {
                if (Verdi(serie, nr) is not decimal v)
                {
                    continue;
                }
                antall++;
                Linje(serie.Navn, serie.Farge, v);
                if (_d.Type is Graftype.Linjer or Graftype.Flate)
                {
                    Prikk(_pek, new Point(X(nr), Y(v)), serie.Farge);
                }
            }
            if (antall > 1 && _d.Type != Graftype.VedSiden)
            {
                decimal sum = _d.Serier.Sum(x => Verdi(x, nr) ?? 0);
                s.Children.Add(Ui.Kolonner(8, new double[] { 10, -1, 0 }, null, Ui.Tekst("Samlet", 13), Ui.Tall(_d.Verdi(sum), str: 13, fet: true)));
            }
            if (_d.Trend != null && Verdi(_d.Trend, nr) is decimal t)
            {
                Linje(_d.Trend.Navn, _d.Trend.Farge, t);
            }
            if (antall == 0)
            {
                s.Children.Add(Ui.Tekst("Ingen tall", 13, Ui.Graa));
            }
            var boks = new Border { Background = Ui.Pensel(0x2C2C2E), BorderBrush = Ui.Pensel(0x5A5A5E), BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(6), Padding = new Thickness(12, 8, 12, 10), MinWidth = 170, MaxWidth = 320, Child = s };
            boks.Measure(new Size(320, double.PositiveInfinity));
            double b = boks.DesiredSize.Width;
            double x = X(nr) + 14;
            if (x + b > _c.ActualWidth)
            {
                x = Math.Max(0, X(nr) - 14 - b);
            }
            Canvas.SetLeft(boks, x);
            Canvas.SetTop(boks, 4);
            _pek.Children.Add(boks);
            AutomationProperties.SetHelpText(this, string.Join(", ", lest));
        }

        protected override void OnKeyDown(KeyRoutedEventArgs e)
        {
            base.OnKeyDown(e);
            if (e.Handled || !ReferenceEquals(e.OriginalSource, this) || e.Key is not (VirtualKey.Left or VirtualKey.Right))
            {
                return;
            }
            e.Handled = true;
            int fra = _nr < 0 ? _d.Maneder.Count : _nr;
            Pek(Math.Clamp(fra + (e.Key == VirtualKey.Left ? -1 : 1), 0, _d.Maneder.Count - 1));
            Microsoft.UI.Xaml.Automation.Peers.FrameworkElementAutomationPeer.FromElement(this)?.RaiseNotificationEvent(
                Microsoft.UI.Xaml.Automation.Peers.AutomationNotificationKind.Other, Microsoft.UI.Xaml.Automation.Peers.AutomationNotificationProcessing.MostRecent, AutomationProperties.GetHelpText(this), "graf");
        }

        /// <summary>De samme tallene som tabell, nyeste først.</summary>
        private UIElement Tabell()
        {
            List<Grafserie> kolonner = _d.Serier.ToList();
            double[] bredder = new[] { 120.0 }.Concat(kolonner.Select(_ => 110.0)).ToArray();
            var s = new StackPanel();
            s.Children.Add(Ui.Kolonner(14, bredder, new UIElement?[] { Ui.Liten("Måned") }.Concat(kolonner.Select(k => (UIElement?)Ui.Liten(k.Navn).Med(t =>
            {
                t.TextAlignment = TextAlignment.Right;
                t.VerticalAlignment = VerticalAlignment.Bottom;
            }))).ToArray()).Marg(0, 0, 0, 6));
            for (int n = _d.Maneder.Count - 1; n >= 0; n--)
            {
                int denne = n;
                s.Children.Add(Ui.Kolonner(14, bredder, new UIElement?[] { Ui.Tekst(Fmt.Maned(_d.Maneder[n]), 13) }
                    .Concat(kolonner.Select(k => (UIElement?)Ui.Tall(Verdi(k, denne) is decimal v ? _d.Verdi(v) : "", str: 13))).ToArray()).Marg(0, 3, 0, 3));
            }
            return new ScrollViewer { Content = s, HorizontalScrollMode = ScrollMode.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollMode = ScrollMode.Disabled, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, Padding = new Thickness(0, 0, 0, 12) };
        }
    }
}
