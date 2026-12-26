using System;
using System.Globalization;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Magasin – designet Tor godkjente 20.12.2026 (forbilde: Brev Mac, MacMagasin.swift). Ingen venstremeny:
    /// mørkeblå topp med postkassen i serif som meny («Innboks ⌄»), lista over hele bredden, og åpnet e-post fyller
    /// vinduet med «← Innboks» (Esc). Alt annet er Klassisk: samme liste, leser, knapper og logikk – her byttes bare
    /// ramme, skrift og luft. Bryteren står i Innstillinger → Generelt («Design»), og valget huskes.
    /// </summary>
    public sealed partial class HovedSide
    {
        private static readonly CultureInfo Norsk = new CultureInfo("nb-NO");

        private bool _magasin;
        private bool _magasinKoblet;

        /// <summary>Kobles én gang når siden er lastet: tittelen speiles, og bryteren i Innstillinger følges.</summary>
        private void KobleMagasin()
        {
            if (_magasinKoblet)
            {
                return;
            }
            _magasinKoblet = true;
            PostkasseTittel.RegisterPropertyChangedCallback(TextBlock.TextProperty, (_, _) => TittelEndret());
            Innstillinger.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                bool magasin = Innstillinger.Felles.Design == BrevDesign.Magasin;
                if (magasin != _magasin)
                {
                    BrukDesign(magasin);
                }
            });
            _hentKlokke.Tick += (_, _) => OppdaterMagasinDato();
            BrukDesign(Innstillinger.Felles.Design == BrevDesign.Magasin);
        }

        /// <summary>Bytter mellom Magasin og Klassisk med en gang. Lista beholder plassen sin.</summary>
        private void BrukDesign(bool magasin)
        {
            bool smal = Innstillinger.Felles.SmalVenstrekolonne;
            HuskTopp();
            _magasin = magasin;

            // Kontrollene som ellers står nederst i venstremenyen, flyttes til toppen (og tilbake)
            Fot.Children.Remove(InnloggingMangler);
            Fot.Children.Remove(ClaudeKnappen);
            Fot.Children.Remove(Oppdatering);
            MagasinClaude.Child = null;
            MagasinLinjer.Children.Remove(InnloggingMangler);
            MagasinOppdatering.Child = null;
            ListeFlate.Children.Remove(SokFelt);
            MagasinSok.Children.Remove(SokFelt);

            if (magasin)
            {
                Meny.IsPaneVisible = false;
                MagasinTopp.Visibility = Visibility.Visible;
                PostkasseTittel.Visibility = Visibility.Collapsed;
                ClaudeKnappen.Kompakt = true;
                ClaudeKnappen.HorizontalAlignment = HorizontalAlignment.Left;
                MagasinClaude.Child = ClaudeKnappen;
                MagasinLinjer.Children.Insert(0, InnloggingMangler);
                Oppdatering.Kompakt = true;
                MagasinOppdatering.Child = Oppdatering;
                Grid.SetRow(SokFelt, 0);
                SokFelt.Margin = new Thickness(0, 6, 0, 0);
                MagasinSok.Children.Add(SokFelt);
                ListeKolonne.MinWidth = 0;
                Leseren.Magasin = true;
                Leseren.VisLukk = false;
            }
            else
            {
                MagasinTopp.Visibility = Visibility.Collapsed;
                PostkasseTittel.Visibility = Visibility.Visible;
                ClaudeKnappen.Kompakt = false;
                ClaudeKnappen.HorizontalAlignment = HorizontalAlignment.Stretch;
                Fot.Children.Insert(0, InnloggingMangler);
                Fot.Children.Insert(1, ClaudeKnappen);
                Oppdatering.Kompakt = false;
                Fot.Children.Insert(2, Oppdatering);
                Grid.SetRow(SokFelt, 1);
                SokFelt.Margin = new Thickness(12, 4, 12, 8);
                ListeFlate.Children.Add(SokFelt);
                ListeKolonne.MinWidth = 300;
                Leseren.Magasin = false;
                Leseren.VisLukk = true;
                Meny.IsPaneVisible = true;
                Meny.IsPaneOpen = !smal;
            }
            Kontohenting.Endret -= InnloggingEndret;
            Kontohenting.Endret += InnloggingEndret;
            TittelEndret();
            OppdaterMagasinLinjer();

            // Magasin: e-posten som er åpen, fyller vinduet – ellers lista. Klassisk: som før byttet.
            if (magasin)
            {
                if (_leserApen && _apen != null)
                {
                    AapneMagasinLeser();
                }
                else
                {
                    LukkLeser();
                }
            }
            else if (_leserApen)
            {
                VisKlassiskLeser();
            }
            else
            {
                LukkLeser();
            }
        }

        private void InnloggingEndret(object? sender, EventArgs e) => DispatcherQueue.TryEnqueue(OppdaterMagasinLinjer);

        /// <summary>«Logg inn og hent kontoene» står i toppen så lenge kontosynken ikke er logget inn.</summary>
        private void OppdaterMagasinLinjer()
        {
            MagasinLoggInn.Visibility = _magasin && !Kontohenting.ErInnlogget ? Visibility.Visible : Visibility.Collapsed;
        }

        private void TittelEndret()
        {
            MagasinTittel.Text = PostkasseTittel.Text;
            Leseren.Tilbake = PostkasseTittel.Text;
            OppdaterMagasinDato();
        }

        /// <summary>Små bokstaver øverst: «søndag · desember · innboks».</summary>
        private void OppdaterMagasinDato()
        {
            DateTime naa = DateTime.Now;
            MagasinDato.Text = naa.ToString("dddd", Norsk) + " · " + naa.ToString("MMMM", Norsk) + " · "
                + PostkasseTittel.Text.ToLower(Norsk);
        }

        /// <summary>Magasin: e-posten fyller vinduet. Plassen i lista huskes først.</summary>
        private void AapneMagasinLeser()
        {
            HuskTopp();
            MagasinTopp.Visibility = Visibility.Collapsed;
            ListeFlate.Visibility = Visibility.Collapsed;
            ListeKolonne.Width = new GridLength(0);
            LeserKolonne.Width = new GridLength(1, GridUnitType.Star);
            Leseren.Visibility = Visibility.Visible;
            Animasjon.TonInn(Leseren, 0, 160); // tones inn i stedet for å hoppe (gjennomgang 21.12.2026)
        }

        /// <summary>Klassisk med leseren åpen: lista i midten (400 pt) og leseren til høyre.</summary>
        private void VisKlassiskLeser()
        {
            ListeFlate.Visibility = Visibility.Visible;
            ListeKolonne.Width = new GridLength(400);
            LeserKolonne.Width = new GridLength(1, GridUnitType.Star);
            Leseren.Visibility = Visibility.Visible;
            ListeFlate.BorderThickness = new Thickness(0, 0, 1, 0);
            Liste.ItemTemplate = (DataTemplate)Resources["RadMal"];
        }

        /// <summary>Magasin: tilbake til lista over hele bredden, på samme sted som før e-posten ble åpnet.</summary>
        private void LukkMagasinLeser()
        {
            Leseren.Visibility = Visibility.Collapsed;
            LeserKolonne.Width = new GridLength(0);
            ListeKolonne.Width = new GridLength(1, GridUnitType.Star);
            ListeFlate.BorderThickness = new Thickness(0);
            ListeFlate.Visibility = Visibility.Visible;
            MagasinTopp.Visibility = Visibility.Visible;
            Liste.ItemTemplate = (DataTemplate)Resources["MagasinRadMal"];
            Animasjon.TonInn(ListeFlate, 0, 160);
            OppdaterMagasinDato();
            if (_toppPerPostkasse.ContainsKey(_postkasse))
            {
                _maaRulle = true;
                DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, RullTilHusketTopp);
            }
        }

        private void MagasinInnstillinger_Click(object sender, RoutedEventArgs e) => InnstillingerVindu.Vis(InnstillingerDel.Generelt);

        private void MagasinHent_Click(object sender, RoutedEventArgs e) => _ = HentAsync();

        private void MagasinNy_Click(object sender, RoutedEventArgs e) => NyEpost();

        private void MagasinLoggInn_Click(object sender, RoutedEventArgs e) => InnstillingerVindu.Vis(InnstillingerDel.Kontoer);

        /// <summary>
        /// «Innboks ⌄»: det samme som venstremenyen i Klassisk, som meny (som tittelmenyen på Mac). Lages fra
        /// menypunktene hver gang den åpnes, så tellere, Utboks og mappene alltid er de samme som der.
        /// </summary>
        private void MagasinMeny_Opening(object sender, object e)
        {
            MagasinMeny.Items.Clear();
            bool kontoerStartet = false;
            foreach (object element in Meny.MenuItems)
            {
                if (element is NavigationViewItemHeader)
                {
                    MagasinMeny.Items.Add(new MenuFlyoutSeparator());
                    kontoerStartet = true;
                    continue;
                }
                if (element is not NavigationViewItem punkt || punkt.Visibility != Visibility.Visible)
                {
                    continue;
                }
                if (punkt.Tag is Postkasse postkasse)
                {
                    MagasinMeny.Items.Add(MenyValg(punkt, postkasse, null));
                    foreach (object barn in punkt.MenuItems)
                    {
                        if (barn is NavigationViewItem underpunkt && underpunkt.Tag is Postkasse konto)
                        {
                            MagasinMeny.Items.Add(MenyValg(underpunkt, konto, konto.KontoId));
                        }
                    }
                }
                else if (kontoerStartet && punkt.Tag is Guid kontoId)
                {
                    MagasinMeny.Items.Add(KontoMeny(punkt, kontoId));
                }
            }

            MagasinMeny.Items.Add(new MenuFlyoutSeparator());
            var leggTil = new MenuFlyoutItem { Text = "Legg til konto", Icon = new FontIcon { Glyph = "\uE710" } };
            leggTil.Click += (_, _) => InnstillingerVindu.Vis(InnstillingerDel.Kontoer, leggTil: true);
            MagasinMeny.Items.Add(leggTil);
        }

        private MenuFlyoutItem MenyValg(NavigationViewItem punkt, Postkasse postkasse, Guid? kontoId)
        {
            string navn = punkt.Content as string ?? postkasse.Tittel;
            var valg = new MenuFlyoutItem
            {
                Text = kontoId == null ? navn : "Innboks – " + navn,
                Icon = kontoId is Guid id && Epost.Finn(id) is Account konto
                    ? Strek(konto.ColorIndex)
                    : (punkt.Icon is FontIcon ikon ? new FontIcon { Glyph = ikon.Glyph } : null),
            };
            if (punkt.InfoBadge is InfoBadge merke && (merke.Value > 0 || postkasse.Type == PostkasseType.Utsatt))
            {
                valg.KeyboardAcceleratorTextOverride = merke.Value.ToString(Norsk);
            }
            if (postkasse == _postkasse)
            {
                valg.FontWeight = Microsoft.UI.Text.FontWeights.SemiBold;
            }
            valg.Click += (_, _) => VelgFraMagasin(punkt, postkasse);
            return valg;
        }

        /// <summary>En konto med mappene sine (hentes første gang, som når kontoen foldes ut i Klassisk).</summary>
        private MenuFlyoutSubItem KontoMeny(NavigationViewItem punkt, Guid kontoId)
        {
            var meny = new MenuFlyoutSubItem { Text = punkt.Content as string ?? "Konto" };
            if (Epost.Finn(kontoId) is Account konto)
            {
                meny.Icon = Strek(konto.ColorIndex);
            }
            if (punkt.MenuItems.Count == 0)
            {
                _ = FyllMapperIMenyenAsync(punkt, kontoId);
                meny.Items.Add(new MenuFlyoutItem { Text = "Henter mappene, åpne menyen igjen", IsEnabled = false });
                return meny;
            }
            foreach (object barn in punkt.MenuItems)
            {
                if (barn is NavigationViewItem mappe && mappe.Tag is Postkasse postkasse)
                {
                    var valg = new MenuFlyoutItem { Text = mappe.Content as string ?? postkasse.Tittel };
                    valg.Click += (_, _) => VelgFraMagasin(mappe, postkasse);
                    meny.Items.Add(valg);
                }
                else if (barn is NavigationViewItem melding)
                {
                    meny.Items.Add(new MenuFlyoutItem { Text = melding.Content as string ?? "", IsEnabled = false });
                }
            }
            return meny;
        }

        /// <summary>Samme valg som et klikk i venstremenyen: postkassen byttes, og menyen følger med.</summary>
        private void VelgFraMagasin(NavigationViewItem punkt, Postkasse postkasse)
        {
            VelgPostkasse(postkasse);
            _byggerMeny = true;
            try
            {
                Meny.SelectedItem = punkt;
            }
            catch (Exception feil)
            {
                Logg.Feil("Velge postkasse i menyen", feil);
            }
            finally
            {
                _byggerMeny = false;
            }
        }
    }
}
