using Microsoft.UI.Xaml.Automation;

namespace Budsjett.Win.Sider
{
    /// <summary>Kategorien som er åpnet: tallene for måneden, kjøpene, og «Flytt penger» og «Mål» rett under tallene.</summary>
    internal sealed class KategoriSkjerm : Skjerm
    {
        private readonly KategoriSide _side;
        private readonly HashSet<string> _valgte = new HashSet<string>();
        private string _panel;
        private bool _velger;
        private string _del = "";

        /// <param name="panel">«flytt» eller «mal» når det skal stå åpent fra start.</param>
        public KategoriSkjerm(Hovedside h, string id, string panel = "") : base(h)
        {
            KategoriId = id;
            _panel = panel;
            _side = Koble(new KategoriSide(h.Lager, id));
            Folg(_side.Mal, nameof(MalSkjema.BelopTekst), nameof(MalSkjema.InnenDato), nameof(MalSkjema.KanLagre));
            Folg(_side.Flytt, nameof(FlyttSkjema.BelopTekst), nameof(FlyttSkjema.KanFlytte));
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode), nameof(Lager.Laster));
        }

        public string KategoriId { get; }
        public override string Navn => _side.Navn;
        public override BudsjettKategori? Aapen => _side.Kategori;

        // ---- Toppen ----

        protected override string Toppstempel() => string.Join("|", _side.FordelTekst, _side.Kategori?.Fordelt, _side.ErFordelt, _side.SnittValg, _side.HarUndergrupper, _panel, _velger, _side.Kategori == null, _side.HenterManeden, L.ManedFeilet, L.ManedNavn,
            _side.Kategori is BudsjettKategori k ? string.Join(",", Hurtigvalg.Liste(k)) : "");

        protected override IEnumerable<UIElement?> Knapper()
        {
            if (_side.Kategori is not BudsjettKategori k)
            {
                yield break;
            }
            if (_side.HenterManeden)
            {
                yield return Ui.HenterManeden(L);
                yield break;
            }
            Button fordel = Ui.Hovedknapp(_side.ErFordelt ? "Fordelt " + Fmt.Kolonne(k.Fordelt) + " kr" : "Fordel " + Fmt.Kolonne(_side.FordelBelop - k.Fordelt) + " kr", () => L.Kjor(_side.FordelMedAngreAsync), _side.ErFordelt ? "\uE73E" : null,
                hjelp: _side.ErFordelt ? "Målet og det som er brukt er dekket" : "Legges til i Fordelt, som blir " + Fmt.Kolonne(_side.FordelBelop) + " kr. Da er målet og det som er brukt dekket", paa: !_side.ErFordelt);
            fordel.CornerRadius = new CornerRadius(5, 0, 0, 5);
            fordel.MinHeight = 34;
            Button pil = Ui.Hovedknapp("Andre beløp", null);
            pil.Content = new FontIcon { Glyph = "\uE70D", FontSize = 10 };
            pil.CornerRadius = new CornerRadius(0, 5, 5, 0);
            pil.Padding = new Thickness(9, 0, 9, 0);
            pil.MinHeight = 34;
            ToolTipService.SetToolTip(pil, "Andre beløp");
            MenuFlyout meny = Ui.Meny(Ui.Punkt("Skriv beløp", () => Kategorivelger.Skriv(pil, "Fordelt til " + _side.Navn, Fmt.Felt(k.Fordelt), "Lagre beløpet",
                t => Tolk.Belop(t, k.Fordelt) != null, t => L.Kjor(() => _side.SkrivBelopAsync(t)), "«+500» legger til."), "\uE70F"));
            foreach (Hurtigvalg v in Hurtigvalg.Liste(k))
            {
                meny.Items.Add(Ui.Punkt(v.Tittel, () => L.Kjor(() => L.FordelMedAngreAsync(k, v.Belop))));
            }
            pil.Flyout = meny;
            StackPanel delt = Ui.Rad(1, fordel, pil);
            yield return delt;

            yield return Ui.Toppknapp("Flytt penger", () => Panel("flytt"), hjelp: "Mellom kategoriene i budsjettet");
            yield return Ui.Toppknapp("Mål", () => Panel("mal"));
            Button mer = Ui.Toppknapp(null, null, "\uE712", hjelp: "Flere valg", navn: "Flere valg");
            mer.Flyout = Ui.Meny(
                Ui.Punkt("Flytt flere kjøp til en annen kategori", () => Velger(true), "\uE762"),
                _side.HarUndergrupper ? Ui.Punkt("Undergrupper", () => H.Aapne(new UndergrupperSkjerm(H)), "\uE8FD") : null,
                Ui.Punkt("Endre navn eller skjul", () => H.AapneInnstillinger("kategorier"), "\uE70F"));
            yield return mer;
        }

        private void Panel(string navn)
        {
            _panel = _panel == navn ? "" : navn;
            if (_panel.Length > 0)
            {
                Rull.ChangeView(null, 0, null, true);
            }
            TegnNaa();
        }

        private void Velger(bool paa)
        {
            _velger = paa;
            _valgte.Clear();
            Oppfrisk();
        }

        public override bool Tast(Windows.System.VirtualKey tast, bool ctrl, bool shift)
        {
            if (tast == Windows.System.VirtualKey.Escape && (_velger || _panel.Length > 0))
            {
                _velger = false;
                _valgte.Clear();
                _panel = "";
                TegnNaa();
                return true;
            }
            return false;
        }

        public override Task<bool> LukkAsync()
        {
            // Målet lagres når siden i motoren kastes. Kan beløpet ikke leses, må Tor få se det først
            if (_side.Mal.KanLagre)
            {
                return Task.FromResult(true);
            }
            _panel = "mal";
            H.Si("Beløpet i målet kan ikke leses. Rett det, eller velg «Ingen».", 6);
            TegnNaa();
            return Task.FromResult(false);
        }

        // ---- Innholdet ----

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(_side.Navn));
            if (_side.Kategori is not BudsjettKategori k)
            {
                Innhold.Children.Add(L.Oversikt == null ? Ui.Venter(_side) : Ui.Tomt("Kategorien finnes ikke i " + L.ManedNavn.ToLowerInvariant()));
                return;
            }
            if (_side.HenterManeden)
            {
                return; // toppen sier hva som hentes; forrige måneds tall skal ikke stå under den nye tittelen
            }
            TextBox sok = Ui.Felt("Søk i kjøpene", _side.Sok, v => _side.Sok = v, hint: "Søk i kjøpene", bredde: 200, overskrift: false);
            Innhold.Children.Add(new Todelt(Ui.Flyt(
                InntekterSkjerm.Nokkeltall("Fordelt", Fmt.Belop(k.Fordelt)),
                InntekterSkjerm.Nokkeltall("Brukt", Fmt.Belop(k.Aktivitet)),
                InntekterSkjerm.Nokkeltall("Tilgjengelig", Fmt.Belop(k.Tilgjengelig), k.Tilgjengelig < -50 ? Fargetone.Oransje : Fargetone.Vanlig),
                _side.Snitt12Tekst == null ? null : InntekterSkjerm.Nokkeltall("Snitt per måned", _side.Snitt12Tekst),
                L.Maned == L.DenneManed ? null : InntekterSkjerm.Nokkeltall("Måned", L.ManedNavn)).Med(f => f.Mellomrom = 32), sok).Marg(Ui.Kant, 0, Ui.Kant, 14));
            if (_side.Mal.FremdriftTekst is string mal)
            {
                Innhold.Children.Add(Ui.Tekst(mal, 13, Ui.Farge(k.MalFremdrift >= 1 ? Fargetone.Gronn : Fargetone.Gul)).Marg(Ui.Kant, 0, Ui.Kant, 8));
            }
            if (_side.Anslag is Anslag anslag)
            {
                Innhold.Children.Add(Prognosevisning.Forklaring("Anslag " + Fmt.Belop(anslag.Belop), anslag.Grunn).Marg(Ui.Kant, 0, Ui.Kant, 10));
            }
            if (!string.IsNullOrWhiteSpace(k.Notat))
            {
                Innhold.Children.Add(Ui.Tekst(k.Notat, 13, Ui.Graa).Marg(Ui.Kant, 0, Ui.Kant, 8));
            }
            if (_side.Tilbakebetaling is TilbakebetalingBuffer t)
            {
                Innhold.Children.Add(Tilbakebetaling(t));
            }
            if (_panel == "flytt")
            {
                Innhold.Children.Add(Boks(Flytt()));
            }
            else if (_panel == "mal")
            {
                Innhold.Children.Add(Boks(Mal()));
            }
            Kjop();
        }

        private static Border Boks(UIElement innhold) => new Border
        {
            Background = Ui.Flate,
            BorderBrush = Ui.Pensel(0x38383B),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(8),
            Padding = new Thickness(18, 14, 18, 16),
            Margin = new Thickness(Ui.Kant, 8, Ui.Kant, 10),
            MaxWidth = 700,
            HorizontalAlignment = HorizontalAlignment.Left,
            Child = innhold,
        };

        private UIElement Tilbakebetaling(TilbakebetalingBuffer t)
        {
            Button del = Ui.Knapp("Fordel en del", null, paa: TilbakebetalingBuffer.KanBetale(_del));
            void Betal() => L.Kjor(async () =>
            {
                if (await t.BetalDelAsync(_del))
                {
                    _del = "";
                    Oppfrisk();
                }
            });
            del.Click += (_, _) => Betal();
            TextBox felt = Ui.Felt("Del av beløpet", _del, v =>
            {
                _del = v;
                del.IsEnabled = TilbakebetalingBuffer.KanBetale(v);
            }, hint: "Del av beløpet", bredde: 150, overskrift: false, tall: true);
            Ui.VedEnter(felt, Betal);
            return Ui.Stabel(8,
                Ui.Tekst("Felles skylder denne kategorien. Beløpet fordeles hit i budsjettet; ingen penger flyttes i banken.", 13, Ui.Graa),
                Ui.Flyt(Ui.Knapp(t.HeleTekst, () => L.Kjor(t.BetalHeleAsync), "\uE7A7"), felt, del),
                t.FastTekst == null ? null : Ui.Liten(t.FastTekst)).Marg(Ui.Kant, 6, Ui.Kant, 12);
        }

        // ---- Flytt penger ----

        private UIElement Flytt()
        {
            FlyttSkjema f = _side.Flytt;
            Button ok = Ui.Hovedknapp("Flytt beløpet", null, paa: f.KanFlytte);
            void Gjor() => L.Kjor(async () =>
            {
                if (f.KanFlytte && await f.FlyttAsync())
                {
                    _panel = "";
                    TegnNaa();
                }
            });
            ok.Click += (_, _) => Gjor();
            TextBox belop = Ui.Felt("Beløp", f.BelopTekst, v =>
            {
                f.BelopTekst = v;
                ok.IsEnabled = f.KanFlytte;
            }, bredde: 140, tall: true);
            Ui.VedEnter(belop, Gjor);
            return Ui.Stabel(12,
                Ui.Overskrift("Flytt penger", 17, Ui.Topptekst),
                Ui.Valg("Retning", new[] { "Hent hit", "Gi bort" }, f.HentHit ? 0 : 1, v => f.HentHit = v == 0),
                Ui.Flyt(
                    Ui.Stabel(6, Ui.Tekst(f.AnnenTekst), Kategorivelger.Knapp(f.AnnenTekst, () => f.Valg, f.Annen, v => f.Annen = v.Nokkel, minst: 240)),
                    belop).Med(p => p.Mellomrom = 16),
                f.OverforbrukTekst == null ? null : Ui.Lenkeknapp(f.OverforbrukTekst, () =>
                {
                    f.BrukOverforbruk();
                    Oppfrisk();
                }),
                Ui.Rad(8, ok, Ui.Knapp("Lukk", () => Panel("flytt"))),
                Ui.Liten("Beløpet flyttes mellom kategoriene i budsjettet, ikke mellom kontoene i banken."));
        }

        // ---- Mål ----

        private UIElement Mal()
        {
            MalSkjema m = _side.Mal;
            Button ok = Ui.Hovedknapp("Lagre målet", null, paa: m.KanLagre);
            void Gjor() => L.Kjor(async () =>
            {
                if (m.KanLagre && await m.LagreAsync())
                {
                    _panel = "";
                    TegnNaa();
                }
            });
            ok.Click += (_, _) => Gjor();
            TextBox? belop = null;
            if (m.HarBelop)
            {
                belop = Ui.Felt("Beløp", m.BelopTekst, v =>
                {
                    m.BelopTekst = v;
                    ok.IsEnabled = m.KanLagre;
                }, bredde: 160, tall: true);
                Ui.VedEnter(belop, Gjor);
            }
            return Ui.Stabel(12,
                Ui.Overskrift("Mål", 17, Ui.Topptekst),
                Ui.Valg("Type mål", MalSkjema.Typer.Select(t => t.Navn), Math.Max(0, MalSkjema.Typer.ToList().FindIndex(t => t.Type == m.Type)), v => m.Type = MalSkjema.Typer[v].Type),
                m.Forklaring == null ? null : Ui.Tekst(m.Forklaring, 13, Ui.Graa),
                m.HarBelop ? Ui.Flyt(belop, m.HarDato ? Ui.Datofelt("Innen", m.InnenDato, d => m.InnenDato = d) : null).Med(p => p.Mellomrom = 16) : null,
                Ui.Rad(8, ok, Ui.Knapp("Lukk", () => Panel("mal"), hjelp: "Det du har skrevet, lagres når du går ut av kategorien")));
        }

        // ---- Kjøpene ----

        private void Kjop()
        {
            if (_velger)
            {
                Button flytt = Ui.Hovedknapp(_valgte.Count == 0 ? "Merk kjøpene du vil flytte" : $"Flytt {_valgte.Count} til", null, pil: _valgte.Count > 0, paa: _valgte.Count > 0);
                flytt.Click += (_, _) => Kategorivelger.Vis(flytt, _side.Flyttevalg, null, v =>
                {
                    List<string> ider = _valgte.ToList();
                    Velger(false);
                    L.Kjor(() => _side.FlyttAsync(ider, v.Nokkel));
                });
                Innhold.Children.Add(Ui.Rad(8, flytt, Ui.Knapp("Avbryt", () => Velger(false))).Marg(Ui.Kant, 0, Ui.Kant, 12));
            }
            if (_side.Kjop.Count == 0)
            {
                Innhold.Children.Add(_side.Lastet ? Ui.Avsnitt(_side.Sok.Length > 0 ? "Ingen treff i " + Fmt.BareManed(L.Maned) : "Ingen kjøp i " + Fmt.BareManed(L.Maned) + " ennå") : Ui.Venter(_side));
            }
            foreach (Kjopsrad r in _side.Kjop)
            {
                Innhold.Children.Add(Rad(r));
            }
            foreach (Kjopsmaned e in _side.Eldre)
            {
                Innhold.Children.Add(Ui.Gruppe(e.Navn, Fmt.Kolonne(e.Kjop.Sum(x => x.Belop))));
                foreach (Kjopsrad r in e.Kjop)
                {
                    Innhold.Children.Add(Rad(r));
                }
            }
            if (_side.FinnesEldre)
            {
                Innhold.Children.Add(Ui.Knapp("Vis eldre", () => L.Kjor(_side.VisEldreAsync)).Marg(Ui.Kant, 16, Ui.Kant, 8));
            }
        }

        private UIElement Rad(Kjopsrad r)
        {
            Transaksjon t = r.Transaksjon;
            string belop = Belop(r.Belop);
            // Beløpene står rett under hverandre ytterst; knappen har sin egen plass innenfor
            double plass = !r.KanFlyttes ? 0 : r.Forslag == null ? 40 : 220;
            UIElement dato = Ui.Tekst(Fmt.KortDato(t.Dato, L.Naa), 13, Ui.Graa);
            UIElement navn = Ui.Stabel(1, Ui.Tekst(t.Tittel), Ui.Liten((t.IkkeSendt ? "Ikke sendt ennå · " : "") + t.Konto + (string.IsNullOrWhiteSpace(t.Notat) ? "" : " · " + t.Notat), t.IkkeSendt ? Ui.Farge(Fargetone.Oransje) : null));
            UIElement tall = Ui.Stabel(1, Ui.Tall(belop, Ui.Farge(r.Farge)), r.AvTekst == null ? null : Ui.Tall(r.AvTekst, Ui.Graa, 12)).Med(p => p.VerticalAlignment = VerticalAlignment.Center);
            UIElement innhold = _velger
                ? Ui.Kolonner(14, new double[] { 20, 70, -1, 0 }, new FontIcon { Glyph = _valgte.Contains(t.Id) ? "\uE73A" : "\uE739", FontSize = 16, Foreground = r.KanFlyttes ? Ui.Lenke : Ui.Pensel(0x5A5A5D) }, dato, navn, tall)
                : Ui.Kolonner(14, new double[] { 70, -1, plass, r.AvTekst == null ? 84 : 120 }, dato, navn, null, tall);
            if (_velger)
            {
                Border b = Ui.Knapperad(innhold, $"{t.Tittel}, {belop}, {(_valgte.Contains(t.Id) ? "merket" : "ikke merket")}", () =>
                {
                    if (r.KanFlyttes && !_valgte.Remove(t.Id))
                    {
                        _valgte.Add(t.Id);
                    }
                    Oppfrisk();
                });
                AutomationProperties.SetAutomationId(b.Child, "kjop-" + t.Id);
                ((Button)b.Child).IsEnabled = r.KanFlyttes;
                return b;
            }

            Button? flytt = null;
            if (r.KanFlyttes)
            {
                flytt = r.Forslag is Forslagsvalg f
                    ? Ui.Knapp(f.Navn, () => L.Kjor(() => _side.FlyttAsync(new[] { t.Id }, f.Id)), "\uE72A", hjelp: "Forslag: flytt kjøpet til " + f.Navn)
                    : Ui.Ikonknapp("\uE8DE", "Flytt " + t.Tittel + " til en annen kategori");
                if (r.Forslag == null)
                {
                    flytt.Click += (_, _) => VelgFlytt(flytt, t);
                }
            }
            Border rad = Ui.Knapperad(innhold, $"{Fmt.KortDato(t.Dato, L.Naa)} {t.Tittel}, {belop}", () => H.AapneTransaksjon(new TransaksjonsSkjema(L, t)), null, "Åpne kjøpet");
            if (flytt != null)
            {
                UIElement knapp = rad.Child;
                rad.Child = null;
                var lag = new Grid();
                lag.Children.Add(knapp);
                flytt.HorizontalAlignment = HorizontalAlignment.Right;
                flytt.VerticalAlignment = VerticalAlignment.Center;
                flytt.Margin = new Thickness(0, 0, Ui.Kant + (r.AvTekst == null ? 84 : 120) + 14, 0);
                lag.Children.Add(flytt);
                rad.Child = lag;
            }
            rad.ContextFlyout = Ui.Meny(
                Ui.Punkt("Rediger", () => H.AapneTransaksjon(new TransaksjonsSkjema(L, t)), "\uE70F"),
                r.KanFlyttes ? Ui.Punkt("Flytt til en annen kategori", () => VelgFlytt(rad, t), "\uE8DE") : null,
                Ui.Punkt("Kopier mottaker", () => Kopier(t.Tittel), "\uE8C8"));
            return rad;
        }

        private void VelgFlytt(FrameworkElement anker, Transaksjon t) =>
            Kategorivelger.Vis(anker, _side.Flyttevalg, null, v => L.Kjor(() => _side.FlyttAsync(new[] { t.Id }, v.Nokkel)));

        /// <summary>«−412,50»: med øre og fortegn, uten «kr», som i skissen.</summary>
        internal static string Belop(long ore) => (ore > 0 ? "+" : "") + Fmt.Belop(ore, true).Replace("kr", "").TrimEnd(' ', '\u00a0', '\u202f');

        internal KategoriSide Side => _side;
    }

    /// <summary>Undergruppene i Diverse. Hver av dem kan bli en egen kategori.</summary>
    internal sealed class UndergrupperSkjerm : Skjerm
    {
        private readonly UndergrupperSide _side;

        public UndergrupperSkjerm(Hovedside h) : base(h) => _side = Koble(new UndergrupperSide(h.Lager));

        public override string Navn => "Undergrupper";

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel("Undergrupper i Diverse", "Det som går igjen, kan bli en egen kategori. Kjøpene flyttes med."));
            if (_side.Grupper.Count == 0)
            {
                Innhold.Children.Add(_side.Laster || _side.HentingFeilet ? Ui.Venter(_side) : Ui.Tomt("Ingen undergrupper", "De kommer når Diverse har kjøp som ligner på hverandre."));
                return;
            }
            foreach (Undergruppe g in _side.Grupper)
            {
                Button ut = Ui.Knapp("Lag egen kategori", null);
                AutomationProperties.SetName(ut, "Lag egen kategori av " + g.Detalj);
                ut.Click += (_, _) => Kategorivelger.Skriv(ut, "Navn på kategorien", g.Detalj.Length > KategoriInfo.MaksNavn ? "" : g.Detalj, "Lag kategorien", KategorierSide.GyldigNavn,
                    n => L.Kjor(() => _side.SkillUtAsync(g, n)), KategorierSide.Hjelpetekst);
                Innhold.Children.Add(Ui.Listerad(Ui.Kolonner(16, new double[] { -1, 0, 0 }, Ui.Stabel(1, Ui.Tekst(g.Detalj), Ui.Liten(g.Tekst)), Ui.Tall(Fmt.Belop(g.Sum)), ut)));
            }
        }
    }
}
