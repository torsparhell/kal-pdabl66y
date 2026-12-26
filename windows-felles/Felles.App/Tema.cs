using System;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace Felles.App
{
    /// <summary>
    /// Appens egen farge i stedet for aksentfargen i Windows (Tor 13.12.2026: den er oransje på PC-en hans). Samme pensler
    /// som i Brev.App/App.xaml, regnet ut fra én farge.
    /// </summary>
    internal static class Tema
    {
        internal static void Bruk(Application app, Color aksent)
        {
            Color lys1 = Bland(aksent, Colors.White, 0.13), lys2 = Bland(aksent, Colors.White, 0.26), lys3 = Bland(aksent, Colors.White, 0.46);
            Color mork1 = Bland(aksent, Colors.Black, 0.12), mork2 = Bland(aksent, Colors.Black, 0.27), mork3 = Bland(aksent, Colors.Black, 0.44);

            // Rett i appens egne ressurser, foran WinUI sine. Appen er alltid mørk (Appvert.Koble), så ett sett er nok.
            ResourceDictionary til = app.Resources;
            til["SystemAccentColor"] = aksent;
            til["SystemAccentColorLight1"] = lys1;
            til["SystemAccentColorLight2"] = lys2;
            til["SystemAccentColorLight3"] = lys3;
            til["SystemAccentColorDark1"] = mork1;
            til["SystemAccentColorDark2"] = mork2;
            til["SystemAccentColorDark3"] = mork3;

            void Pensel(Color farge, double dekning, params string[] nokler)
            {
                foreach (string n in nokler)
                {
                    til[n] = new SolidColorBrush(farge) { Opacity = dekning };
                }
            }

            Pensel(aksent, 1, "AppAksent");
            // Fyll: selve fargen med hvit tekst, som knappene på iPhone og Mac
            Pensel(aksent, 1, "AccentFillColorDefaultBrush", "AccentFillColorSelectedTextBackgroundBrush", "SystemFillColorAttentionBrush",
                "AccentButtonBackground", "NavigationViewSelectionIndicatorForeground",
                "ListViewItemSelectionIndicatorBrush", "ListViewItemSelectionIndicatorPointerOverBrush", "ListViewItemSelectionIndicatorPressedBrush",
                "InfoBadgeBackground", "ToggleSwitchFillOn", "CheckBoxCheckBackgroundFillChecked", "CheckBoxCheckBackgroundStrokeChecked",
                "RadioButtonOuterEllipseCheckedFill", "RadioButtonOuterEllipseCheckedStroke", "ProgressRingForegroundThemeBrush", "ProgressBarForeground",
                "SliderTrackValueFill", "SliderThumbBackground");
            Pensel(aksent, 0.9, "AccentFillColorSecondaryBrush", "AccentButtonBackgroundPointerOver", "ToggleSwitchFillOnPointerOver",
                "CheckBoxCheckBackgroundFillCheckedPointerOver", "SliderTrackValueFillPointerOver", "SliderThumbBackgroundPointerOver");
            Pensel(aksent, 0.8, "AccentFillColorTertiaryBrush", "AccentButtonBackgroundPressed", "ToggleSwitchFillOnPressed",
                "CheckBoxCheckBackgroundFillCheckedPressed", "SliderTrackValueFillPressed", "SliderThumbBackgroundPressed");
            Pensel(Colors.White, 1, "TextOnAccentFillColorPrimaryBrush", "TextOnAccentFillColorSelectedTextBrush", "AccentButtonForeground",
                "AccentButtonForegroundPointerOver", "InfoBadgeForeground", "ToggleSwitchKnobFillOn", "ToggleSwitchKnobFillOnPointerOver",
                "ToggleSwitchKnobFillOnPressed", "CheckBoxCheckGlyphForegroundChecked", "CheckBoxCheckGlyphForegroundCheckedPointerOver");
            Pensel(Colors.White, 0.8, "AccentButtonForegroundPressed", "CheckBoxCheckGlyphForegroundCheckedPressed");
            Pensel(Colors.White, 0.7, "TextOnAccentFillColorSecondaryBrush");
            // Tekst i aksentfarge (lenker o.l.) er lysere, så den kan leses på mørk bakgrunn
            Pensel(lys3, 1, "AccentTextFillColorPrimaryBrush", "AccentTextFillColorSecondaryBrush", "HyperlinkButtonForeground");
            Pensel(lys2, 1, "AccentTextFillColorTertiaryBrush");
        }

        private static Color Bland(Color a, Color b, double andel) => ColorHelper.FromArgb(255,
            (byte)Math.Round(a.R + (b.R - a.R) * andel), (byte)Math.Round(a.G + (b.G - a.G) * andel), (byte)Math.Round(a.B + (b.B - a.B) * andel));
    }
}
