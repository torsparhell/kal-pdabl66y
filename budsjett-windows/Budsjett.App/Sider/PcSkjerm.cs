namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Over hele vinduet når budsjettet på PC-en er låst, og første gang, før adressen er skrevet inn. Ingen tall synes bak.
    /// </summary>
    internal sealed class Laasskjerm : Grid
    {
        private enum Del { Adresse, Laast, Kode }

        private readonly PcKlient _pc;
        private readonly Func<Task> _laasOpp;
        private readonly Func<string, Task<string?>> _medKode;
        private readonly Func<string, Task<string?>> _kobleTil;
        private readonly StackPanel _plass = new StackPanel { Spacing = 16, Width = 380, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        private Del? _del;
        private bool _kode;
        private bool _endreAdresse;
        private Button? _laasKnapp;
        private bool _jobber;

        public Laasskjerm(PcKlient pc, Func<Task> laasOpp, Func<string, Task<string?>> medKode, Func<string, Task<string?>> kobleTil)
        {
            _pc = pc;
            _laasOpp = laasOpp;
            _medKode = medKode;
            _kobleTil = kobleTil;
            Background = Ui.Bakgrunn;
            RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            Children.Add(new Border { Background = Ui.Toppfarge, Padding = new Thickness(Ui.Kant, 14, Ui.Kant, 18), Child = Ui.Overskrift("Budsjett", 32, Ui.Topptekst) });
            SetRow(_plass, 1);
            Children.Add(_plass);
        }

        /// <summary>Viser den delen som gjelder nå. Det Tor holder på å skrive, røres ikke.</summary>
        public void Oppdater()
        {
            Del del = !_pc.IBruk || _endreAdresse ? Del.Adresse : _kode ? Del.Kode : Del.Laast;
            if (_del == del)
            {
                return;
            }
            _del = del;
            _laasKnapp = null;
            _plass.Children.Clear();
            switch (del)
            {
                case Del.Adresse: Adresse(); break;
                case Del.Kode: Reservekode(); break;
                default: Laast(); break;
            }
        }

        /// <summary>Står mens Windows viser QR-koden.</summary>
        public void Venter(bool venter)
        {
            _jobber = venter;
            if (_laasKnapp != null)
            {
                _laasKnapp.IsEnabled = !venter;
            }
        }

        /// <summary>Får ikke kontakt: kanskje har PC-en fått et nytt navn.</summary>
        public void UtenKontakt()
        {
            if (_del == Del.Laast && _plass.Children.Count < 5)
            {
                _plass.Children.Add(Lenke("Endre adressen", () => _endreAdresse = true));
            }
        }

        private Button Lenke(string tekst, Action velg)
        {
            Button k = Ui.Lenkeknapp(tekst, () =>
            {
                velg();
                Oppdater();
            });
            k.HorizontalAlignment = HorizontalAlignment.Center;
            return k;
        }

        private static Button Bred(Button k)
        {
            k.HorizontalAlignment = HorizontalAlignment.Stretch;
            k.MinHeight = 38;
            return k;
        }

        private static TextBlock Feiltekst()
        {
            TextBlock t = Ui.Tekst("", 13, Ui.Farge(Fargetone.Oransje));
            t.Visibility = Visibility.Collapsed;
            return t;
        }

        private static void Vis(TextBlock felt, string? tekst)
        {
            felt.Text = tekst ?? "";
            felt.Visibility = tekst == null ? Visibility.Collapsed : Visibility.Visible;
        }

        private void Adresse()
        {
            TextBox felt = Ui.Felt("Adresse til PC-en", _pc.Adresse, _ => { });
            felt.IsSpellCheckEnabled = false;
            TextBlock feil = Feiltekst();
            async Task Koble()
            {
                Vis(feil, await _kobleTil(felt.Text));
                if (feil.Visibility == Visibility.Collapsed)
                {
                    _endreAdresse = false;
                    Oppdater();
                }
            }
            Ui.VedEnter(felt, () => _ = Koble());
            _plass.Children.Add(Ui.Overskrift("Koble til PC-en"));
            _plass.Children.Add(Ui.Tekst("Budsjettet ligger på PC-en. Adressen står i status.txt i budsjettmappa, og på iPhone under Innstillinger.", 14, Ui.Graa));
            _plass.Children.Add(felt);
            _plass.Children.Add(feil);
            _plass.Children.Add(Bred(Ui.Hovedknapp("Koble til", () => _ = Koble())));
        }

        private void Laast()
        {
            _laasKnapp = Bred(Ui.Hovedknapp("Lås opp og hent", () => _ = _laasOpp(), "\uE785", paa: !_jobber));
            _plass.Children.Add(Ui.Overskrift("Budsjettet er låst"));
            _plass.Children.Add(Ui.Tekst("Windows viser en QR-kode. Skann den med kameraet på iPhone, og godkjenn med Face ID eller Touch ID.", 14, Ui.Graa));
            _plass.Children.Add(_laasKnapp);
            _plass.Children.Add(Lenke("Bruk reservekoden", () => _kode = true));
        }

        private void Reservekode()
        {
            TextBox felt = Ui.Felt("Reservekode", "", _ => { });
            felt.IsSpellCheckEnabled = false;
            felt.TextWrapping = TextWrapping.Wrap;
            felt.FontFamily = new FontFamily("Consolas");
            TextBlock feil = Feiltekst();
            async Task Aapne()
            {
                if (felt.Text.Trim().Length == 0)
                {
                    return;
                }
                Vis(feil, await _medKode(felt.Text));
                if (feil.Visibility == Visibility.Collapsed)
                {
                    felt.Text = "";
                    _kode = false;
                    _del = null;
                }
            }
            async Task Lim()
            {
                var innhold = Windows.ApplicationModel.DataTransfer.Clipboard.GetContent();
                if (innhold.Contains(Windows.ApplicationModel.DataTransfer.StandardDataFormats.Text))
                {
                    felt.Text = (await innhold.GetTextAsync()).Trim();
                }
            }
            Ui.VedEnter(felt, () => _ = Aapne());
            _plass.Children.Add(Ui.Overskrift("Bruk reservekoden"));
            _plass.Children.Add(felt);
            _plass.Children.Add(Ui.Knapp("Lim inn", () => _ = Lim(), "\uE77F"));
            _plass.Children.Add(feil);
            _plass.Children.Add(Bred(Ui.Hovedknapp("Lås opp", () => _ = Aapne())));
            _plass.Children.Add(Lenke("Avbryt", () => _kode = false));
        }

        /// <summary>Det åpnede budsjettet låses igjen: start på låst-siden, ikke i et gammelt kodefelt.</summary>
        public void Nullstill()
        {
            _kode = false;
            _endreAdresse = false;
            _del = null;
        }
    }
}
