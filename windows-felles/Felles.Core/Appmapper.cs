using System;
using System.IO;

namespace Felles.Core;

/// <summary>
/// Mappene en app bruker.
///  – Brukerdata i %APPDATA%\&lt;App&gt; overlever avinstallering og oppdatering.
///  – %LOCALAPPDATA%\&lt;App&gt; er installasjonsmappa til Velopack og slettes ved avinstallering: bare logg og kø.
/// </summary>
public sealed class Appmapper
{
    public Appmapper(string app)
        : this(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), Gyldig(app)),
               Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), Gyldig(app)))
    {
    }

    /// <summary>Egne mapper (tester).</summary>
    public Appmapper(string data, string lokalt)
    {
        Data = data;
        Lokalt = lokalt;
    }

    public string Data { get; }
    public string Lokalt { get; }
    public string Logg => Path.Combine(Lokalt, "logg");
    public string VentendeFeil => Path.Combine(Lokalt, "feil-ventende");

    private static string Gyldig(string app) =>
        !string.IsNullOrWhiteSpace(app) && app.IndexOfAny(Path.GetInvalidFileNameChars()) < 0
            ? app : throw new ArgumentException("Appnavnet kan ikke brukes som mappenavn.", nameof(app));
}
