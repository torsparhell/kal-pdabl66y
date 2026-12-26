using Windows.System;
using Microsoft.UI.Xaml.Automation;

namespace Budsjett.Win.Sider
{
    /// <summary>Anslaget for én framtidig måned. Vises i hovedsiden når måneden er framtid, og som egen side fra Framover.</summary>
    internal sealed class Prognosevisning
    {
        private readonly Hovedside _h;
        private readonly Action _tegn;

        public Prognosevisning(Hovedside h, DateOnly maned, Action tegn)
        {
            _h = h;
            _tegn = tegn;
            Side = new PrognoseSide(h.Lager, maned);
            Side.PropertyChanged += Endret;
            h.Lager.Kjor(Side.LastAsync);
        }

        public PrognoseSide Side { get; }

        private void Endret(object? s, System.ComponentModel.PropertyChangedEventArgs e)
        {
            if (e.PropertyName == nameof(PrognoseSide.Venter))
            {
                if (Side.Venter is Endringsvalg v)
                {
                    _ = SporAsync(v);
                }
                return;
            }
            // Mens han skriver, er feltet fasit
            if (e.PropertyName != nameof(PrognoseSide.Tekst))
            {
                _tegn();
            }
        }

        /// <summary>«Bare juli, eller fra juli og framover?» med oversikt over månedene (Tor 26.12.2026).</summary>
        private async Task SporAsync(Endringsvalg v)
        {
            string? svar = null;
            var boks = new ContentDialog { XamlRoot = _h.XamlRoot, RequestedTheme = ElementTheme.Dark };
            var ruter = new Grid { ColumnSpacing = 6, RowSpacing = 6 };
            for (int i = 0; i < 4; i++)
            {
                ruter.ColumnDefinitions.Add(new ColumnDefinition());
            }
            int n = 0;
            foreach ((string maned, string belop, bool denne) in v.Maneder)
            {
                if (n % 4 == 0)
                {
                    ruter.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                }
                var rute = new Border
                {
                    Background = Ui.Flate,
                    BorderBrush = denne ? Ui.Lenke : Ui.Pensel(0x38383B),
                    BorderThickness = new Thickness(1),
                    CornerRadius = new CornerRadius(6),
                    Padding = new Thickness(6, 4, 6, 5),
                    Child = Ui.Stabel(0, Ui.Liten(maned).Med(t => t.HorizontalAlignment = HorizontalAlignment.Center),
                        Ui.Tall(belop, denne ? Ui.Lenke : null).Med(t => t.HorizontalAlignment = HorizontalAlignment.Center)),
                };
                Grid.SetColumn(rute, n % 4);
                Grid.SetRow(rute, n / 4);
                ruter.Children.Add(rute);
                n++;
            }
            Button Valg(Button b, string? verdi)
            {
                b.HorizontalAlignment = HorizontalAlignment.Stretch;
                b.HorizontalContentAlignment = HorizontalAlignment.Center;
                b.Click += (_, _) =>
                {
                    svar = verdi;
                    boks.Hide();
                };
                return b;
            }
            boks.Content = Ui.Stabel(12, Ui.Tekst(v.Tittel, 16), ruter, Ui.Stabel(8,
                Valg(Ui.Hovedknapp(v.BareTekst), "bare"), Valg(Ui.Knapp(v.FramoverTekst), "framover"), Valg(Ui.Knapp(v.BeholdTekst), null))).Med(s => s.Width = 380);
            try
            {
                await boks.ShowAsync();
            }
            catch (System.Runtime.InteropServices.COMException)
            {
                // En annen boks står åpen: da endres ingenting
            }
            _h.Lager.Kjor(() => Side.VelgAsync(svar));
        }

        /// <summary>Hvorfor beløpet er som det er.</summary>
        internal static Grid Forklaring(string tittel, string grunn) => Ui.Kolonner(10, new double[] { 18, -1 },
            new FontIcon { Glyph = "\uE946", FontSize = 14, Foreground = Ui.Lenke, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 3, 0, 0) },
            Ui.Stabel(1, Ui.Tekst(tittel, 13), Ui.Tekst(grunn, 13)));

        public void Rydd()
        {
            Side.PropertyChanged -= Endret;
            Side.Dispose();
        }

        public void Tegn(StackPanel ut)
        {
            if (Side.Data == null)
            {
                ut.Children.Add(Ui.Venter(Side));
                return;
            }
            ut.Children.Add(Ui.Stabel(3,
                Ui.Tekst(Side.OverskriftTekst, 13, Ui.Graa),
                Ui.Tall(Side.TilOvers, Ui.Farge(Side.TilOversFarge), 30).Med(t => t.HorizontalAlignment = HorizontalAlignment.Left),
                Ui.Tekst(Side.TilRadighet),
                Ui.Tekst(PrognoseSide.Forklaring, 13, Ui.Graa)).Marg(Ui.Kant, 20, Ui.Kant, 14));
            ut.Children.Add(Ui.Gruppe("Måneden"));
            if (Side.Inntekt is Prognoserad inntekt)
            {
                Rad(ut, inntekt);
            }
            foreach (Prognoserad inn in Side.AndreInn)
            {
                Rad(ut, inn);
            }
            ut.Children.Add(Ui.Listerad(Ui.Kolonner(12, new double[] { -1, 0 }, Ui.Tekst("Utgifter"), Ui.Tall(Side.Utgifter))));
            foreach (Prognosegruppe g in Side.Grupper)
            {
                ut.Children.Add(Ui.Gruppe(g.Navn, Fmt.Kolonne(g.Rader.Sum(r => r.Belop))));
                foreach (Prognoserad r in g.Rader)
                {
                    Rad(ut, r);
                }
            }
            ut.Children.Add(Ui.Knapp("Legg til eller skjul poster", () => _h.AapneInnstillinger("kategorier"), "\uE70F").Marg(Ui.Kant, 20, Ui.Kant, 8));
        }

        private void Rad(StackPanel ut, Prognoserad r)
        {
            bool apen = Side.Apen == r.Nokkel;
            UIElement venstre = Ui.Rad(8,
                new FontIcon { Glyph = apen ? "\uE70D" : "\uE76C", FontSize = 10, Foreground = Ui.Graa, Width = 12 },
                Ui.Stabel(1, Ui.Tekst(r.Navn), r.Undertekst == null ? null : Ui.Liten(r.Undertekst)));
            var hoyre = Ui.Rad(6);
            if (r.KanTilbakestilles || r.AngrerForslag)
            {
                hoyre.Children.Add(Ui.Ikonknapp("\uE7A7", "Tilbake til forslaget for " + r.Navn, () => _h.Lager.Kjor(() => Side.TilbakeTilForslagAsync(r)), Ui.Lenke));
            }
            if (Side.Redigerer == r.Nokkel)
            {
                TextBox felt = Ui.Felt("Nytt beløp for " + r.Navn, Side.Tekst, v => Side.Tekst = v, bredde: 120, overskrift: false, tall: true);
                AutomationProperties.SetAutomationId(felt, "prognose-felt");
                bool ferdig = false;
                felt.Loaded += (_, _) =>
                {
                    felt.Focus(FocusState.Programmatic);
                    felt.SelectAll();
                };
                felt.PreviewKeyDown += (_, e) =>
                {
                    if (e.Key == VirtualKey.Enter)
                    {
                        e.Handled = ferdig = true;
                        _h.Lager.Kjor(Side.LagreAsync);
                    }
                    else if (e.Key == VirtualKey.Escape)
                    {
                        e.Handled = ferdig = true;
                        Side.AvbrytRedigering();
                    }
                };
                felt.LostFocus += (_, _) =>
                {
                    // Tegnes siden på nytt, forsvinner feltet uten at Tor gikk ut av det
                    if (!ferdig && felt.IsLoaded)
                    {
                        ferdig = true;
                        _h.Lager.Kjor(Side.LagreAsync);
                    }
                };
                hoyre.Children.Add(felt);
            }
            else if (r.KanEndres)
            {
                Button b = Ui.Knapp(r.BelopTekst, () => _h.Lager.Kjor(() => Side.RedigerAsync(r)), hjelp: "Endre anslaget");
                b.Content = Ui.Tall(r.BelopTekst);
                b.HorizontalContentAlignment = HorizontalAlignment.Right;
                b.MinWidth = 100;
                AutomationProperties.SetName(b, r.Navn + " " + r.BelopTekst + ". Endre anslaget");
                hoyre.Children.Add(b);
            }
            else
            {
                hoyre.Children.Add(Ui.Tall(r.BelopTekst));
            }
            ut.Children.Add(Ui.Knapperad(venstre, r.Navn + (apen ? ", skjul historikken" : ", vis historikken"), () => _h.Lager.Kjor(() => Side.VeksleHistorikkAsync(r.Nokkel)), hoyre));
            if (!apen)
            {
                return;
            }
            var under = new StackPanel { Padding = new Thickness(Ui.Kant + 22, 6, Ui.Kant, 10), Background = Ui.Flate };
            if (r.Grunn != null)
            {
                under.Children.Add(Forklaring(r.GrunnTittel, r.Grunn).Marg(0, 4, 0, 8));
            }
            if (Side.Linjer is not IReadOnlyList<Historikklinje> linjer)
            {
                under.Children.Add(Ui.Liten("Henter"));
            }
            else if (linjer.Count == 0)
            {
                under.Children.Add(Ui.Tekst(Side.TomTekst, 13, Ui.Graa));
            }
            else
            {
                foreach (Historikklinje l in linjer)
                {
                    under.Children.Add(Ui.Kolonner(12, new double[] { -1, 0 }, Ui.Tekst(l.Tekst + (l.Dato == null ? "" : " · " + l.Dato), 13), Ui.Tall(l.Belop, str: 13)).Marg(0, 3, 0, 3));
                }
            }
            ut.Children.Add(under);
        }
    }

    /// <summary>Én framtidig måned som egen side.</summary>
    internal sealed class PrognoseSkjerm : Skjerm
    {
        private readonly Prognosevisning _v;

        public PrognoseSkjerm(Hovedside h, DateOnly maned) : base(h) => _v = new Prognosevisning(h, maned, Oppfrisk);

        public override string Navn => _v.Side.Tittel;

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn));
            _v.Tegn(Innhold);
        }

        public override void Rydd()
        {
            _v.Rydd();
            base.Rydd();
        }
    }

    /// <summary>Ett år framover: til overs og til rådighet per måned.</summary>
    internal sealed class FramoverSkjerm : Skjerm
    {
        private readonly FramoverSide _side;

        public FramoverSkjerm(Hovedside h) : base(h) => _side = Koble(new FramoverSide(h.Lager));

        public override string Navn => "Framover";

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel("Framover", "Et anslag for det neste året. " + PrognoseSide.Forklaring + "."));
            if (_side.Maneder.Count == 0)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            double[] bredder = { -1, 110, 110 };
            Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, bredder, Ui.Liten("Måned"), Ui.Tall("Til overs", Ui.Graa, 12), Ui.Tall("Til rådighet", Ui.Graa, 12)), 2).Med(b => b.MinHeight = 34));
            foreach (Prognosemaned m in _side.Maneder)
            {
                Innhold.Children.Add(Ui.Knapperad(
                    Ui.Kolonner(16, bredder, Ui.Tekst(m.Navn), Ui.Tall(Fmt.Kolonne(m.TilOvers), Ui.Farge(m.TilOversFarge)), Ui.Tall(m.SamletTekst, Ui.Farge(m.SamletFarge), fet: true)),
                    $"{m.Navn}, {m.TilOversTekst}, til rådighet {m.SamletTekst}", () => H.Aapne(new PrognoseSkjerm(H, m.Maned))));
            }
        }
    }

    /// <summary>Inntektene i måneden, og det som står i banken.</summary>
    internal sealed class InntekterSkjerm : Skjerm
    {
        private readonly InntekterSide _side;

        public InntekterSkjerm(Hovedside h, DateOnly maned) : base(h)
        {
            _side = Koble(new InntekterSide(h.Lager, maned));
            Folg(h.Lager, nameof(Lager.Laster));
        }

        public override string Navn => _side.Tittel;

        protected override string Toppstempel() => L.Synker.ToString();

        protected override IEnumerable<UIElement?> Knapper()
        {
            yield return Ui.Toppknapp(L.Synker ? "Henter" : "Hent fra banken", () => L.Kjor(L.SynkAsync), "\uE72C", hjelp: "Ctrl+Shift+R", paa: !L.Synker);
            yield return Ui.Toppknapp("Forrige måned", () => H.Aapne(new InntekterSkjerm(H, _side.Maned.AddMonths(-1))), "\uE81C");
        }

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(_side.Tittel));
            if (_side.Data is not Inntekter d)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            Innhold.Children.Add(Ui.Flyt(
                Nokkeltall("Teller i budsjettet", _side.Sum, Fargetone.Gronn),
                _side.Pengealder == null ? null : Nokkeltall("Pengealder", _side.Pengealder)).Med(f => f.Mellomrom = 36).Marg(Ui.Kant, 0, Ui.Kant, 8));

            if (_side.Faste.Count > 0 || d.Ventes.Count > 0)
            {
                Innhold.Children.Add(Ui.Gruppe("Faste inntekter"));
                foreach (Inntekt i in _side.Faste)
                {
                    Rad(i.Navn, _side.Undertekst(i), Fmt.Kolonne(i.Belop), "\uE73E", Fargetone.Gronn);
                }
                foreach (VentetInntekt v in d.Ventes)
                {
                    Rad(v.Navn, v.Undertekst, Fmt.Kolonne(v.Belop), "\uE823", Fargetone.Dempet, dempet: true);
                }
            }
            if (d.IkkeMed.Count > 0)
            {
                Innhold.Children.Add(Ui.Gruppe("Ikke tatt med"));
                foreach (Inntekt i in d.IkkeMed)
                {
                    Button med = Ui.Knapp("Ta med", () => L.Kjor(() => _side.TaMedAsync(i)), hjelp: "Lar inntekten telle i budsjettet", paa: _side.KanTaMed);
                    AutomationProperties.SetName(med, "Ta med " + i.Navn);
                    Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0, 0 },
                        Ui.Stabel(1, Ui.Tekst(i.Navn, farge: Ui.Farge(Fargetone.Oransje)), Ui.Liten(_side.Undertekst(i))), Ui.Tall(Fmt.Kolonne(i.Belop)), med)));
                }
            }
            if (_side.Andre.Count > 0)
            {
                Innhold.Children.Add(Ui.Gruppe("Andre"));
                foreach (Inntekt i in _side.Andre)
                {
                    Rad(i.Navn, _side.Undertekst(i), Fmt.Kolonne(i.Belop), null, Fargetone.Vanlig);
                }
            }
            if (_side.IBanken.Count > 0)
            {
                Innhold.Children.Add(Ui.Gruppe("I banken"));
                foreach (Bankrad b in _side.IBanken)
                {
                    Innhold.Children.Add(Ui.Knapperad(Ui.Kolonner(16, new double[] { -1, 0 },
                        Ui.Stabel(1, Ui.Tekst(b.Konto.Navn), b.Hentet == null ? null : Ui.Liten(b.Hentet), b.Avvik == null ? null : Ui.Liten(b.Avvik, Ui.Farge(Fargetone.Oransje))),
                        Ui.Tall(b.Belop)), b.Konto.Navn + " " + b.Belop, () => H.GaaTil("konto:" + b.Konto.Id)));
                }
            }
        }

        internal static StackPanel Nokkeltall(string navn, string? tall, Fargetone farge = Fargetone.Vanlig) =>
            Ui.Stabel(2, Ui.Liten(navn), Ui.Tall(tall, Ui.Farge(farge), 16).Med(t => t.HorizontalAlignment = HorizontalAlignment.Left));

        private void Rad(string navn, string under, string belop, string? glyf, Fargetone farge, bool dempet = false) =>
            Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(12, new double[] { 18, -1, 0 },
                glyf == null ? null : new FontIcon { Glyph = glyf, FontSize = 14, Foreground = Ui.Farge(farge) },
                Ui.Stabel(1, Ui.Tekst(navn), Ui.Liten(under)), Ui.Tall(belop, dempet ? Ui.Graa : null))));
    }
}
