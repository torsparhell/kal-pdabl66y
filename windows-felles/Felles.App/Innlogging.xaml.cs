using System;
using Felles.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;

namespace Felles.App
{
    /// <summary>
    /// E-post og passord, samme innlogging som Gjøreliste. Bruker <see cref="Appvert.Supabase"/>. Er noen innlogget, vises
    /// én linje med «Logg ut». Lytt på <see cref="ISupabase.InnloggingEndret"/> for å bytte side.
    /// </summary>
    public sealed partial class Innlogging : UserControl
    {
        private bool _opptatt;

        public Innlogging()
        {
            InitializeComponent();
            Kodefelt.Koble(KodeFelt, Kodefeil, kode => Appvert.Supabase.BekreftKodeAsync(kode), () =>
            {
                Oppdater();
                if (Appvert.Supabase.ErInnlogget || Appvert.Supabase.VenterPaaKode) return;
                // Den halve innloggingen gikk ut: si det ved passordet
                Feilfelt.Text = Kodefeil.Text;
                Feilfelt.Visibility = Visibility.Visible;
            });
            Oppdater();
            EventHandler endret = (_, _) => DispatcherQueue.TryEnqueue(Oppdater);
            Loaded += (_, _) =>
            {
                Appvert.Supabase.InnloggingEndret -= endret;
                Appvert.Supabase.InnloggingEndret += endret;
                Oppdater();
            };
            Unloaded += (_, _) => Appvert.Supabase.InnloggingEndret -= endret;
        }

        public string Tittel
        {
            get => Tittelfelt.Text;
            set => Tittelfelt.Text = value;
        }

        public string Forklaring
        {
            get => Forklaringsfelt.Text;
            set => Forklaringsfelt.Text = value;
        }

        private void Oppdater()
        {
            bool inne = Appvert.Supabase.ErInnlogget;
            bool kode = !inne && Appvert.Supabase.VenterPaaKode;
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
            InnloggetTekst.Text = "Logget inn" + (Appvert.Supabase.Konto is string konto ? " som " + konto : "");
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
            Feilfelt.Visibility = Visibility.Collapsed;
            try
            {
                await Appvert.Supabase.LoggInnAsync(EpostFelt.Text, PassordFelt.Password);
                PassordFelt.Password = "";
            }
            catch (SupabaseFeil feil) when (feil.KreverKode)
            {
                // Passordet var riktig. Oppdater() viser feltet for koden
                PassordFelt.Password = "";
            }
            catch (Exception feil)
            {
                // Rett ved feltet, der det kan rettes – ikke i banneret
                Logg.Feil("Innlogging", feil);
                Feilfelt.Text = Feiltekst.Norsk(feil);
                Feilfelt.Visibility = Visibility.Visible;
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

        private void Epost_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == global::Windows.System.VirtualKey.Enter)
            {
                e.Handled = true;
                PassordFelt.Focus(FocusState.Keyboard);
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

        private void KodeTilbake_Click(object sender, RoutedEventArgs e)
        {
            Appvert.Supabase.AvbrytKode();
            Oppdater();
            PassordFelt.Focus(FocusState.Programmatic);
        }

        private async void LoggUt_Click(object sender, RoutedEventArgs e)
        {
            try
            {
                await Appvert.Supabase.LoggUtAsync();
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Logge ut", feil);
            }
        }
    }
}
