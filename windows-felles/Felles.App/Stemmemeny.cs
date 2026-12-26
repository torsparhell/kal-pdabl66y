using System;
using Microsoft.UI.Xaml.Controls;

namespace Felles.App
{
    /// <summary>
    /// Den lille pila ved mikrofonknappen (Tor 16.12.2026, skisse godkjent): samme mikrofonliste som
    /// Innstillinger → Stemme, så valget er det samme begge steder. Nederst: «Innstillinger for stemme».
    /// </summary>
    internal static class Stemmemeny
    {
        public static void Fyll(MenuFlyout meny, Action? aapneInnstillinger)
        {
            meny.Items.Clear();
            string? valgt = Stemme.Valg.Mikrofon;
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
            string? sist = Stemme.SistTale;
            if (!string.IsNullOrEmpty(sist))
            {
                var kopier = new MenuFlyoutItem { Text = "Kopier det du sa sist" };
                ToolTipService.SetToolTip(kopier, sist);
                kopier.Click += (_, _) =>
                {
                    var pakke = new global::Windows.ApplicationModel.DataTransfer.DataPackage();
                    pakke.SetText(sist);
                    global::Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(pakke);
                };
                meny.Items.Add(kopier);
            }
            if (aapneInnstillinger != null)
            {
                var innstillinger = new MenuFlyoutItem { Text = "Innstillinger for stemme" };
                innstillinger.Click += (_, _) => aapneInnstillinger();
                meny.Items.Add(innstillinger);
            }
            // Ingen skillelinje nederst uten noe under
            if (meny.Items[^1] is MenuFlyoutSeparator)
            {
                meny.Items.RemoveAt(meny.Items.Count - 1);
            }
        }

        /// <summary>
        /// Viser en snurrende ring i mikrofonknappen mens appen gjør talen om til tekst eller Claude skriver
        /// (Tor 16.12.2026: det tok 5 sekunder uten tegn på at noe skjedde). Trykk på knappen avbryter som før.
        /// </summary>
        public static void Arbeider(Button knapp, bool jobber)
        {
            knapp.Content = jobber
                ? new ProgressRing { IsActive = true, Width = 16, Height = 16, Foreground = new Microsoft.UI.Xaml.Media.SolidColorBrush(Microsoft.UI.Colors.White) }
                : new FontIcon { Glyph = "\uE720", FontSize = 14 };
        }

        /// <summary>
        /// Teksten er satt inn: et hake-merke som spretter i knappen i litt over et sekund (gjennomgang
        /// 21.12.2026 – KI-venting skal ha en liten belønning når den er ferdig), så mikrofonen igjen.
        /// </summary>
        public static void Ferdig(Button knapp)
        {
            var hake = new FontIcon { Glyph = "\uE73E", FontSize = 14 };
            knapp.Content = hake;
            Animasjon.Sprett(hake);
            var klokke = knapp.DispatcherQueue.CreateTimer();
            klokke.Interval = TimeSpan.FromMilliseconds(1300);
            klokke.IsRepeating = false;
            klokke.Tick += (_, _) =>
            {
                klokke.Stop();
                if (ReferenceEquals(knapp.Content, hake))
                {
                    knapp.Content = new FontIcon { Glyph = "\uE720", FontSize = 14 };
                }
            };
            klokke.Start();
        }

        private static ToggleMenuFlyoutItem Punkt(string tekst, string? id, bool valgt)
        {
            var punkt = new ToggleMenuFlyoutItem { Text = tekst, IsChecked = valgt };
            punkt.Click += (_, _) =>
            {
                Stemme.Valg.Mikrofon = id;
                Stemme.LagreValg();
            };
            return punkt;
        }
    }
}
