using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Felles.Core;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Media;
using Windows.ApplicationModel.DataTransfer;
using Windows.UI;

namespace Felles.App
{
    /// <summary>
    /// Feilbanneret øverst i hovedvinduet. Kall <c>Vis(tjeneste, kode, melding)</c>
    /// (eller <c>Vis(tjeneste, feil)</c>) fra hvor som helst – hvilken som helst tråd, også før
    /// vinduet er klart (da venter feilen til banneret finnes). Hver feil får:
    ///   – hva som feilet («Hente gjøremålene», «Lagre»),
    ///   – feilkoden (statuskoden eller typen feil),
    ///   – den norske meldingen,
    ///   – «Prøv igjen» (når det finnes noe å prøve igjen), «Kopier feilteksten» og × for å skjule.
    /// Hver feil skrives også i loggfila (Logg) og sendes til Supabase (Feillogg).
    /// Høyst tre stables, nyeste øverst; samme feil to ganger erstatter den gamle.
    /// </summary>
    public sealed partial class Feilbanner : UserControl
    {
        private const int MaksAntall = 3;

        // Rolige farger: mørk grå flate, rav-gult merke (aldri rødt – Tor 12.12.2026)
        private static readonly Color Flate = ColorHelper.FromArgb(255, 0x2B, 0x29, 0x25);
        private static readonly Color Kant = ColorHelper.FromArgb(0x66, 0xE0, 0xA0, 0x30);
        private static readonly Color Merke = ColorHelper.FromArgb(255, 0xE8, 0xA3, 0x3D);
        private static readonly Color Graa = ColorHelper.FromArgb(255, 0xA8, 0xA8, 0xAD);

        private static readonly object Laas = new object();
        private static readonly List<Melding> Ventende = new List<Melding>();
        private static Feilbanner? _vert;
        private static DispatcherQueue? _ko;

        private readonly List<(Melding Melding, FrameworkElement Rad)> _rader = new List<(Melding, FrameworkElement)>();

        public Feilbanner()
        {
            InitializeComponent();
        }

        /// <summary>Én feil i banneret.</summary>
        private sealed class Melding
        {
            public string Tjeneste = "";
            public string Kode = "";
            public string Tekst = "";
            public Func<Task>? ProvIgjen;
            public Exception? Feil;
            public Uri? Lenke;
            public string? Lenketekst;
            public DateTime Tid = DateTime.Now;
        }

        // =====================================================================
        // Offentlig
        // =====================================================================

        /// <summary>
        /// Kobler banneret i hovedvinduet til. Feil som kom før vinduet var klart, vises nå.
        /// Kalles fra UI-tråden (Hovedvindu gjør det).
        /// </summary>
        public static void Koble(Feilbanner vert)
        {
            List<Melding> ventende;
            lock (Laas)
            {
                _vert = vert;
                _ko = vert.DispatcherQueue;
                ventende = Ventende.ToList();
                Ventende.Clear();
            }
            foreach (Melding m in ventende)
            {
                vert.Legg(m);
            }
        }

        /// <summary>
        /// Viser en feil i banneret og lagrer den i loggen og i Supabase.
        /// </summary>
        /// <param name="tjeneste">Hva som feilet, for eksempel «Hente gjøremålene» eller «Lagre».</param>
        /// <param name="kode">Feilkoden, for eksempel «HTTP 500» eller «Uten nett · SocketException (HostNotFound)». Se <see cref="Kode"/>.</param>
        /// <param name="melding">Norsk tekst om hva som skjedde og hva Tor kan gjøre.</param>
        /// <param name="provIgjen">Gjør det samme på nytt. Uten den vises ikke «Prøv igjen».</param>
        /// <param name="feil">Selve feilen, til loggen og «Kopier feilteksten».</param>
        /// <param name="lenke">En side som hjelper (vises som egen knapp).</param>
        /// <param name="lenketekst">Teksten på lenkeknappen.</param>
        /// <param name="loggtekst">Lagres i loggen og Supabase i stedet for meldingen, når den har noe privat i seg (beløp, navn).</param>
        public static void Vis(string tjeneste, string kode, string melding, Func<Task>? provIgjen = null,
            Exception? feil = null, Uri? lenke = null, string? lenketekst = null, string? loggtekst = null)
        {
            var m = new Melding
            {
                Tjeneste = string.IsNullOrWhiteSpace(tjeneste) ? AppOppsett.Felles.Navn : tjeneste.Trim(),
                Kode = string.IsNullOrWhiteSpace(kode) ? "Ukjent" : kode.Trim(),
                Tekst = string.IsNullOrWhiteSpace(melding) ? "Ingen forklaring fra tjenesten. Kopier feilteksten og send den til Claude." : melding.Trim(),
                ProvIgjen = provIgjen,
                Feil = feil,
                Lenke = lenke,
                Lenketekst = lenketekst,
            };

            // Loggen og Supabase først – de virker uansett om vinduet finnes
            Logg.Banner(m.Tjeneste, m.Kode, loggtekst ?? m.Tekst, feil);
            var detaljer = new Dictionary<string, string> { ["kode"] = m.Kode };
            if (feil != null)
            {
                detaljer["feil"] = feil.ToString();
            }
            Feillogg.Send(m.Tjeneste, loggtekst ?? m.Tekst, detaljer);

            Feilbanner? vert;
            DispatcherQueue? ko;
            lock (Laas)
            {
                vert = _vert;
                ko = _ko;
                if (vert == null || ko == null)
                {
                    Ventende.Add(m);
                    if (Ventende.Count > MaksAntall)
                    {
                        Ventende.RemoveAt(0);
                    }
                    return;
                }
            }

            if (ko.HasThreadAccess)
            {
                vert.Legg(m);
            }
            else if (!ko.TryEnqueue(() => vert.Legg(m)))
            {
                Logg.Info("Feilbanneret kunne ikke vise feilen (vinduet er lukket).");
            }
        }

        /// <summary>
        /// Viser en feil fra et unntak med norsk tekst (<see cref="Feiltekst.Norsk"/>): meldingen fra
        /// <see cref="SupabaseFeil"/> og <see cref="NorskFeil"/> er alt norsk; ellers en norsk forklaring – aldri rå systemtekst
        /// (gjennomgang 21.12.2026). Den tekniske teksten følger med i loggen og «Kopier feilteksten».
        /// </summary>
        public static void Vis(string tjeneste, Exception feil, Func<Task>? provIgjen = null) =>
            Vis(tjeneste, Kode(feil), Feiltekst.Norsk(feil), provIgjen, feil);

        /// <summary>
        /// Tar bort banner-radene fra en tjeneste når den virker igjen (for eksempel når nettet er tilbake). Lagrede feil i app_feil blir stående.
        /// </summary>
        public static void Skjul(string tjeneste)
        {
            Feilbanner? vert;
            DispatcherQueue? ko;
            lock (Laas)
            {
                Ventende.RemoveAll(m => m.Tjeneste == tjeneste);
                vert = _vert;
                ko = _ko;
            }
            if (vert == null || ko == null)
            {
                return;
            }
            void Gjor()
            {
                foreach (var r in vert._rader.Where(r => r.Melding.Tjeneste == tjeneste).ToList())
                {
                    vert.Fjern(r.Melding);
                }
            }
            if (ko.HasThreadAccess)
            {
                Gjor();
            }
            else
            {
                ko.TryEnqueue(Gjor);
            }
        }

        /// <summary>Kort, stabil feilkode til banneret og loggen (<see cref="Feiltekst.Kode"/>).</summary>
        public static string Kode(Exception? feil) => Feiltekst.Kode(feil);

        // =====================================================================
        // Visningen
        // =====================================================================

        private void Legg(Melding m)
        {
            try
            {
                // Samme feil fra samme tjeneste: den nye erstatter den gamle (ikke tre like rader)
                foreach (var gammel in _rader.Where(r => r.Melding.Tjeneste == m.Tjeneste && r.Melding.Kode == m.Kode).ToList())
                {
                    Fjern(gammel.Melding);
                }

                FrameworkElement rad = LagRad(m);
                _rader.Insert(0, (m, rad));
                Liste.Children.Insert(0, rad);
                while (_rader.Count > MaksAntall)
                {
                    Fjern(_rader[_rader.Count - 1].Melding);
                }
                Visibility = Visibility.Visible;
            }
            catch (Exception feil)
            {
                Logg.Feil("Vise feilbanneret", feil);
            }
        }

        private void Fjern(Melding m)
        {
            int i = _rader.FindIndex(r => ReferenceEquals(r.Melding, m));
            if (i < 0)
            {
                return;
            }
            Liste.Children.Remove(_rader[i].Rad);
            _rader.RemoveAt(i);
            if (_rader.Count == 0)
            {
                Visibility = Visibility.Collapsed;
            }
        }

        private FrameworkElement LagRad(Melding m)
        {
            var rutenett = new Grid { ColumnSpacing = 12 };
            rutenett.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rutenett.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rutenett.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            // Merket til venstre
            var ikon = new FontIcon
            {
                Glyph = "", // Advarsel
                FontSize = 16,
                Foreground = new SolidColorBrush(Merke),
                VerticalAlignment = VerticalAlignment.Top,
                Margin = new Thickness(0, 2, 0, 0),
            };
            rutenett.Children.Add(ikon);

            // Midten: tjeneste · kode, meldingen, knappene
            var midten = new StackPanel { Spacing = 6 };
            Grid.SetColumn(midten, 1);

            var tittel = new TextBlock { TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
            tittel.Inlines.Add(new Run { Text = m.Tjeneste, FontWeight = FontWeights.SemiBold });
            tittel.Inlines.Add(new Run { Text = "   " + m.Kode, Foreground = new SolidColorBrush(Graa), FontSize = 12 });
            midten.Children.Add(tittel);

            midten.Children.Add(new TextBlock
            {
                Text = m.Tekst,
                TextWrapping = TextWrapping.Wrap,
                IsTextSelectionEnabled = true,
            });

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            if (m.ProvIgjen != null)
            {
                var prov = LagKnapp("", "Prøv igjen", aksent: true);
                prov.Click += async (_, _) => await ProvIgjenAsync(m, prov);
                knapper.Children.Add(prov);
            }
            if (m.Lenke != null)
            {
                var lenke = LagKnapp("", string.IsNullOrWhiteSpace(m.Lenketekst) ? "Åpne siden" : m.Lenketekst!, aksent: m.ProvIgjen == null);
                Uri adresse = m.Lenke;
                lenke.Click += async (_, _) => await Windows.System.Launcher.LaunchUriAsync(adresse);
                knapper.Children.Add(lenke);
            }
            var kopier = LagKnapp("", "Kopier feilteksten", aksent: false);
            kopier.Click += (_, _) => Kopier(m, kopier);
            knapper.Children.Add(kopier);
            midten.Children.Add(knapper);
            rutenett.Children.Add(midten);

            // × til høyre
            var lukk = new Button
            {
                Content = new FontIcon { Glyph = "", FontSize = 12 },
                Background = new SolidColorBrush(Colors.Transparent),
                BorderThickness = new Thickness(0),
                Padding = new Thickness(8),
                VerticalAlignment = VerticalAlignment.Top,
            };
            ToolTipService.SetToolTip(lukk, "Skjul feilmeldingen");
            AutomationProperties.SetName(lukk, "Skjul feilmeldingen");
            lukk.Click += (_, _) => Fjern(m);
            Grid.SetColumn(lukk, 2);
            rutenett.Children.Add(lukk);

            return new Border
            {
                Background = new SolidColorBrush(Flate),
                BorderBrush = new SolidColorBrush(Kant),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(14, 10, 6, 10),
                Child = rutenett,
            };
        }

        private static Button LagKnapp(string glyf, string tekst, bool aksent)
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            innhold.Children.Add(new FontIcon { Glyph = glyf, FontSize = 12 });
            innhold.Children.Add(new TextBlock { Text = tekst });
            var knapp = new Button { Content = innhold };
            AutomationProperties.SetName(knapp, tekst);
            if (aksent && Application.Current.Resources.TryGetValue("AccentButtonStyle", out object? stil) && stil is Style s)
            {
                knapp.Style = s;
            }
            return knapp;
        }

        private static void SettKnappetekst(Button knapp, string tekst)
        {
            if (knapp.Content is StackPanel innhold && innhold.Children.LastOrDefault() is TextBlock t)
            {
                t.Text = tekst;
            }
        }

        private async Task ProvIgjenAsync(Melding m, Button knapp)
        {
            Func<Task>? handling = m.ProvIgjen;
            if (handling == null)
            {
                return;
            }
            knapp.IsEnabled = false;
            SettKnappetekst(knapp, "Prøver igjen");
            try
            {
                await handling();
                Fjern(m);
            }
            catch (Exception feil)
            {
                // Gikk ikke denne gangen heller: ny rad med den nye feilen i stedet for den gamle
                Fjern(m);
                Vis(m.Tjeneste, feil, handling);
            }
            finally
            {
                knapp.IsEnabled = true;
                SettKnappetekst(knapp, "Prøv igjen");
            }
        }

        private static void Kopier(Melding m, Button knapp)
        {
            try
            {
                string tekst = AppOppsett.Felles.Navn + " " + Versjon() + " for Windows – " + m.Tid.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture)
                    + Environment.NewLine + "Tjeneste: " + m.Tjeneste
                    + Environment.NewLine + "Kode: " + m.Kode
                    + Environment.NewLine + "Melding: " + m.Tekst
                    + (m.Feil == null ? "" : Environment.NewLine + Environment.NewLine + m.Feil);
                var pakke = new DataPackage();
                pakke.SetText(tekst);
                Clipboard.SetContent(pakke);
                SettKnappetekst(knapp, "Kopiert");
            }
            catch (Exception feil)
            {
                Logg.Feil("Kopiere feilteksten", feil);
            }
        }

        private static string Versjon()
        {
            try
            {
                return UpdateService.Felles.DenneVersjonen;
            }
            catch
            {
                return "";
            }
        }
    }
}
