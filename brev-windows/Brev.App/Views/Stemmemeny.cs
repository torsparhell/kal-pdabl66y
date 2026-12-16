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
