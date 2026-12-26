using Microsoft.UI.Xaml.Automation;

namespace Budsjett.Win.Sider
{
    /// <summary>Plan: grafen over tid, snittet, gjelda og langtidsmålene.</summary>
    internal sealed class PlanSkjerm : Skjerm
    {
        private readonly PlanSide _side;

        public PlanSkjerm(Hovedside h) : base(h)
        {
            _side = Koble(new PlanSide(h.Lager));
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode), nameof(Lager.Laster), nameof(Lager.Synker));
        }

        public override string Navn => "Plan";
        public override string Rot => "plan";

        public void VisFemStorste(bool vis) => _side.FemStorste = vis;

        public void VisNettoformue()
        {
            _side.Visning = Visning.Nettoformue;
            Rull.ChangeView(null, 0, null, true);
        }

        protected override string Toppstempel() => H.Toppstempel;

        protected override IEnumerable<UIElement?> Knapper() => H.Toppknapper(gjennomgang: true);

        protected override void Tegn()
        {
            OverTidDelen();
            SnittDelen();
            if (_side.TilGode is TilGode g)
            {
                Innhold.Children.Add(Ui.Gruppe("Til gode for felles"));
                Innhold.Children.Add(Ui.Knapperad(Ui.Kolonner(16, new double[] { -1, 0 },
                    Ui.Stabel(1, Ui.Tekst(g.Navn), _side.TilGodeTekst == null ? null : Ui.Liten(_side.TilGodeTekst)), Ui.Tall(Fmt.Belop(g.Belop))), g.Tekst, () => H.AapneKategori(g.KategoriId)));
            }
            Innhold.Children.Add(Ui.Gruppe("Gjeld"));
            if (_side.Gjeld.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt(PlanSide.IngenGjeld));
            }
            foreach (Gjeld x in _side.Gjeld)
            {
                Innhold.Children.Add(Ui.Knapperad(Ui.Kolonner(16, new double[] { -1, 0 },
                    Ui.Stabel(1, Ui.Tekst(x.Navn), x.RenteTekst == null ? null : Ui.Liten(x.RenteTekst)), Ui.Tall(x.Gjenstar)), x.Navn + ", gjenstår " + x.Gjenstar,
                    () => H.Aapne(new NedbetalingSkjerm(H, x)), hjelp: "Nedbetalingsplan"));
            }

            Innhold.Children.Add(Ui.Gruppe("Langtidsmål", null, Ui.Knapp("Nytt mål", NyttMal, "\uE710")));
            if (_side.Mal.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt(PlanSide.IngenMal));
            }
            foreach (Malrad m in _side.Mal)
            {
                Innhold.Children.Add(Ui.Knapperad(Malet(m), m.Navn + ", " + m.SpartTekst, () => H.Aapne(new LangtidsmalSkjerm(H, _side.Rediger(m)))));
            }

            Innhold.Children.Add(Ui.Gruppe("Rapporter"));
            Innhold.Children.Add(Ui.Knapperad(Ui.Stabel(1, Ui.Tekst("Inntekt mot utgift"), Ui.Liten("Det som kom inn og gikk ut, måned for måned")), "Inntekt mot utgift", () => H.Aapne(new InntektMotUtgiftSkjerm(H))));
            Innhold.Children.Add(Ui.Knapperad(Ui.Stabel(1, Ui.Tekst("Alder på pengene"), Ui.Liten("Hvor lenge pengene ligger før de brukes")), "Alder på pengene", () => H.Aapne(new PengealderSkjerm(H))));
        }

        private void NyttMal()
        {
            bool kladd = H.Kladder.Remove("mal", out object? k);
            H.Aapne(new LangtidsmalSkjerm(H, kladd ? (LangtidsmalSkjema)k! : _side.NyttMal()));
        }

        private static UIElement Malet(Malrad m)
        {
            string under = string.Join(" · ", new[] { m.Ferdig ? "Nådd" : null, m.InnenTekst, m.Ferdig ? null : m.BehovTekst, m.Mal.Notat }.Where(s => !string.IsNullOrWhiteSpace(s)));
            var strek = new Grid { Height = 4, Width = 260, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 5, 0, 2) };
            if (m.Fremdrift is double f)
            {
                strek.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(f, GridUnitType.Star) });
                strek.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1 - f, GridUnitType.Star) });
                strek.Children.Add(new Border { Background = Ui.Pensel(0x38383B), CornerRadius = new CornerRadius(2) }.Med(b => Grid.SetColumnSpan(b, 2)));
                strek.Children.Add(new Border { Background = f >= 1 || m.Ferdig ? Ui.Farge(Fargetone.Gronn) : Ui.Pensel(0x3987E5), CornerRadius = new CornerRadius(2) });
            }
            return Ui.Kolonner(16, new double[] { -1, 0 },
                Ui.Stabel(1, Ui.Rad(8, m.Ferdig ? new FontIcon { Glyph = "\uE73E", FontSize = 13, Foreground = Ui.Farge(Fargetone.Gronn) } : null, Ui.Tekst(m.Navn)),
                    m.Fremdrift == null ? null : strek, under.Length == 0 ? null : Ui.Liten(under)),
                Ui.Tall(m.SpartTekst));
        }

        // ---- Over tid ----

        private void OverTidDelen()
        {
            StackPanel s = Ui.Stabel(12, Ui.Overskrift("Over tid", 18, Ui.Topptekst));
            s.Margin = new Thickness(Ui.Kant, 20, Ui.Kant, 0);
            Innhold.Children.Add(s);
            var valg = new List<UIElement?> { Ui.Valg("Vis", new[] { "Inntekt", "Utgifter", "Nettoformue" }, (int)_side.Visning, v => _side.Visning = (Visning)v) };
            if (_side.Visning != Visning.Nettoformue)
            {
                valg.Add(Ui.Valg("Graf", new[] { "Linjer", "Søyler" }, _side.Linjer ? 0 : 1, v => _side.Linjer = v == 0));
            }
            if (_side.Visning == Visning.Utgifter)
            {
                valg.Add(Ui.Valg("Deling", new[] { "Samlet", "Fem største" }, _side.FemStorste ? 1 : 0, v => _side.FemStorste = v == 1));
                valg.Add(Kategoriknapp());
            }
            if (_side.Visning == Visning.Inntekt && _side.Hvem.Count > 1)
            {
                valg.AddRange(_side.Hvem.Select(h => (UIElement?)Ui.Avkryssing(Historikk.InntektNavn(h), Historikk.InntektNavn(h), _side.VisesHvem(h), paa => _side.VisHvem(h, paa))));
            }
            s.Children.Add(Ui.Flyt(valg.ToArray()).Med(f => f.Mellomrom = 18));
            if (_side.OverTid is not OverTid o)
            {
                s.Children.Add(Ui.Venter(_side).Marg(0, 24, 0, 24));
                return;
            }
            if (o.Punkter.Count == 0)
            {
                s.Children.Add(Ui.Tekst("Ingen tall å vise for dette valget.", 14, Ui.Graa).Marg(0, 12, 0, 12));
                return;
            }
            List<DateOnly> maneder = o.Punkter.Select(p => p.Maned).Distinct().OrderBy(m => m).ToList();
            uint Farge(string serie, int nr)
            {
                if (serie == OverTid.Resten)
                {
                    return Graf.Ovrige;
                }
                // Fargen følger personen, også når en annen er skjult
                int fast = _side.Visning == Visning.Inntekt ? _side.Hvem.Select(Historikk.InntektNavn).ToList().IndexOf(serie) : nr;
                return Graf.Farger[Math.Max(0, fast) % Graf.Farger.Length];
            }
            var serier = o.Serier.Select((navn, nr) => new Grafserie(navn, Farge(navn, nr), maneder.Select(m => o.Punkter.FirstOrDefault(p => p.Maned == m && p.Serie == navn)?.Sum
                ?? (_side.Visning == Visning.Nettoformue ? null : 0m)).ToList())).ToList();
            bool netto = _side.Visning == Visning.Nettoformue;
            s.Children.Add(Ui.Tekst(o.SnittTekst, 16));
            s.Children.Add(new Graf(new Grafdata
            {
                Navn = _side.Visning switch { Visning.Inntekt => "Inntekt over tid", Visning.Utgifter => "Utgifter over tid", _ => "Nettoformue over tid" },
                Maneder = maneder,
                Serier = serier,
                Type = netto ? Graftype.Flate : _side.Linjer ? Graftype.Linjer : Graftype.Stablet,
                Trend = netto || o.Trend.Count < 2 ? null : new Grafserie("Trend (12 mnd snitt)", 0xD6D6D9, maneder.Select(m => o.Trend.FirstOrDefault(p => p.Maned == m)?.Sum).ToList()),
                Strek = netto ? null : o.Snitt,
                Strektekst = o.SnittTekst,
            }));
            if (o.TrendForklaring != null)
            {
                s.Children.Add(Ui.Tekst(o.TrendForklaring, 13, Ui.Graa).Med(t => t.MaxWidth = 720).Med(t => t.HorizontalAlignment = HorizontalAlignment.Left));
            }
        }

        private Button Kategoriknapp()
        {
            Button b = Ui.Knapp(_side.KategoriTekst, null, pil: true, hjelp: "Velg hvilke kategorier som er med");
            AutomationProperties.SetAutomationId(b, "Velg kategorier");
            b.Click += (_, _) =>
            {
                var liste = new StackPanel();
                foreach (string k in _side.OverTid?.AlleKategorier ?? Array.Empty<string>())
                {
                    liste.Children.Add(Ui.Avkryssing(k, k, _side.ErValgt(k), paa => _side.VelgKategori(k, paa)));
                }
                var f = new Flyout { Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.BottomEdgeAlignedLeft };
                f.Content = Ui.Stabel(8, Ui.Knapp("Alle kategorier", () =>
                {
                    f.Hide();
                    _side.VelgAlleKategorier();
                }), new ScrollViewer { Content = liste, MaxHeight = 360, Width = 280 });
                f.ShowAt(b);
            };
            return b;
        }

        // ---- Snitt ----

        private void SnittDelen()
        {
            Innhold.Children.Add(Ui.Gruppe("Snitt per måned"));
            if (_side.SnittTomTekst is string tom)
            {
                Innhold.Children.Add(Ui.Avsnitt(tom));
                return;
            }
            Innhold.Children.Add(Ui.Avsnitt("De tre siste hele månedene.", 8, 4));
            Innhold.Children.Add(Ui.Flyt(
                InntekterSkjerm.Nokkeltall("Inntekt", _side.SnittInntekt),
                InntekterSkjerm.Nokkeltall("Utgifter", _side.SnittUtgifter),
                InntekterSkjerm.Nokkeltall("Til overs", _side.SnittTilOvers, _side.SnittTilOversFarge)).Med(f => f.Mellomrom = 36).Marg(Ui.Kant, 6, Ui.Kant, 12));
            long storst = Math.Max(1, _side.Utgifter.Select(u => u.PerManed).DefaultIfEmpty(1).Max());
            foreach (Snitt u in _side.Utgifter)
            {
                var strek = new Border { Height = 6, CornerRadius = new CornerRadius(3), Background = Ui.Pensel(0x3987E5), HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Center };
                double del = u.PerManed / (double)storst;
                Grid soyle = Ui.Kolonner(0, new[] { -Math.Max(del, 0.005), -Math.Max(1 - del, 0.0001) }, strek);
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, -1, 100 }, Ui.Tekst(u.Navn), soyle, Ui.Tall(Fmt.Kolonne(u.PerManed))), 6).Med(b => b.MinHeight = 38));
            }
        }
    }

    /// <summary>Nedbetalingsplanen for ett lån eller kort.</summary>
    internal sealed class NedbetalingSkjerm : Skjerm
    {
        private readonly Nedbetaling _n;
        private readonly StackPanel _svar = Ui.Stabel(12);
        private readonly TextBlock _manedlig = Ui.Tall("", str: 18);

        public NedbetalingSkjerm(Hovedside h, Gjeld g) : base(h)
        {
            _n = new Nedbetaling(g, h.Lager.Naa);
            void Endret(object? s, System.ComponentModel.PropertyChangedEventArgs e) => VisSvar();
            _n.PropertyChanged += Endret;
            VedSlutt(() => _n.PropertyChanged -= Endret);
        }

        public override string Navn => _n.Navn;

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(_n.Navn, "Nedbetalingsplan. Den regnes på PC-en og lagres ikke."));
            var skyver = new Slider { Minimum = (double)_n.Minst, Maximum = (double)_n.Mest, StepFrequency = Nedbetaling.Trinn, SmallChange = Nedbetaling.Trinn, LargeChange = 1000, Value = (double)_n.Manedlig, Width = 320, IsThumbToolTipEnabled = false };
            Ui.Navn(skyver, "Betaling per måned");
            skyver.ValueChanged += (_, e) => _n.Manedlig = (decimal)e.NewValue;
            Innhold.Children.Add(Ui.Flyt(
                InntekterSkjerm.Nokkeltall("Gjenstår", _n.Gjenstar),
                Ui.Felt("Effektiv rente i prosent", _n.RenteTekst, v => _n.RenteTekst = v, bredde: 170, tall: true),
                Ui.Stabel(2, Ui.Tekst("Betaling per måned"), Ui.Rad(14, skyver, Ui.Gjenbruk(_manedlig)))).Med(f => f.Mellomrom = 32).Marg(Ui.Kant, 0, Ui.Kant, 18));
            Innhold.Children.Add(Ui.Gjenbruk(_svar).Marg(Ui.Kant, 0, Ui.Kant, 0));
            VisSvar();
        }

        private void VisSvar()
        {
            _manedlig.Text = _n.ManedligTekst;
            _svar.Children.Clear();
            if (_n.Advarsel is string a)
            {
                _svar.Children.Add(Ui.Tekst(a, 14, Ui.Farge(Fargetone.Oransje)));
            }
            else
            {
                _svar.Children.Add(Ui.Flyt(InntekterSkjerm.Nokkeltall("Gjeldfri", _n.GjeldfriTekst, Fargetone.Gronn), InntekterSkjerm.Nokkeltall("Renter til sammen", _n.RenterTekst)).Med(f => f.Mellomrom = 36));
            }
            if (_n.Punkter.Count > 1 && _n.Advarsel == null)
            {
                _svar.Children.Add(new Graf(new Grafdata
                {
                    Navn = "Gjeld som gjenstår",
                    Maneder = _n.Punkter.Select(p => p.Maned).ToList(),
                    Serier = new[] { new Grafserie("Gjenstår", Graf.Farger[0], _n.Punkter.Select(p => (decimal?)p.Saldo).ToList()) },
                    Type = Graftype.Flate,
                }));
            }
            _svar.Children.Add(Ui.Tekst(Nedbetaling.Forklaring, 13, Ui.Graa).Med(t => t.MaxWidth = 720).Med(t => t.HorizontalAlignment = HorizontalAlignment.Left));
        }
    }

    /// <summary>Rapporten «Inntekt mot utgift».</summary>
    internal sealed class InntektMotUtgiftSkjerm : Skjerm
    {
        private const uint Inn = 0x199E70, Ut = 0x9085E9;
        private readonly InntektMotUtgift _side;

        public InntektMotUtgiftSkjerm(Hovedside h) : base(h) => _side = Koble(new InntektMotUtgift(h.Lager));

        public override string Navn => "Inntekt mot utgift";

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn, InntektMotUtgift.Forklaring));
            if (_side.Maneder is not IReadOnlyList<InnUtManed> m)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            if (_side.IngenTall)
            {
                Innhold.Children.Add(Ui.Tomt("Ingen tall ennå", "Rapporten kommer når budsjettet har transaksjoner."));
                return;
            }
            Innhold.Children.Add(InntekterSkjerm.Nokkeltall("Til overs i snitt, de hele månedene", _side.SnittTekst, _side.SnittFarge).Marg(Ui.Kant, 0, Ui.Kant, 14));
            Innhold.Children.Add(new Graf(new Grafdata
            {
                Navn = "Inntekt mot utgift",
                Maneder = m.Select(x => x.Maned).ToList(),
                Serier = new[] { new Grafserie("Inntekt", Inn, m.Select(x => (decimal?)x.Inn).ToList()), new Grafserie("Utgift", Ut, m.Select(x => (decimal?)x.Ut).ToList()) },
                Type = Graftype.VedSiden,
            }).Marg(Ui.Kant, 0, Ui.Kant, 8));
            double[] bredder = { -1, 100, 100, 100 };
            Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, bredder, Ui.Liten("Måned"), Ui.Tall("Inntekt", Ui.Graa, 12), Ui.Tall("Utgift", Ui.Graa, 12), Ui.Tall("Til overs", Ui.Graa, 12)), 2).Med(b => b.MinHeight = 32));
            foreach (InnUtManed x in _side.NyesteForst)
            {
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, bredder, Ui.Tekst(x.Navn), Ui.Tall(Fmt.KolonneKr(x.Inn)), Ui.Tall(Fmt.KolonneKr(x.Ut)), Ui.Tall(Fmt.KolonneKr(x.TilOvers), x.Farge == Fargetone.Dempet ? null : Ui.Farge(x.Farge))), 6).Med(b => b.MinHeight = 38));
            }
        }
    }

    /// <summary>Rapporten «Alder på pengene».</summary>
    internal sealed class PengealderSkjerm : Skjerm
    {
        private readonly PengealderSide _side;

        public PengealderSkjerm(Hovedside h) : base(h) => _side = Koble(new PengealderSide(h.Lager));

        public override string Navn => "Alder på pengene";

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn, PengealderSide.Forklaring));
            Innhold.Children.Add(InntekterSkjerm.Nokkeltall("Nå", _side.Naa is int n ? n + " dager" : "Ikke brukt noe ennå", _side.Naa >= PengealderSide.Mal ? Fargetone.Gronn : Fargetone.Vanlig).Marg(Ui.Kant, 0, Ui.Kant, 14));
            if (_side.Punkter is not IReadOnlyList<Alderspunkt> p)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            if (p.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt("Grafen kommer når budsjettet har minst én hel måned."));
                return;
            }
            Innhold.Children.Add(new Graf(new Grafdata
            {
                Navn = "Alder på pengene",
                Maneder = p.Select(x => x.Maned).ToList(),
                Serier = new[] { new Grafserie("Alder", Graf.Farger[0], p.Select(x => (decimal?)x.Dager).ToList()) },
                Strek = PengealderSide.Mal,
                Strektekst = $"Målet er {PengealderSide.Mal} dager",
                Akse = v => ((int)v).ToString(),
                Verdi = v => (int)v == 1 ? "1 dag" : (int)v + " dager",
            }).Marg(Ui.Kant, 0, Ui.Kant, 4));
            Innhold.Children.Add(Ui.Avsnitt($"Den stiplede linjen er målet på {PengealderSide.Mal} dager.", 0));
        }
    }
}
