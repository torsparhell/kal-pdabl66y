using System;
using System.IO;
using Brev.Win.Services;
using Brev.Win.Views;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;

namespace Brev.Win
{
    /// <summary>
    /// Hovedvinduet: tittellinja og et skall rundt siden i «Innhold» (Views/HovedSide). Oppdateringen
    /// (Services/UpdateService og Views/OppdateringsKnapp) trenger ikke røres når siden endres.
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

            // Før siden lages, så den kan vise riktig versjon.
            UpdateService.Felles.Start(DispatcherQueue);

            Innhold.Navigate(Hovedside);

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
