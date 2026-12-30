using System;
using System.Linq;
using System.Threading.Tasks;
using Felles.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;

namespace Felles.App
{
    /// <summary>
    /// Oppførselen til feltet for den sekssifrede koden (tofaktor, Tor 29.12.2026), lik i Gjøremål, Budsjett og Almanakk.
    /// Bare tall (innliming med mellomrom virker), sender av seg selv ved siste siffer. Feil kode: teksten under og tomt felt.
    /// </summary>
    public static class Kodefelt
    {
        public const string Tittel = "Skriv koden";
        public const string Forklaring = "Fra Proton Authenticator";

        /// <param name="send">Fullfører innloggingen. Kaster ved feil kode.</param>
        /// <param name="ferdig">Kalles etter hvert forsøk, også når innloggingen er gått ut og passordet må skrives på nytt.</param>
        public static void Koble(TextBox felt, TextBlock feil, Func<string, Task> send, Action ferdig)
        {
            felt.InputScope = new InputScope { Names = { new InputScopeName(InputScopeNameValue.Number) } };
            felt.IsSpellCheckEnabled = false;
            felt.FontSize = 22;
            felt.CharacterSpacing = 200;
            felt.TextAlignment = TextAlignment.Center;
            AutomationProperties.SetName(felt, "Kode");
            AutomationProperties.SetLiveSetting(feil, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Assertive);
            felt.TextChanged += async (_, _) =>
            {
                string tall = new(felt.Text.Where(char.IsAsciiDigit).Take(6).ToArray());
                if (tall != felt.Text)
                {
                    felt.Text = tall; // kommer hit igjen med bare tallene
                    felt.SelectionStart = tall.Length;
                    return;
                }
                if (tall.Length > 0) feil.Visibility = Visibility.Collapsed;
                if (tall.Length != 6 || felt.IsReadOnly) return;
                felt.IsReadOnly = true;
                try
                {
                    await send(tall);
                }
                catch (Exception e)
                {
                    if (e is not SupabaseFeil { Status: 400 or 422 }) Logg.Feil("Innlogging med kode", e);
                    feil.Text = Feiltekst.Norsk(e);
                    feil.Visibility = Visibility.Visible;
                }
                felt.Text = "";
                felt.IsReadOnly = false;
                ferdig();
                felt.Focus(FocusState.Programmatic);
            };
        }
    }
}
