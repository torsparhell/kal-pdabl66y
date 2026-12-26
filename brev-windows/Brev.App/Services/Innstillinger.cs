using System;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Brev.Win.Services
{
    /// <summary>Når en åpnet e-post merkes som lest.</summary>
    public enum MerkSomLestValg
    {
        /// <summary>Når e-posten har vært åpen i 2 sekunder (standard). Blar du forbi, forblir den ulest.</summary>
        EtterToSekunder,

        /// <summary>Med en gang den åpnes.</summary>
        MedEnGang,

        /// <summary>Aldri av seg selv – bare med U eller knappen.</summary>
        Aldri,
    }

    /// <summary>Designet på hovedvinduet (Tor 20.12.2026, skisse godkjent). Magasin er standard; byttes i Innstillinger → Generelt.</summary>
    public enum BrevDesign
    {
        /// <summary>Ingen venstremeny, mørkeblå topp med postkassen i serif, lista til venstre og e-posten til høyre.</summary>
        Magasin,

        /// <summary>Tre kolonner: postkasser · liste · e-post.</summary>
        Klassisk,
    }

    /// <summary>
    /// Mappene Brev bruker.
    ///  – Brukerdata (kontoer, innstillinger) i %APPDATA%\Brev – den overlever avinstallering og oppdatering.
    ///  – %LOCALAPPDATA%\Brev er installasjonsmappa til Velopack og slettes ved avinstallering; der ligger bare
    ///    logg og nettleserbufferen til visningen av e-post.
    /// </summary>
    public static class Appmapper
    {
        public static string Data { get; } = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Brev");

        /// <summary>
        /// Prøveutgaven (grenen brev-windows-prove, mappa brev-prove) deler kontoer og kladder med den installerte Brev,
        /// men skal ikke endre hvilken postkasse eller vindusplass Tor hadde sist (22.12.2026).
        /// </summary>
        public static bool ErProveutgave { get; } =
            AppContext.BaseDirectory.Contains("\\brev-prove\\", StringComparison.OrdinalIgnoreCase);

        public static string Buffer { get; } = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Brev", "visning");

        /// <summary>Nedlastinger-mappa til brukeren (vedlegg lagres der).</summary>
        public static string Nedlastinger
        {
            get
            {
                string hjem = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
                string mappe = Path.Combine(hjem, "Downloads");
                return Directory.Exists(mappe) ? mappe : hjem;
            }
        }
    }

    /// <summary>
    /// Innstillingene i appen (aldri i Windows' egne innstillinger). Lagres som JSON i %APPDATA%\Brev\innstillinger.json
    /// hver gang noe endres. Er fila låst ved oppstart, brukes standardverdiene uten å skrive over den; feil ved lagring logges.
    /// </summary>
    public sealed class Innstillinger
    {
        private const string Filnavn = "innstillinger.json";

        private static readonly JsonSerializerOptions Json = new JsonSerializerOptions
        {
            WriteIndented = true,
            Converters = { new JsonStringEnumConverter() },
        };

        private static Innstillinger? _felles;

        /// <summary>Innstillingene, lest fra disk første gang.</summary>
        public static Innstillinger Felles => _felles ??= Les();

        /// <summary>Sendes når en innstilling er endret (fra vindustråden).</summary>
        public static event EventHandler? Endret;

        /// <summary>Magasin (standard fra 20.12.2026) eller Klassisk. Byttes med en gang i Innstillinger → Generelt.</summary>
        public BrevDesign Design { get; set; } = BrevDesign.Magasin;

        /// <summary>Lys modus (sol- og måneknappen). Mørk er standard. Se <see cref="Tema"/>.</summary>
        public bool LysModus { get; set; }

        /// <summary>Venstre kolonne er bare en smal stripe med ikoner.</summary>
        public bool SmalVenstrekolonne { get; set; }

        public MerkSomLestValg MerkSomLest { get; set; } = MerkSomLestValg.EtterToSekunder;

        /// <summary>Innboks er foldet ut til én innboks per konto.</summary>
        public bool InnboksUtfoldet { get; set; }

        /// <summary>Hvor lenge «Sender · Angre» står før e-posten faktisk sendes (6, 10, 20 eller 30 sekunder; standard 6 som på iPhone/Mac).</summary>
        public int AngreSendingSekunder { get; set; } = 6;

        /// <summary>VIP-avsendere (adresser med små bokstaver). Endres fra høyreklikkmenyen på en e-post, se <see cref="VipListe"/>.</summary>
        public System.Collections.Generic.List<string> Vip { get; set; } = new System.Collections.Generic.List<string>();

        /// <summary>VIP-endringer som ikke er sendt til serveren ennå (se <see cref="VipListe.SynkAsync"/>).</summary>
        public System.Collections.Generic.List<Brev.Core.VipEndring>? VipKo { get; set; }

        /// <summary>VIP-lista fra før synken er lagt i køen (gjøres én gang).</summary>
        public bool VipSynket { get; set; }

        /// <summary>Utsatt e-post: Message-ID → når den skal tilbake i innboksen (se <see cref="Brev.Win.Services.Utsatt"/>).</summary>
        public System.Collections.Generic.Dictionary<string, DateTimeOffset>? UtsattEpost { get; set; }

        /// <summary>
        /// Selve e-postene som er utsatt (hodet: konto, mappe, UID, avsender, emne), slått opp på samme nøkkel som
        /// <see cref="UtsattEpost"/>. Da kommer e-posten alltid tilbake når den våkner, også når den ikke lenger er blant
        /// de nyeste som hentes i innboksen.
        /// </summary>
        public System.Collections.Generic.Dictionary<string, Brev.Core.MessageSummary>? UtsattRader { get; set; }

        /// <summary>
        /// Egen rekkefølge på postkassene i menyen (Innstillinger → Generelt → «Rekkefølge i menyen»): navnene på
        /// postkassetypene, øverst først. Tom = vanlig rekkefølge. Det som ikke står i lista, kommer til slutt.
        /// </summary>
        public System.Collections.Generic.List<string> Menyrekkefolge { get; set; } = new System.Collections.Generic.List<string>();

        /// <summary>Det du har svart på møteinvitasjoner: hendelsens UID → ACCEPTED, TENTATIVE eller DECLINED.</summary>
        public System.Collections.Generic.Dictionary<string, string>? MotesvarSendt { get; set; }

        /// <summary>Fikens e-postadresse for bilag («Send til Fiken»). Spørres første gang, i kortet i leseren.</summary>
        public string? FikenAdresse { get; set; }

        /// <summary>Postkassen som var valgt sist (åpnes igjen når Brev starter).</summary>
        public Brev.Win.ViewModels.Postkasse? SistePostkasse { get; set; }

        /// <summary>E-posten øverst i lista sist (lista rulles dit igjen når Brev starter).</summary>
        public string? SisteToppId { get; set; }

        // ---- Stemme (Tor 16.12.2026) ----

        /// <summary>Mikrofonen stemmeknappen bruker. Tom = Windows' standard (den Claude og andre apper bruker).</summary>
        public string? StemmeMikrofon { get; set; }

        /// <summary>Skrur opp svak lyd før NB-Whisper, som Chrome gjør.</summary>
        public bool StemmeForsterk { get; set; } = true;

        /// <summary>Følsomhet 1–10 (høyere = hører svakere tale). 0 = automatisk ut fra støyen i rommet.</summary>
        public int StemmeFolsomhet { get; set; }

        /// <summary>Sekunder stille før Brev slutter å lytte. 0 = automatisk (1,6 s).</summary>
        public double StemmePause { get; set; }

        // Satt når fila fantes, men var låst da Brev startet: da skrives det ikke over den (VIP, utsatt e-post, Fiken-adressen)
        private static bool _lesesperre;

        public void Lagre()
        {
            if (_lesesperre)
            {
                Endret?.Invoke(this, EventArgs.Empty); // gjelder til Brev startes på nytt, se banneret fra Les
                return;
            }
            try
            {
                Directory.CreateDirectory(Appmapper.Data);
                string fil = Path.Combine(Appmapper.Data, Filnavn);
                string ny = fil + ".ny";
                File.WriteAllText(ny, JsonSerializer.Serialize(this, Json));
                File.Move(ny, fil, true);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lagre innstillingene", feil);
            }
            Endret?.Invoke(this, EventArgs.Empty);
        }

        private static Innstillinger Les()
        {
            string fil = Path.Combine(Appmapper.Data, Filnavn);
            for (int forsok = 1; ; forsok++)
            {
                try
                {
                    if (!File.Exists(fil))
                    {
                        return new Innstillinger();
                    }
                    return JsonSerializer.Deserialize<Innstillinger>(File.ReadAllText(fil), Json) ?? new Innstillinger();
                }
                catch (Exception feil) when (feil is IOException or UnauthorizedAccessException)
                {
                    // Låst av et annet program (virusskanner, OneDrive): fila er ikke ødelagt. Som kontolista (AccountStore).
                    if (forsok < 5)
                    {
                        System.Threading.Thread.Sleep(100 * forsok);
                        continue;
                    }
                    _lesesperre = true;
                    Views.Feilbanner.Vis("Innstillinger", "Fila er låst",
                        "Innstillingene er låst av et annet program, så Brev bruker standardvalgene nå. Ingenting er borte. Start Brev på nytt om litt – det du endrer før det, blir ikke lagret.",
                        null, feil);
                    return new Innstillinger();
                }
                catch (Exception feil)
                {
                    // Uleselig innhold: ta vare på fila, så den kan reddes
                    Logg.Feil("Lese innstillingene", feil);
                    try
                    {
                        File.Copy(fil, fil + ".uleselig-" + DateTime.Now.ToString("yyyyMMdd-HHmmss"), true);
                    }
                    catch (Exception kopifeil)
                    {
                        Logg.Feil("Ta vare på de uleselige innstillingene", kopifeil);
                    }
                    return new Innstillinger();
                }
            }
        }
    }
}
