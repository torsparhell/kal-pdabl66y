using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace Budsjett.Win
{
    /// <summary>
    /// Adressen banken sender Tor tilbake med etter BankID: <c>budsjett://koblet</c>. Registreres bare for brukeren (HKCU), og
    /// bare av den installerte appen. Enhver nettside kan åpne en slik adresse, så den må være nøyaktig lik, og ingenting i
    /// den brukes: appen henter bare tallene på nytt.
    /// </summary>
    internal static class Protokoll
    {
        private const string Nokkel = @"Software\Classes\budsjett";

        /// <summary>Kalles ved hver start av den installerte appen. Skriver bare når noe er endret.</summary>
        public static void Registrer()
        {
            try
            {
                if (Vert.Prove || !UpdateService.Felles.ErInstallert || Environment.ProcessPath is not string exe)
                {
                    return;
                }
                string kommando = "\"" + exe + "\" \"%1\"";
                using (RegistryKey? finnes = Registry.CurrentUser.OpenSubKey(Nokkel + @"\shell\open\command"))
                {
                    if (finnes?.GetValue(null) as string == kommando)
                    {
                        return;
                    }
                }
                using RegistryKey rot = Registry.CurrentUser.CreateSubKey(Nokkel);
                rot.SetValue(null, "URL:Budsjett");
                rot.SetValue("URL Protocol", "");
                using RegistryKey ikon = rot.CreateSubKey("DefaultIcon");
                ikon.SetValue(null, "\"" + exe + "\",0");
                using RegistryKey apne = rot.CreateSubKey(@"shell\open\command");
                apne.SetValue(null, kommando);
            }
            catch (Exception feil)
            {
                // Uten den virker koblingen fortsatt: tallene hentes når vinduet får fokus
                Logg.Feil("Registrere budsjett://", feil);
            }
        }

        /// <summary>Appen avinstalleres.</summary>
        public static void Fjern()
        {
            try
            {
                Registry.CurrentUser.DeleteSubKeyTree(Nokkel, throwOnMissingSubKey: false);
            }
            catch
            {
                // Nøkkelen peker på en fil som er borte, og gjør ingenting
            }
        }

        /// <summary>
        /// Er dette starten nettleseren gjør etter BankID? Bare <c>budsjett://koblet</c> (med eller uten skråstrek), alene, etter
        /// programmet selv. Med spørrestreng, anker eller flere argumenter er det ikke banken.
        /// </summary>
        public static bool ErRetur(string kommandolinje)
        {
            string s = kommandolinje.Trim();
            if (s.Length > 600)
            {
                return false;
            }
            // Windows gir enten hele kommandolinja eller bare argumentene
            s = Regex.Replace(s, "^(\"[^\"]*\\.exe\"|[^\"\\s]*\\.exe)\\s+", "", RegexOptions.IgnoreCase).Trim();
            if (s.Length > 1 && s[0] == '"' && s[^1] == '"')
            {
                s = s[1..^1];
            }
            return s is "budsjett://koblet" or "budsjett://koblet/" && KobleBank.ErRetur(s);
        }
    }
}
