using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>
/// Talemodellen NB-Whisper medium (Nasjonalbiblioteket, ca. 0,5 GB). Den deles: har Brev den alt i
/// %LOCALAPPDATA%\Brev\modeller, brukes den derfra. Ellers lastes den ned én gang til %LOCALAPPDATA%\Sparhell\modeller,
/// som ingen av appene sletter når de avinstalleres. Fila sjekkes mot SHA-256 før den brukes.
/// </summary>
public sealed class Talemodell
{
    // Låst til én utgave hos kilden. Summen er den samme som i Brev.
    public const string Kilde = "https://huggingface.co/NbAiLab/nb-whisper-medium/resolve/0ed074d5985bd56ca4140159a9dbffbc3fb5117e/ggml-model-q5_0.bin";
    public const string Sjekksum = "18733de634af639a43b0f8c5f5a2ea0920de4c5b32a5570ec130981581c0e5e7";
    public const string Filnavn = "nb-whisper-medium-q5_0.bin";

    private readonly string _brev;
    private readonly string _felles;
    private readonly HttpMessageHandler? _handler;
    private readonly string _sum;
    private readonly long _minst;
    private readonly TimeSpan _stopp;
    private readonly SemaphoreSlim _laas = new(1, 1);
    private readonly HashSet<string> _avvist = new(StringComparer.OrdinalIgnoreCase);
    private string? _godkjent;

    public Talemodell() : this(Lokal("Brev"), Lokal("Sparhell"))
    {
    }

    /// <summary>Egne mapper, sum og nett (tester).</summary>
    public Talemodell(string brevMappe, string fellesMappe, HttpMessageHandler? handler = null, string? sjekksum = null,
        long minsteStorrelse = 100_000_000, TimeSpan? stoppEtter = null)
    {
        _brev = Path.Combine(brevMappe, Filnavn);
        _felles = Path.Combine(fellesMappe, Filnavn);
        _handler = handler;
        _sum = sjekksum ?? Sjekksum;
        _minst = minsteStorrelse;
        _stopp = stoppEtter ?? TimeSpan.FromSeconds(60);
    }

    private static string Lokal(string app) =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), app, "modeller");

    /// <summary>Modellen ligger på PC-en (Brevs eller den felles), så ingenting trenger å lastes ned.</summary>
    public bool Finnes => Kandidater().Any();

    private IEnumerable<string> Kandidater() => new[] { _brev, _felles }.Where(f =>
    {
        lock (_avvist)
        {
            if (_avvist.Contains(f)) return false;
        }
        var info = new FileInfo(f);
        return info.Exists && info.Length >= _minst;
    });

    /// <summary>Stien til en modell som er sjekket. Første gang tar sjekken et sekund eller to.</summary>
    public async Task<string> KlarAsync(CancellationToken avbryt = default)
    {
        await _laas.WaitAsync(avbryt).ConfigureAwait(false);
        try
        {
            if (_godkjent != null && File.Exists(_godkjent)) return _godkjent;
            foreach (string fil in Kandidater().ToList())
            {
                if (await StemmerAsync(fil, avbryt).ConfigureAwait(false)) return _godkjent = fil;
                Avvis(fil);
            }
            throw new NorskFeil("Talemodellen var ikke den ventede. Trykk på mikrofonen igjen, så lastes den ned på nytt.");
        }
        finally
        {
            _laas.Release();
        }
    }

    /// <summary>Laster ned modellen til den felles mappa. <paramref name="framdrift"/> får prosent (0–100) på en bakgrunnstråd.</summary>
    public async Task LastNedAsync(Action<int>? framdrift = null, CancellationToken avbryt = default)
    {
        await _laas.WaitAsync(avbryt).ConfigureAwait(false);
        try
        {
            if (Finnes) return;
            string mappe = Path.GetDirectoryName(_felles)!;
            Directory.CreateDirectory(mappe);
            // Rester etter nedlastinger som ble brutt av at appen stoppet
            foreach (string rest in Directory.GetFiles(mappe, Filnavn + ".*.laster").Where(f => File.GetLastWriteTimeUtc(f) < DateTime.UtcNow.AddHours(-6)))
            {
                try { File.Delete(rest); } catch { /* i bruk */ }
            }

            // Eget navn per forsøk: Gjøremål og Budsjett kan laste ned samtidig uten å skrive i samme fil
            string midlertidig = _felles + "." + Guid.NewGuid().ToString("N") + ".laster";
            try
            {
                await HentAsync(midlertidig, framdrift, avbryt).ConfigureAwait(false);
                if (!await StemmerAsync(midlertidig, avbryt).ConfigureAwait(false))
                    throw new NorskFeil("Talemodellen som ble lastet ned, var ikke den ventede og er slettet. Trykk på mikrofonen igjen, så lastes den ned på nytt.");
                File.Move(midlertidig, _felles, overwrite: true);
                lock (_avvist) _avvist.Remove(_felles);
                _godkjent = _felles;
            }
            finally
            {
                try { File.Delete(midlertidig); } catch { /* ryddes neste gang */ }
            }
        }
        finally
        {
            _laas.Release();
        }
    }

    private async Task HentAsync(string fil, Action<int>? framdrift, CancellationToken avbryt)
    {
        using var klient = _handler == null ? new HttpClient() : new HttpClient(_handler, disposeHandler: false);
        klient.Timeout = Timeout.InfiniteTimeSpan;
        // Fristen gjelder hver bit, ikke hele fila: et tregt nett får ta den tida det trenger, men stopper det helt, gis det opp
        using var stopp = CancellationTokenSource.CreateLinkedTokenSource(avbryt);
        stopp.CancelAfter(_stopp);
        try
        {
            using HttpResponseMessage svar = await klient.GetAsync(Kilde, HttpCompletionOption.ResponseHeadersRead, stopp.Token).ConfigureAwait(false);
            svar.EnsureSuccessStatusCode();
            long? total = svar.Content.Headers.ContentLength;
            await using Stream inn = await svar.Content.ReadAsStreamAsync(stopp.Token).ConfigureAwait(false);
            await using var ut = new FileStream(fil, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1 << 16, useAsync: true);
            var buffer = new byte[1 << 16];
            long lest = 0;
            int sist = -1, n;
            while ((n = await inn.ReadAsync(buffer, stopp.Token).ConfigureAwait(false)) > 0)
            {
                stopp.CancelAfter(_stopp);
                await ut.WriteAsync(buffer.AsMemory(0, n), stopp.Token).ConfigureAwait(false);
                lest += n;
                int prosent = total > 0 ? (int)(lest * 100 / total.Value) : 0;
                if (total > 0 && prosent != sist) framdrift?.Invoke(sist = prosent);
            }
        }
        catch (OperationCanceledException feil) when (!avbryt.IsCancellationRequested)
        {
            throw new NorskFeil("Nedlastingen av talemodellen stoppet opp. Sjekk nettforbindelsen og prøv igjen.", new TimeoutException("Ingen data på " + _stopp.TotalSeconds + " sekunder", feil));
        }
    }

    private async Task<bool> StemmerAsync(string fil, CancellationToken avbryt)
    {
        await using var inn = new FileStream(fil, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 20, useAsync: true);
        byte[] sum = await SHA256.HashDataAsync(inn, avbryt).ConfigureAwait(false);
        return string.Equals(Convert.ToHexString(sum), _sum, StringComparison.OrdinalIgnoreCase);
    }

    /// <summary>Den felles fila slettes når den er ødelagt. Brevs fil røres aldri – den blir bare ikke brukt.</summary>
    private void Avvis(string fil)
    {
        lock (_avvist) _avvist.Add(fil);
        if (!string.Equals(fil, _felles, StringComparison.OrdinalIgnoreCase)) return;
        try { File.Delete(fil); } catch { /* lastes ned over */ }
    }
}
