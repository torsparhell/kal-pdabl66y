using System;
using System.Linq;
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
            bool kode = !inne && Kontohenting.Synk.VenterPaaKode;
            bool nyKode = kode && Kodeskjema.Visibility != Visibility.Visible;
            Skjema.Visibility = inne || kode ? Visibility.Collapsed : Visibility.Visible;
            Kodeskjema.Visibility = kode ? Visibility.Visible : Visibility.Collapsed;
            if (nyKode)
            {
                KodeFelt.Text = "";
                Kodefeil.Visibility = Visibility.Collapsed;
                DispatcherQueue.TryEnqueue(() => KodeFelt.Focus(FocusState.Programmatic));
            }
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

        /// <summary>Bare tall (innliming med mellomrom virker). Sender av seg selv ved siste siffer.</summary>
        private async void Kode_TextChanged(object sender, TextChangedEventArgs e)
        {
            string tall = new string(KodeFelt.Text.Where(char.IsAsciiDigit).Take(6).ToArray());
            if (tall != KodeFelt.Text)
            {
                KodeFelt.Text = tall; // kommer hit igjen med bare tallene
                KodeFelt.SelectionStart = tall.Length;
                return;
            }
            if (tall.Length > 0)
            {
                Kodefeil.Visibility = Visibility.Collapsed;
            }
            if (tall.Length != 6 || KodeFelt.IsReadOnly)
            {
                return;
            }
            KodeFelt.IsReadOnly = true;
            string? feil;
            try
            {
                feil = await Kontohenting.BekreftKodeAsync(tall);
            }
            finally
            {
                KodeFelt.Text = "";
                KodeFelt.IsReadOnly = false;
            }
            Oppdater();
            if (feil == null)
            {
                return;
            }
            // Gikk den halve innloggingen ut, står beskjeden ved passordet i stedet
            TextBlock her = Kontohenting.Synk.VenterPaaKode ? Kodefeil : Feiltekst;
            her.Text = feil;
            her.Visibility = Visibility.Visible;
            KodeFelt.Focus(FocusState.Programmatic);
        }

        private void KodeTilbake_Click(object sender, RoutedEventArgs e)
        {
            Kontohenting.Synk.AvbrytKode();
            Oppdater();
            PassordFelt.Focus(FocusState.Programmatic);
        }

        private void LoggUt_Click(object sender, RoutedEventArgs e) => Kontohenting.LoggUt();
    }
}
