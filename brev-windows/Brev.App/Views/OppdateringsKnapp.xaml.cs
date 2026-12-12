using System.ComponentModel;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Den blå knappen «Start på nytt for å oppgradere». Skjult til en ny versjon er lastet ned.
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

        private void Vis()
        {
            switch (UpdateService.Felles.Tilstand)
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
                    Visibility = Visibility.Collapsed;
                    break;
            }
        }
    }
}
