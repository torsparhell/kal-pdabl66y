using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Arket «Sending» i skrivevinduet (som Brev iPhone/Mac 12.12.2026), her som en flate under knappen «Sending»:
    /// «Påminn hvis ingen svarer» øverst, så Viktig og Lesekvittering, så Send senere, og nederst «Send og arkiver».
    /// Valgene lagres i kladden med en gang. Det som er valgt, står som én linje over teksten.
    /// </summary>
    public sealed partial class Skrivevindu
    {
        /// <summary>«Send senere» er valgt: tidspunktet følger med gjennom Send (også «Send likevel» etter vedleggsvarselet).</summary>
        private DateTimeOffset? _senere;

        private static readonly (int Dager, string Tekst)[] Paaminnelser =
        {
            (0, "Ikke påminn"),
            (1, "Om 1 dag"),
            (3, "Om 3 dager"),
            (7, "Om 1 uke"),
        };

        private void SendingFlyt_Opening(object sender, object e)
        {
            SendingInnhold.Children.Clear();

            // ---- Påminn hvis ingen svarer ----
            SendingInnhold.Children.Add(Overskrift("Påminn hvis ingen svarer"));
            if (Kontohenting.ErInnlogget)
            {
                var valg = new ComboBox { HorizontalAlignment = HorizontalAlignment.Stretch };
                Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(valg, "Påminn hvis ingen svarer");
                foreach ((int dager, string tekst) in Paaminnelser)
                {
                    valg.Items.Add(new ComboBoxItem { Content = tekst, Tag = dager });
                }
                valg.SelectedIndex = Math.Max(0, Array.FindIndex(Paaminnelser, p => p.Dager == _kladd.PaaminnDager));
                valg.SelectionChanged += (_, _) =>
                {
                    if (valg.SelectedItem is ComboBoxItem punkt && punkt.Tag is int dager)
                    {
                        _kladd.PaaminnDager = dager;
                        SendingEndret();
                    }
                };
                SendingInnhold.Children.Add(valg);
            }
            else
            {
                SendingInnhold.Children.Add(Forklaring("Logg inn og hent kontoene for å få påminnelser."));
            }

            // ---- Viktig og lesekvittering ----
            var viktig = new CheckBox { Content = "Viktig", IsChecked = _kladd.Viktig };
            viktig.Checked += (_, _) => { _kladd.Viktig = true; SendingEndret(); };
            viktig.Unchecked += (_, _) => { _kladd.Viktig = false; SendingEndret(); };
            SendingInnhold.Children.Add(viktig);
            var kvittering = new CheckBox { Content = "Be om lesekvittering", IsChecked = _kladd.Lesekvittering };
            kvittering.Checked += (_, _) => { _kladd.Lesekvittering = true; SendingEndret(); };
            kvittering.Unchecked += (_, _) => { _kladd.Lesekvittering = false; SendingEndret(); };
            SendingInnhold.Children.Add(kvittering);

            // ---- Send senere ----
            SendingInnhold.Children.Add(Skille());
            SendingInnhold.Children.Add(Overskrift("Send senere"));
            string? hvorforIkke = Utsending.HvorforIkkeSenere(Epost.Finn(_kladd.KontoId));
            if (hvorforIkke != null)
            {
                SendingInnhold.Children.Add(Forklaring(hvorforIkke));
            }
            else
            {
                foreach (UtsettValg valg in Utsatt.Valg())
                {
                    DateTimeOffset tid = valg.Tid;
                    Button knapp = Radknapp(valg.Ikon, valg.Tittel, Utsatt.Beskriv(tid));
                    knapp.Click += (_, _) => SendSenere(tid);
                    SendingInnhold.Children.Add(knapp);
                }
                // Egen dag og tid
                var dag = new CalendarDatePicker
                {
                    PlaceholderText = "Velg dag",
                    MinDate = DateTimeOffset.Now.Date,
                    HorizontalAlignment = HorizontalAlignment.Stretch,
                    FirstDayOfWeek = Windows.Globalization.DayOfWeek.Monday,
                };
                var tidspunkt = new TimePicker { ClockIdentifier = "24HourClock", MinuteIncrement = 5, Time = new TimeSpan(8, 0, 0), HorizontalAlignment = HorizontalAlignment.Stretch };
                Button egen = Radknapp("\uE787", "Send på valgt dag og tid", "");
                egen.IsEnabled = false;
                dag.DateChanged += (_, _) => egen.IsEnabled = dag.Date != null;
                egen.Click += (_, _) =>
                {
                    if (dag.Date is not DateTimeOffset valgtDag)
                    {
                        return;
                    }
                    DateTime lokal = valgtDag.LocalDateTime.Date + tidspunkt.Time;
                    var naar = new DateTimeOffset(lokal, TimeZoneInfo.Local.GetUtcOffset(lokal));
                    if (naar <= DateTimeOffset.Now.AddMinutes(1))
                    {
                        egen.Content = "Tidspunktet har vært – velg et senere";
                        return;
                    }
                    SendSenere(naar);
                };
                SendingInnhold.Children.Add(dag);
                SendingInnhold.Children.Add(tidspunkt);
                SendingInnhold.Children.Add(egen);
            }

            // ---- Send og arkiver (bare for svar) ----
            if (_kladd.Original != null && _kladd.Type is KladdType.Svar or KladdType.SvarAlle)
            {
                SendingInnhold.Children.Add(Skille());
                Button arkiver = Radknapp("\uE7B8", "Send og arkiver", "samtalen arkiveres når svaret er levert");
                arkiver.Click += (_, _) =>
                {
                    SendingFlyt.Hide();
                    _kladd.ArkiverEtterSending = true;
                    _senere = null;
                    Send(sjekket: false);
                    if (!_ferdig && _sendEtterInnlesing == null && VedleggsAdvarsel.Visibility != Visibility.Visible)
                    {
                        _kladd.ArkiverEtterSending = false; // Send stoppet (mottaker mangler, «vedlagt» uten vedlegg): velg på nytt
                    }
                };
                SendingInnhold.Children.Add(arkiver);
            }
        }

        private void SendSenere(DateTimeOffset tid)
        {
            SendingFlyt.Hide();
            _senere = tid;
            _kladd.ArkiverEtterSending = false;
            Send(sjekket: false);
        }

        /// <summary>Et valg i arket er endret: lagres som resten av kladden, og linja over teksten oppdateres.</summary>
        private void SendingEndret()
        {
            OppdaterSendingLinje();
            Endret();
        }

        private void OppdaterSendingLinje()
        {
            var deler = new List<string>();
            if (_kladd.PaaminnDager > 0)
            {
                deler.Add(_kladd.PaaminnDager == 1 ? "Påminner deg i morgen hvis ingen svarer"
                    : "Påminner deg om " + (_kladd.PaaminnDager == 7 ? "en uke" : _kladd.PaaminnDager + " dager") + " hvis ingen svarer");
            }
            if (_kladd.Viktig)
            {
                deler.Add("Viktig");
            }
            if (_kladd.Lesekvittering)
            {
                deler.Add("Ber om lesekvittering");
            }
            SendingLinje.Text = string.Join(" · ", deler);
            SendingLinje.Visibility = deler.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
            SendingIkon.Foreground = deler.Count > 0
                ? new SolidColorBrush(Farger.Blaa)
                : (Brush)Application.Current.Resources["TextFillColorPrimaryBrush"];
        }

        private static TextBlock Overskrift(string tekst) =>
            new TextBlock { Text = tekst, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap };

        private static TextBlock Forklaring(string tekst) =>
            new TextBlock { Text = tekst, Opacity = 0.75, TextWrapping = TextWrapping.Wrap };

        private static Border Skille() =>
            new Border { Height = 1, Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x3A, 0x3A, 0x3C)) };

        /// <summary>En knapp over hele bredden: symbol, navn og en dempet tilleggstekst til høyre.</summary>
        private static Button Radknapp(string glyf, string tekst, string tillegg)
        {
            var innhold = new Grid { ColumnSpacing = 10 };
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.Children.Add(new FontIcon { Glyph = glyf, FontSize = 14, VerticalAlignment = VerticalAlignment.Center });
            var navn = new TextBlock { Text = tekst, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(navn, 1);
            innhold.Children.Add(navn);
            if (tillegg.Length > 0)
            {
                var ekstra = new TextBlock { Text = tillegg, Opacity = 0.65, FontSize = 12, TextWrapping = TextWrapping.Wrap, MaxWidth = 150, VerticalAlignment = VerticalAlignment.Center };
                Grid.SetColumn(ekstra, 2);
                innhold.Children.Add(ekstra);
            }
            return new Button
            {
                Content = innhold,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(10, 7, 10, 7),
            };
        }
    }
}
