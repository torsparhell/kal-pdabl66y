using System.Text.Encodings.Web;
using System.Text.Json;

namespace Brev.Core;

/// <summary>
/// Kontolista, lagret som JSON i en mappe appen velger (%APPDATA%\Brev i Windows-appen – ikke %LOCALAPPDATA%, den slettes ved avinstallering).
/// Skriver alltid til en midlertidig fil først og bytter den inn, så fila aldri blir halvskrevet.
/// </summary>
public sealed class AccountStore
{
    public const string FileName = "kontoer.json";

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    private readonly object _lock = new();
    private readonly string _directory;
    private List<Account> _accounts = new();

    public AccountStore(string directory)
    {
        if (string.IsNullOrWhiteSpace(directory))
            throw new ArgumentException("Mappen for kontolista mangler.", nameof(directory));
        _directory = directory;
    }

    public string FilePath => Path.Combine(_directory, FileName);

    /// <summary>
    /// Satt når kontofila ikke kunne leses ved <see cref="Load"/>. Den uleselige fila er da tatt vare på
    /// ved siden av, og lista starter tom. Teksten kan vises til brukeren.
    /// </summary>
    public string? LoadWarning { get; private set; }

    /// <summary>Et øyeblikksbilde av kontoene.</summary>
    public IReadOnlyList<Account> Accounts
    {
        get { lock (_lock) return _accounts.ToArray(); }
    }

    public Account? Find(Guid id)
    {
        lock (_lock) return _accounts.FirstOrDefault(a => a.Id == id);
    }

    /// <summary>Leser kontolista fra disk. Mangler fila, er lista tom.</summary>
    public void Load()
    {
        lock (_lock)
        {
            LoadWarning = null;
            _accounts = new List<Account>();
            var path = FilePath;
            if (!File.Exists(path)) return;
            // En låst fil (virusskanner, OneDrive) er ikke ødelagt: prøv igjen noen ganger, og lagre aldri over
            // den før den er lest (gjennomgang 21.12.2026 – lista kunne gå tapt ved neste lagring)
            for (var forsok = 1; ; forsok++)
            {
                try
                {
                    _accounts = LesFil(path);
                    _lesesperre = false;
                    return;
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException && forsok < 5)
                {
                    Thread.Sleep(200 * forsok);
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    _lesesperre = true;
                    LoadWarning = "Kontolista er låst av et annet program (for eksempel virusskanner eller OneDrive). Kontoene er ikke borte – start Brev på nytt om litt.";
                    return;
                }
                catch (Exception ex) when (ex is JsonException or NotSupportedException)
                {
                    break;
                }
            }
            {
                var kopi = path + ".uleselig-" + DateTime.Now.ToString("yyyyMMdd-HHmmss");
                try { File.Copy(path, kopi, overwrite: true); } catch (Exception) { kopi = ""; }
                LoadWarning = kopi.Length > 0
                    ? $"Kontolista kunne ikke leses, så Brev starter uten kontoer. Den gamle fila er tatt vare på som «{Path.GetFileName(kopi)}». Legg til kontoene på nytt."
                    : "Kontolista kunne ikke leses, så Brev starter uten kontoer. Legg til kontoene på nytt.";
            }
        }
    }

    /// <summary>Legger til kontoen, eller erstatter den som har samme ID. Lagrer med en gang.</summary>
    public void Upsert(Account account)
    {
        ArgumentNullException.ThrowIfNull(account);
        lock (_lock)
        {
            var index = _accounts.FindIndex(a => a.Id == account.Id);
            if (index >= 0) _accounts[index] = account; else _accounts.Add(account);
            SaveLocked();
        }
    }

    /// <summary>Fjerner kontoen. Lagrer med en gang. Hemmelighetene må appen slette selv.</summary>
    public bool Remove(Guid id)
    {
        lock (_lock)
        {
            var removed = _accounts.RemoveAll(a => a.Id == id) > 0;
            if (removed) SaveLocked();
            return removed;
        }
    }

    /// <summary>Bytter ut hele lista (f.eks. etter at brukeren har endret rekkefølgen).</summary>
    public void ReplaceAll(IEnumerable<Account> accounts)
    {
        ArgumentNullException.ThrowIfNull(accounts);
        lock (_lock)
        {
            _accounts = accounts.ToList();
            SaveLocked();
        }
    }

    private static List<Account> LesFil(string path)
    {
        var json = File.ReadAllText(path);
        var read = JsonSerializer.Deserialize<List<Account>>(json, JsonOptions);
        return read == null ? new List<Account>() : read.Where(a => a != null).ToList();
    }

    // Satt når kontofila fantes, men var låst ved Load: da lagres det ikke over den før den er lest
    private bool _lesesperre;

    private void SaveLocked()
    {
        Directory.CreateDirectory(_directory);
        var path = FilePath;
        if (_lesesperre)
        {
            try
            {
                // Les fila nå og legg endringene herfra oppå: det som står i lista her, vinner
                var paaDisk = LesFil(path);
                var her = _accounts.Select(a => a.Id).ToHashSet();
                _accounts = _accounts.Concat(paaDisk.Where(a => !her.Contains(a.Id))).ToList();
                _lesesperre = false;
                LoadWarning = null;
            }
            catch (Exception)
            {
                return; // Fortsatt låst: lagres neste gang, aldri over en fil som ikke er lest
            }
        }
        var temp = path + ".ny-" + Guid.NewGuid().ToString("N");
        try
        {
            var json = JsonSerializer.Serialize(_accounts, JsonOptions);
            using (var stream = new FileStream(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            using (var writer = new StreamWriter(stream, new System.Text.UTF8Encoding(false)))
            {
                writer.Write(json);
                writer.Flush();
                stream.Flush(flushToDisk: true);
            }
            // Bytter inn den nye fila i ett grep (samme mappe, så dette er et rent navnebytte)
            File.Move(temp, path, overwrite: true);
        }
        finally
        {
            try { if (File.Exists(temp)) File.Delete(temp); } catch (Exception) { /* ryddes neste gang */ }
        }
    }
}
