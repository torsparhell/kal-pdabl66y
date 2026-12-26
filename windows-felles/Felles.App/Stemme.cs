using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Felles.Core;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using Whisper.net;

namespace Felles.App
{
    /// <summary>Valgene for stemmen, lagret i %APPDATA%\&lt;App&gt;\stemme.json.</summary>
    public sealed class Stemmevalg
    {
        /// <summary>Mikrofonen som brukes. Tom = Windows' standard.</summary>
        public string? Mikrofon { get; set; }

        /// <summary>Skrur opp svak lyd før NB-Whisper, som Chrome gjør.</summary>
        public bool Forsterk { get; set; } = true;

        /// <summary>1–10 (høyere = hører svakere tale). 0 = automatisk ut fra støyen i rommet.</summary>
        public int Folsomhet { get; set; }

        /// <summary>Sekunder stille før opptaket stopper. 0 = automatisk (1,6 s).</summary>
        public double Pause { get; set; }
    }

    /// <summary>
    /// Stemmeknappen (Tor 16.12.2026): tar opp fra mikrofonen til du tar en pause, og gjør talen om til tekst
    /// på PC-en med NB-Whisper (Nasjonalbibliotekets norske Whisper, medium, ca. 0,5 GB, lastes ned én gang).
    /// Gratis og privat: lyden forlater aldri PC-en. Grafikkortet brukes når det går (Vulkan), ellers prosessoren.
    /// </summary>
    public static class Stemme
    {
        /// <summary>Så lenge stille etter at du har sagt noe, før opptaket stopper.</summary>
        private static TimeSpan Pause => TimeSpan.FromSeconds(Valg.Pause > 0 ? Valg.Pause : 1.6);
        private static readonly TimeSpan Lengst = TimeSpan.FromSeconds(90);
        /// <summary>Venter du lenger enn dette uten å si noe, stopper opptaket.</summary>
        private static readonly TimeSpan IngenTale = TimeSpan.FromSeconds(8);

        private static readonly SemaphoreSlim ModellLaas = new SemaphoreSlim(1, 1);
        private static WhisperFactory? _fabrikk;

        private static readonly Lazy<Innstillingsfil<Stemmevalg>> Fil = new Lazy<Innstillingsfil<Stemmevalg>>(() =>
            new Innstillingsfil<Stemmevalg>(Path.Combine(AppOppsett.Felles.Mapper.Data, "stemme.json"), Logg.Info));

        /// <summary>Mikrofon, følsomhet, pause og forsterkning. Kall <see cref="LagreValg"/> etter en endring.</summary>
        public static Stemmevalg Valg => Fil.Value.Verdi;

        public static void LagreValg() => Fil.Value.Lagre();

        /// <summary>Talemodellen, delt med Brev når den ligger der.</summary>
        public static Talemodell Modell { get; } = new Talemodell();

        /// <summary>
        /// Tar opp til du tar en pause (eller <paramref name="ct"/> avbryter). Gir lyden som 16 kHz mono, 16 bit.
        /// <paramref name="stopp"/> avslutter opptaket og beholder det som er sagt. Tom når ingenting ble sagt.
        ///
        /// Bruker Windows' standardmikrofon – den samme som Claude og andre apper bruker (Tor 16.12.2026).
        /// Opptaket går via WASAPI i mikrofonens egen lydformat (slik Chrome gjør), og appen gjør selv om til 16 kHz.
        /// Den gamle måten (WinMM med 16 kHz bestilt) ga bare stillhet fra USB-mikrofonen, selv om Claude hørte den.
        /// Appen lytter også på de andre mikrofonene: gir standarden ingen lyd mens en annen hører tale, brukes den andre.
        /// </summary>
        public static async Task<byte[]> TaOppAsync(CancellationToken ct, CancellationToken stopp = default, Action? taleHort = null, TimeSpan? pause = null)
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
            string? valgtId = Valg.Mikrofon;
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
                    l.Omformer = Omformer(l.Mikrofon.WaveFormat);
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
                throw new NorskFeil("Windows finner ingen mikrofon på denne PC-en. Koble til en og prøv igjen.");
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
                        double rms = Lyd.Rms(pcm);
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
            using CancellationTokenRegistration stoppReg = stopp.Register(() => ferdig.TrySetResult(true));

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
                throw startFeil is UnauthorizedAccessException
                    ? new NorskFeil("Windows slipper ikke apper til mikrofonen. Det slås på i Windows under Personvern og Mikrofon.", startFeil)
                    : new NorskFeil("Mikrofonen kunne ikke åpnes. Den kan være i bruk av et annet program. Prøv igjen.", startFeil);
            }

            // Reserve: noen drivere slutter å sende lyd uten å si fra. Da kommer DataAvailable aldri, og opptaket ville stått for alltid
            using var vakt = new Timer(_ =>
            {
                lock (laas)
                {
                    DateTime naa = DateTime.UtcNow;
                    TimeSpan slakk = TimeSpan.FromSeconds(2);
                    if (naa - start > Lengst + slakk || (valgt == null ? naa - start > IngenTale + slakk : naa - sistTale > (pause ?? Pause) + slakk))
                    {
                        ferdig.TrySetResult(true);
                    }
                }
            }, null, 1000, 500);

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
                return best != null && (valgt != null || best.Hoyest > 0.0006) ? (Valg.Forsterk ? Lyd.Forsterk(best.Lyd.ToArray()) : best.Lyd.ToArray()) : Array.Empty<byte>();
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

        /// <summary>Grensen for tale med følsomheten som er valgt (<see cref="Lyd.Terskel"/>).</summary>
        public static double Terskel(double stoy) => Lyd.Terskel(stoy, Valg.Folsomhet);

        private static Til16k Omformer(WaveFormat f) => new Til16k(f.SampleRate, f.Channels, f.BitsPerSample,
            f.Encoding == WaveFormatEncoding.IeeeFloat
                || (f is WaveFormatExtensible utvidet && utvidet.SubFormat == new Guid("00000003-0000-0010-8000-00aa00389b71")));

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
                var omformer = Omformer(opptak.WaveFormat);
                opptak.DataAvailable += (_, e) =>
                {
                    byte[] pcm = omformer.Gjor(e.Buffer, e.BytesRecorded);
                    niva(Lyd.Rms(pcm));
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

        private static string SistTaleFil => Path.Combine(AppOppsett.Felles.Mapper.Data, "siste-tale.txt");

        /// <summary>
        /// Det du sa sist, slik NB-Whisper hørte det (Tor 16.12.2026: «hvor ble det av alt det jeg sa?»).
        /// Lagres på PC-en, så det finnes også etter at Claude har skrevet det om eller appen er startet på nytt.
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
        /// Som <see cref="GjenkjennAsync"/>, men med når hver del ble sagt (fra starten av opptaket) – Claude-knappen i Brev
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
                Lyd.SkrivWav(wav, pcm);
                wav.Position = 0;
                var deler = new List<(TimeSpan, TimeSpan, string)>();
                await foreach (SegmentData del in prosessor.ProcessAsync(wav, ct))
                {
                    deler.Add((del.Start, del.End, del.Text.Trim()));
                }
                string alt = string.Join(" ", deler.ConvertAll(d => d.Item3)).Trim();
                if (alt.Length > 0 && AppOppsett.Felles.HuskSisteTale)
                {
                    try
                    {
                        Directory.CreateDirectory(AppOppsett.Felles.Mapper.Data);
                        File.WriteAllText(SistTaleFil, alt);
                    }
                    catch
                    {
                        // Bare en hjelp – appen virker uten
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
        // (gjennomgang 21.12.2026: den ble liggende i minnet så lenge appen kjørte)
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
                if (_fabrikk == null)
                {
                    string fil = await Modell.KlarAsync();
                    _fabrikk = await Task.Run(() => WhisperFactory.FromPath(fil));
                }
                return _fabrikk;
            }
            finally
            {
                ModellLaas.Release();
            }
        }
    }
}
