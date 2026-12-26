using Microsoft.UI.Xaml.Automation;

namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Ny eller endret transaksjon. Den som finnes, lagres når siden lukkes. En ny som ikke er lagt til, ligger klar som kladd
    /// til Tor legger den til eller trykker «Avbryt».
    /// </summary>
    internal sealed class TransaksjonSkjerm : Skjerm
    {
        private readonly TransaksjonsSkjema _s;
        private readonly TextBlock _mangel = Ui.Tekst("", 13, Ui.Farge(Fargetone.Oransje));
        private readonly TextBlock _igjen = Ui.Tall("");
        private readonly TextBlock _huskTekst = Ui.Tekst("");
        private readonly ToggleSwitch _husk;
        private Button? _leggTil;
        private bool _ferdig;

        public TransaksjonSkjerm(Hovedside h, TransaksjonsSkjema s) : base(h)
        {
            _s = s;
            _husk = new ToggleSwitch { IsOn = s.Husk, OnContent = null, OffContent = null, MinWidth = 0 };
            _husk.Toggled += (_, _) => _s.Husk = _husk.IsOn;
            void Endret(object? o, System.ComponentModel.PropertyChangedEventArgs e)
            {
                if (e.PropertyName is nameof(TransaksjonsSkjema.Deler) or nameof(TransaksjonsSkjema.Delt) or nameof(TransaksjonsSkjema.Valg) or nameof(TransaksjonsSkjema.Utgift) or nameof(TransaksjonsSkjema.Konto))
                {
                    Oppfrisk();
                }
                Status();
            }
            s.PropertyChanged += Endret;
            VedSlutt(() => s.PropertyChanged -= Endret);
            Folg(h.Lager, nameof(Lager.AngreTilbud), nameof(Lager.Feil), nameof(Lager.FeilKode), nameof(Lager.Laster), nameof(Lager.Oversikt), nameof(Lager.Synker));
        }

        public bool ErNy => _s.ErNy;
        public override string Navn => _s.ErNy ? "Ny transaksjon" : _s.Eksisterende!.Tittel;
        public override bool HarKladd => _s.HarEndring;

        protected override string Toppstempel() => $"{_s.HarEndring}|{_s.KanSlettes}";

        protected override IEnumerable<UIElement?> Knapper()
        {
            if (_s.ErNy)
            {
                _leggTil = Ui.Hovedknapp("Legg til", () => L.Kjor(LeggTilAsync), "\uE73E", hjelp: "Ctrl+Enter", paa: _s.Gyldig);
                yield return _leggTil;
                yield return Ui.Toppknapp("Avbryt", Avbryt, hjelp: "Lukk uten å lagre");
                yield break;
            }
            if (_s.HarEndring)
            {
                yield return Ui.Toppknapp("Forkast endringen", Avbryt, "\uE7A7", hjelp: "Lukk uten å lagre");
            }
            if (_s.KanSlettes)
            {
                yield return Ui.Toppknapp("Slett", () =>
                {
                    _ferdig = true;
                    _s.Slett();
                    H.Lukk(this);
                }, "\uE74D");
            }
        }

        private async Task LeggTilAsync()
        {
            if (await _s.LeggTilAsync())
            {
                _ferdig = true;
                H.Si("Transaksjonen er lagt til");
                H.Lukk(this);
            }
        }

        private void Avbryt()
        {
            _ferdig = true;
            _s.Forkast();
            H.Lukk(this);
        }

        public override async Task<bool> LukkAsync()
        {
            if (_ferdig)
            {
                return true;
            }
            if (_s.ErNy)
            {
                if (_s.HarEndring)
                {
                    H.Kladder["transaksjon"] = _s;
                    H.Si("Kladden ligger klar under «Ny transaksjon»");
                }
                else
                {
                    _s.Forkast();
                }
                return true;
            }
            bool ok = await _s.LukkAsync();
            if (!ok)
            {
                Status();
                H.Si(_s.Mangel ?? "Endringen kan ikke lagres ennå", 6);
            }
            return ok;
        }

        public override bool Tast(Windows.System.VirtualKey tast, bool ctrl, bool shift)
        {
            if (tast == Windows.System.VirtualKey.Enter && ctrl)
            {
                L.Kjor(_s.ErNy ? LeggTilAsync : H.TilbakeAsync);
                return true;
            }
            return false;
        }

        // ---- Skjemaet ----

        private void Status()
        {
            _mangel.Text = _s.Mangel ?? "";
            _mangel.Visibility = _s.Mangel == null ? Visibility.Collapsed : Visibility.Visible;
            _igjen.Text = _s.IgjenTekst;
            _igjen.Foreground = Ui.Farge(_s.IgjenFarge);
            string? husk = _s.HuskTekst;
            _huskTekst.Text = husk ?? "";
            if (husk != null)
            {
                AutomationProperties.SetName(_husk, husk);
            }
            _husk.Visibility = _huskTekst.Visibility = husk == null ? Visibility.Collapsed : Visibility.Visible;
            if (_leggTil != null)
            {
                _leggTil.IsEnabled = _s.Gyldig;
            }
            TegnTopp();
        }

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn, _s.ErNy ? null : _s.FraBank ? "Fra banken. Konto, dato og beløp kan ikke endres." : "Lagres når du går tilbake."));
            StackPanel skjema = Ui.Stabel(18);
            skjema.MaxWidth = 640;
            skjema.HorizontalAlignment = HorizontalAlignment.Stretch;
            skjema.Margin = new Thickness(Ui.Kant, 0, Ui.Kant, 0);
            var ramme = Ui.Kolonner(0, new double[] { -1 }, skjema);
            ramme.MaxWidth = 700;
            ramme.HorizontalAlignment = HorizontalAlignment.Left;
            Innhold.Children.Add(ramme);

            if (_s.FraBank)
            {
                Transaksjon t = _s.Eksisterende!;
                skjema.Children.Add(Ui.Flyt(
                    InntekterSkjerm.Nokkeltall("Beløp", Fmt.Belop(t.Belop, true), t.BelopFarge),
                    InntekterSkjerm.Nokkeltall("Dato", Dato.Les(t.Dato) is DateOnly d ? Fmt.LangDato(d) : t.Dato),
                    InntekterSkjerm.Nokkeltall("Konto", t.Konto)).Med(f => f.Mellomrom = 32));
            }
            else
            {
                TextBox belop = Ui.Felt("Beløp", _s.BelopTekst, v => _s.BelopTekst = v, bredde: 160, tall: true, hint: "0");
                if (_s.ErNy && _s.BelopTekst.Length == 0)
                {
                    belop.Loaded += (_, _) => belop.Focus(FocusState.Programmatic);
                }
                skjema.Children.Add(Ui.Valg("Retning", new[] { "Utgift", "Inntekt" }, _s.Utgift ? 0 : 1, v => _s.Utgift = v == 0));
                skjema.Children.Add(Ui.Flyt(belop,
                    Ui.Rullevalg("Konto", _s.Kontoer.Select(k => (k.Id, k.Navn)), _s.Konto, v => _s.Konto = v),
                    Ui.Datofelt("Dato", _s.Dag, v => _s.Dag = v)).Med(f => f.Mellomrom = 16));
            }

            TextBox mottaker = Ui.Felt("Mottaker", _s.Mottaker, v => _s.Mottaker = v);
            skjema.Children.Add(Ui.Stabel(4, mottaker, _s.Banktekst == null ? null : Ui.Liten("Tekst fra banken: " + _s.Banktekst)));

            if (!_s.Delt)
            {
                skjema.Children.Add(Ui.Stabel(6, Ui.Tekst("Kategori"),
                    Kategorivelger.Knapp("Kategori", () => _s.Valgliste, _s.Valg, v => _s.Valg = v.Nokkel, minst: 280),
                    Ui.Rad(10, Ui.Gjenbruk(_husk), Ui.Gjenbruk(_huskTekst))));
            }
            skjema.Children.Add(Ui.Bryter("Del opp på flere kategorier", _s.Delt, v => _s.Delt = v));
            if (_s.Delt)
            {
                skjema.Children.Add(Deler());
            }
            skjema.Children.Add(Ui.Felt("Notat", _s.Notat, v => _s.Notat = v));
            skjema.Children.Add(Ui.Gjenbruk(_mangel));
            Status();
        }

        private UIElement Deler()
        {
            StackPanel alle = Ui.Stabel(10);
            int nr = 0;
            foreach (Delfelt d in _s.Deler)
            {
                nr++;
                string navn = "Del " + nr;
                Button kategori = Kategorivelger.Knapp(navn + ", kategori", () => _s.Delvalg, d.Kategori, v =>
                {
                    d.Kategori = v.Nokkel;
                    Oppfrisk();
                }, minst: 200);
                TextBox belop = Ui.Felt(navn + ", beløp", d.BelopTekst, v => d.BelopTekst = v, hint: "Beløp", bredde: 110, overskrift: false, tall: true);
                TextBox notat = Ui.Felt(navn + ", notat", d.Notat, v => d.Notat = v, hint: "Notat", bredde: 170, overskrift: false);
                alle.Children.Add(Ui.Flyt(kategori, belop, notat, Ui.Ikonknapp("\uE711", "Fjern del " + nr, () => _s.FjernDel(d))));
            }
            alle.Children.Add(Ui.Rad(16, Ui.Knapp("Legg til del", _s.LeggTilDel, "\uE710"), Ui.Gjenbruk(_igjen)));
            return alle;
        }
    }
}
