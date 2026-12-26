using System;
using System.Collections.Generic;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace Brev.Win.Services
{
    /// <summary>
    /// Mørk og lys modus (Tor 26.12.2026). Mørk er standard. Brevs egne farger er penslene i App.xaml: de deles av alle
    /// vinduene og får ny farge her når modusen byttes, så alt som bruker dem, følger med straks. Windows' egne kontroller
    /// følger <see cref="FrameworkElement.RequestedTheme"/> på roten i hvert vindu. Bruk aldri faste gråfarger i koden – legg
    /// til en pensel her og i App.xaml. Brukes bare fra vindustråden.
    /// </summary>
    public static class Tema
    {
        /// <summary>Navnet på penselen i App.xaml → fargen i mørk og lys modus (AARRGGBB).</summary>
        private static readonly Dictionary<string, (uint Mork, uint Lys)> Farger = new Dictionary<string, (uint Mork, uint Lys)>
        {
            ["TemaVindu"] = (0xFF1A1A1B, 0xFFF3F3F5),
            ["TemaListe"] = (0xFF202021, 0xFFF7F7F9),
            ["TemaLeser"] = (0xFF161617, 0xFFFFFFFF),
            ["TemaSkriv"] = (0xFF1A1A1B, 0xFFFFFFFF),
            ["TemaKort"] = (0xFF222224, 0xFFF1F1F4),
            ["TemaPanel"] = (0xFF262628, 0xFFFFFFFF),
            ["TemaMeny"] = (0xFF2C2C2C, 0xFFFAFAFB),
            ["TemaBoble"] = (0xFF2C2C2E, 0xFFE9E9ED),
            ["TemaAngreboble"] = (0xFF2C2C2E, 0xFFFFFFFF),
            ["TemaNavn"] = (0xFF1E3A6B, 0xFFD3E3FD),
            ["TemaMerke"] = (0xFF343437, 0xFFE4E4E9),
            ["TemaSkille"] = (0xFF2C2C2E, 0xFFDCDCE1),
            ["TemaStrek"] = (0xFF3A3A3C, 0xFFD2D2D8),
            ["TemaKant"] = (0x33FFFFFF, 0x26000000),
            ["TemaTekst"] = (0xFFFFFFFF, 0xFF1A1A1A),
            ["TemaDempet"] = (0x99FFFFFF, 0x99000000),
            ["TemaBlaaTekst"] = (0xFF7FB0FF, 0xFF1650B0),
            ["TemaVip"] = (0xFFFFCC00, 0xFFA86F00),
            ["TemaGronn"] = (0xFF34C759, 0xFF1D7F38),
            ["TemaOransje"] = (0xFFFF9500, 0xFFB25000),
            ["TemaGraa"] = (0xFFA8A8AD, 0xFF5F5F65),
            ["TemaValgt"] = (0xFF2A3B55, 0xFFD6E6FD),
            ["TemaValgtOver"] = (0xFF314563, 0xFFC8DCFB),
            ["TemaMaler"] = (0xFF6E6E73, 0xFFA4A4AA),
            ["TemaMalerAktiv"] = (0xFF5A9CF8, 0xFF2172F2),
            ["TemaFeil"] = (0xFF2B2925, 0xFFFFF6E0),
            ["TemaFeilKant"] = (0x66E0A030, 0x99B87A10),
            ["TemaFeilMerke"] = (0xFFE8A33D, 0xFF9A5B00),
            ["TemaVarsel"] = (0xFF3A3220, 0xFFFFF1CF),
        };

        public static bool Lys { get; private set; }

        public static ElementTheme Element => Lys ? ElementTheme.Light : ElementTheme.Dark;

        /// <summary>Modusen er byttet: vinduene og e-posten som vises, må følge etter.</summary>
        public static event EventHandler? Endret;

        public static Brush Tekst => Pensel("TemaTekst");
        public static Brush Dempet => Pensel("TemaDempet");
        public static Brush Graa => Pensel("TemaGraa");
        public static Brush Kort => Pensel("TemaKort");
        public static Brush Kant => Pensel("TemaKant");
        public static Brush Gronn => Pensel("TemaGronn");
        public static Brush Oransje => Pensel("TemaOransje");

        /// <summary>Den felles penselen. Den skifter farge av seg selv når modusen byttes.</summary>
        public static SolidColorBrush Pensel(string navn) => (SolidColorBrush)Application.Current.Resources[navn];

        /// <summary>Modusen fra sist. Kalles når appen starter, før vinduene lages.</summary>
        public static void Start()
        {
            Lys = Innstillinger.Felles.LysModus;
            Farg();
        }

        /// <summary>Sol- og måneknappen: bytter i alle vinduene med en gang, og husker valget.</summary>
        public static void Bytt()
        {
            Lys = !Lys;
            Farg();
            Endret?.Invoke(null, EventArgs.Empty);
            Innstillinger.Felles.LysModus = Lys;
            Innstillinger.Felles.Lagre();
        }

        private static void Farg()
        {
            foreach (KeyValuePair<string, (uint Mork, uint Lys)> f in Farger)
            {
                Pensel(f.Key).Color = Fra(Lys ? f.Value.Lys : f.Value.Mork);
            }
        }

        private static Color Fra(uint argb) =>
            ColorHelper.FromArgb((byte)(argb >> 24), (byte)(argb >> 16), (byte)(argb >> 8), (byte)argb);

        /// <summary>
        /// Vinduet følger modusen: kontrollene under <paramref name="rot"/> og vindusknappene øverst til høyre.
        /// <paramref name="morkTittel"/>: tittellinja er mørk også i lys modus (den blå toppen i Magasin).
        /// </summary>
        public static Action Folg(Window vindu, FrameworkElement rot, Func<bool>? morkTittel = null, bool tittelknapper = true)
        {
            void Sett()
            {
                rot.RequestedTheme = Element;
                if (!tittelknapper)
                {
                    return; // Vinduet bruker Windows' egen tittellinje
                }
                try
                {
                    bool hvit = !Lys || morkTittel?.Invoke() == true;
                    AppWindowTitleBar linje = vindu.AppWindow.TitleBar;
                    linje.ButtonBackgroundColor = Colors.Transparent;
                    linje.ButtonInactiveBackgroundColor = Colors.Transparent;
                    linje.ButtonForegroundColor = hvit ? Colors.White : Colors.Black;
                    linje.ButtonInactiveForegroundColor = Colors.Gray;
                    linje.ButtonHoverForegroundColor = hvit ? Colors.White : Colors.Black;
                    linje.ButtonHoverBackgroundColor = Fra(hvit ? 0x22FFFFFFu : 0x18000000u);
                    linje.ButtonPressedForegroundColor = hvit ? Colors.White : Colors.Black;
                    linje.ButtonPressedBackgroundColor = Fra(hvit ? 0x33FFFFFFu : 0x28000000u);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Fargene på vindusknappene", feil); // Vinduet virker uansett
                }
            }
            void NaarEndret(object? sender, EventArgs e) => Sett();
            Sett();
            Endret += NaarEndret;
            vindu.Closed += (_, _) => Endret -= NaarEndret;
            return Sett;
        }

        /// <summary>Skriftfargen i teksten i skrivevinduet, som RTF-en lagrer: den følger modusen, ikke kladden.</summary>
        public static string Rtf(string rtf) => Standardskrift.Replace(rtf, Lys ? @"\red26\green26\blue26;" : @"\red255\green255\blue255;");

        private static readonly System.Text.RegularExpressions.Regex Standardskrift = new System.Text.RegularExpressions.Regex(
            @"\\red(255|26|0)\\green\1\\blue\1;", System.Text.RegularExpressions.RegexOptions.Compiled);

        /// <summary>
        /// Menyer som åpnes fra den mørkeblå toppen, arver mørke farger derfra. De skal følge modusen som resten.
        /// </summary>
        public static void FolgMeny(FlyoutBase? meny)
        {
            if (meny == null)
            {
                return;
            }
            meny.Opened += (_, _) =>
            {
                if (meny.XamlRoot == null)
                {
                    return;
                }
                foreach (Popup apen in VisualTreeHelper.GetOpenPopupsForXamlRoot(meny.XamlRoot))
                {
                    if (apen.Child is MenuFlyoutPresenter flate)
                    {
                        flate.RequestedTheme = Element;
                        flate.Background = Pensel("TemaMeny"); // Bakgrunnen er alt laget i den mørke modusen
                    }
                }
            };
        }
    }
}
