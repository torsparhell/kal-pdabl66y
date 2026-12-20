using System.ComponentModel;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Den blå knappen «Start på nytt for å oppgradere» når en ny versjon er lastet ned, ellers grå «Se etter ny versjon».
    /// Følger <see cref="UpdateService"/> og trenger ingenting fra siden eller vinduet den står i.
    /// </summary>
    public sealed partial class OppdateringsKnapp : UserControl
    {
        private const string TekstKlar = "Start på nytt for å oppgradere";
        private const string TekstJobber = "Oppgraderer";

        public OppdateringsKnapp()
        {
            InitializeComponent();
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
            SeIkon.Glyph = t == OppdateringsTilstand.Nyeste ? "\uE73E" : "\uE72C";
            SeRing.IsActive = ser;
            SeRing.Visibility = ser ? Visibility.Visible : Visibility.Collapsed;
            SeTekst.Text = t switch
            {
                OppdateringsTilstand.Ser => "Ser etter ny versjon",
                OppdateringsTilstand.Nyeste => "Du har den nyeste",
                OppdateringsTilstand.Feilet => "Fikk ikke sjekket – prøv igjen",
                _ => "Se etter ny versjon",
            };

            switch (t)
            {
                case OppdateringsTilstand.KlarTilOmstart:
                    Visibility = Visibility.Visible;
                    Knapp.IsEnabled = true;
                    Ikon.Visibility = Visibility.Visible;
                    Ring.IsActive = false;
                    Ring.Visibility = Visibility.Collapsed;
                    Tekst.Text = TekstKlar;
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
                    // Grå knapp bare når Brev er installert (kjører den fra en byggemappe, finnes ingen oppdatering)
                    Visibility = UpdateService.Felles.ErInstallert ? Visibility.Visible : Visibility.Collapsed;
                    break;
            }
        }
    }
}
