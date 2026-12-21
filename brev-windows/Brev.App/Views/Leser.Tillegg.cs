using System;
using System.Collections.Generic;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Kortene som står over e-posten i leseren (panelet «Tillegg»): invitasjon, møtesvar og møteforslag
    /// (Leser.Kalender.cs) og Fiken (Leser.Fiken.cs). Bygges når innholdet i e-posten er hentet.
    /// </summary>
    public sealed partial class Leser
    {
        private void ByggTillegg(EpostRad rad, Account konto, MessageBody innhold, int versjon)
        {
            Tillegg.Children.Clear();
            try
            {
                ByggKalender(rad, konto, innhold, versjon);
                ByggFiken(rad, konto, innhold, versjon);
            }
            catch (Exception feil)
            {
                Logg.Feil("Kortene over e-posten", feil); // E-posten vises uansett
            }
        }

        /// <summary>Et kort i «Tillegg»: mørk flate med avrundede hjørner, som samtalekortene.</summary>
        private static Border Tilleggskort(UIElement innhold) =>
            new Border
            {
                Child = innhold,
                Padding = new Thickness(14, 10, 14, 12),
                CornerRadius = new CornerRadius(8),
                Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x22, 0x22, 0x24)),
            };

        /// <summary>En kort knapp med symbol og ett eller to ord (knapper på skjermen skal være korte).</summary>
        private static Button Kortknapp(string glyf, string tekst, string hjelp, bool blaa = false)
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            innhold.Children.Add(new FontIcon { Glyph = glyf, FontSize = 13 });
            innhold.Children.Add(new TextBlock { Text = tekst });
            var knapp = new Button { Content = innhold };
            if (blaa)
            {
                knapp.Background = new SolidColorBrush(Farger.Blaa);
                knapp.Foreground = new SolidColorBrush(Microsoft.UI.Colors.White);
            }
            ToolTipService.SetToolTip(knapp, hjelp);
            return knapp;
        }

        /// <summary>Teksten i e-posten som ren tekst (til Claude), høyst <paramref name="maks"/> tegn.</summary>
        private static string RenTekst(MessageBody innhold, int maks)
        {
            string tekst = !string.IsNullOrWhiteSpace(innhold.Text) ? innhold.Text! : MessageComposer.HtmlToText(innhold.Html ?? "");
            tekst = tekst.Trim();
            return tekst.Length > maks ? tekst.Substring(0, maks) : tekst;
        }

        /// <summary>Nøkkelen e-posten har i databasen (Message-ID, ellers id-en i Brev) – som Fiken.key på iPhone/Mac.</summary>
        private static string Epostnokkel(MessageSummary epost) =>
            string.IsNullOrWhiteSpace(epost.MessageId) ? epost.Id : epost.MessageId!.Trim();
    }
}
