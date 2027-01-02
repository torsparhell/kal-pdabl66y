using System;
using System.IO;

namespace Felles.Core;

/// <summary>
/// Vern mot omstartsløkke: samme versjon legges bare inn av seg selv ved oppstart én gang. Gikk det ikke, åpnes appen som
/// vanlig med den blå knappen. Brukes av alle Windows-appene (Brev kompilerer inn denne fila).
/// </summary>
public static class Startforsok
{
    /// <summary>Sann første gang for versjonen. Kan merket ikke skrives, prøves det ikke.</summary>
    public static bool Ta(string merkefil, string versjon)
    {
        if (versjon.Length == 0)
        {
            return false;
        }
        try
        {
            if (File.Exists(merkefil) && File.ReadAllText(merkefil).Trim() == versjon)
            {
                return false;
            }
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(merkefil))!);
            File.WriteAllText(merkefil, versjon);
            return true;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            return false;
        }
    }
}
