using System.ComponentModel;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace Felles.App
{
    /// <summary>
    /// Den lyse knappen «Start på nytt for å oppgradere» når en ny versjon er lastet ned, ellers «Se etter ny versjon».
    /// Følger <see cref="UpdateService"/> og trenger ingenting fra siden eller vinduet den står i.
    /// </summary>
    public sealed partial class OppdateringsKnapp : UserControl
    {
        private const string TekstKlar = "Start på nytt for å oppgradere";
        private const string TekstJobber = "Oppgraderer";

        public OppdateringsKnapp()
        {
            InitializeComponent();
            Color topp = AppOppsett.Felles.Toppfarge, tekst = AppOppsett.Felles.Topptekst;
            // Som de andre knappene i toppen: lys tekst og tynn ramme. Er en ny versjon klar, er den fylt lys med mørk tekst
            Farg(SeKnapp, Colors.Transparent, Lys(tekst, 0x26), Lys(tekst, 0x3D), tekst, Lys(tekst, 0x66));
            Farg(Knapp, tekst, Lys(tekst, 0xE0), Lys(tekst, 0xC4), topp, Colors.Transparent);
            SeRing.Foreground = new SolidColorBrush(tekst);
            Ring.Foreground = new SolidColorBrush(topp);
            UpdateService.Felles.PropertyChanged += TjenestenEndret;
            Vis();
            Loaded += (_, _) =>
            {
                UpdateService.Felles.PropertyChanged -= TjenestenEndret;
                UpdateService.Felles.PropertyChanged += TjenestenEndret;
                Vis();
            };
            Unloaded += (_, _) => UpdateService.Felles.PropertyChanged -= TjenestenEndret;
        }

        private bool _kompakt;

        /// <summary>I et smalt vindu: bare symbolet med hjelpetekst, og «Oppgrader» når en ny versjon er klar.</summary>
        public bool Kompakt
        {
            get => _kompakt;
            set
            {
                if (_kompakt == value) return;
                _kompakt = value;
                Vis();
            }
        }

        private static Color Lys(Color farge, byte styrke) => ColorHelper.FromArgb(styrke, farge.R, farge.G, farge.B);

        private static void Farg(Button k, Color bunn, Color over, Color trykt, Color tekst, Color ramme)
        {
            SolidColorBrush b = new(bunn), t = new(tekst), r = new(ramme);
            (k.Background, k.Foreground, k.BorderBrush) = (b, t, r);
            foreach (var (tilstand, flate) in new[] { ("", b), ("PointerOver", new SolidColorBrush(over)), ("Pressed", new SolidColorBrush(trykt)), ("Disabled", b) })
            {
                k.Resources["ButtonBackground" + tilstand] = flate;
                k.Resources["ButtonForeground" + tilstand] = t;
                k.Resources["ButtonBorderBrush" + tilstand] = r;
            }
        }

        private void TjenestenEndret(object? sender, PropertyChangedEventArgs e) => Vis();

        private void Knapp_Click(object sender, RoutedEventArgs e) =>
            UpdateService.Felles.StartPaaNyttOgOppgrader();

        private void SeKnapp_Click(object sender, RoutedEventArgs e) => UpdateService.Felles.SeEtterNaa();

        private void Vis()
        {
            OppdateringsTilstand t = UpdateService.Felles.Tilstand;
            bool blaa = t is OppdateringsTilstand.KlarTilOmstart or OppdateringsTilstand.Oppgraderer;
            Knapp.Visibility = blaa ? Visibility.Visible : Visibility.Collapsed;
            SeKnapp.Visibility = blaa ? Visibility.Collapsed : Visibility.Visible;
            bool ser = t == OppdateringsTilstand.Ser;
            SeIkon.Visibility = ser ? Visibility.Collapsed : Visibility.Visible;
            SeIkon.Glyph = t switch
            {
                OppdateringsTilstand.Nyeste => "\uE73E",
                OppdateringsTilstand.Feilet when _kompakt => "\uE7BA",
                _ => "\uE896", // «Oppdater» ved siden av har alt pila i ring
            };
            SeRing.IsActive = ser;
            SeRing.Visibility = ser ? Visibility.Visible : Visibility.Collapsed;
            SeTekst.Text = t switch
            {
                OppdateringsTilstand.Ser => "Ser etter ny versjon",
                OppdateringsTilstand.Nyeste => "Du har den nyeste",
                OppdateringsTilstand.Feilet => "Fikk ikke sjekket – prøv igjen",
                _ => "Se etter ny versjon",
            };
            ToolTipService.SetToolTip(SeKnapp, _kompakt ? SeTekst.Text : null);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(SeKnapp, SeTekst.Text);
            SeTekst.Visibility = _kompakt ? Visibility.Collapsed : Visibility.Visible;
            ToolTipService.SetToolTip(Knapp, _kompakt ? TekstKlar : null);

            switch (t)
            {
                case OppdateringsTilstand.KlarTilOmstart:
                    Visibility = Visibility.Visible;
                    Knapp.IsEnabled = true;
                    Ikon.Visibility = Visibility.Visible;
                    Ring.IsActive = false;
                    Ring.Visibility = Visibility.Collapsed;
                    Tekst.Text = _kompakt ? "Oppgrader" : TekstKlar;
                    break;

                case OppdateringsTilstand.Oppgraderer:
                    Visibility = Visibility.Visible;
                    Knapp.IsEnabled = false;
                    Ikon.Visibility = Visibility.Collapsed;
                    Ring.IsActive = true;
                    Ring.Visibility = Visibility.Visible;
                    Tekst.Text = TekstJobber;
                    break;

                default:
                    // Grå knapp bare når appen er installert (kjører den fra en byggemappe, finnes ingen oppdatering)
                    Visibility = UpdateService.Felles.ErInstallert ? Visibility.Visible : Visibility.Collapsed;
                    break;
            }
        }
    }
}
