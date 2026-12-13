using System;
using System.IO;
using Brev.Win.Services;
using Brev.Win.Views;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.Web.WebView2.Core;

namespace Brev.Win
{
    /// <summary>
    /// Hovedvinduet: tittellinja, feilbanneret (Views/Feilbanner) og et skall rundt siden i «Innhold»
    /// (Views/HovedSide). Oppdateringen (Services/UpdateService og Views/OppdateringsKnapp) trenger ikke
    /// røres når siden endres.
    /// </summary>
    public sealed partial class MainWindow : Window
    {
        /// <summary>Siden som vises i vinduet.</summary>
        private static readonly Type Hovedside = typeof(HovedSide);

        public MainWindow()
        {
            InitializeComponent();

            ExtendsContentIntoTitleBar = true;
            SetTitleBar(Tittellinje);
            SettOppVinduet();

            // Før siden lages, så feil fra oppstarten havner i banneret
            Feilbanner.Koble(Banner);

            // Før siden lages, så den kan vise riktig versjon.
            UpdateService.Felles.Start(DispatcherQueue);

            try
            {
                Innhold.Navigate(Hovedside);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Hovedsiden", Feilbanner.Kode(feil),
                    "Hovedsiden i Brev kunne ikke åpnes: " + feil.Message + " Kopier feilteksten og send den til Claude.", null, feil);
            }

            SjekkWebView2();

            Activated += (_, e) =>
            {
                if (e.WindowActivationState != WindowActivationState.Deactivated)
                {
                    UpdateService.Felles.VinduetBleAktivt();
                }
            };
            Closed += (_, _) =>
            {
                InnstillingerVindu.LukkHvisApent();
                UpdateService.Felles.AppenLukkes();
            };
        }

        /// <summary>
        /// E-posten vises med Microsoft Edge WebView2. Mangler den på maskinen, sies det fra i banneret
        /// med en gang, med lenke til nedlastingen hos Microsoft (Evergreen Runtime).
        /// </summary>
        private static void SjekkWebView2()
        {
            const string Hjelp = "https://developer.microsoft.com/microsoft-edge/webview2/#download";
            string? versjon = null;
            Exception? feil = null;
            try
            {
                versjon = CoreWebView2Environment.GetAvailableBrowserVersionString();
            }
            catch (Exception f)
            {
                feil = f;
            }
            if (string.IsNullOrEmpty(versjon))
            {
                Feilbanner.Vis("Visning av e-post (WebView2)",
                    feil == null ? "WebView2 mangler" : Feilbanner.Kode(feil),
                    "Microsoft Edge WebView2 Runtime mangler på denne PC-en, så innholdet i e-postene kan ikke vises. Last ned «Evergreen Bootstrapper» fra Microsoft, installer den og start Brev på nytt.",
                    null, feil, new Uri(Hjelp), "Last ned WebView2");
            }
        }

        private void SettOppVinduet()
        {
            try
            {
                AppWindow vindu = AppWindow;
                vindu.Title = "Brev";

                string ikon = Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                if (File.Exists(ikon))
                {
                    vindu.SetIcon(ikon);
                }

                // Mørkt vindu: lyse vindusknapper på gjennomsiktig bakgrunn.
                AppWindowTitleBar linje = vindu.TitleBar;
                linje.ButtonBackgroundColor = Colors.Transparent;
                linje.ButtonInactiveBackgroundColor = Colors.Transparent;
                linje.ButtonForegroundColor = Colors.White;
                linje.ButtonInactiveForegroundColor = Colors.Gray;

                // Passe stort og midt på skjermen.
                DisplayArea skjerm = DisplayArea.GetFromWindowId(vindu.Id, DisplayAreaFallback.Primary);
                int bredde = Math.Min(1400, skjerm.WorkArea.Width);
                int hoyde = Math.Min(880, skjerm.WorkArea.Height);
                vindu.MoveAndResize(new global::Windows.Graphics.RectInt32(
                    skjerm.WorkArea.X + (skjerm.WorkArea.Width - bredde) / 2,
                    skjerm.WorkArea.Y + (skjerm.WorkArea.Height - hoyde) / 2,
                    bredde,
                    hoyde));
            }
            catch (Exception feil)
            {
                // Utseendet på vinduet er ikke verdt å stoppe for.
                Logg.Feil("Oppsett av vinduet", feil);
            }
        }
    }
}
