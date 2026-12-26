using System.Text.Json.Nodes;
using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>
/// Filene motoren bruker. Uten mappe ligger alt i minnet (tester). Skriver atomisk og i rekkefølge, og kaster aldri:
/// får den ikke skrevet, står det i loggen, og neste endring prøver igjen.
/// </summary>
public sealed class Disk
{
    private readonly string? _mappe;
    private readonly Action<string>? _logg;
    private readonly Dictionary<string, string> _minne = new(StringComparer.Ordinal);
    private readonly object _laas = new();
    private Task _kjede = Task.CompletedTask;

    public Disk(string? mappe, Action<string>? logg = null)
    {
        _mappe = mappe;
        _logg = logg;
    }

    public string? Les(string navn)
    {
        if (_mappe == null) return _minne.GetValueOrDefault(navn);
        string fil = Path.Combine(_mappe, navn);
        for (int forsok = 1; ; forsok++)
        {
            try
            {
                return File.Exists(fil) ? File.ReadAllText(fil) : null;
            }
            catch (Exception feil) when (feil is IOException or UnauthorizedAccessException)
            {
                // Låst av virusskanner eller OneDrive et øyeblikk
                if (forsok >= 5)
                {
                    _logg?.Invoke("Lese " + navn + ": " + feil.Message);
                    return null;
                }
                Thread.Sleep(60 * forsok);
            }
        }
    }

    /// <summary>Skriver med en gang, etter det som alt står for tur.</summary>
    public bool Skriv(string navn, string innhold)
    {
        Tom();
        return SkrivNaa(navn, innhold);
    }

    /// <summary>Skriver i bakgrunnen, så skjermen aldri venter på disken.</summary>
    public void SkrivSnart(string navn, string innhold)
    {
        if (_mappe == null) { _minne[navn] = innhold; return; }
        lock (_laas) _kjede = _kjede.ContinueWith(_ => SkrivNaa(navn, innhold), TaskScheduler.Default);
    }

    /// <summary>Venter til alt som står for tur, er skrevet.</summary>
    public void Tom()
    {
        Task k;
        lock (_laas) k = _kjede;
        k.Wait();
    }

    public void Slett(string navn)
    {
        Tom();
        _minne.Remove(navn);
        if (_mappe == null) return;
        try { File.Delete(Path.Combine(_mappe, navn)); }
        catch (Exception feil) when (feil is IOException or UnauthorizedAccessException) { _logg?.Invoke("Slette " + navn + ": " + feil.Message); }
    }

    /// <summary>Tar vare på en fil som ikke kunne leses, før det skrives en ny.</summary>
    public void TaVarePaa(string navn)
    {
        if (_mappe == null || Les(navn) is not string innhold) return;
        SkrivNaa(navn + ".uleselig", innhold);
    }

    private bool SkrivNaa(string navn, string innhold)
    {
        if (_mappe == null) { _minne[navn] = innhold; return true; }
        for (int forsok = 1; ; forsok++)
        {
            try
            {
                Atomisk.Skriv(Path.Combine(_mappe, navn), innhold);
                return true;
            }
            catch (Exception feil) when (feil is IOException or UnauthorizedAccessException)
            {
                if (forsok >= 3)
                {
                    _logg?.Invoke("Skrive " + navn + ": " + feil.Message);
                    return false;
                }
                Thread.Sleep(40 * forsok);
            }
        }
    }
}

/// <summary>Små ting som bare gjelder denne PC-en, som UserDefaults på Apple. Én JSON-fil.</summary>
public sealed class Lokalt
{
    private const string Fil = "lokalt.json";
    private readonly Disk _disk;
    private readonly JsonObject _verdier;

    public Lokalt(Disk disk)
    {
        _disk = disk;
        string? tekst = disk.Les(Fil);
        _verdier = Json.Les(tekst) as JsonObject ?? new JsonObject();
        if (tekst != null && _verdier.Count == 0) disk.TaVarePaa(Fil);
    }

    public string? Str(string k) => Json.Str(_verdier[k]);
    public bool? Bool(string k) => Json.Bool(_verdier[k]);
    public double? Tall(string k) => Json.Tall(_verdier[k]);
    public JsonNode? Node(string k) => _verdier[k];

    public void Sett(string k, JsonNode? v)
    {
        if (Json.Lik(_verdier[k], v)) return;
        if (v == null) _verdier.Remove(k);
        else _verdier[k] = v.Parent == null ? v : v.DeepClone();
        _disk.SkrivSnart(Fil, Json.Tekst(_verdier));
    }
}
