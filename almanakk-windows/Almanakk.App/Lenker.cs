using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace Almanakk.Skjerm;

/// <summary>«almanakk://» i Windows, bare for brukeren og bare når appen er installert. Selve lenken leses strengt i motoren.</summary>
internal static partial class Lenker
{
    private const string Plass = @"Software\Classes\almanakk";

    public static void Registrer()
    {
        if (Program.Prove || Environment.ProcessPath is not { } exe) return;
        try
        {
            using var n = Registry.CurrentUser.CreateSubKey(Plass);
            n.SetValue("", "URL:Almanakk");
            n.SetValue("URL Protocol", "");
            using (var i = n.CreateSubKey("DefaultIcon")) i.SetValue("", $"\"{exe}\",0");
            using (var k = n.CreateSubKey(@"shell\open\command")) k.SetValue("", $"\"{exe}\" \"%1\"");
        }
        catch (Exception f) { Logg.Feil("Registrere almanakk://", f); }
    }

    /// <summary>Når appen avinstalleres. Peker lenken til en annen utgave, får den stå.</summary>
    public static void Fjern()
    {
        try
        {
            using (var k = Registry.CurrentUser.OpenSubKey(Plass + @"\shell\open\command"))
                if (k?.GetValue("") is string s && Environment.ProcessPath is { } exe && s.Contains(exe, StringComparison.OrdinalIgnoreCase)) Registry.CurrentUser.DeleteSubKeyTree(Plass, false);
            Varsling.Fjern();
        }
        catch (Exception f) { Logg.Feil("Fjerne almanakk://", f); }
    }

    [GeneratedRegex("\"([^\"]*)\"|(\\S+)")] private static partial Regex Deler();
    /// <summary>Kommandolinja fra en ny oppstart, delt slik Windows gjør det.</summary>
    public static string[] Del(string linje) => Deler().Matches(linje).Select(m => m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value).ToArray();
}
