using System.Collections.Generic;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Innstillinger → Generelt → «Rekkefølge i menyen»: postkassene i Tors egen rekkefølge (som Brev Mac, der radene
    /// dras). Her har hver rad «Flytt opp» og «Flytt ned», så det ikke krever dra. Endringen gjelder med en gang.
    /// </summary>
    public sealed partial class InnstillingerVindu
    {
        private void ByggRekkefolge()
        {
            RekkefolgeListe.Children.Clear();
            List<(PostkasseType Type, string Navn)> liste = Menyrekkefolgen.Gjeldende();
            for (int i = 0; i < liste.Count; i++)
            {
                (PostkasseType type, string navn) = liste[i];
                var rad = new Grid { ColumnSpacing = 6, MaxWidth = 420, HorizontalAlignment = HorizontalAlignment.Left, MinWidth = 320 };
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                rad.Children.Add(new TextBlock { Text = navn, VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap });

                Button opp = Pilknapp("\uE70E", "Flytt " + navn + " opp");
                opp.IsEnabled = i > 0;
                opp.Click += (_, _) => FlyttIMenyen(type, -1);
                Grid.SetColumn(opp, 1);
                rad.Children.Add(opp);

                Button ned = Pilknapp("\uE70D", "Flytt " + navn + " ned");
                ned.IsEnabled = i < liste.Count - 1;
                ned.Click += (_, _) => FlyttIMenyen(type, 1);
                Grid.SetColumn(ned, 2);
                rad.Children.Add(ned);

                RekkefolgeListe.Children.Add(rad);
            }
            if (Menyrekkefolgen.ErEndret)
            {
                var vanlig = new HyperlinkButton { Content = "Tilbake til vanlig rekkefølge", Padding = new Thickness(0, 4, 0, 4) };
                vanlig.Click += (_, _) =>
                {
                    List<string> gammel = Menyrekkefolgen.Nullstill();
                    ByggRekkefolge();
                    ReglerBoble.Vis("Menyen har vanlig rekkefølge igjen", () =>
                    {
                        Menyrekkefolgen.Sett(gammel);
                        ByggRekkefolge();
                    }, 6);
                };
                RekkefolgeListe.Children.Add(vanlig);
            }
        }

        private void FlyttIMenyen(PostkasseType type, int retning)
        {
            Menyrekkefolgen.Flytt(type, retning);
            ByggRekkefolge();
        }

        private static Button Pilknapp(string glyf, string navn)
        {
            var knapp = new Button
            {
                Width = 34,
                Height = 30,
                Padding = new Thickness(0),
                Content = new FontIcon { Glyph = glyf, FontSize = 12 },
            };
            ToolTipService.SetToolTip(knapp, navn);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(knapp, navn);
            return knapp;
        }
    }
}
