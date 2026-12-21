using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// Hovedsiden: kommandosenteret med Ctrl+K (Spark-punkt 2). Ett søkefelt midt i vinduet som finner handlinger
    /// og postkasser, med hurtigtasten til høyre. Piltastene og Enter velger, Esc lukker. Søket bryr seg ikke om
    /// store og små bokstaver eller aksenter.
    /// </summary>
    public sealed partial class HovedSide
    {
        /// <summary>Én linje i kommandosenteret.</summary>
        private sealed class Kommando
        {
            public Kommando(string tittel, string ikon, string tast, Action handling, string ekstraOrd = "")
            {
                Tittel = tittel;
                Ikon = ikon;
                Tast = tast;
                Handling = handling;
                Sok = Tekstsok.Normaliser(tittel + " " + ekstraOrd);
            }

            public string Tittel { get; }
            public string Ikon { get; }
            public string Tast { get; }
            public Action Handling { get; }
            public string Sok { get; }
        }

        private List<Kommando> _kommandoer = new List<Kommando>();

        private void VisKommandosenter()
        {
            if (Meny.Visibility != Visibility.Visible)
            {
                return;
            }
            _kommandoer = LagKommandoer();
            Kommandosok.Text = "";
            FyllKommandoliste();
            Kommandoflate.Visibility = Visibility.Visible;
            Kommandosok.Focus(FocusState.Programmatic);
        }

        private void LukkKommandosenter()
        {
            Kommandoflate.Visibility = Visibility.Collapsed;
            Liste.Focus(FocusState.Programmatic);
        }

        /// <summary>Handlingene som gir mening nå (Svar osv. bare når en e-post er valgt), så postkassene.</summary>
        private List<Kommando> LagKommandoer()
        {
            var alle = new List<Kommando>
            {
                new Kommando("Ny e-post", "", "C", NyEpost, "skriv ny melding"),
            };

            EpostRad? rad = Valgt;
            if (rad != null && KladdLager.FraRad(rad.Epost) is Kladd kladd)
            {
                alle.Add(new Kommando("Fortsett å skrive", "", "Enter", () => FortsettKladd(kladd), "kladd rediger"));
                alle.Add(new Kommando("Forkast kladden", "", "Delete", () => ForkastKladd(kladd), "slett"));
            }
            else if (rad != null)
            {
                alle.Add(new Kommando("Svar", "", "R", () => Utfor(LeserHandling.Svar, rad), "reply"));
                alle.Add(new Kommando("Svar alle", "", "A", () => Utfor(LeserHandling.SvarAlle, rad), "reply all"));
                alle.Add(new Kommando("Videresend", "", "F", () => Utfor(LeserHandling.Videresend, rad), "forward"));
                alle.Add(new Kommando("Arkiver", "", "E", () => _ = FlyttAsync(rad, MoveKind.Archive), "archive"));
                alle.Add(new Kommando("Slett", "", "Delete", () => _ = FlyttAsync(rad, MoveKind.Delete), "delete papirkurv"));
                alle.Add(rad.ErLest
                    ? new Kommando("Merk som ulest", "", "U", () => _ = SettLestAsync(rad, false), "lest unread")
                    : new Kommando("Merk som lest", "", "U", () => _ = SettLestAsync(rad, true), "ulest read"));
                alle.Add(rad.ErFestet
                    ? new Kommando("Løsne", "", "S", () => _ = SettFestetAsync(rad, false), "fest unpin flagg")
                    : new Kommando("Fest", "", "S", () => _ = SettFestetAsync(rad, true), "pin flagg"));
                alle.Add(new Kommando("Åpne i eget vindu", "", "Dobbeltklikk", () => AapneIEgetVindu(rad), "vindu"));
            }

            alle.Add(new Kommando("Gå til Innboks", "", "", () => GaaTil(Postkasse.SamletInnboks), "innboks inbox"));
            alle.Add(new Kommando("Gå til Festet", "", "", () => GaaTil(new Postkasse(PostkasseType.Festet, "Festet")), "festet"));
            alle.Add(new Kommando("Gå til Sendt", "", "", () => GaaTil(new Postkasse(PostkasseType.Sendt, "Sendt")), "sendt sent"));
            alle.Add(new Kommando("Gå til Kladd", "", "", () => GaaTil(new Postkasse(PostkasseType.Kladd, "Kladd")), "kladd utkast drafts"));
            if (KladdLager.Utboks.Count > 0)
            {
                alle.Add(new Kommando("Gå til Utboks", "", "", () => GaaTil(new Postkasse(PostkasseType.Utboks, "Utboks")), "utboks outbox"));
            }
            alle.Add(new Kommando("Gå til Arkiv", "", "", () => GaaTil(new Postkasse(PostkasseType.Arkiv, "Arkiv")), "arkiv archive"));
            if (Epost.Alle.Count > 1)
            {
                foreach (Account konto in Epost.Alle)
                {
                    string navn = Epost.Navn(konto);
                    Postkasse p = new Postkasse(PostkasseType.KontoInnboks, "Innboks – " + navn, konto.Id);
                    alle.Add(new Kommando("Gå til innboksen til " + navn, "", "", () => GaaTil(p), konto.Email));
                }
            }
            alle.Add(new Kommando("Hent ny e-post", "", "F5", () => _ = HentAsync(), "oppdater refresh"));
            alle.Add(new Kommando("Angre", "", "Ctrl+Z", () =>
            {
                if (!Boble.Angre() && _angring != null && DateTime.UtcNow - _angring.Tid < TimeSpan.FromSeconds(30))
                {
                    _ = AngreAsync();
                }
            }, "undo"));
            alle.Add(new Kommando(Meny.IsPaneOpen ? "Smal venstrekolonne" : "Bred venstrekolonne", "", "/",
                () => Meny.IsPaneOpen = !Meny.IsPaneOpen, "meny sidemeny"));
            alle.Add(new Kommando("Innstillinger", "", "", () => InnstillingerVindu.Vis(InnstillingerDel.Generelt), "settings"));
            alle.Add(new Kommando("Hurtigtaster", "", "", () => InnstillingerVindu.Vis(InnstillingerDel.Hurtigtaster), "taster tastatur"));
            alle.Add(new Kommando("Legg til konto", "", "", () => InnstillingerVindu.Vis(InnstillingerDel.Kontoer, leggTil: true), "konto"));
            return alle;
        }

        /// <summary>Velger postkassen i venstre kolonne (og viser den).</summary>
        private void GaaTil(Postkasse postkasse)
        {
            NavigationViewItem? punkt = FinnPunkt(postkasse);
            if (punkt != null)
            {
                Meny.SelectedItem = punkt; // SelectionChanged viser postkassen
            }
            else
            {
                VelgPostkasse(postkasse);
            }
        }

        private void FyllKommandoliste()
        {
            string sok = Tekstsok.Normaliser(Kommandosok.Text.Trim());
            Kommandoliste.Items.Clear();
            foreach (Kommando k in _kommandoer.Where(k => sok.Length == 0 || Tekstsok.Passer(k.Sok, sok)))
            {
                Kommandoliste.Items.Add(KommandoRad(k));
            }
            if (Kommandoliste.Items.Count > 0)
            {
                Kommandoliste.SelectedIndex = 0;
            }
            IngenKommandoer.Visibility = Kommandoliste.Items.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        }

        private static ListViewItem KommandoRad(Kommando k)
        {
            var rad = new Grid { ColumnSpacing = 12, Padding = new Thickness(4, 6, 4, 6), Tag = k };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(new FontIcon { Glyph = k.Ikon, FontSize = 14, VerticalAlignment = VerticalAlignment.Center });
            var tittel = new TextBlock { Text = k.Tittel, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(tittel, 1);
            rad.Children.Add(tittel);
            if (k.Tast.Length > 0)
            {
                var tast = new Border
                {
                    Padding = new Thickness(8, 2, 8, 3),
                    CornerRadius = new CornerRadius(4),
                    Background = new Microsoft.UI.Xaml.Media.SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x34, 0x34, 0x37)),
                    VerticalAlignment = VerticalAlignment.Center,
                    Child = new TextBlock { Text = k.Tast, FontSize = 12, Opacity = 0.8 },
                };
                Grid.SetColumn(tast, 2);
                rad.Children.Add(tast);
            }
            return new ListViewItem { Content = rad, Tag = k };
        }

        private void Kommandosok_TextChanged(object sender, TextChangedEventArgs e) => FyllKommandoliste();

        private void Kommandosok_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            int antall = Kommandoliste.Items.Count;
            switch (e.Key)
            {
                case VirtualKey.Down:
                    if (antall > 0)
                    {
                        Kommandoliste.SelectedIndex = (Kommandoliste.SelectedIndex + 1) % antall;
                        if (Kommandoliste.SelectedItem is object valgt)
                        {
                            Kommandoliste.ScrollIntoView(valgt);
                        }
                    }
                    e.Handled = true;
                    break;
                case VirtualKey.Up:
                    if (antall > 0)
                    {
                        Kommandoliste.SelectedIndex = (Kommandoliste.SelectedIndex - 1 + antall) % antall;
                        if (Kommandoliste.SelectedItem is object forrige)
                        {
                            Kommandoliste.ScrollIntoView(forrige);
                        }
                    }
                    e.Handled = true;
                    break;
                case VirtualKey.Enter:
                    KjorValgtKommando();
                    e.Handled = true;
                    break;
                case VirtualKey.Escape:
                    LukkKommandosenter();
                    e.Handled = true;
                    break;
            }
        }

        private void Kommandoliste_ItemClick(object sender, ItemClickEventArgs e)
        {
            // ClickedItem er raden eller innholdet i den – begge har kommandoen i Tag
            if ((e.ClickedItem as FrameworkElement)?.Tag is Kommando k)
            {
                Kjor(k);
            }
        }

        private void Kommandoflate_Tapped(object sender, TappedRoutedEventArgs e)
        {
            // Klikk utenfor boksen lukker
            if (ReferenceEquals(e.OriginalSource, Kommandoflate))
            {
                LukkKommandosenter();
            }
        }

        private void KjorValgtKommando()
        {
            if (Kommandoliste.SelectedItem is ListViewItem { Tag: Kommando k })
            {
                Kjor(k);
            }
        }

        private void Kjor(Kommando k)
        {
            LukkKommandosenter();
            try
            {
                k.Handling();
            }
            catch (Exception feil)
            {
                Logg.Feil("Kommando «" + k.Tittel + "»", feil);
            }
        }
    }
}
