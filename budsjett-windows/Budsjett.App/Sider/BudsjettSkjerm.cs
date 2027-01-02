using System.ComponentModel;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Input;
using Windows.System;

namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Hovedsiden etter skissen: måneden, «Klar til fordeling» og tabellen. Radene lever så lenge kategoriene er de samme, så
    /// et beløp Tor skriver på, ikke forsvinner når nye tall kommer. I framtidige måneder vises anslaget i stedet.
    /// </summary>
    internal sealed class BudsjettSkjerm : Skjerm
    {
        /// <summary>Kategori, Fordelt, Brukt og Tilgjengelig.</summary>
        private static readonly double[] Bredder = { -1, 92, 92, 100 };
        private const double Luft = 20;

        private readonly BudsjettSide _side;
        private readonly StackPanel _tabell = new StackPanel();
        private readonly List<Action> _slipp = new List<Action>();
        private readonly List<(TextBox Boks, FrameworkElement Gruppe)> _felt = new List<(TextBox, FrameworkElement)>();
        private IReadOnlyList<Grupperad>? _tegnet;
        private Prognosevisning? _prognose;

        public BudsjettSkjerm(Hovedside h) : base(h)
        {
            _side = Koble(new BudsjettSide(h.Lager), hent: false);
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode));
        }

        public override string Navn => "Budsjett";
        public override string Rot => "budsjett";

        // ---- Toppen ----

        protected override string Toppstempel() => string.Join("|", H.Toppstempel, L.ManedNavn, L.Fordeler, L.SporKi, L.TallPaPc?.Invoke(), _side.KlarBelop, _side.KlarTittel, _side.InntektStatus?.Tekst,
            L.Oversikt?.Pengealder, _side.UtenKategoriTekst, _side.TilGode?.Tekst, _side.SkylderBuffer?.Tekst, _side.VisPrognose, _side.VanligBudsjett, L.ErFramtid, _side.InntektTekst, _side.HenterManeden, L.ManedFeilet);

        protected override IEnumerable<UIElement?> Knapper() => H.Toppknapper(gjennomgang: true);

        protected override IEnumerable<UIElement?> Underlinjer()
        {
            bool naa = L.Maned == L.DenneManed;
            Button maned = Ui.Lenkeknapp(L.ManedNavn, () => L.Kjor(L.GaTilDenneManed), Ui.Pensel(0xFFFFFF), 16, naa ? null : "Til denne måneden (Ctrl+T)");
            maned.Margin = new Thickness(0);
            maned.IsHitTestVisible = !naa;
            maned.IsTabStop = !naa;
            StackPanel venstre = Ui.Rad(6,
                Ui.Toppknapp(null, () => L.Kjor(() => L.ByttManed(-1)), "\uE76B", hjelp: "Forrige måned (Alt+venstre)", navn: "Forrige måned"),
                maned,
                Ui.Toppknapp(null, () => L.Kjor(() => L.ByttManed(1)), "\uE76C", hjelp: "Neste måned (Alt+høyre)", navn: "Neste måned"),
                naa ? null : Ui.Toppknapp("Denne måneden", () => L.Kjor(L.GaTilDenneManed), hjelp: "Ctrl+T"));

            Button fordel = Ui.Toppknapp(L.Fordeler && !L.SporKi ? "Fordeler" : "Fordel automatisk", null, "\uE945", pil: true, hjelp: "Øker beløpene for hele måneden. Tar aldri penger bort", paa: !L.Fordeler && L.TallForManeden);
            fordel.Flyout = Ui.Meny(
                Ui.Punkt("Dekk forbruk og fyll resten", () => L.Kjor(L.FordelSmartAsync), "\uE945"),
                Ui.Punkt("Fyll opp alle mål", () => L.Kjor(() => L.AutoFordelAsync(Autofordeling.Mal))),
                Ui.Punkt("Som forrige måned", () => L.Kjor(() => L.AutoFordelAsync(Autofordeling.Forrige))),
                Ui.Punkt("Det som ble brukt forrige måned", () => L.Kjor(() => L.AutoFordelAsync(Autofordeling.BruktForrige))),
                Ui.Punkt("Snitt siste 12 måneder", () => L.Kjor(L.FordelSnitt12Async)),
                new MenuFlyoutSeparator(),
                Ui.Punkt("Nullstill fordelingen", () => L.Kjor(L.NullstillMedAngreAsync), "\uE72C"));
            Flytpanel hoyre = Ui.Flyt(
                L.ErFramtid ? Ui.Toppknapp(_side.VanligBudsjett ? "Vis anslaget" : "Vanlig budsjett", () => _side.VanligBudsjett = !_side.VanligBudsjett, "\uE8AB",
                    hjelp: "Bytt mellom anslaget og det vanlige budsjettet for måneden") : null,
                Ui.Toppknapp("Framover", H.AapneFramover, "\uE787", hjelp: "Hva som blir til overs hver måned det neste året"),
                _side.VisPrognose ? null : fordel,
                // Egen knapp, så det synes at det er KI som fordeler (Tor 2.1.2027)
                _side.VisPrognose || L.TallPaPc?.Invoke() != true ? null
                    : Ui.Toppknapp(L.SporKi ? "Lokal KI fordeler" : "Spør Lokal KI", () => L.Kjor(L.FordelKiAsync), "\uE99A",
                        hjelp: "Lokal KI foreslår fordelingen. Tar aldri penger bort", paa: !L.Fordeler && L.TallForManeden));
            yield return new Todelt(venstre, hoyre);

            if (_side.VisPrognose || _side.KlarBelop is not string belop)
            {
                yield break;
            }
            if (_side.HenterManeden)
            {
                yield return Ui.HenterManeden(L);
                yield break;
            }

            // Hele linja åpner inntektene
            TextBlock tall = Ui.Tall(belop, Ui.Farge(_side.KlarFarge), 34);
            string under = string.Join(" · ", new[] { Status(), L.Oversikt?.Pengealder is int p ? $"pengealder {p} dager" : null }.Where(s => s != null));
            var klar = new Button
            {
                Content = Ui.Rad(16, tall, Ui.Stabel(1, Ui.Tekst(_side.KlarTittel, 14, Ui.Pensel(0xFFFFFF)), Ui.Tekst(under, 13, Ui.Topptekst))),
                Background = Ui.Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(6, 2, 12, 4),
                Margin = new Thickness(-6, 0, 0, 0),
            };
            Ui.Navn(klar, _side.KlarTittel + " " + belop + ". " + under, "Åpner inntektene. " + _side.InntektTekst);
            klar.Click += (_, _) => H.AapneInntekter();
            yield return klar;

            Flytpanel linjer = Ui.Flyt(
                _side.UtenKategoriTekst is string uten ? Ui.Toppknapp(uten, () => H.GaaTil("gjennomgang"), "\uE8F1", hjelp: "Åpner Til gjennomgang") : null,
                _side.TilGode is TilGode g ? Ui.Toppknapp(g.Tekst, () => H.AapneKategori(g.KategoriId), "\uE8AB", hjelp: "Åpner kategorien") : null,
                _side.SkylderBuffer is TilGode b ? Ui.Toppknapp(b.Tekst, () => H.AapneKategori(b.KategoriId), "\uE8AB", hjelp: "Åpner kategorien, der det kan betales tilbake") : null);
            if (linjer.Children.Count > 0)
            {
                yield return linjer;
            }
        }

        private string Status()
        {
            if (_side.InntektStatus is not Inntektstatus s)
            {
                return "Inntekter";
            }
            return s.Kommet && s.Tekst.StartsWith("Lønn kommet", StringComparison.Ordinal) ? "Lønna har kommet" : s.Tekst;
        }

        // ---- Tabellen ----

        protected override void TegnInnhold()
        {
            if (_side.VisPrognose)
            {
                _tegnet = null;
                SettFast(null);
                Innhold.Children.Clear();
                if (_prognose?.Side.Maned != L.Maned)
                {
                    _prognose?.Rydd();
                    _prognose = new Prognosevisning(H, L.Maned, Oppfrisk);
                }
                _prognose!.Tegn(Innhold);
                return;
            }
            _prognose?.Rydd();
            _prognose = null;

            // Forrige måneds tall skal ikke kunne forveksles med den nye, og ikke endres
            _tabell.Opacity = _side.HenterManeden ? 0.3 : 1;
            _tabell.IsHitTestVisible = !_side.HenterManeden;

            if (!ReferenceEquals(_tegnet, _side.Rader) || Innhold.Children.Count == 0)
            {
                bool forste = _tegnet == null || Innhold.Children.Count == 0 || !ReferenceEquals(Innhold.Children[0], _tabell);
                BygTabell();
                if (forste)
                {
                    Innhold.Children.Clear();
                    Innhold.Children.Add(_tabell);
                    SettFast(Kolonnetitler());
                }
            }
        }

        private static UIElement Kolonnetitler() => new Border
        {
            Padding = new Thickness(Ui.Kant, 9, Ui.Kant, 9),
            BorderBrush = Ui.Linje,
            BorderThickness = new Thickness(0, 0, 0, 1),
            Child = Ui.Kolonner(Luft, Bredder, Ui.Liten("Kategori"), Ui.Tall("Fordelt", Ui.Graa, 12), Ui.Tall("Brukt", Ui.Graa, 12), Ui.Tall("Tilgjengelig", Ui.Graa, 12)),
        };

        private void BygTabell()
        {
            foreach (Action a in _slipp)
            {
                a();
            }
            _slipp.Clear();
            _felt.Clear();
            _tabell.Children.Clear();
            _tegnet = _side.Rader;
            if (_side.Rader.Count == 0)
            {
                _tegnet = null; // tegnes på nytt når tallene kommer
                _tabell.Children.Add(L.Oversikt != null
                    ? Ui.Tomt("Ingen kategorier ennå", "Lag gruppene og kategoriene pengene skal fordeles på.", Ui.Hovedknapp("Lag kategorier", () => H.AapneInnstillinger("kategorier")))
                    : L.Innlogget ? Ui.Venter(_side) : Ui.Tomt("Logg inn for å se budsjettet"));
                return;
            }
            foreach (Grupperad g in _side.Rader)
            {
                var rader = new StackPanel();
                _tabell.Children.Add(Grupperaden(g, rader));
                foreach (Kategorirad k in g.Kategorier)
                {
                    rader.Children.Add(Kategoriraden(k, rader));
                }
                _tabell.Children.Add(rader);
            }
        }

        /// <summary>Følger en rad i motoren til tabellen bygges på nytt.</summary>
        private void Bind(INotifyPropertyChanged kilde, Action vis)
        {
            void Endret(object? s, PropertyChangedEventArgs e) => vis();
            kilde.PropertyChanged += Endret;
            _slipp.Add(() => kilde.PropertyChanged -= Endret);
            vis();
        }

        private UIElement Grupperaden(Grupperad g, StackPanel rader)
        {
            var pil = new FontIcon { FontSize = 11, Foreground = Ui.Topptekst, Width = 14, Margin = new Thickness(0, 3, 0, 0) };
            TextBlock fordelt = Ui.Tall(""), brukt = Ui.Tall(""), igjen = Ui.Tall("");
            Border rad = Ui.Knapperad(Ui.Kolonner(Luft, Bredder, Ui.Rad(8, pil, Ui.Overskrift(g.Navn, 17, Ui.Topptekst)), fordelt, brukt, igjen), g.Navn, () => _side.Veksle(g));
            var knapp = (Button)rad.Child;
            Bind(g, () =>
            {
                pil.Glyph = g.Utvidet ? "\uE70D" : "\uE76C";
                fordelt.Text = g.Fordelt;
                brukt.Text = g.Brukt;
                igjen.Text = g.Tilgjengelig;
                rader.Visibility = g.Utvidet ? Visibility.Visible : Visibility.Collapsed;
                AutomationProperties.SetName(knapp, $"{g.Navn}, {(g.Utvidet ? "åpen" : "lukket")}. Fordelt {g.Fordelt}, brukt {g.Brukt}, tilgjengelig {g.Tilgjengelig}");
            });
            return rad;
        }

        private UIElement Kategoriraden(Kategorirad k, StackPanel gruppe)
        {
            TextBlock navn = Ui.Tekst(k.Navn), brukt = Ui.Tall("");
            brukt.IsHitTestVisible = false;
            var strek = new Grid { Height = 3, Width = 160, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 0), IsHitTestVisible = false };
            var igjen = new Border { IsHitTestVisible = false };
            StackPanel venstre = Ui.Stabel(0, navn, strek);
            venstre.VerticalAlignment = VerticalAlignment.Center;
            venstre.IsHitTestVisible = false;
            venstre.Padding = new Thickness(0, 7, 0, 7);

            // Knappen ligger under hele raden; feltet ligger over den
            var knapp = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                Background = Ui.Gjennomsiktig,
                BorderThickness = new Thickness(0),
                CornerRadius = new CornerRadius(0),
                Margin = new Thickness(-Ui.Kant, 0, -Ui.Kant, 0),
                FocusVisualMargin = new Thickness(2),
            };
            Ui.Navn(knapp, k.Navn);
            AutomationProperties.SetAutomationId(knapp, "kategori-" + k.Id);
            knapp.Click += (_, _) => H.AapneKategori(k.Id);
            Grid.SetColumnSpan(knapp, 4);

            TextBox felt = Feltet(k, knapp);
            _felt.Add((felt, gruppe));

            Grid g = Ui.Kolonner(Luft, Bredder, venstre, felt, brukt, igjen);
            g.Children.Insert(0, knapp);
            g.MinHeight = 43;
            var rad = new Border { BorderBrush = Ui.Linje, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(Ui.Kant, 0, Ui.Kant, 0), Child = g };
            var meny = new MenuFlyout();
            meny.Opening += (_, _) => FyllMeny(meny, k);
            rad.ContextFlyout = meny;

            Bind(k, () =>
            {
                navn.Text = k.Navn;
                brukt.Text = k.Brukt;
                igjen.Child = Ui.Pille(k.Tilgjengelig, k.Farge);
                strek.Children.Clear();
                strek.ColumnDefinitions.Clear();
                strek.Visibility = k.Fremdrift == null ? Visibility.Collapsed : Visibility.Visible;
                if (k.Fremdrift is double f)
                {
                    f = Math.Clamp(f, 0, 1);
                    strek.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(f, GridUnitType.Star) });
                    strek.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1 - f, GridUnitType.Star) });
                    var bunn = new Border { Background = Ui.Pensel(0x38383B), CornerRadius = new CornerRadius(1.5) };
                    Grid.SetColumnSpan(bunn, 2);
                    strek.Children.Add(bunn);
                    strek.Children.Add(new Border { Background = Ui.Farge(k.FremdriftFarge), CornerRadius = new CornerRadius(1.5) });
                }
                AutomationProperties.SetName(knapp, $"{k.Navn}. Brukt {k.Brukt}, tilgjengelig {k.Tilgjengelig}" + (k.Fremdrift is double m ? $", {(int)(m * 100)} % av målet" : ""));
            });
            return rad;
        }

        private void FyllMeny(MenuFlyout meny, Kategorirad k)
        {
            meny.Items.Clear();
            BudsjettKategori fra = k.Kategori; // beløpene i menyen er regnet ut fra disse tallene
            foreach (Hurtigvalg v in L.TallForManeden ? k.Hurtigvalg : Array.Empty<Hurtigvalg>())
            {
                meny.Items.Add(Ui.Punkt(v.Tittel, () => L.Kjor(() => L.FordelMedAngreAsync(fra, v.Belop))));
            }
            if (meny.Items.Count > 0)
            {
                meny.Items.Add(new MenuFlyoutSeparator());
            }
            meny.Items.Add(Ui.Punkt("Åpne " + k.Navn, () => H.AapneKategori(k.Id)));
            meny.Items.Add(Ui.Punkt("Flytt penger", () => H.Aapne(new KategoriSkjerm(H, k.Id, "flytt"))));
            meny.Items.Add(Ui.Punkt("Mål", () => H.Aapne(new KategoriSkjerm(H, k.Id, "mal"))));
        }

        // ---- Feltet i Fordelt ----

        private TextBox Feltet(Kategorirad k, Button raden)
        {
            var b = new TextBox
            {
                Padding = new Thickness(6, 4, 10, 4),
                // Rammen stikker utenfor, så sifrene står rett under summen
                Margin = new Thickness(-8, 0, -11, 0),
                MinHeight = 30,
                MinWidth = 0,
                BorderBrush = Ui.Pensel(0x4A4A4D),
                CornerRadius = new CornerRadius(4),
                VerticalAlignment = VerticalAlignment.Center,
            };
            Ui.Tallfelt(b);
            Ui.Navn(b, "Fordelt til " + k.Navn);
            AutomationProperties.SetAutomationId(b, "fordelt-" + k.Id);
            FordeltFelt f = k.Felt;
            bool setter = false;
            Bind(f, () =>
            {
                if (b.Text != f.Tekst)
                {
                    setter = true;
                    b.Text = f.Tekst;
                    setter = false;
                }
                b.IsReadOnly = f.Laast;
            });
            b.TextChanging += (_, _) =>
            {
                if (!setter && f.HarFokus)
                {
                    f.Tekst = b.Text;
                }
            };
            b.GotFocus += (_, _) =>
            {
                f.FaaFokus();
                b.SelectAll();
            };
            b.LostFocus += (_, _) => L.Kjor(f.MistFokusAsync);
            b.PreviewKeyDown += (_, e) =>
            {
                bool shift = Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(VirtualKey.Shift).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down);
                bool ctrl = Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(VirtualKey.Control).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down);
                switch (e.Key)
                {
                    case VirtualKey.Enter when ctrl:
                        e.Handled = true;
                        H.AapneKategori(k.Id);
                        break;
                    case VirtualKey.Enter:
                    case VirtualKey.Down:
                    case VirtualKey.Tab when !shift:
                        e.Handled = Neste(b, 1) || e.Key != VirtualKey.Tab;
                        if (e.Key == VirtualKey.Enter && ReferenceEquals(FocusManager.GetFocusedElement(XamlRoot), b))
                        {
                            // Siste felt: gå ut av det, så det viser det serveren har, også når lagringen feiler
                            raden.Focus(FocusState.Programmatic);
                        }
                        break;
                    case VirtualKey.Up:
                    case VirtualKey.Tab when shift:
                        e.Handled = Neste(b, -1) || e.Key != VirtualKey.Tab;
                        break;
                    case VirtualKey.Escape:
                        e.Handled = true;
                        f.Forkast();
                        b.SelectAll();
                        break;
                }
            };
            return b;
        }

        /// <summary>Går til neste synlige felt. Når feltet mister fokus, lagres beløpet.</summary>
        private bool Neste(TextBox b, int retning)
        {
            List<TextBox> synlige = _felt.Where(f => f.Gruppe.Visibility == Visibility.Visible).Select(f => f.Boks).ToList();
            int nr = synlige.IndexOf(b) + retning;
            if (nr < 0 || nr >= synlige.Count)
            {
                return false;
            }
            return synlige[nr].Focus(FocusState.Keyboard);
        }

        protected override void Tegn() { }

        public override void Rydd()
        {
            _prognose?.Rydd();
            base.Rydd();
        }

        // ---- Til selvtesten ----

        internal IReadOnlyList<TextBox> Feltene => _felt.Select(f => f.Boks).ToList();
    }
}
