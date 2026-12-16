using System;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;

namespace Brev.Win.Views
{
    /// <summary>
    /// «Hent kontoene dine» (kontosynk, Tor 16.12.2026): logger inn med samme konto som Brev på iPhone og henter
    /// kontolista. Når det er logget inn: én linje med «Logg ut».
    /// </summary>
    public sealed partial class HentKontoer : UserControl
    {
        private bool _opptatt;

        public HentKontoer()
        {
            InitializeComponent();
            Oppdater();
            EventHandler endret = (_, _) => DispatcherQueue.TryEnqueue(Oppdater);
            Loaded += (_, _) => { Kontohenting.Endret += endret; Oppdater(); };
            Unloaded += (_, _) => Kontohenting.Endret -= endret;
        }

        /// <summary>Viser skjemaet eller «logget inn»-linja etter hva som stemmer nå.</summary>
        public void Oppdater()
        {
            bool inne = Kontohenting.ErInnlogget;
            Skjema.Visibility = inne ? Visibility.Collapsed : Visibility.Visible;
            Innlogget.Visibility = inne ? Visibility.Visible : Visibility.Collapsed;
            InnloggetTekst.Text = "Logget inn som " + (Kontohenting.Synk.InnloggetSom ?? "deg");
        }

        private async void LoggInn_Click(object sender, RoutedEventArgs e)
        {
            if (_opptatt)
            {
                return;
            }
            _opptatt = true;
            LoggInnKnapp.IsEnabled = false;
            Opptatt.IsActive = true;
            Opptatt.Visibility = Visibility.Visible;
            Feiltekst.Visibility = Visibility.Collapsed;
            try
            {
                string? feil = await Kontohenting.LoggInnAsync(EpostFelt.Text, PassordFelt.Password);
                if (feil == null)
                {
                    PassordFelt.Password = "";
                }
                else
                {
                    Feiltekst.Text = feil;
                    Feiltekst.Visibility = Visibility.Visible;
                }
            }
            finally
            {
                _opptatt = false;
                LoggInnKnapp.IsEnabled = true;
                Opptatt.IsActive = false;
                Opptatt.Visibility = Visibility.Collapsed;
                Oppdater();
            }
        }

        private void Passord_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == global::Windows.System.VirtualKey.Enter)
            {
                e.Handled = true;
                LoggInn_Click(sender, new RoutedEventArgs());
            }
        }

        private void LoggUt_Click(object sender, RoutedEventArgs e) => Kontohenting.LoggUt();
    }
}
