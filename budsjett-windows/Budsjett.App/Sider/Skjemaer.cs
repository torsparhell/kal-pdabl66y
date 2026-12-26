using Microsoft.UI.Xaml.Automation;
using Windows.System;

namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Et skjema som fyller vinduet. Et som finnes fra før, lagres når siden lukkes. Et nytt legges til med knappen, og ligger
    /// klart som kladd når Tor går fra det uten å trykke «Avbryt».
    /// </summary>
    internal abstract class Skjemaskjerm : Skjerm
    {
        private bool _ferdig;
        private Button? _leggTil;

        protected Skjemaskjerm(Hovedside h) : base(h) { }

        protected abstract bool ErNytt { get; }
        protected abstract bool KanLagre { get; }
        protected abstract bool HarInnhold { get; }
        /// <summary>Det som må rettes før det kan lagres.</summary>
        protected abstract string? Mangel { get; }
        protected abstract string Kladdnavn { get; }
        protected abstract object Skjema { get; }
        protected abstract bool LeggTilNaa();
        protected abstract void LukkSkjema();
        protected abstract void ForkastSkjema();
        protected virtual Action? Slett => null;
        protected virtual string Knappenavn => "Legg til";

        public override bool HarKladd => HarInnhold;

        /// <summary>Kalles når et felt endres.</summary>
        protected void Vurder()
        {
            if (_leggTil != null)
            {
                _leggTil.IsEnabled = KanLagre;
            }
        }

        protected override IEnumerable<UIElement?> Knapper()
        {
            if (ErNytt)
            {
                yield return _leggTil = Ui.Hovedknapp(Knappenavn, LeggTil, "\uE73E", hjelp: "Ctrl+Enter", paa: KanLagre);
                yield return Ui.Toppknapp("Avbryt", Avbryt, hjelp: "Lukk uten å lagre");
                yield break;
            }
            yield return Ui.Toppknapp("Avbryt", Avbryt, hjelp: "Lukk uten å lagre endringene");
            if (Slett is Action slett)
            {
                yield return Ui.Toppknapp("Slett", () =>
                {
                    _ferdig = true;
                    slett();
                    H.Lukk(this);
                }, "\uE74D");
            }
        }

        private void LeggTil()
        {
            if (Mangel is string m)
            {
                H.Si(m, 6);
                return;
            }
            if (LeggTilNaa())
            {
                _ferdig = true;
                H.Lukk(this);
            }
        }

        private void Avbryt()
        {
            _ferdig = true;
            ForkastSkjema();
            H.Lukk(this);
        }

        public override Task<bool> LukkAsync()
        {
            if (_ferdig)
            {
                return Task.FromResult(true);
            }
            if (ErNytt)
            {
                if (HarInnhold)
                {
                    H.Kladder[Kladdnavn] = Skjema;
                    H.Si("Kladden ligger klar til neste gang");
                }
                else
                {
                    ForkastSkjema();
                }
                return Task.FromResult(true);
            }
            if (Mangel is string m)
            {
                H.Si(m, 6);
                return Task.FromResult(false);
            }
            LukkSkjema();
            return Task.FromResult(true);
        }

        public override bool Tast(VirtualKey tast, bool ctrl, bool shift)
        {
            if (tast != VirtualKey.Enter || !ctrl)
            {
                return false;
            }
            if (ErNytt)
            {
                LeggTil();
            }
            else
            {
                L.Kjor(H.TilbakeAsync);
            }
            return true;
        }

        /// <summary>Feltene under hverandre, ikke bredere enn at de er lette å lese.</summary>
        protected void Felter(params UIElement?[] felt)
        {
            StackPanel s = Ui.Stabel(18, felt);
            Grid g = Ui.Kolonner(0, new double[] { -1 }, s);
            g.MaxWidth = 640;
            g.HorizontalAlignment = HorizontalAlignment.Left;
            g.Margin = new Thickness(Ui.Kant, 0, Ui.Kant, 0);
            // Kolonnen skal være full bredde også når feltene er smale
            s.MinWidth = 320;
            Innhold.Children.Add(g);
        }

        protected static UIElement Under(string navn, UIElement felt) => Ui.Stabel(6, Ui.Tekst(navn), felt);
    }

    internal sealed class LangtidsmalSkjerm : Skjemaskjerm
    {
        private readonly LangtidsmalSkjema _s;

        public LangtidsmalSkjerm(Hovedside h, LangtidsmalSkjema s) : base(h) => _s = s;

        public override string Navn => _s.ErNy ? "Nytt mål" : _s.Navn.Trim().Length == 0 ? "Langtidsmål" : _s.Navn;
        protected override bool ErNytt => _s.ErNy;
        protected override bool KanLagre => _s.KanLagre;
        protected override bool HarInnhold => _s.ErNy && (_s.Navn + _s.BelopTekst + _s.Notat).Trim().Length > 0;
        protected override string? Mangel => !_s.KanLagre ? "Målet må ha et navn" : _s.BelopTekst.Trim().Length > 0 && Tolk.Belop(_s.BelopTekst) == null ? "Beløpet kan ikke leses" : null;
        protected override string Kladdnavn => "mal";
        protected override object Skjema => _s;
        protected override bool LeggTilNaa() => _s.LeggTil();
        protected override void LukkSkjema() => _s.Lukk();
        protected override void ForkastSkjema() => _s.Forkast();
        protected override Action? Slett => _s.Slett;

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(_s.ErNy ? "Nytt mål" : "Langtidsmål", _s.ErNy ? PlanSide.IngenMal : "Lagres når du går tilbake."));
            Felter(
                Ui.Felt("Navn", _s.Navn, v =>
                {
                    _s.Navn = v;
                    Vurder();
                }),
                Ui.Felt("Målbeløp", _s.BelopTekst, v => _s.BelopTekst = v, bredde: 180, tall: true),
                Ui.Bryter("Har en frist", _s.HarFrist, v =>
                {
                    _s.HarFrist = v;
                    Oppfrisk();
                }),
                _s.HarFrist ? Ui.Datofelt("Innen", _s.Frist, v => _s.Frist = v) : null,
                Under("Følg saldoen til", Kategorivelger.Knapp("Følg saldoen til", () => _s.Koblingsvalg, _s.Kobling, v =>
                {
                    _s.Kobling = v.Nokkel;
                    Oppfrisk();
                }, minst: 280)),
                Ui.Felt("Notat", _s.Notat, v => _s.Notat = v),
                _s.ErNy ? null : Ui.Bryter("Nådd", _s.Nadd, v => _s.Nadd = v));
        }
    }

    internal sealed class PlanlagtSkjerm : Skjemaskjerm
    {
        private readonly PlanlagtSkjema _s;

        public PlanlagtSkjerm(Hovedside h, Planlagt? p) : base(h) =>
            _s = p != null ? h.Lager.Planlagte.Rediger(p) : h.Kladder.Remove("planlagt", out object? k) ? (PlanlagtSkjema)k! : h.Lager.Planlagte.Ny();

        public override string Navn => _s.ErNy ? "Ny planlagt" : _s.Mottaker.Trim().Length == 0 ? "Planlagt" : _s.Mottaker;
        protected override bool ErNytt => _s.ErNy;
        protected override bool KanLagre => _s.KanLagre;
        protected override bool HarInnhold => _s.ErNy && (_s.BelopTekst + _s.Mottaker + _s.Notat).Trim().Length > 0;
        protected override string? Mangel => _s.KanLagre ? null : _s.Konto.Length == 0 ? "Velg en konto" : "Skriv et beløp som kan leses";
        protected override string Kladdnavn => "planlagt";
        protected override object Skjema => _s;
        protected override bool LeggTilNaa() => _s.LeggTil();
        protected override void LukkSkjema() => _s.Lukk();
        protected override void ForkastSkjema() => _s.Forkast();
        protected override Action? Slett => _s.Slett;

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(_s.ErNy ? "Ny planlagt" : "Planlagt", "Føres i budsjettet av seg selv på datoen. Appen betaler ikke noe."));
            Felter(
                Ui.Valg("Retning", new[] { "Utgift", "Inntekt" }, _s.Utgift ? 0 : 1, v =>
                {
                    _s.Utgift = v == 0;
                    Oppfrisk();
                }),
                Ui.Flyt(
                    Ui.Felt("Beløp", _s.BelopTekst, v =>
                    {
                        _s.BelopTekst = v;
                        Vurder();
                    }, bredde: 160, tall: true, hint: "0"),
                    Ui.Rullevalg("Konto", _s.Kontoer.Select(k => (k.Id, k.Navn)), _s.Konto, v =>
                    {
                        _s.Konto = v;
                        Vurder();
                    })).Med(f => f.Mellomrom = 16),
                Ui.Felt(_s.Utgift ? "Betalt til" : "Betalt fra", _s.Mottaker, v => _s.Mottaker = v),
                Under("Kategori", Kategorivelger.Knapp("Kategori", () => _s.Kategorivalg, _s.Kategori, v =>
                {
                    _s.Kategori = v.Nokkel;
                    Oppfrisk();
                }, tom: "Uten kategori", minst: 280)),
                Ui.Flyt(
                    Ui.Datofelt("Neste gang", _s.Neste, v => _s.Neste = v),
                    Ui.Rullevalg("Gjentas", _s.Gjentakelsesvalg, _s.Gjentakelse, v => _s.Gjentakelse = v)).Med(f => f.Mellomrom = 16),
                Ui.Felt("Notat", _s.Notat, v => _s.Notat = v));
        }
    }

    internal sealed class NyKontoSkjerm : Skjemaskjerm
    {
        private readonly NyKontoSkjema _s;

        public NyKontoSkjerm(Hovedside h) : base(h)
        {
            _s = h.Kladder.Remove("konto", out object? k) ? (NyKontoSkjema)k! : new NyKontoSkjema(h.Lager);
        }

        public override string Navn => "Ny konto";
        protected override bool ErNytt => true;
        protected override bool KanLagre => _s.KanLagre;
        protected override bool HarInnhold => (_s.Navn + _s.SaldoTekst + _s.RenteTekst).Trim().Length > 0;
        protected override string? Mangel => _s.KanLagre ? null : "Kontoen må ha et navn";
        protected override string Kladdnavn => "konto";
        protected override object Skjema => _s;
        protected override bool LeggTilNaa() => _s.LeggTil();
        protected override void LukkSkjema() { }
        protected override void ForkastSkjema() { }

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel("Legg til konto for hånd", "For kontoer som ikke kan kobles til banken, for eksempel kontanter og lån."));
            Felter(
                Ui.Felt("Navn", _s.Navn, v =>
                {
                    _s.Navn = v;
                    Vurder();
                }),
                Ui.Rullevalg("Type", Konto.Typer.Select(t => (t, Konto.Navnet(t))), _s.Type, v =>
                {
                    _s.Type = v;
                    Oppfrisk();
                }),
                Ui.Stabel(4, Ui.Felt("Saldo nå", _s.SaldoTekst, v => _s.SaldoTekst = v, bredde: 180, tall: true), Ui.Liten("Skriv minus foran gjeld, for eksempel −120 000.")),
                _s.HarRente ? Ui.Felt("Rente i prosent", _s.RenteTekst, v => _s.RenteTekst = v, bredde: 180, tall: true) : null,
                Ui.Bryter("I budsjettet", _s.PaBudsjett, v => _s.PaBudsjett = v, "Pengene på kontoen kan fordeles på kategoriene"));
        }
    }

    /// <summary>Kobler til eller fornyer en bank. BankID skjer i nettleseren, og «Avbryt» står her så lenge appen venter.</summary>
    internal sealed class KobleBankSkjerm : Skjerm
    {
        private readonly KobleBank _side;
        private readonly TextBox _sok;
        private bool _forsokt;

        public KobleBankSkjerm(Hovedside h, string? bank) : base(h)
        {
            _side = Koble(new KobleBank(h.Lager, bank), hent: false);
            _sok = Ui.Felt("Søk etter bank", "", v => _side.Sok = v, hint: "Søk etter bank", bredde: 280, overskrift: false);
            _side.Koblet += Koblet;
            _side.IkkeKoblet += IkkeKoblet;
            VedSlutt(() =>
            {
                _side.Koblet -= Koblet;
                _side.IkkeKoblet -= IkkeKoblet;
                if (ReferenceEquals(Vert.Venter, _side))
                {
                    Vert.Venter = null;
                }
            });
            L.Kjor(async () =>
            {
                await _side.LastAsync();
                // Forny: banken er alt valgt
                if (_side.Forhandsvalgt is string b && !_forsokt && !_side.HentingFeilet)
                {
                    await StartAsync(b);
                }
            });
        }

        public override string Navn => _side.Forhandsvalgt == null ? "Koble til bank" : "Forny " + _side.Forhandsvalgt;

        private void Koblet(object? s, EventArgs e)
        {
            string bank = _side.Forhandsvalgt ?? "Banken";
            H.Lukk(this);
            H.Si(bank + " er koblet til");
        }

        /// <summary>Tor avbrøt hos banken, eller det kan ikke sjekkes. Siden blir stående, så han kan prøve igjen.</summary>
        private void IkkeKoblet(string tekst)
        {
            Vert.Venter = null;
            H.Si(tekst, 8);
        }

        private async Task StartAsync(string bank)
        {
            _forsokt = true;
            if (await _side.StartAsync(bank) is not Uri u)
            {
                return;
            }
            Vert.Venter = _side;
            if (Vert.Prove)
            {
                return; // prøven åpner aldri nettleseren
            }
            if (!await Windows.System.Launcher.LaunchUriAsync(u))
            {
                await AvbrytAsync();
                H.Si("Windows fikk ikke åpnet nettleseren. Prøv igjen.", 8);
            }
        }

        private async Task AvbrytAsync()
        {
            Vert.Venter = null;
            await _side.AvbrytAsync();
        }

        public override async Task<bool> LukkAsync()
        {
            if (_side.Kobler != null)
            {
                await AvbrytAsync();
            }
            return true;
        }

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn, KobleBank.Vernetekst));
            if (_side.Kobler is string bank)
            {
                Innhold.Children.Add(Ui.Stabel(14,
                    Ui.Rad(12, new ProgressRing { IsActive = true, Width = 20, Height = 20, Foreground = Ui.Lenke }, Ui.Tekst("Venter på BankID for " + bank, 16)),
                    Ui.Tekst("Fullfør i nettleseren. Appen henter kontoene når du er ferdig der.", 14, Ui.Graa),
                    Ui.Knapp("Avbryt", () => L.Kjor(AvbrytAsync))).Marg(Ui.Kant, 10, Ui.Kant, 20));
                return;
            }
            if (_side.Banker.Count == 0 && _side.Sok.Length == 0)
            {
                Innhold.Children.Add(Ui.Venter(_side));
                return;
            }
            Innhold.Children.Add(Ui.Gjenbruk(_sok.Med(b => b.HorizontalAlignment = HorizontalAlignment.Left)).Marg(Ui.Kant, 0, Ui.Kant, 12));
            foreach (Bank b in _side.Banker)
            {
                Innhold.Children.Add(Ui.Knapperad(Ui.Rad(10, Ui.Tekst(b.Navn), b.Beta ? Ui.Merke("beta") : null), b.Navn, () => L.Kjor(() => StartAsync(b.Navn)), hjelp: "Åpner BankID i nettleseren"));
            }
            if (_side.Banker.Count == 0)
            {
                Innhold.Children.Add(Ui.Avsnitt("Ingen banker med det navnet"));
            }
        }
    }

    /// <summary>«Slik virker budsjettet».</summary>
    internal sealed class OmSkjerm : Skjerm
    {
        public OmSkjerm(Hovedside h) : base(h) { }

        public override string Navn => OmMetoden.Tittel;

        protected override void Tegn()
        {
            Innhold.Children.Add(Sidetittel(Navn));
            StackPanel s = Ui.Stabel(18);
            foreach ((string overskrift, string tekst) in OmMetoden.Regler)
            {
                s.Children.Add(Ui.Stabel(4, Ui.Overskrift(overskrift, 17, Ui.Topptekst), Ui.Tekst(tekst)));
            }
            s.Children.Add(Ui.Tekst(OmMetoden.Kort, 13, Ui.Graa));
            s.MaxWidth = 680;
            s.HorizontalAlignment = HorizontalAlignment.Left;
            Innhold.Children.Add(s.Marg(Ui.Kant, 0, Ui.Kant, 0));
        }
    }
}
