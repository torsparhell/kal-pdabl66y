using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using NAudio.Wave;
using Whisper.net;

namespace Brev.Win.Services
{
    /// <summary>
    /// Stemmeknappen (Tor 16.12.2026): tar opp fra mikrofonen til du tar en pause, og gjør talen om til tekst
    /// på PC-en med NB-Whisper (Nasjonalbibliotekets norske Whisper, medium, ca. 0,5 GB, lastes ned én gang).
    /// Gratis og privat: lyden forlater aldri PC-en. Grafikkortet brukes når det går (Vulkan), ellers prosessoren.
    /// </summary>
    public static class Stemme
    {
        private const string ModellAdresse = "https://huggingface.co/NbAiLab/nb-whisper-medium/resolve/main/ggml-model-q5_0.bin";
        private const int Frekvens = 16000;
        /// <summary>Så lenge stille etter at du har sagt noe, før opptaket stopper.</summary>
        private static readonly TimeSpan Pause = TimeSpan.FromSeconds(1.6);
        private static readonly TimeSpan Lengst = TimeSpan.FromSeconds(90);
        /// <summary>Venter du lenger enn dette uten å si noe, stopper opptaket.</summary>
        private static readonly TimeSpan IngenTale = TimeSpan.FromSeconds(8);

        private static readonly SemaphoreSlim ModellLaas = new SemaphoreSlim(1, 1);
        private static WhisperFactory? _fabrikk;

        public static string ModellFil { get; } = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "modeller", "nb-whisper-medium-q5_0.bin");

        public static bool ModellFinnes => File.Exists(ModellFil) && new FileInfo(ModellFil).Length > 100_000_000;

        /// <summary>Laster ned modellen (én gang). <paramref name="framdrift"/> får prosent (0–100).</summary>
        public static async Task LastNedModellAsync(Action<int> framdrift, CancellationToken ct)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(ModellFil)!);
            string midlertidig = ModellFil + ".laster";
            using var klient = new HttpClient { Timeout = TimeSpan.FromMinutes(30) };
            using HttpResponseMessage svar = await klient.GetAsync(ModellAdresse, HttpCompletionOption.ResponseHeadersRead, ct);
            svar.EnsureSuccessStatusCode();
            long? total = svar.Content.Headers.ContentLength;
            await using (Stream inn = await svar.Content.ReadAsStreamAsync(ct))
            await using (var ut = new FileStream(midlertidig, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 16, useAsync: true))
            {
                var buffer = new byte[1 << 16];
                long lest = 0;
                int sist = -1;
                int n;
                while ((n = await inn.ReadAsync(buffer, ct)) > 0)
                {
                    await ut.WriteAsync(buffer.AsMemory(0, n), ct);
                    lest += n;
                    if (total is long t && t > 0)
                    {
                        int prosent = (int)(lest * 100 / t);
                        if (prosent != sist)
                        {
                            sist = prosent;
                            framdrift(prosent);
                        }
                    }
                }
            }
            File.Move(midlertidig, ModellFil, overwrite: true);
        }

        /// <summary>
        /// Tar opp til du tar en pause (eller <paramref name="ct"/> avbryter). Lytter på ALLE mikrofonene samtidig
        /// og bruker den første som hører tale (Tor 16.12.2026: Windows' standardmikrofon var en død USB-overgang,
        /// mens hodesettet virket – Brev skal ikke være avhengig av hva som er valgt under Lyd i Windows).
        /// Gir lyden som 16 kHz mono, 16 bit. Tom når ingenting ble sagt.
        /// </summary>
        public static async Task<byte[]> TaOppAsync(CancellationToken ct, Action? taleHort = null)
        {
            var ferdig = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            DateTime start = DateTime.UtcNow;
            DateTime sistTale = DateTime.MinValue;
            object laas = new object();
            Lytter? valgt = null;
            var lyttere = new List<Lytter>();

            int antall = WaveInEvent.DeviceCount;
            for (int i = 0; i < antall; i++)
            {
                string navn;
                try
                {
                    navn = WaveInEvent.GetCapabilities(i).ProductName;
                }
                catch
                {
                    navn = "mikrofon " + (i + 1);
                }
                var l = new Lytter(i, navn);
                try
                {
                    l.Mikrofon = new WaveInEvent { DeviceNumber = i, WaveFormat = new WaveFormat(Frekvens, 16, 1), BufferMilliseconds = 100 };
                }
                catch
                {
                    continue;
                }
                lyttere.Add(l);
            }
            if (lyttere.Count == 0)
            {
                // Ingen mikrofoner å telle opp: prøv Windows' standard
                lyttere.Add(new Lytter(-1, Standardmikrofon())
                {
                    Mikrofon = new WaveInEvent { DeviceNumber = -1, WaveFormat = new WaveFormat(Frekvens, 16, 1), BufferMilliseconds = 100 },
                });
            }

            foreach (Lytter l in lyttere)
            {
                Lytter denne = l;
                denne.Mikrofon!.DataAvailable += (_, e) =>
                {
                    lock (laas)
                    {
                        if (valgt != null && valgt != denne)
                        {
                            return;
                        }
                        denne.Lyd.Write(e.Buffer, 0, e.BytesRecorded);
                        double rms = Rms(e.Buffer, e.BytesRecorded);
                        denne.Hoyest = Math.Max(denne.Hoyest, rms);
                        DateTime naa = DateTime.UtcNow;
                        // Nivået for «stille» måles de første 300 ms for hver mikrofon, så tale er tydelig over det.
                        if (naa - start < TimeSpan.FromMilliseconds(300))
                        {
                            denne.Stoy = (denne.Stoy * denne.StoyMalinger + rms) / (denne.StoyMalinger + 1);
                            denne.StoyMalinger++;
                            return;
                        }
                        double terskel = Math.Max(0.003, Math.Min(denne.Stoy, 0.02) * 2.5);
                        if (rms > terskel)
                        {
                            if (valgt == null)
                            {
                                // Første mikrofon som hører tale, vinner – de andre stoppes
                                valgt = denne;
                                foreach (Lytter annen in lyttere)
                                {
                                    if (annen != denne)
                                    {
                                        annen.Lyd.SetLength(0);
                                        try { annen.Mikrofon?.StopRecording(); } catch { }
                                    }
                                }
                                taleHort?.Invoke();
                            }
                            sistTale = naa;
                        }
                        bool harTale = valgt != null;
                        if ((harTale && naa - sistTale > Pause) || naa - start > Lengst || (!harTale && naa - start > IngenTale))
                        {
                            ferdig.TrySetResult(true);
                        }
                    }
                };
                denne.Mikrofon.RecordingStopped += (_, e) =>
                {
                    lock (laas)
                    {
                        denne.Stoppet = true;
                        if (e.Exception != null)
                        {
                            denne.Feil = e.Exception;
                        }
                        // Stoppet den valgte, eller alle (ingen virker), er vi ferdige
                        if (valgt == denne || lyttere.TrueForAll(x => x.Stoppet))
                        {
                            if (valgt == null && lyttere.TrueForAll(x => x.Feil != null))
                            {
                                ferdig.TrySetException(denne.Feil!);
                            }
                            else
                            {
                                ferdig.TrySetResult(true);
                            }
                        }
                    }
                };
            }
            using CancellationTokenRegistration reg = ct.Register(() => ferdig.TrySetCanceled());

            int startet = 0;
            Exception? startFeil = null;
            foreach (Lytter l in lyttere)
            {
                try
                {
                    l.Mikrofon!.StartRecording();
                    startet++;
                }
                catch (Exception feil)
                {
                    // En mikrofon som ikke kan åpnes (opptatt, frakoblet) hoppes over
                    l.Stoppet = true;
                    l.Feil = feil;
                    startFeil = feil;
                }
            }
            if (startet == 0)
            {
                foreach (Lytter l in lyttere)
                {
                    l.Mikrofon?.Dispose();
                }
                throw startFeil ?? new InvalidOperationException("Fant ingen mikrofon");
            }

            try
            {
                await ferdig.Task;
            }
            finally
            {
                foreach (Lytter l in lyttere)
                {
                    try { l.Mikrofon?.StopRecording(); } catch { }
                    l.Mikrofon?.Dispose();
                }
            }

            lock (laas)
            {
                Lytter? best = valgt;
                if (best == null)
                {
                    // Ingen krysset terskelen: ta den som hadde mest lyd, og la Whisper prøve hvis det var noe
                    foreach (Lytter l in lyttere)
                    {
                        if (best == null || l.Hoyest > best.Hoyest)
                        {
                            best = l;
                        }
                    }
                }
                SistNiva = best?.Hoyest ?? 0;
                SistMikrofon = best?.Navn ?? "";
                AlleMikrofoner = string.Join(", ", lyttere.ConvertAll(l => l.Navn + " " + l.Hoyest.ToString("0.0000")));
                return best != null && (valgt != null || best.Hoyest > 0.002) ? best.Lyd.ToArray() : Array.Empty<byte>();
            }
        }

        private sealed class Lytter
        {
            public Lytter(int nummer, string navn)
            {
                Nummer = nummer;
                Navn = navn;
            }

            public int Nummer { get; }
            public string Navn { get; }
            public WaveInEvent? Mikrofon { get; set; }
            public MemoryStream Lyd { get; } = new MemoryStream();
            public double Stoy { get; set; }
            public int StoyMalinger { get; set; }
            public double Hoyest { get; set; }
            public bool Stoppet { get; set; }
            public Exception? Feil { get; set; }
        }

        /// <summary>Mikrofonen som ble brukt i siste opptak.</summary>
        public static string SistMikrofon { get; private set; } = "";

        /// <summary>Alle mikrofonene i siste opptak med høyeste nivå, til feilsøking i app_feil.</summary>
        public static string AlleMikrofoner { get; private set; } = "";

        /// <summary>Høyeste lydnivå i siste opptak (0–1), til feilsøking: 0 betyr at mikrofonen ikke ga lyd.</summary>
        public static double SistNiva { get; private set; }

        /// <summary>Navnet på mikrofonen Windows bruker som standard (til feilmeldinger).</summary>
        public static string Standardmikrofon()
        {
            try
            {
                using var e = new NAudio.CoreAudioApi.MMDeviceEnumerator();
                return e.GetDefaultAudioEndpoint(NAudio.CoreAudioApi.DataFlow.Capture, NAudio.CoreAudioApi.Role.Communications).FriendlyName
                    + " / " + e.GetDefaultAudioEndpoint(NAudio.CoreAudioApi.DataFlow.Capture, NAudio.CoreAudioApi.Role.Console).FriendlyName;
            }
            catch (Exception feil)
            {
                return "ukjent (" + feil.GetType().Name + ")";
            }
        }

        private static double Rms(byte[] buffer, int lengde)
        {
            int antall = lengde / 2;
            if (antall == 0)
            {
                return 0;
            }
            double sum = 0;
            for (int i = 0; i < antall; i++)
            {
                double s = BitConverter.ToInt16(buffer, i * 2) / 32768.0;
                sum += s * s;
            }
            return Math.Sqrt(sum / antall);
        }

        /// <summary>Gjør lyden (16 kHz mono, 16 bit) om til norsk tekst med NB-Whisper.</summary>
        public static async Task<string> GjenkjennAsync(byte[] pcm, CancellationToken ct)
        {
            WhisperFactory fabrikk = await FabrikkAsync();
            await using WhisperProcessor prosessor = fabrikk.CreateBuilder()
                .WithLanguage("no")
                .WithThreads(Math.Max(2, Environment.ProcessorCount / 2))
                .Build();
            using var wav = new MemoryStream();
            SkrivWav(wav, pcm);
            wav.Position = 0;
            var tekst = new StringBuilder();
            await foreach (SegmentData del in prosessor.ProcessAsync(wav, ct))
            {
                tekst.Append(del.Text);
            }
            return tekst.ToString().Trim();
        }

        private static async Task<WhisperFactory> FabrikkAsync()
        {
            if (_fabrikk != null)
            {
                return _fabrikk;
            }
            await ModellLaas.WaitAsync();
            try
            {
                // Lastes én gang og blir liggende i minnet (det tar et par sekunder første gang)
                _fabrikk ??= await Task.Run(() => WhisperFactory.FromPath(ModellFil));
                return _fabrikk;
            }
            finally
            {
                ModellLaas.Release();
            }
        }

        private static void SkrivWav(Stream ut, byte[] pcm)
        {
            using var w = new BinaryWriter(ut, Encoding.ASCII, leaveOpen: true);
            w.Write(Encoding.ASCII.GetBytes("RIFF"));
            w.Write(36 + pcm.Length);
            w.Write(Encoding.ASCII.GetBytes("WAVE"));
            w.Write(Encoding.ASCII.GetBytes("fmt "));
            w.Write(16);
            w.Write((short)1);
            w.Write((short)1);
            w.Write(Frekvens);
            w.Write(Frekvens * 2);
            w.Write((short)2);
            w.Write((short)16);
            w.Write(Encoding.ASCII.GetBytes("data"));
            w.Write(pcm.Length);
            w.Write(pcm);
        }
    }
}
