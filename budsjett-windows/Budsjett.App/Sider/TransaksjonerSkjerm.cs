using Microsoft.UI.Xaml.Automation;
using Windows.System;

namespace Budsjett.Win.Sider
{
    /// <summary>Alle transaksjoner, eller én konto. Radene lages etter hvert som de rulles fram, så tusenvis går greit.</summary>
    internal sealed class TransaksjonerSkjerm : Skjerm
    {
        private static readonly double[] Bredder = { 28, 70, -3, -2, 34, 104 };
        private const double Luft = 12;

        private readonly TransaksjonsListe _side;
        private readonly ItemsRepeater _liste;
        private readonly TextBox _sok;
        private readonly Border _bjelke = new Border();
        private IReadOnlyList<Transaksjon>? _tegnet;

        public TransaksjonerSkjerm(Hovedside h, string? konto) : base(h)
        {
            KontoId = konto;
            _side = Koble(new TransaksjonsListe(h.Lager, konto));
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode));
            _liste = new ItemsRepeater { ItemTemplate = new Radfabrikk(o => Rad((Transaksjon)o)), Layout = new StackLayout() };
            _sok = Ui.Felt("Søk", "", v => _side.Sok = v, hint: "Søk i mottaker, tekst og notat", bredde: 280, overskrift: false);
        }

        public string? KontoId { get; }
        public override string Navn => _side.Tittel;
        public override string Rot => KontoId == null ? "alle" : "konto:" + KontoId;

        /// <summary>Søker i alle måneder (fra stemmen).</summary>
        public void Sok(string tekst)
        {
            _side.BareManed = false;
            _sok.Text = tekst;
            TegnNaa();
        }

        // ---- Toppen ----

        protected override string Toppstempel() => string.Join("|", H.Toppstempel, _side.BareManed, L.ManedNavn, _side.Saldo, _side.IBanken, _side.Oppdatert, _side.Konto?.Type, _side.Konto?.PaBudsjett);

        protected override IEnumerable<UIElement?> Knapper() => H.Toppknapper(gjennomgang: true);

        protected override IEnumerable<UIElement?> Underlinjer()
        {
            if (_side.Konto is Konto k)
            {
                Flytpanel tall = Ui.Flyt(
                    Toppfakta("Saldo", _side.Saldo),
                    _side.IBanken == null ? null : Toppfakta("I banken", _side.IBanken, _side.IBankenFarge),
                    Toppfakta("Type", k.TypeNavn),
                    Toppfakta("Budsjett", k.PaBudsjett ? "I budsjettet" : "Utenfor budsjettet"),
                    _side.Oppdatert == null ? null : Toppfakta("Fra banken", _side.Oppdatert));
                tall.Mellomrom = 28;
                Button avstem = Ui.Toppknapp("Avstem saldo", null, "\uE9D5", hjelp: TransaksjonsListe.AvstemForklaring);
                avstem.Click += (_, _) => Kategorivelger.Skriv(avstem, "Saldo i banken", _side.AvstemForslag, "Avstem og juster saldoen", t => Tolk.Belop(t) != null,
                    t => L.Kjor(async () =>
                    {
                        if (await _side.AvstemAsync(t))
                        {
                            H.Si("Saldoen er avstemt");
                        }
                    }), TransaksjonsListe.AvstemForklaring);
                yield return new Todelt(tall, avstem);
            }
            StackPanel venstre = Ui.Rad(6,
                !_side.BareManed ? null : Ui.Toppknapp(null, () => L.Kjor(() => L.ByttManed(-1)), "\uE76B", hjelp: "Forrige måned (Alt+venstre)", navn: "Forrige måned"),
                !_side.BareManed ? Ui.Tekst("Alle måneder", 16, Ui.Pensel(0xFFFFFF)) : Ui.Tekst(L.ManedNavn, 16, Ui.Pensel(0xFFFFFF)).Marg(6, 0, 6, 0),
                !_side.BareManed ? null : Ui.Toppknapp(null, () => L.Kjor(() => L.ByttManed(1)), "\uE76C", hjelp: "Neste måned (Alt+høyre)", navn: "Neste måned"),
                Ui.Toppknapp(_side.BareManed ? "Vis alle måneder" : "Bare valgt måned", () => _side.BareManed = !_side.BareManed));
            yield return new Todelt(venstre, Ui.Gjenbruk(_sok));
        }

        private static StackPanel Toppfakta(string navn, string? verdi, Fargetone farge = Fargetone.Vanlig) =>
            Ui.Stabel(1, Ui.Tekst(navn, 12, Ui.Topptekst), Ui.Tall(verdi, farge == Fargetone.Vanlig ? Ui.Pensel(0xFFFFFF) : Ui.Farge(farge)).Med(t => t.HorizontalAlignment = HorizontalAlignment.Left));

        // ---- Lista ----

        protected override void TegnInnhold()
        {
            SettFast(Ui.Stabel(0, Ui.Gjenbruk(_bjelke), Kolonnetitler()));
            TegnBjelke();
            if (Innhold.Children.Count == 0 || !ReferenceEquals(_tegnet, _side.Rader))
            {
                bool forste = _tegnet == null;
                _tegnet = _side.Rader;
                if (_side.Rader.Count > 0)
                {
                    _liste.ItemsSource = _side.Rader.ToList();
                    if (Innhold.Children.Count != 1 || !ReferenceEquals(Innhold.Children[0], _liste))
                    {
                        Innhold.Children.Clear();
                        Innhold.Children.Add(_liste);
                    }
                    return;
                }
                if (forste)
                {
                    _tegnet = null;
                }
            }
            if (_side.Rader.Count == 0)
            {
                Innhold.Children.Clear();
                Innhold.Children.Add(_side.Laster || _side.HentingFeilet ? Ui.Venter(_side)
                    : Ui.Tomt(_side.TomTekst, _side.BareManed ? "Viser bare " + L.ManedNavn.ToLowerInvariant() + "." : null,
                        _side.BareManed ? Ui.Knapp("Vis alle måneder", () => _side.BareManed = false) : null));
            }
        }

        protected override void Tegn() { }

        private UIElement Kolonnetitler()
        {
            Button Sorter(string navn, Sorteringsfelt felt, bool hoyre)
            {
                bool denne = _side.SorterFelt == felt;
                Button b = Ui.Lenkeknapp(navn, () => _side.Sorter(felt), denne ? Ui.Hvit : Ui.Graa, 12, "Sorter etter " + navn.ToLowerInvariant());
                b.Content = Ui.Rad(4, Ui.Tekst(navn, 12, denne ? Ui.Hvit : Ui.Graa), denne ? new FontIcon { Glyph = _side.Synkende ? "\uE70D" : "\uE70E", FontSize = 8, Foreground = Ui.Hvit } : null);
                b.HorizontalAlignment = hoyre ? HorizontalAlignment.Right : HorizontalAlignment.Left;
                if (hoyre)
                {
                    b.Margin = new Thickness(0, 0, -4, 0);
                }
                return b;
            }
            bool alle = _side.Rader.Count > 0 && _side.Rader.All(t => _side.Valgte.Contains(t.Id));
            CheckBox merk = Ui.Avkryssing(null, "Merk alle", alle, paa =>
            {
                _side.Valgte.Clear();
                if (paa)
                {
                    _side.Valgte.UnionWith(_side.Rader.Select(t => t.Id));
                }
                _tegnet = null;
                TegnNaa();
            });
            return new Border
            {
                Padding = new Thickness(Ui.Kant, 2, Ui.Kant, 2),
                BorderBrush = Ui.Linje,
                BorderThickness = new Thickness(0, 0, 0, 1),
                Child = Ui.Kolonner(Luft, Bredder, merk, Sorter("Dato", Sorteringsfelt.Dato, false), Ui.Liten("Mottaker"), Ui.Liten("Kategori"), null, Sorter("Beløp", Sorteringsfelt.Belop, true)),
            };
        }

        private List<string> Valgte => _side.Rader.Where(t => _side.Valgte.Contains(t.Id)).Select(t => t.Id).ToList();

        /// <summary>Knappene for det som er merket.</summary>
        private void TegnBjelke()
        {
            List<string> valgte = Valgte;
            if (valgte.Count == 0)
            {
                _bjelke.Child = null;
                return;
            }
            Button kategori = Ui.Knapp("Sett kategori", null, "\uE8EC", pil: true);
            kategori.Click += (_, _) => Kategorivelger.Vis(kategori, _side.Kategorivalg(), null, v => L.Kjor(() => _side.SettKategoriAsync(valgte, v.Nokkel)));
            int kan = _side.KanSlettes(valgte).Count;
            _bjelke.Child = new Border
            {
                Background = Ui.Flate,
                Padding = new Thickness(Ui.Kant, 8, Ui.Kant, 8),
                Child = Ui.Flyt(
                    Ui.Tekst(valgte.Count == 1 ? "1 merket" : valgte.Count + " merket").Marg(0, 6, 6, 0),
                    Ui.Hovedknapp("Godkjenn", () => Godkjenn(valgte), "\uE73E", hjelp: "Ctrl+Enter"),
                    kategori,
                    Ui.Knapp(kan == valgte.Count ? "Slett" : $"Slett {kan} av {valgte.Count}", () => _side.Slett(valgte), "\uE74D", paa: kan > 0, hjelp: "Bare de som er ført for hånd, kan slettes (Delete)"),
                    Ui.Knapp("Fjern merkingen", () =>
                    {
                        _side.Valgte.Clear();
                        _tegnet = null;
                        TegnNaa();
                    })),
            };
        }

        private void Godkjenn(IReadOnlyList<string> ider)
        {
            _side.Godkjenn(ider);
            _side.Valgte.Clear();
            _tegnet = null;
            TegnNaa();
        }

        private UIElement Rad(Transaksjon t)
        {
            CheckBox merk = Ui.Avkryssing(null, "Merk " + t.Tittel, _side.Valgte.Contains(t.Id), paa =>
            {
                if (paa)
                {
                    _side.Valgte.Add(t.Id);
                }
                else
                {
                    _side.Valgte.Remove(t.Id);
                }
                                SettFast(Ui.Stabel(0, Ui.Gjenbruk(_bjelke), Kolonnetitler()));
                TegnBjelke();
            });
            string under = string.Join(" · ", new[] { t.IkkeSendt ? "Ikke sendt ennå" : null, KontoId == null ? t.Konto : null, string.IsNullOrWhiteSpace(t.Notat) ? null : t.Notat, t.VenterFaktura ? "venter på faktura" : null }.Where(s => !string.IsNullOrEmpty(s)));
            var knapp = new Button
            {
                Content = Ui.Kolonner(Luft, new double[] { 70, -1 }, Ui.Tekst(Fmt.KortDato(t.Dato, L.Naa), 13, Ui.Graa), Ui.Stabel(1, Ui.Tekst(t.Tittel), under.Length == 0 ? null : Ui.Liten(under, t.IkkeSendt ? Ui.Farge(Fargetone.Oransje) : null))),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                VerticalContentAlignment = VerticalAlignment.Center,
                Background = Ui.Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(6, 7, 0, 7),
                Margin = new Thickness(-6, 0, 0, 0),
            };
            Ui.Navn(knapp, $"{Fmt.KortDato(t.Dato, L.Naa)} {t.Tittel}, {t.KategoriTekst}, {Fmt.Belop(t.Belop, true)}. {t.StatusTekst}");
            knapp.Click += (_, _) => Rediger(t);
            Grid.SetColumnSpan(knapp, 2);

            FrameworkElement kategori;
            if (t.KanBytteKategori)
            {
                Button b = Ui.Lenkeknapp(t.KategoriTekst, null, Ui.Farge(t.KategoriFarge), 14, "Bytt kategori");
                AutomationProperties.SetName(b, "Kategori for " + t.Tittel + ": " + t.KategoriTekst);
                b.Click += (_, _) => Kategorivelger.Vis(b, _side.Kategorivalg(t), t.KategoriId, v => L.Kjor(() => _side.SettKategoriAsync(new[] { t.Id }, v.Nokkel)));
                kategori = b;
            }
            else
            {
                kategori = Ui.Tekst(t.KategoriTekst, 14, Ui.Farge(t.KategoriFarge));
            }
            FrameworkElement status = t.Status is Transaksjonsstatus.Forslag or Transaksjonsstatus.IkkeGodkjent
                ? Ui.Ikonknapp("\uE73E", "Godkjenn " + t.Tittel, () => Godkjenn(new[] { t.Id }), Ui.Lenke).Med(b => ToolTipService.SetToolTip(b, t.StatusTekst + ". Trykk for å godkjenne"))
                : new FontIcon
                {
                    Glyph = t.Status == Transaksjonsstatus.Godkjent ? "\uE73E" : t.IkkeSendt ? "\uE823" : "\uE783",
                    FontSize = 13,
                    Foreground = Ui.Farge(t.Status == Transaksjonsstatus.Godkjent ? Fargetone.Gronn : Fargetone.Oransje),
                }.Med(i => ToolTipService.SetToolTip(i, t.StatusTekst));

            Grid g = Ui.Kolonner(Luft, Bredder, merk, knapp, null, kategori, status, Ui.Tall(KategoriSkjerm.Belop(t.Belop), Ui.Farge(t.BelopFarge)));
            var rad = new Border { BorderBrush = Ui.Linje, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(Ui.Kant, 0, Ui.Kant, 0), MinHeight = 44, Child = g, Background = Ui.Gjennomsiktig };
            rad.ContextFlyout = Ui.Meny(
                t.Godkjent || t.TrengerKategori ? null : Ui.Punkt("Godkjenn", () => Godkjenn(new[] { t.Id }), "\uE73E"),
                t.KanBytteKategori ? Ui.Punkt("Sett kategori", () => Kategorivelger.Vis(rad, _side.Kategorivalg(t), t.KategoriId, v => L.Kjor(() => _side.SettKategoriAsync(new[] { t.Id }, v.Nokkel))), "\uE8EC") : null,
                Ui.Punkt("Rediger", () => Rediger(t), "\uE70F"),
                Ui.Punkt("Kopier mottaker", () => Kopier(t.Tittel), "\uE8C8"),
                t.FraBank ? null : Ui.Punkt("Slett", () => _side.Slett(new[] { t.Id }), "\uE74D"));
            return rad;
        }

        private void Rediger(Transaksjon t) => H.AapneTransaksjon(_side.Rediger(t));

        public override bool Tast(VirtualKey tast, bool ctrl, bool shift)
        {
            List<string> valgte = Valgte;
            if (tast == VirtualKey.Enter && ctrl && valgte.Count > 0)
            {
                Godkjenn(valgte);
                return true;
            }
            if (tast == VirtualKey.Delete && valgte.Count > 0)
            {
                if (!_side.Slett(valgte))
                {
                    H.Si("Kjøp fra banken kan ikke slettes");
                }
                return true;
            }
            if (tast == VirtualKey.F && ctrl)
            {
                _sok.Focus(FocusState.Keyboard);
                return true;
            }
            return false;
        }
    }

    /// <summary>Lager radene i en lang liste først når de skal vises.</summary>
    internal sealed partial class Radfabrikk : IElementFactory
    {
        private readonly Func<object, UIElement> _lag;

        public Radfabrikk(Func<object, UIElement> lag) => _lag = lag;

        public UIElement GetElement(ElementFactoryGetArgs args) => _lag(args.Data);

        public void RecycleElement(ElementFactoryRecycleArgs args) { }
    }
}
