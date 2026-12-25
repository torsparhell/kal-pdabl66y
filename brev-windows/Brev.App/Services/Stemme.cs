using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using Whisper.net;

namespace Brev.Win.Services
{
    /// <summary>Modellfila stemte ikke med sjekksummen. Meldingen er ment for Tor.</summary>
    public sealed class FeilTalemodell : Exception
    {
        public FeilTalemodell(string melding) : base(melding) { }
    }

    /// <summary>
    /// Stemmeknappen (Tor 16.12.2026): tar opp fra mikrofonen til du tar en pause, og gjør talen om til tekst
    /// på PC-en med NB-Whisper (Nasjonalbibliotekets norske Whisper, medium, ca. 0,5 GB, lastes ned én gang).
    /// Gratis og privat: lyden forlater aldri PC-en. Grafikkortet brukes når det går (Vulkan), ellers prosessoren.
    /// </summary>
    public static class Stemme
    {
        // Låst til én utgave hos kilden, og fila sjekkes mot SHA-256 før den brukes (25.12.2026)
        private const string ModellAdresse = "https://huggingface.co/NbAiLab/nb-whisper-medium/resolve/0ed074d5985bd56ca4140159a9dbffbc3fb5117e/ggml-model-q5_0.bin";
        private const string ModellSum = "18733de634af639a43b0f8c5f5a2ea0920de4c5b32a5570ec130981581c0e5e7";
        private const int Frekvens = 16000;
        /// <summary>Så lenge stille etter at du har sagt noe, før opptaket stopper.</summary>
        private static TimeSpan Pause => TimeSpan.FromSeconds(Innstillinger.Felles.StemmePause > 0 ? Innstillinger.Felles.StemmePause : 1.6);
        private static readonly TimeSpan Lengst = TimeSpan.FromSeconds(90);
        /// <summary>Venter du lenger enn dette uten å si noe, stopper opptaket.</summary>
        private static readonly TimeSpan IngenTale = TimeSpan.FromSeconds(8);

        private static readonly SemaphoreSlim ModellLaas = new SemaphoreSlim(1, 1);
        private static WhisperFactory? _fabrikk;
        private static bool _modellSjekket;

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
            await SjekkModellAsync(midlertidig, ct);
            File.Move(midlertidig, ModellFil, overwrite: true);
        }

        /// <summary>Kaster og sletter fila når den ikke er nøyaktig den modellen Brev venter.</summary>
        private static async Task SjekkModellAsync(string fil, CancellationToken ct)
        {
            string sum = await Task.Run(async () =>
            {
                await using var inn = new FileStream(fil, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20, useAsync: true);
                return Convert.ToHexString(await SHA256.HashDataAsync(inn, ct));
            }, ct);
            if (!string.Equals(sum, ModellSum, StringComparison.OrdinalIgnoreCase))
            {
                File.Delete(fil);
                throw new FeilTalemodell("Talemodellen var ikke den ventede og er slettet. Trykk på mikrofonen igjen, så lastes den ned på nytt.");
            }
        }

        /// <summary>
        /// Tar opp til du tar en pause (eller <paramref name="ct"/> avbryter). Gir lyden som 16 kHz mono, 16 bit.
        /// Tom når ingenting ble sagt.
        ///
        /// Bruker Windows' standardmikrofon – den samme som Claude og andre apper bruker (Tor 16.12.2026).
        /// Opptaket går via WASAPI i mikrofonens egen lydformat (slik Chrome gjør), og Brev gjør selv om til 16 kHz.
        /// Den gamle måten (WinMM med 16 kHz bestilt) ga bare stillhet fra USB-mikrofonen, selv om Claude hørte den.
        /// Brev lytter også på de andre mikrofonene: gir standarden ingen lyd mens en annen hører tale, brukes den andre.
        /// </summary>
        public static async Task<byte[]> TaOppAsync(CancellationToken ct, Action? taleHort = null, TimeSpan? pause = null)
        {
            var ferdig = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            DateTime start = DateTime.UtcNow;
            OpptakStart = start;
            DateTime sistTale = DateTime.MinValue;
            object laas = new object();
            Lytter? valgt = null;
            var lyttere = new List<Lytter>();

            using var oppteller = new MMDeviceEnumerator();
            string standardId = "";
            try
            {
                standardId = oppteller.GetDefaultAudioEndpoint(DataFlow.Capture, Role.Console).ID;
            }
            catch
            {
                // Ingen standardmikrofon valgt i Windows
            }
            // Har du valgt en mikrofon i Innstillinger → Stemme, brukes bare den (finnes den ikke lenger: standarden)
            string? valgtId = Innstillinger.Felles.StemmeMikrofon;
            bool barValgt = false;
            if (!string.IsNullOrEmpty(valgtId))
            {
                foreach (MMDevice enhet in oppteller.EnumerateAudioEndPoints(DataFlow.Capture, DeviceState.Active))
                {
                    if (enhet.ID == valgtId)
                    {
                        standardId = valgtId;
                        barValgt = true;
                    }
                }
            }
            foreach (MMDevice enhet in oppteller.EnumerateAudioEndPoints(DataFlow.Capture, DeviceState.Active))
            {
                if (barValgt && enhet.ID != standardId)
                {
                    continue;
                }
                try
                {
                    var l = new Lytter(enhet.FriendlyName, enhet.ID == standardId) { Mikrofon = new WasapiCapture(enhet) };
                    l.Omformer = new Til16k(l.Mikrofon.WaveFormat);
                    if (l.ErStandard)
                    {
                        lyttere.Insert(0, l);
                    }
                    else
                    {
                        lyttere.Add(l);
                    }
                }
                catch
                {
                    // Mikrofonen kan ikke åpnes (opptatt, frakoblet) – hoppes over
                }
            }
            if (lyttere.Count == 0)
            {
                throw new InvalidOperationException("Fant ingen mikrofon i Windows");
            }

            void Velg(Lytter denne)
            {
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
                        byte[] pcm = denne.Omformer!.Gjor(e.Buffer, e.BytesRecorded);
                        denne.Lyd.Write(pcm, 0, pcm.Length);
                        double rms = Rms(pcm, pcm.Length);
                        denne.Hoyest = Math.Max(denne.Hoyest, rms);
                        DateTime naa = DateTime.UtcNow;
                        // Nivået for «stille» måles de første 300 ms for hver mikrofon, så tale er tydelig over det.
                        if (naa - start < TimeSpan.FromMilliseconds(300))
                        {
                            denne.Stoy = (denne.Stoy * denne.StoyMalinger + rms) / (denne.StoyMalinger + 1);
                            denne.StoyMalinger++;
                            return;
                        }
                        // Lav bunn (Tor 16.12.2026: USB-mikrofonen ga bare 0,0012 på tale – Chrome forsterker selv, det gjør ikke Windows)
                        double terskel = Terskel(denne.Stoy);
                        if (rms > terskel)
                        {
                            denne.ForsteTale ??= naa;
                            if (valgt == null && denne.ErStandard)
                            {
                                Velg(denne);
                            }
                            if (valgt == denne)
                            {
                                sistTale = naa;
                            }
                        }
                        // En annen mikrofon får overta bare når standarden har vært stille et sekund mens den hørte tale
                        if (valgt == null && !denne.ErStandard && denne.ForsteTale is DateTime t && naa - t > TimeSpan.FromSeconds(1))
                        {
                            Velg(denne);
                            sistTale = naa;
                        }
                        bool harTale = valgt != null;
                        if ((harTale && naa - sistTale > (pause ?? Pause)) || naa - start > Lengst || (!harTale && naa - start > IngenTale))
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

            // Tida regnes fra mikrofonene åpnes, ikke fra før de ble funnet – ellers kan de 300 ms til støymålingen
            // være brukt opp før den første lyden kommer
            lock (laas)
            {
                start = DateTime.UtcNow;
                OpptakStart = start;
            }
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
                    // Ingen krysset terskelen: standarden hvis den ga noe, ellers den med mest lyd
                    foreach (Lytter l in lyttere)
                    {
                        if (best == null || l.Hoyest > best.Hoyest + (best.ErStandard ? 0.002 : 0))
                        {
                            best = l;
                        }
                    }
                }
                SistNiva = best?.Hoyest ?? 0;
                SistMikrofon = best?.Navn ?? "";
                AlleMikrofoner = string.Join(", ", lyttere.ConvertAll(l =>
                    (l.ErStandard ? "[standard] " : "") + l.Navn + " " + l.Hoyest.ToString("0.0000")
                    + (l.Feil != null ? " (" + l.Feil.GetType().Name + ")" : "")));
                return best != null && (valgt != null || best.Hoyest > 0.0006) ? (Innstillinger.Felles.StemmeForsterk ? Forsterk(best.Lyd.ToArray()) : best.Lyd.ToArray()) : Array.Empty<byte>();
            }
        }

        private sealed class Lytter
        {
            public Lytter(string navn, bool erStandard)
            {
                Navn = navn;
                ErStandard = erStandard;
            }

            public string Navn { get; }
            public bool ErStandard { get; }
            public WasapiCapture? Mikrofon { get; set; }
            public Til16k? Omformer { get; set; }
            public MemoryStream Lyd { get; } = new MemoryStream();
            public double Stoy { get; set; }
            public int StoyMalinger { get; set; }
            public double Hoyest { get; set; }
            public DateTime? ForsteTale { get; set; }
            public bool Stoppet { get; set; }
            public Exception? Feil { get; set; }
        }

        /// <summary>Gjør mikrofonens eget format (ofte 48 kHz, 2 kanaler, flyttall) om til 16 kHz mono, 16 bit.</summary>
        private sealed class Til16k
        {
            private readonly WaveFormat _inn;
            private readonly int _kanaler;
            private readonly int _bytesPerProve;
            private readonly bool _flyt;
            private readonly double _steg;
            private double _pos;
            private float _forrige;

            public Til16k(WaveFormat inn)
            {
                _inn = inn;
                _kanaler = Math.Max(1, inn.Channels);
                _bytesPerProve = Math.Max(1, inn.BitsPerSample / 8);
                _flyt = inn.Encoding == WaveFormatEncoding.IeeeFloat
                    || (inn is WaveFormatExtensible ext && ext.SubFormat == new Guid("00000003-0000-0010-8000-00aa00389b71"));
                _steg = (double)inn.SampleRate / Frekvens;
            }

            private float Les(byte[] b, int i)
            {
                if (_flyt && _bytesPerProve == 4)
                {
                    return BitConverter.ToSingle(b, i);
                }
                return _bytesPerProve switch
                {
                    2 => BitConverter.ToInt16(b, i) / 32768f,
                    3 => ((b[i] << 8) | (b[i + 1] << 16) | (b[i + 2] << 24)) / 2147483648f,
                    4 => BitConverter.ToInt32(b, i) / 2147483648f,
                    _ => (b[i] - 128) / 128f,
                };
            }

            public byte[] Gjor(byte[] buffer, int lengde)
            {
                int ramme = _bytesPerProve * _kanaler;
                int rammer = lengde / ramme;
                var mono = new float[rammer];
                for (int r = 0; r < rammer; r++)
                {
                    float sum = 0;
                    for (int k = 0; k < _kanaler; k++)
                    {
                        sum += Les(buffer, r * ramme + k * _bytesPerProve);
                    }
                    mono[r] = sum / _kanaler;
                }
                var ut = new List<byte>(rammer * 2 / Math.Max(1, (int)_steg) + 4);
                // Lineær interpolering mellom prøvene; _pos fortsetter over buffergrensene
                while (_pos < rammer)
                {
                    int i = (int)_pos;
                    double brok = _pos - i;
                    float a = i == 0 ? _forrige : mono[i - 1];
                    float b = mono[i];
                    // _pos er forskjøvet én prøve bakover, så i-1 kan peke på forrige buffer
                    double v = a + (b - a) * brok;
                    short s = (short)Math.Clamp(v * 32767.0, -32768, 32767);
                    ut.Add((byte)(s & 0xff));
                    ut.Add((byte)((s >> 8) & 0xff));
                    _pos += _steg;
                }
                _pos -= rammer;
                if (rammer > 0)
                {
                    _forrige = mono[rammer - 1];
                }
                return ut.ToArray();
            }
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

        /// <summary>
        /// Grensen for tale. Automatisk: 2,5 ganger støyen i rommet (målt de første 300 ms), minst 0,0005.
        /// Fast følsomhet 1–10 fra Innstillinger: 1 = 0,02 (bare tydelig tale), 10 = 0,0002 (hører svært svak lyd).
        /// </summary>
        public static double Terskel(double stoy)
        {
            int f = Innstillinger.Felles.StemmeFolsomhet;
            if (f >= 1)
            {
                return 0.02 * Math.Pow(0.6, Math.Clamp(f, 1, 10) - 1);
            }
            return Math.Max(0.0005, Math.Min(stoy, 0.02) * 2.5);
        }

        /// <summary>Mikrofonene Windows har slått på, med Windows' standard først.</summary>
        public static List<(string Id, string Navn, bool ErStandard)> Mikrofoner()
        {
            var liste = new List<(string, string, bool)>();
            try
            {
                using var oppteller = new MMDeviceEnumerator();
                string standard = "";
                try
                {
                    standard = oppteller.GetDefaultAudioEndpoint(DataFlow.Capture, Role.Console).ID;
                }
                catch
                {
                    // Ingen standard
                }
                foreach (MMDevice enhet in oppteller.EnumerateAudioEndPoints(DataFlow.Capture, DeviceState.Active))
                {
                    var rad = (enhet.ID, enhet.FriendlyName, enhet.ID == standard);
                    if (rad.Item3)
                    {
                        liste.Insert(0, rad);
                    }
                    else
                    {
                        liste.Add(rad);
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Liste mikrofonene", feil);
            }
            return liste;
        }

        /// <summary>
        /// Testmåleren i Innstillinger → Stemme: lytter på mikrofonen (tom id = Windows' standard) og gir lydnivået
        /// omtrent ti ganger i sekundet. Stopp ved å kaste det som returneres.
        /// </summary>
        public static IDisposable? StartMaling(string? id, Action<double> niva)
        {
            try
            {
                using var oppteller = new MMDeviceEnumerator();
                MMDevice enhet = string.IsNullOrEmpty(id)
                    ? oppteller.GetDefaultAudioEndpoint(DataFlow.Capture, Role.Console)
                    : oppteller.GetDevice(id);
                var opptak = new WasapiCapture(enhet);
                var omformer = new Til16k(opptak.WaveFormat);
                opptak.DataAvailable += (_, e) =>
                {
                    byte[] pcm = omformer.Gjor(e.Buffer, e.BytesRecorded);
                    niva(Rms(pcm, pcm.Length));
                };
                opptak.StartRecording();
                return new Stopper(opptak);
            }
            catch (Exception feil)
            {
                Logg.Feil("Starte testmåleren for mikrofonen", feil);
                return null;
            }
        }

        private sealed class Stopper : IDisposable
        {
            private WasapiCapture? _opptak;

            public Stopper(WasapiCapture opptak) => _opptak = opptak;

            public void Dispose()
            {
                WasapiCapture? o = _opptak;
                _opptak = null;
                if (o == null)
                {
                    return;
                }
                try { o.StopRecording(); } catch { }
                o.Dispose();
            }
        }

        /// <summary>
        /// Skrur opp svak lyd så den sterkeste toppen havner rundt halv styrke (høyst 40 ganger), slik Chrome gjør
        /// med automatisk forsterkning. NB-Whisper hører svak tale mye dårligere.
        /// </summary>
        private static byte[] Forsterk(byte[] pcm)
        {
            int antall = pcm.Length / 2;
            int topp = 1;
            for (int i = 0; i < antall; i++)
            {
                topp = Math.Max(topp, Math.Abs((int)BitConverter.ToInt16(pcm, i * 2)));
            }
            double faktor = Math.Min(40.0, 16000.0 / topp);
            if (faktor <= 1.05)
            {
                return pcm;
            }
            var ut = new byte[antall * 2];
            for (int i = 0; i < antall; i++)
            {
                int v = (int)Math.Clamp(BitConverter.ToInt16(pcm, i * 2) * faktor, -32768, 32767);
                ut[i * 2] = (byte)(v & 0xff);
                ut[i * 2 + 1] = (byte)((v >> 8) & 0xff);
            }
            return ut;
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

        private static string SistTaleFil => Path.Combine(Appmapper.Data, "siste-tale.txt");

        /// <summary>
        /// Det du sa sist, slik NB-Whisper hørte det (Tor 16.12.2026: «hvor ble det av alt det jeg sa?»).
        /// Lagres på PC-en, så det finnes også etter at Claude har skrevet det om eller Brev er startet på nytt.
        /// </summary>
        public static string? SistTale
        {
            get
            {
                try
                {
                    return File.Exists(SistTaleFil) ? File.ReadAllText(SistTaleFil) : null;
                }
                catch
                {
                    return null;
                }
            }
        }

        /// <summary>Når siste opptak startet (UTC) – lyden starter her, så tidene i <see cref="GjenkjennDelerAsync"/> regnes fra den.</summary>
        public static DateTime OpptakStart { get; private set; }

        /// <summary>
        /// Som <see cref="GjenkjennAsync"/>, men med når hver del ble sagt (fra starten av opptaket) – Claude-knappen
        /// bruker det til å finne hvor musa var da Tor sa «her» eller «dette».
        /// </summary>
        public static async Task<List<(TimeSpan Start, TimeSpan Slutt, string Tekst)>> GjenkjennDelerAsync(byte[] pcm, CancellationToken ct)
        {
            Interlocked.Increment(ref _ibruk);
            try
            {
                WhisperFactory fabrikk = await FabrikkAsync();
                await using WhisperProcessor prosessor = fabrikk.CreateBuilder()
                    .WithLanguage("no")
                    .WithThreads(Math.Max(2, Environment.ProcessorCount / 2))
                    .Build();
                using var wav = new MemoryStream();
                SkrivWav(wav, pcm);
                wav.Position = 0;
                var deler = new List<(TimeSpan, TimeSpan, string)>();
                await foreach (SegmentData del in prosessor.ProcessAsync(wav, ct))
                {
                    deler.Add((del.Start, del.End, del.Text.Trim()));
                }
                string alt = string.Join(" ", deler.ConvertAll(d => d.Item3)).Trim();
                if (alt.Length > 0)
                {
                    try
                    {
                        Directory.CreateDirectory(Appmapper.Data);
                        File.WriteAllText(SistTaleFil, alt);
                    }
                    catch
                    {
                        // Bare en hjelp – Brev virker uten
                    }
                }
                return deler;
            }
            finally
            {
                Interlocked.Decrement(ref _ibruk);
                SlippModellenSenere();
            }
        }

        /// <summary>Gjør lyden (16 kHz mono, 16 bit) om til norsk tekst med NB-Whisper.</summary>
        public static async Task<string> GjenkjennAsync(byte[] pcm, CancellationToken ct)
        {
            // Samme gjenkjenning som delene, bare satt sammen (gjennomgang 21.12.2026: koden sto to ganger)
            List<(TimeSpan Start, TimeSpan Slutt, string Tekst)> deler = await GjenkjennDelerAsync(pcm, ct);
            return string.Join(" ", deler.Select(d => d.Tekst).Where(t => t.Length > 0)).Trim();
        }

        // Talemodellen (ca. 0,5 GB i minnet) slippes etter 10 minutter uten tale og lastes igjen neste gang
        // (gjennomgang 21.12.2026: den ble liggende i minnet så lenge Brev kjørte)
        private static int _ibruk;
        private static Timer? _slippKlokke;

        private static void SlippModellenSenere()
        {
            _slippKlokke ??= new Timer(_ => _ = SlippModellenAsync(), null, Timeout.Infinite, Timeout.Infinite);
            _slippKlokke.Change(TimeSpan.FromMinutes(10), Timeout.InfiniteTimeSpan);
        }

        private static async Task SlippModellenAsync()
        {
            await ModellLaas.WaitAsync();
            try
            {
                if (_fabrikk != null && Volatile.Read(ref _ibruk) == 0)
                {
                    _fabrikk.Dispose();
                    _fabrikk = null;
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Slippe talemodellen", feil);
            }
            finally
            {
                ModellLaas.Release();
            }
        }

        private static async Task<WhisperFactory> FabrikkAsync()
        {
            await ModellLaas.WaitAsync();
            try
            {
                // Lastes ved første tale (det tar et par sekunder) og blir liggende til den har vært ubrukt en stund
                if (!_modellSjekket)
                {
                    await SjekkModellAsync(ModellFil, CancellationToken.None);
                    _modellSjekket = true;
                }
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
