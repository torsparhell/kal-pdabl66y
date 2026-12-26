using System;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Felles.App
{
    /// <summary>
    /// Innstillingene for stemmen, til appens innstillingsvindu. Testmåleren lytter bare mens <see cref="Lytter"/> er sann
    /// og panelet vises; lyden lagres aldri.
    /// </summary>
    public sealed partial class Stemmepanel : UserControl
    {
        /// <summary>Slå av når siden har sin egen overskrift over panelet.</summary>
        public bool VisTittel
        {
            get => Tittel.Visibility == Visibility.Visible;
            set => Tittel.Visibility = value ? Visibility.Visible : Visibility.Collapsed;
        }

        public Stemmepanel()
        {
            // Skyveren og valgene melder endringer mens XAML-en leses
            _laster = true;
            InitializeComponent();
            Loaded += (_, _) => ByggStemme();
            Unloaded += (_, _) => StoppMaler();
        }

        /// <summary>Slå av når panelet er skjult bak en annen fane. Standard på.</summary>
        public bool Lytter
        {
            get => _lytter;
            set
            {
                _lytter = value;
                if (!value)
                {
                    StoppMaler();
                }
                else if (IsLoaded)
                {
                    StartMaler();
                }
            }
        }

        private bool _lytter = true;
        private IDisposable? _maler;
        private bool _laster;
        private double _stoy = -1;
        private DateTime _stoyFra;

        private void ByggStemme()
        {
            _laster = true;
            MikrofonBoks.Items.Clear();
            string? valgt = Stemme.Valg.Mikrofon;
            int indeks = 0;
            var standard = new ComboBoxItem { Tag = "" };
            MikrofonBoks.Items.Add(standard);
            string standardNavn = "";
            foreach ((string id, string navn, bool erStandard) in Stemme.Mikrofoner())
            {
                if (erStandard)
                {
                    standardNavn = navn;
                }
                MikrofonBoks.Items.Add(new ComboBoxItem { Content = Linje(navn), Tag = id });
                if (id == valgt)
                {
                    indeks = MikrofonBoks.Items.Count - 1;
                }
            }
            standard.Content = Linje("Windows' standard" + (standardNavn.Length > 0 ? " – " + standardNavn : ""));
            MikrofonBoks.SelectedIndex = indeks;

            int f = Stemme.Valg.Folsomhet;
            AutoFolsomhetBryter.IsOn = f <= 0;
            FolsomhetSkyver.Value = f <= 0 ? 6 : f;
            FolsomhetSkyver.Visibility = f <= 0 ? Visibility.Collapsed : Visibility.Visible;
            double pause = Stemme.Valg.Pause;
            PauseBoks.SelectedIndex = pause <= 0 ? 0 : pause <= 1 ? 1 : pause <= 2 ? 2 : pause <= 3 ? 3 : 4;
            ForsterkBryter.IsOn = Stemme.Valg.Forsterk;
            _laster = false;
            StartMaler();
        }

        /// <summary>Lange mikrofonnavn brytes over flere linjer – de kuttes aldri.</summary>
        private static TextBlock Linje(string tekst) => new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, MaxWidth = 520 };

        private void StartMaler()
        {
            StoppMaler();
            if (!_lytter)
            {
                return;
            }
            _stoy = -1;
            _stoyFra = DateTime.UtcNow;
            MalerTekst.Text = "Blått forbi den hvite streken regnes som tale.";
            _maler = Stemme.StartMaling(Stemme.Valg.Mikrofon, niva =>
                DispatcherQueue.TryEnqueue(() => VisNiva(niva)));
            if (_maler == null)
            {
                MalerTekst.Text = "Fikk ikke åpnet mikrofonen. Velg en annen over.";
            }
        }

        private void StoppMaler()
        {
            _maler?.Dispose();
            _maler = null;
        }

        /// <summary>Måleren går i desibel (−70 til 0), så svak tale også synes.</summary>
        private static double Plass(double rms) => Math.Clamp((20 * Math.Log10(Math.Max(rms, 1e-6)) + 70) / 70, 0, 1);

        private void VisNiva(double niva)
        {
            if (_maler == null)
            {
                return;
            }
            // Støyen måles som det laveste nivået de siste sekundene, slik den automatiske grensen gjør
            if (_stoy < 0 || DateTime.UtcNow - _stoyFra > TimeSpan.FromSeconds(4))
            {
                _stoy = niva;
                _stoyFra = DateTime.UtcNow;
            }
            else
            {
                _stoy = Math.Min(_stoy, niva);
            }
            double bredde = Maler.ActualWidth;
            MalerFyll.Width = bredde * Plass(niva);
            MalerGrense.Margin = new Thickness(bredde * Plass(Stemme.Terskel(_stoy)) - 1, -3, 0, -3);
            MalerFyll.Background = new SolidColorBrush(niva > Stemme.Terskel(_stoy)
                ? ColorHelper.FromArgb(255, 0x5A, 0x9C, 0xF8)
                : ColorHelper.FromArgb(255, 0x6E, 0x6E, 0x73));
        }

        private void Mikrofon_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || MikrofonBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            string id = valgt.Tag as string ?? "";
            Stemme.Valg.Mikrofon = id.Length == 0 ? null : id;
            Stemme.LagreValg();
            StartMaler();
        }

        private void AutoFolsomhet_Toggled(object sender, RoutedEventArgs e)
        {
            if (_laster)
            {
                return;
            }
            Stemme.Valg.Folsomhet = AutoFolsomhetBryter.IsOn ? 0 : (int)Math.Round(FolsomhetSkyver.Value);
            FolsomhetSkyver.Visibility = AutoFolsomhetBryter.IsOn ? Visibility.Collapsed : Visibility.Visible;
            Stemme.LagreValg();
        }

        private void Folsomhet_ValueChanged(object sender, Microsoft.UI.Xaml.Controls.Primitives.RangeBaseValueChangedEventArgs e)
        {
            if (_laster || AutoFolsomhetBryter.IsOn)
            {
                return;
            }
            Stemme.Valg.Folsomhet = (int)Math.Round(FolsomhetSkyver.Value);
            Stemme.LagreValg();
        }

        private void Pause_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || PauseBoks.SelectedItem is not ComboBoxItem valgt)
            {
                return;
            }
            if (double.TryParse(valgt.Tag as string, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out double sek))
            {
                Stemme.Valg.Pause = sek;
                Stemme.LagreValg();
            }
        }

        private void Forsterk_Toggled(object sender, RoutedEventArgs e)
        {
            if (_laster)
            {
                return;
            }
            Stemme.Valg.Forsterk = ForsterkBryter.IsOn;
            Stemme.LagreValg();
        }
    }
}
