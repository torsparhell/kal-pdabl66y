using System;
using System.Threading.Tasks;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.ApplicationModel.DataTransfer;

namespace Brev.Win.Views
{
    /// <summary>
    /// Den ene boksen Brev viser: en uventet feil (krasj), med hele feilteksten og «Kopier feilteksten»,
    /// så Tor kan sende den til Claude. Alle andre feil vises stille i lista eller angre-bobla.
    /// Feilen står også i loggen (%LOCALAPPDATA%\Brev\logg).
    /// </summary>
    public static class Feilvisning
    {
        private static bool _vises;

        public static async Task VisAsync(XamlRoot? rot, Exception feil)
        {
            if (_vises || rot == null)
            {
                return;
            }
            _vises = true;
            try
            {
                string tekst = "Brev " + UpdateService.Felles.DenneVersjonen + " – " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
                    + Environment.NewLine + feil;

                var feiltekst = new TextBlock
                {
                    Text = tekst,
                    TextWrapping = TextWrapping.Wrap,
                    IsTextSelectionEnabled = true,
                    FontFamily = new Microsoft.UI.Xaml.Media.FontFamily("Consolas"),
                    FontSize = 12,
                };
                var innhold = new StackPanel { Spacing = 10 };
                innhold.Children.Add(new TextBlock
                {
                    Text = "Brev fikk en feil den ikke ventet. Kopier feilteksten og send den til Claude, så blir den rettet. Brev kan brukes videre.",
                    TextWrapping = TextWrapping.Wrap,
                });
                innhold.Children.Add(new ScrollViewer { Content = feiltekst, MaxHeight = 320 });

                var boks = new ContentDialog
                {
                    XamlRoot = rot,
                    Title = "Uventet feil i Brev",
                    Content = innhold,
                    PrimaryButtonText = "Kopier feilteksten",
                    CloseButtonText = "Lukk feilmeldingen",
                    DefaultButton = ContentDialogButton.Primary,
                    RequestedTheme = ElementTheme.Dark,
                };
                boks.PrimaryButtonClick += (_, args) =>
                {
                    try
                    {
                        var pakke = new DataPackage();
                        pakke.SetText(tekst);
                        Clipboard.SetContent(pakke);
                        boks.PrimaryButtonText = "Kopiert";
                    }
                    catch (Exception kopifeil)
                    {
                        Logg.Feil("Kopiere feilteksten", kopifeil);
                    }
                    args.Cancel = true; // Boksen blir stående til den lukkes
                };
                await boks.ShowAsync();
            }
            catch (Exception visfeil)
            {
                Logg.Feil("Vise feilmeldingen", visfeil);
            }
            finally
            {
                _vises = false;
            }
        }
    }
}
