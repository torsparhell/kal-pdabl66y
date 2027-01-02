using Microsoft.UI.Xaml.Automation;
using Windows.System;

namespace Budsjett.Win.Sider
{
    /// <summary>Nye kjøp med forslag, og de som mangler kategori. Alt gjøres rett på raden.</summary>
    internal sealed class GjennomgangSkjerm : Skjerm
    {
        private readonly Gjennomgang _side;
        private int _gjetninger;

        public GjennomgangSkjerm(Hovedside h) : base(h)
        {
            _side = Koble(new Gjennomgang(h.Lager));
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode));
            L.Kjor(HentGjetningerAsync);
        }

        /// <summary>Nye gjetninger fra kortfakturaen som venter på å bli bekreftet, vises på knappen.</summary>
        private async System.Threading.Tasks.Task HentGjetningerAsync()
        {
            if (L.TallPaPc?.Invoke() != true)
            {
                return;
            }
            try
            {
                var svar = (await L.Api.KallAsync("faktura_status")).Data;
                _gjetninger = svar.TryGetProperty("gjetninger", out var g) ? g.GetArrayLength() : 0;
                Oppfrisk();
            }
            catch (BudsjettFeil)
            {
                // Låst eller uten kontakt: knappen står uten tall
            }
        }

        public override string Navn => "Til gjennomgang";
        public override string Rot => "gjennomgang";

        private bool NoeKanGodtas => _side.Grupper.Any(g => g.KanGodtas);

        /// <summary>«godta alle» med stemmen. Venter til lista er hentet.</summary>
        public async Task GodtaAlleAsync()
        {
            if (!_side.Lastet)
            {
                await _side.LastAsync();
            }
            _side.GodtaAlle();
        }

        protected override string Toppstempel() => $"{H.Toppstempel}|{NoeKanGodtas}|{_side.Undertittel}";

        protected override IEnumerable<UIElement?> Knapper() => H.Toppknapper(gjennomgang: false);

        protected override IEnumerable<UIElement?> Underlinjer()
        {
            yield return new Todelt(Ui.Tekst(_side.Undertittel, 14, Ui.Topptekst),
                Ui.Toppknapp("Godta alle", _side.GodtaAlle, "\uE73E", hjelp: "Godtar alle forslagene. De uten kategori blir stående", paa: NoeKanGodtas));
        }

        /// <summary>Det som er merket, står fast så lenge noe er merket.</summary>
        protected override UIElement? Fast()
        {
            ToggleSwitch husk = Ui.Bryter("Husk valget", _side.Husk, v => _side.Husk = v, "Når du setter en kategori, får nye kjøp samme sted den samme");
            if (_side.Valgte.Count == 0)
            {
                return _side.Grupper.Count == 0 ? null : new Border
                {
                    Padding = new Thickness(Ui.Kant, 4, Ui.Kant, 4),
                    BorderBrush = Ui.Linje,
                    BorderThickness = new Thickness(0, 0, 0, 1),
                    Child = husk,
                };
            }
            List<string> valgte = _side.Valgte.ToList();
            Button kategori = Ui.Knapp("Sett kategori", null, "\uE8EC", pil: true);
            kategori.Click += (_, _) => Kategorivelger.Vis(kategori, Alle(valgte[0]), null, v => L.Kjor(() => _side.SettKategoriAsync(valgte, v.Nokkel)));
            return new Border
            {
                Background = Ui.Flate,
                Padding = new Thickness(Ui.Kant, 8, Ui.Kant, 8),
                Child = Ui.Flyt(
                    Ui.Tekst(valgte.Count == 1 ? "1 merket" : valgte.Count + " merket").Marg(0, 6, 6, 0),
                    Ui.Hovedknapp("Godta valgte", GodtaValgte, "\uE73E", hjelp: "Ctrl+Enter"),
                    kategori,
                    Ui.Knapp("Fjern merkingen", () =>
                    {
                        _side.Valgte.Clear();
                        TegnNaa();
                    })),
            };
        }

        /// <summary>Alle kategoriene, uten forslagene som bare gjelder ett kjøp.</summary>
        private IReadOnlyList<Kategorivalg> Alle(string id) => _side.Grupper.SelectMany(g => g.Transaksjoner).FirstOrDefault(t => t.Id == id) is Transaksjon t
            ? _side.Kategorivalg(t).Skip(t.Forslag?.Alternativer.Count ?? 0).ToList() : Array.Empty<Kategorivalg>();

        private void GodtaValgte()
        {
            _side.GodtaValgte();
            TegnNaa();
        }

        protected override void Tegn()
        {
            // Kortfakturaen leses inn her (Tor 2.1.2027); vises bare når tallene ligger på PC-en
            if (L.TallPaPc?.Invoke() == true)
            {
                Innhold.Children.Add(new Border
                {
                    Padding = new Thickness(Ui.Kant, 8, Ui.Kant, 4),
                    Child = Ui.Knapp(_gjetninger == 0 ? "Les inn faktura" : $"Bekreft {_gjetninger} gjetninger", () => L.Kjor(() => Faktura.VisAsync(L, XamlRoot, async () =>
                    {
                        await L.LastAsync();
                        await _side.LastAsync();
                        await HentGjetningerAsync();
                    })), "\uE8A5"),
                });
            }
            if (!_side.Lastet && _side.Grupper.Count == 0)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            if (_side.AltErGjort)
            {
                Innhold.Children.Add(Ui.Tomt(Gjennomgang.FerdigTittel, Gjennomgang.FerdigTekst));
                return;
            }
            foreach (Gjennomgangsgruppe g in _side.Grupper)
            {
                Button? godta = null;
                if (g.KanGodtas && g.Transaksjoner.Count > 1)
                {
                    godta = Ui.Knapp("Godta " + g.Transaksjoner.Count(Gjennomgang.KanGodtas), () => _side.Godta(g), "\uE73E", hjelp: "Godtar hele gruppen");
                    AutomationProperties.SetName(godta, "Godta alle i " + g.Tittel);
                }
                Border tittel = Ui.Gruppe(g.Tittel, null, godta);
                ((Grid)tittel.Child).Children.RemoveAt(0);
                ((Grid)tittel.Child).Children.Add(Ui.Stabel(1, Ui.Overskrift(g.Tittel, 17, Ui.Topptekst), Ui.Liten(g.Undertekst)));
                Innhold.Children.Add(tittel);
                foreach (Transaksjon t in g.Transaksjoner)
                {
                    Innhold.Children.Add(Rad(t));
                }
            }
            if (_side.VenterPaFaktura.Count > 0)
            {
                Innhold.Children.Add(Ui.Gruppe("Venter på faktura"));
                Innhold.Children.Add(Ui.Avsnitt(Ventendefaktura.Forklaring));
                foreach (Ventendefaktura v in _side.VenterPaFaktura)
                {
                    StackPanel deler = Ui.Stabel(2);
                    foreach (Antattdel d in v.Deler)
                    {
                        deler.Children.Add(Ui.Kolonner(12, new double[] { -1, 60, 110 }, Ui.Tekst(d.Kategori, 13, Ui.Graa), Ui.Tall(d.Prosent, Ui.Graa, 13), Ui.Tall(d.Belop, Ui.Graa, 13)));
                    }
                    Innhold.Children.Add(Ui.Listerad(Ui.Stabel(8, Ui.Kolonner(12, new double[] { -1, 0 }, Ui.Tekst(v.Tittel), Ui.Tall(v.Belop)), deler.Marg(16, 0, 0, 0)), 10));
                }
            }
        }

        private UIElement Rad(Transaksjon t)
        {
            CheckBox merk = Ui.Avkryssing(null, "Merk " + t.Tittel + " " + Fmt.KortDato(t.Dato, L.Naa), _side.Valgte.Contains(t.Id), paa =>
            {
                if (paa)
                {
                    _side.Valgte.Add(t.Id);
                }
                else
                {
                    _side.Valgte.Remove(t.Id);
                }
                Oppfrisk();
            });
            AutomationProperties.SetAutomationId(merk, "merk-" + t.Id);
            string under = string.Join(" · ", new[] { Fmt.KortDato(t.Dato, L.Naa), t.Konto, t.Notat, t.Forslag?.Kilde is null ? null : "forslag" }.Where(s => !string.IsNullOrWhiteSpace(s)));
            var knapp = new Button
            {
                Content = Ui.Stabel(1, Ui.Tekst(t.Tittel), Ui.Liten(under)),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left,
                VerticalContentAlignment = VerticalAlignment.Center,
                Background = Ui.Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(6, 7, 6, 7),
                Margin = new Thickness(-6, 0, 0, 0),
            };
            Ui.Navn(knapp, $"{t.Tittel}, {under}, {Fmt.Belop(t.Belop, true)}", "Rediger");
            AutomationProperties.SetAutomationId(knapp, "rad-" + t.Id);
            knapp.Click += (_, _) => H.AapneTransaksjon(_side.Rediger(t));

            Button endre = t.TrengerKategori ? Ui.Hovedknapp("Velg kategori", null, pil: true) : Ui.Knapp("Endre", null, pil: true);
            AutomationProperties.SetName(endre, (t.TrengerKategori ? "Velg kategori for " : "Endre ") + t.Tittel);
            AutomationProperties.SetAutomationId(endre, "endre-" + t.Id);
            endre.Click += (_, _) => Velg(endre, t);
            Button? godta = null;
            if (Gjennomgang.KanGodtas(t))
            {
                godta = Ui.Knapp("Godta", () => _side.Godta(new[] { t.Id }), "\uE73E");
                AutomationProperties.SetName(godta, "Godta " + t.Tittel);
                AutomationProperties.SetAutomationId(godta, "godta-" + t.Id);
            }
            Border rad = Ui.Listerad(Ui.Kolonner(12, new double[] { 28, -1, 0, 0 }, merk, knapp, Ui.Tall(KategoriSkjerm.Belop(t.Belop), Ui.Farge(t.BelopFarge)), Ui.Rad(8, endre, godta).Med(p => p.VerticalAlignment = VerticalAlignment.Center)), 3);
            rad.ContextFlyout = Ui.Meny(
                godta == null ? null : Ui.Punkt("Godta", () => _side.Godta(new[] { t.Id }), "\uE73E"),
                Ui.Punkt("Rediger", () => H.AapneTransaksjon(_side.Rediger(t)), "\uE70F"),
                Ui.Punkt("Kopier mottaker", () => Kopier(t.Tittel), "\uE8C8"));
            return rad;
        }

        /// <summary>Kategoriene med de andre forslagene øverst, og under dem overføring og ny kategori.</summary>
        private void Velg(FrameworkElement anker, Transaksjon t)
        {
            var under = new StackPanel { Spacing = 2, Margin = new Thickness(0, 8, 0, 0), BorderBrush = Ui.Pensel(0x4A4A4D), BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(0, 8, 0, 0) };
            void Lukk()
            {
                foreach (Microsoft.UI.Xaml.Controls.Primitives.Popup p in VisualTreeHelper.GetOpenPopupsForXamlRoot(XamlRoot))
                {
                    p.IsOpen = false;
                }
            }
            void Valg(string tekst, string glyf, Action gjor)
            {
                Button b = Ui.Knapp(tekst, () =>
                {
                    Lukk();
                    gjor();
                }, glyf);
                b.HorizontalAlignment = HorizontalAlignment.Stretch;
                b.HorizontalContentAlignment = HorizontalAlignment.Left;
                b.Background = Ui.Gjennomsiktig;
                b.BorderThickness = new Thickness(0);
                under.Children.Add(b);
            }
            if (Gjennomgang.SkillUtTekst(t) is string skill)
            {
                Valg(skill, "\uE8F4", () => L.Kjor(() => _side.SkillUtAsync(t)));
            }
            Valg("Overføring til egen konto", "\uE8AB", () => Kategorivelger.Vis(anker,
                _side.Overforingsvalg(t).Select(k => new Kategorivalg(k.Id, k.Navn, "Mellom egne kontoer")).ToList(), null, v => L.Kjor(() => _side.SettOverforingAsync(t, v.Nokkel))));
            foreach (GruppeInfo g in _side.NyKategoriGrupper)
            {
                Valg("Ny kategori i " + g.Navn, "\uE710", () => Kategorivelger.Skriv(anker, "Lag i " + g.Navn, "", "Lag kategorien", KategorierSide.GyldigNavn,
                    navn => L.Kjor(() => _side.NyKategoriAsync(t, navn, g)), "Kjøpet flyttes dit. Høyst 24 tegn i navnet."));
            }
            Kategorivelger.Vis(anker, _side.Kategorivalg(t), t.KategoriId, v => L.Kjor(() => _side.SettKategoriAsync(new[] { t.Id }, v.Nokkel)), under);
        }

        public override bool Tast(VirtualKey tast, bool ctrl, bool shift)
        {
            if (tast == VirtualKey.Enter && ctrl && _side.Valgte.Count > 0)
            {
                GodtaValgte();
                return true;
            }
            return false;
        }
    }
}
