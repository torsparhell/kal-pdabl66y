namespace Budsjett.Win.Sider
{
    /// <summary>
    /// Over hele vinduet når budsjettet på PC-en er låst, og første gang, før adressen er skrevet inn. Ingen tall synes bak.
    /// </summary>
    internal sealed class Laasskjerm : Grid
    {
        private enum Del { Adresse, Laast, Kode }

        private readonly PcKlient _pc;
        private readonly Action _nyKode;
        private readonly Action _avbrytKode;
        private readonly Func<string, Task<string?>> _medKode;
        private readonly Func<string, Task<string?>> _kobleTil;
        private readonly StackPanel _plass = new StackPanel { Spacing = 16, Width = 380, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        private Del? _del;
        private bool _kode;
        private bool _endreAdresse;
        private string? _vist;
        private string _tittel = "Budsjettet er låst";

        public Laasskjerm(PcKlient pc, Action nyKode, Action avbrytKode, Func<string, Task<string?>> medKode, Func<string, Task<string?>> kobleTil)
        {
            _pc = pc;
            _nyKode = nyKode;
            _avbrytKode = avbrytKode;
            _medKode = medKode;
            _kobleTil = kobleTil;
            Background = Ui.Bakgrunn;
            RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            Children.Add(Topp());
            SetRow(_plass, 1);
            Children.Add(_plass);
        }

        /// <summary>
        /// Toppen når vinduet er låst eller ikke logget inn: tittelen og oppdateringsknappen, så en ny versjon alltid kan
        /// hentes og legges inn (Tor 2.1.2027).
        /// </summary>
        public static Border Topp()
        {
            var rad = new Grid { ColumnSpacing = 12 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(Ui.Overskrift("Budsjett", 32, Ui.Topptekst));
            var knapp = new OppdateringsKnapp { VerticalAlignment = VerticalAlignment.Center };
            SetColumn(knapp, 1);
            rad.Children.Add(knapp);
            return new Border { Background = Ui.Toppfarge, Padding = new Thickness(Ui.Kant, 14, Ui.Kant, 18), Child = rad };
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
            _plass.Children.Clear();
            switch (del)
            {
                case Del.Adresse: Adresse(); break;
                case Del.Kode: Reservekode(); break;
                default: Laast(); break;
            }
        }

        /// <summary>Han er på vei til reservekoden: ikke lag noen kode til iPhone imens.</summary>
        public bool SkriverKode => _kode;

        /// <summary>Koden Tor ser etter på iPhone.</summary>
        public void VisKode(string kode)
        {
            _vist = kode;
            TegnLaast();
        }

        /// <summary>Ingen kode venter: si hvorfor, og tilby en ny.</summary>
        public void UtenKode(string tittel)
        {
            _vist = null;
            _tittel = tittel;
            TegnLaast();
        }

        private void TegnLaast()
        {
            if (_del == Del.Laast)
            {
                _plass.Children.Clear();
                Laast();
            }
        }

        /// <summary>Får ikke kontakt: kanskje har PC-en fått et nytt navn.</summary>
        public void UtenKontakt()
        {
            if (_del == Del.Laast && !_plass.Children.OfType<Button>().Any(k => (k.Tag as string) == "adresse"))
            {
                Button lenke = Lenke("Endre adressen", () => _endreAdresse = true);
                lenke.Tag = "adresse";
                _plass.Children.Add(lenke);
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

        private static T Midt<T>(T e) where T : FrameworkElement
        {
            e.HorizontalAlignment = HorizontalAlignment.Center;
            return e;
        }

        private void Laast()
        {
            _plass.Children.Add(Midt(new FontIcon { Glyph = "\uE72E", FontSize = 40, Foreground = Ui.Graa }));
            _plass.Children.Add(Midt(Ui.Overskrift(_vist == null ? _tittel : "Venter på iPhone")));
            if (_vist is { } kode)
            {
                _plass.Children.Add(Midt(Ui.Tekst(kode, 72, fet: true)));
                _plass.Children.Add(Midt(Ui.Tekst("Åpne Budsjett på iPhone", 14, Ui.Graa)));
            }
            else
            {
                _plass.Children.Add(Bred(Ui.Hovedknapp("Vis ny kode", _nyKode)));
            }
            _plass.Children.Add(Lenke("Bruk reservekoden", () =>
            {
                _kode = true;
                _vist = null;
                _avbrytKode();
            }));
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
            _plass.Children.Add(Lenke("Avbryt", () =>
            {
                _kode = false;
                _nyKode();
            }));
        }

    }
}
