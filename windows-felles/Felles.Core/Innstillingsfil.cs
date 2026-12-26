using System;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading;

namespace Felles.Core;

/// <summary>Skriver filer slik at den gamle blir stående hel hvis strømmen går eller appen stopper midt i.</summary>
public static class Atomisk
{
    public static void Skriv(string fil, string innhold)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(fil))!);
        string ny = fil + "." + Guid.NewGuid().ToString("N") + ".ny";
        try
        {
            using (var ut = new FileStream(ny, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                using (var skriver = new StreamWriter(ut, leaveOpen: true)) skriver.Write(innhold);
                ut.Flush(flushToDisk: true);
            }
            File.Move(ny, fil, overwrite: true);
        }
        catch
        {
            try { File.Delete(ny); } catch { /* ryddes ikke, gjør ingen skade */ }
            throw;
        }
    }
}

/// <summary>
/// Én JSON-fil med innstillinger i %APPDATA%\&lt;App&gt;. Lagres atomisk hver gang noe endres. Er fila låst ved oppstart,
/// brukes standardverdiene uten å skrive over den. Er den uleselig, tas en kopi av den før det begynnes på nytt.
/// </summary>
public sealed class Innstillingsfil<T> where T : class, new()
{
    private static readonly JsonSerializerOptions Json = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() },
    };

    private readonly string _fil;
    private readonly Action<string>? _logg;
    private readonly object _laas = new();

    public Innstillingsfil(string fil, Action<string>? logg = null)
    {
        _fil = fil;
        _logg = logg;
        Verdi = Les();
    }

    /// <summary>Innstillingene. Endre dem og kall <see cref="Lagre"/>.</summary>
    public T Verdi { get; }

    /// <summary>Fila var låst da appen startet. Standardverdiene brukes, og ingenting lagres før neste oppstart.</summary>
    public bool VarLaast { get; private set; }

    /// <summary>Sendes etter hver lagring, på tråden som lagret.</summary>
    public event EventHandler? Endret;

    /// <summary>Lagrer. Gir false når det ikke gikk (feilen står i loggen); endringen gjelder likevel til appen lukkes.</summary>
    public bool Lagre()
    {
        bool lagret = false;
        lock (_laas)
        {
            if (!VarLaast)
            {
                try
                {
                    Atomisk.Skriv(_fil, JsonSerializer.Serialize(Verdi, Json));
                    lagret = true;
                }
                catch (Exception feil)
                {
                    _logg?.Invoke("Lagre innstillingene: " + feil.GetType().Name + ": " + feil.Message);
                }
            }
        }
        Endret?.Invoke(this, EventArgs.Empty);
        return lagret;
    }

    private T Les()
    {
        for (int forsok = 1; ; forsok++)
        {
            try
            {
                if (!File.Exists(_fil)) return new T();
                return JsonSerializer.Deserialize<T>(File.ReadAllText(_fil), Json) ?? new T();
            }
            catch (Exception feil) when (feil is IOException or UnauthorizedAccessException)
            {
                // Låst av et annet program (virusskanner, OneDrive): fila er ikke ødelagt
                if (forsok < 5)
                {
                    Thread.Sleep(100 * forsok);
                    continue;
                }
                VarLaast = true;
                _logg?.Invoke("Innstillingene er låst av et annet program. Standardvalgene brukes, og ingenting skrives over.");
                return new T();
            }
            catch (Exception feil)
            {
                _logg?.Invoke("Lese innstillingene: " + feil.GetType().Name + ": " + feil.Message);
                try { File.Copy(_fil, _fil + ".uleselig-" + DateTime.Now.ToString("yyyyMMdd-HHmmss"), true); }
                catch (Exception kopifeil) { _logg?.Invoke("Ta vare på de uleselige innstillingene: " + kopifeil.Message); }
                return new T();
            }
        }
    }
}
