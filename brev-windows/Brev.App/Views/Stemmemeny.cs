using System;
using Brev.Win.Services;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Den lille pila ved mikrofonknappen (Tor 16.12.2026, skisse godkjent): samme mikrofonliste som
    /// Innstillinger → Stemme, så valget er det samme begge steder. Nederst: «Innstillinger for stemme».
    /// </summary>
    public static class Stemmemeny
    {
        public static void Fyll(MenuFlyout meny)
        {
            meny.Items.Clear();
            string? valgt = Innstillinger.Felles.StemmeMikrofon;
            string standardNavn = "";
            var liste = Stemme.Mikrofoner();
            foreach ((string _, string navn, bool erStandard) in liste)
            {
                if (erStandard)
                {
                    standardNavn = navn;
                }
            }
            meny.Items.Add(Punkt("Windows' standard" + (standardNavn.Length > 0 ? " – " + standardNavn : ""), null, string.IsNullOrEmpty(valgt)));
            foreach ((string id, string navn, bool _) in liste)
            {
                meny.Items.Add(Punkt(navn, id, id == valgt));
            }
            meny.Items.Add(new MenuFlyoutSeparator());
            var innstillinger = new MenuFlyoutItem { Text = "Innstillinger for stemme" };
            innstillinger.Click += (_, _) => InnstillingerVindu.Vis(InnstillingerDel.Stemme);
            meny.Items.Add(innstillinger);
        }

        /// <summary>
        /// Viser en snurrende ring i mikrofonknappen mens Brev gjør talen om til tekst eller Claude skriver
        /// (Tor 16.12.2026: det tok 5 sekunder uten tegn på at noe skjedde). Trykk på knappen avbryter som før.
        /// </summary>
        public static void Arbeider(Button knapp, bool jobber)
        {
            knapp.Content = jobber
                ? new ProgressRing { IsActive = true, Width = 16, Height = 16, Foreground = new Microsoft.UI.Xaml.Media.SolidColorBrush(Microsoft.UI.Colors.White) }
                : new FontIcon { Glyph = "\uE720", FontSize = 14 };
        }

        private static ToggleMenuFlyoutItem Punkt(string tekst, string? id, bool valgt)
        {
            var punkt = new ToggleMenuFlyoutItem { Text = tekst, IsChecked = valgt };
            punkt.Click += (_, _) =>
            {
                Innstillinger.Felles.StemmeMikrofon = id;
                Innstillinger.Felles.Lagre();
            };
            return punkt;
        }
    }
}
