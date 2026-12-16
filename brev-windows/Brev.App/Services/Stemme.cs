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
        /// Tar opp fra standardmikrofonen til du tar en pause (eller <paramref name="ct"/> avbryter).
        /// Gir lyden som 16 kHz mono, 16 bit. Tom når ingenting ble sagt.
        /// </summary>
        public static async Task<byte[]> TaOppAsync(CancellationToken ct, Action? taleHort = null)
        {
            var lyd = new MemoryStream();
            var ferdig = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            DateTime start = DateTime.UtcNow;
            DateTime sistTale = DateTime.MinValue;
            bool harTale = false;
            // Nivået for «stille» måles de første 300 ms (rommet ditt), så tale er tydelig over det.
            // Terskelen er lav (Tor 16.12.2026: hodesettmikrofonen ble ikke hørt med 0,015) – Whisper sorterer bort støy.
            double stoy = 0;
            int stoyMalinger = 0;
            double hoyest = 0;

            // DeviceNumber -1 = Windows' standardmikrofon (WAVE_MAPPER), den du velger under Lyd → Inndata.
            // 0 ville vært den første mikrofonen Windows fant, som kan være en annen enn den du bruker.
            using var mikrofon = new WaveInEvent { DeviceNumber = -1, WaveFormat = new WaveFormat(Frekvens, 16, 1), BufferMilliseconds = 100 };
            mikrofon.DataAvailable += (_, e) =>
            {
                lyd.Write(e.Buffer, 0, e.BytesRecorded);
                double rms = Rms(e.Buffer, e.BytesRecorded);
                hoyest = Math.Max(hoyest, rms);
                DateTime naa = DateTime.UtcNow;
                if (naa - start < TimeSpan.FromMilliseconds(300))
                {
                    stoy = (stoy * stoyMalinger + rms) / (stoyMalinger + 1);
                    stoyMalinger++;
                    return;
                }
                double terskel = Math.Max(0.003, Math.Min(stoy, 0.02) * 2.5);
                if (rms > terskel)
                {
                    if (!harTale)
                    {
                        harTale = true;
                        taleHort?.Invoke();
                    }
                    sistTale = naa;
                }
                if ((harTale && naa - sistTale > Pause) || naa - start > Lengst || (!harTale && naa - start > IngenTale))
                {
                    ferdig.TrySetResult(true);
                }
            };
            mikrofon.RecordingStopped += (_, e) =>
            {
                if (e.Exception != null)
                {
                    ferdig.TrySetException(e.Exception);
                }
                else
                {
                    ferdig.TrySetResult(true);
                }
            };
            using CancellationTokenRegistration reg = ct.Register(() => ferdig.TrySetCanceled());

            mikrofon.StartRecording();
            try
            {
                await ferdig.Task;
            }
            finally
            {
                try
                {
                    mikrofon.StopRecording();
                }
                catch
                {
                    // Allerede stoppet
                }
            }
            SistNiva = hoyest;
            // Hørte vi noe i det hele tatt (litt over helt stille), får Whisper prøve – den er god på svak tale
            return harTale || hoyest > 0.002 ? lyd.ToArray() : Array.Empty<byte>();
        }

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
