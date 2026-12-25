using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>Hva slags e-post kladden er.</summary>
    public enum KladdType
    {
        Ny,
        Svar,
        SvarAlle,
        Videresend,
    }

    /// <summary>Hvor kladden er på vei.</summary>
    public enum KladdStatus
    {
        /// <summary>Under skriving (eller lagt bort i Kladd).</summary>
        Skriver,

        /// <summary>Send er trykket – venter de sekundene «Angre» står i bobla.</summary>
        Venter,

        /// <summary>Sendes akkurat nå.</summary>
        Sender,

        /// <summary>Fikk ikke sendt (uten nett) – ligger i Utboks og prøves hvert minutt.</summary>
        Utboks,

        /// <summary>«Send senere»: lastet opp til serveren (brev_planlagt), som sender den når tiden kommer. Står i Utboks.</summary>
        Planlagt,
    }

    /// <summary>Et vedlegg i en kladd. Fila ligger i kladdens egen mappe under %APPDATA%\Brev\kladder\.</summary>
    public sealed class KladdVedlegg
    {
        public string Navn { get; set; } = "";

        /// <summary>Filnavnet i kladdens mappe.</summary>
        public string Fil { get; set; } = "";

        public string Type { get; set; } = "application/octet-stream";

        public long Storrelse { get; set; }

        /// <summary>
        /// Bildet står inni teksten (limt eller dratt inn der markøren sto): Content-ID-en HTML-en peker på
        /// («cid:…»). null = vanlig vedlegg. Tas bildet ut av teksten igjen, sendes det ikke.
        /// </summary>
        public string? InniTeksten { get; set; }

        /// <summary>
        /// Størrelsen bildet vises med i teksten (punkter). Hvert bilde i en kladd har sin egen størrelse – slik
        /// kjennes det igjen i teksten (se RikTekst.BilderIDokumentet).
        /// </summary>
        public int Bredde { get; set; }

        public int Hoyde { get; set; }

        /// <summary>
        /// Bilde i en kladd fra serveren som skrivefeltet ikke kan vise (GIF, WebP o.l.). Endres teksten, sendes det
        /// som vanlig vedlegg i stedet for å bli borte.
        /// </summary>
        public bool IkkeVist { get; set; }
    }

    /// <summary>
    /// En e-post under skriving. Lagres som JSON i %APPDATA%\Brev\kladder\&lt;id&gt;.json 1,5 sekunder etter at du
    /// sluttet å skrive, og når vinduet lukkes eller Brev avslutter.
    /// </summary>
    public sealed class Kladd
    {
        public Guid Id { get; set; } = Guid.NewGuid();

        public Guid KontoId { get; set; }

        public KladdType Type { get; set; }

        public KladdStatus Status { get; set; }

        public List<EmailAddress> Til { get; set; } = new List<EmailAddress>();

        public List<EmailAddress> Kopi { get; set; } = new List<EmailAddress>();

        public List<EmailAddress> Blindkopi { get; set; } = new List<EmailAddress>();

        public string Emne { get; set; } = "";

        /// <summary>Teksten du har skrevet (med signaturen), slik skrivefeltet lagrer den (RTF).</summary>
        public string Rtf { get; set; } = "";

        /// <summary>Teksten du har skrevet, som ren tekst.</summary>
        public string Tekst { get; set; } = "";

        /// <summary>Teksten du har skrevet, som HTML (fet, kursiv, lister og lenker).</summary>
        public string Html { get; set; } = "";

        /// <summary>Signaturen som ble satt inn (så den kan byttes når du velger en annen konto i Fra).</summary>
        public string? Signatur { get; set; }

        public List<KladdVedlegg> Vedlegg { get; set; } = new List<KladdVedlegg>();

        /// <summary>E-posten det svares på eller som videresendes.</summary>
        public MessageSummary? Original { get; set; }

        public string? OriginalHtml { get; set; }

        public string? OriginalTekst { get; set; }

        /// <summary>«Fjern sitat» er trykket.</summary>
        public bool SitatFjernet { get; set; }

        /// <summary>Kladden ble åpnet fra Kladd-mappa på serveren (den slettes der når e-posten er sendt).</summary>
        public MessageSummary? ServerKladd { get; set; }

        /// <summary>Noe er endret siden kladden sist ble lagret i Kladd på serveren. Uten endring lastes den ikke opp på nytt.</summary>
        public bool EndretSidenServer { get; set; }

        /// <summary>
        /// Kladden er åpnet fra serveren, og ingenting er endret ennå. Lukkes vinduet da, blir den på serveren stående
        /// helt urørt, og kopien på PC-en tas bort.
        /// </summary>
        public bool Urort { get; set; }

        /// <summary>HTML-en slik den kom fra serveren. Sendes som den er så lenge teksten ikke er endret.</summary>
        public string? ServerHtml { get; set; }

        /// <summary>HTML-en skrivefeltet gir for den urørte teksten: er den lik nå, er teksten ikke endret.</summary>
        public string? ServerVisning { get; set; }

        /// <summary><see cref="Html"/> er hele HTML-en fra serveren (skal ikke pakkes inn i Brevs egen skrift).</summary>
        public bool HelHtml { get; set; }

        /// <summary>Message-ID-en kladden fra serveren svarer på (når <see cref="Original"/> ikke er kjent).</summary>
        public string? SvarPaa { get; set; }

        /// <summary>References-hodet til kladden fra serveren.</summary>
        public List<string>? Referanser { get; set; }

        /// <summary>Skrivevinduet var åpent da kladden sist ble lagret (bare til opplysning – Brev åpner den ikke av seg selv).</summary>
        public bool Apen { get; set; }

        public DateTimeOffset Endret { get; set; } = DateTimeOffset.Now;

        /// <summary>Hvorfor e-posten ikke ble sendt sist (vises i skrivevinduet).</summary>
        public string? SendFeil { get; set; }

        /// <summary>
        /// Message-ID-en e-posten sendes med (uten vinkelparenteser). Lages ved første forsøk og brukes ved alle
        /// nye forsøk, så Brev kan lete den opp i Sendt.
        /// </summary>
        public string? SendId { get; set; }

        /// <summary>
        /// Sendingen brøt etter at serveren hadde fått innholdet (eller Brev stoppet midt i sendingen):
        /// e-posten kan være sendt. Sendt sjekkes før et nytt forsøk.
        /// </summary>
        public bool Usikker { get; set; }

        /// <summary>Når sendingen som kanskje kom fram, brøt.</summary>
        public DateTimeOffset? UsikkerFra { get; set; }

        /// <summary>Hvor mange ganger Sendt er sjekket uten at e-posten ble funnet.</summary>
        public int SendtSjekker { get; set; }

        // ---- Arket «Sending» (som iPhone/Mac 12.12.2026) ----

        /// <summary>Sendes som viktig (X-Priority 1).</summary>
        public bool Viktig { get; set; }

        /// <summary>Ber om lesekvittering.</summary>
        public bool Lesekvittering { get; set; }

        /// <summary>«Påminn hvis ingen svarer»: antall dager (0 = ingen påminnelse). Lagres i brev_oppfolging når e-posten er levert.</summary>
        public int PaaminnDager { get; set; }

        /// <summary>«Send og arkiver»: samtalen arkiveres når svaret er levert.</summary>
        public bool ArkiverEtterSending { get; set; }

        /// <summary>«Send senere»: når serveren sender e-posten.</summary>
        public DateTimeOffset? SendSenere { get; set; }

        /// <summary>Raden i brev_planlagt på serveren (bare mens Status er Planlagt).</summary>
        public Guid? PlanlagtId { get; set; }

        /// <summary>Egne X-hoder på e-posten (bilag til Fiken får X-Brev-Fiken, som iPhone/Mac).</summary>
        public Dictionary<string, string>? Hoder { get; set; }

        /// <summary>Bilag sendt til Fiken: nøkkelen til e-posten bilaget kom i. Merkes som sendt i databasen når det er levert.</summary>
        public string? FikenNokkel { get; set; }

        /// <summary>Hvor bilaget sendes («Fiken», «Lillebu» …) – til «Sendt til …» på kortet når det er levert.</summary>
        public string? BilagTil { get; set; }

        /// <summary>Påminnelsen (brev_oppfolging) som er lagret før e-posten er levert. Tas bort igjen når sendingen angres.</summary>
        public Guid? PaaminnelseId { get; set; }

        /// <summary>Brev fikk ikke svar da den planlagte e-posten ble lastet opp, så den kan ligge på serveren eller ikke.</summary>
        public bool PlanlagtUsikker { get; set; }

        /// <summary>Teksten uten signaturen.</summary>
        [JsonIgnore]
        public string EgenTekst
        {
            get
            {
                string t = Tekst ?? "";
                string sig = (Signatur ?? "").Trim();
                if (sig.Length > 0)
                {
                    int i = t.LastIndexOf(sig, StringComparison.Ordinal);
                    if (i >= 0)
                    {
                        t = t.Remove(i, sig.Length);
                    }
                }
                return t.Replace("-- ", "").Trim();
            }
        }

        /// <summary>Ingenting er skrevet eller lagt ved – trenger ikke tas vare på.</summary>
        [JsonIgnore]
        public bool ErTom =>
            Til.Count + Kopi.Count + Blindkopi.Count == 0
            && Vedlegg.Count == 0
            && EgenTekst.Length == 0
            && (Type != KladdType.Ny || string.IsNullOrWhiteSpace(Emne));
    }

    /// <summary>
    /// Kladdene på denne PC-en (%APPDATA%\Brev\kladder\). Overlever omstart og krasj. Brukes bare fra vindustråden;
    /// selve filskrivingen er liten og går med en gang.
    /// </summary>
    public static class KladdLager
    {
        /// <summary>Mappenavnet de lokale kladdene får som «mappe» når de vises i lista.</summary>
        public const string Mappeprefiks = "brev-lokal-kladd:";

        private static readonly JsonSerializerOptions Json = new JsonSerializerOptions
        {
            WriteIndented = false,
            Converters = { new JsonStringEnumConverter() },
        };

        private static readonly Dictionary<Guid, Kladd> Kladder = new Dictionary<Guid, Kladd>();
        private static bool _lastet;

        public static string Mappe { get; } = Path.Combine(Appmapper.Data, "kladder");

        /// <summary>Sendes når en kladd er lagret, slettet eller har byttet status.</summary>
        public static event EventHandler? Endret;

        public static IReadOnlyList<Kladd> Alle
        {
            get
            {
                LastInn();
                return Kladder.Values.OrderByDescending(k => k.Endret).ToList();
            }
        }

        /// <summary>
        /// Kladder i Utboks (fikk ikke sendt uten nett). De som står i «Sender · Angre» eller sendes akkurat nå,
        /// er ikke med – de er borte om noen sekunder.
        /// </summary>
        public static IReadOnlyList<Kladd> Utboks => Alle.Where(k => k.Status is KladdStatus.Utboks or KladdStatus.Planlagt).ToList();

        public static Kladd? Finn(Guid id)
        {
            LastInn();
            return Kladder.TryGetValue(id, out Kladd? k) ? k : null;
        }

        /// <summary>Leser kladdene fra disk første gang. Ødelagte filer hoppes over (og står i loggen).</summary>
        public static void LastInn()
        {
            if (_lastet)
            {
                return;
            }
            _lastet = true;
            try
            {
                if (!Directory.Exists(Mappe))
                {
                    return;
                }
                foreach (string fil in Directory.GetFiles(Mappe, "*.json"))
                {
                    try
                    {
                        Kladd? k = JsonSerializer.Deserialize<Kladd>(File.ReadAllText(fil), Json);
                        if (k != null && k.Id != Guid.Empty)
                        {
                            Kladder[k.Id] = k;
                        }
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Lese kladden " + Path.GetFileName(fil), feil);
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese kladdene", feil);
            }
        }

        /// <summary>Lagrer kladden (ny eller endret) med en gang.</summary>
        public static void Lagre(Kladd kladd, bool varsle = true)
        {
            LastInn();
            kladd.Endret = DateTimeOffset.Now;
            Kladder[kladd.Id] = kladd;
            try
            {
                Directory.CreateDirectory(Mappe);
                string fil = Path.Combine(Mappe, kladd.Id.ToString("D") + ".json");
                string ny = fil + ".ny";
                File.WriteAllText(ny, JsonSerializer.Serialize(kladd, Json));
                File.Move(ny, fil, true);
                if (_lagringFeilet)
                {
                    _lagringFeilet = false;
                    Views.Feilbanner.Skjul(Lagringstjeneste);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lagre kladden", feil);
                // Autolagringen prøver hele tiden: ett banner til det går igjen (25.12.2026 – før var det helt stille)
                if (!_lagringFeilet)
                {
                    _lagringFeilet = true;
                    Views.Feilbanner.Vis(Lagringstjeneste, Views.Feilbanner.Kode(feil),
                        "Det du skriver, er ikke lagret på PC-en. Ikke lukk Brev før det er ordnet. " + Feiltekst.Norsk(feil),
                        () =>
                        {
                            _lagringFeilet = false;
                            if (Finn(kladd.Id) != null)
                            {
                                Lagre(kladd);
                            }
                            return Task.CompletedTask;
                        }, feil);
                }
            }
            if (varsle)
            {
                Endret?.Invoke(null, EventArgs.Empty);
            }
        }

        private const string Lagringstjeneste = "Lagring av kladden";
        private static bool _lagringFeilet;

        /// <summary>Sletter kladden og vedleggene dens fra PC-en.</summary>
        public static void Slett(Kladd kladd)
        {
            Kladder.Remove(kladd.Id);
            try
            {
                string fil = Path.Combine(Mappe, kladd.Id.ToString("D") + ".json");
                if (File.Exists(fil))
                {
                    File.Delete(fil);
                }
                string mappe = VedleggsMappe(kladd);
                if (Directory.Exists(mappe))
                {
                    Directory.Delete(mappe, true);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Slette kladden", feil);
            }
            Endret?.Invoke(null, EventArgs.Empty);
        }

        /// <summary>Mappa der vedleggene til kladden ligger.</summary>
        public static string VedleggsMappe(Kladd kladd) => Path.Combine(Mappe, kladd.Id.ToString("D"));

        public static string VedleggsSti(Kladd kladd, KladdVedlegg vedlegg) => Path.Combine(VedleggsMappe(kladd), vedlegg.Fil);

        /// <summary>Legger ved innholdet som en fil i kladdens mappe.</summary>
        public static async Task<KladdVedlegg> LeggVedAsync(Kladd kladd, string navn, byte[] data, string? type = null)
        {
            string mappe = VedleggsMappe(kladd);
            Directory.CreateDirectory(mappe);
            string filnavn = LedigFilnavn(mappe, TryggtFilnavn(navn));
            await File.WriteAllBytesAsync(Path.Combine(mappe, filnavn), data);
            // Bytes fra en e-post eller utklippstavla: «fra Internett»-merket, som nedlastinger (gjennomgang 21.12.2026)
            Vedleggsvern.MerkFraInternett(Path.Combine(mappe, filnavn));
            return new KladdVedlegg
            {
                Navn = string.IsNullOrWhiteSpace(navn) ? "Vedlegg" : navn,
                Fil = filnavn,
                Type = string.IsNullOrWhiteSpace(type) ? Filtype(navn) : type!,
                Storrelse = data.LongLength,
            };
        }

        /// <summary>Kopierer en fil fra PC-en inn i kladdens mappe.</summary>
        public static async Task<KladdVedlegg> LeggVedFilAsync(Kladd kladd, string sti)
        {
            string mappe = VedleggsMappe(kladd);
            Directory.CreateDirectory(mappe);
            string navn = Path.GetFileName(sti);
            string filnavn = LedigFilnavn(mappe, TryggtFilnavn(navn));
            string maal = Path.Combine(mappe, filnavn);
            await Task.Run(() => File.Copy(sti, maal, false));
            return new KladdVedlegg
            {
                Navn = navn,
                Fil = filnavn,
                Type = Filtype(navn),
                Storrelse = new FileInfo(maal).Length,
            };
        }

        /// <summary>Tar vedlegget ut av kladden og sletter fila.</summary>
        public static void FjernVedlegg(Kladd kladd, KladdVedlegg vedlegg)
        {
            kladd.Vedlegg.Remove(vedlegg);
            try
            {
                string sti = VedleggsSti(kladd, vedlegg);
                if (File.Exists(sti))
                {
                    File.Delete(sti);
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Fjerne vedlegg fra kladden", feil);
            }
        }

        /// <summary>Leser vedleggene inn i minnet før kladden forkastes, så «Angre» kan legge dem tilbake.</summary>
        public static async Task<Dictionary<string, byte[]>> LesVedleggAsync(Kladd kladd)
        {
            var filer = new Dictionary<string, byte[]>();
            foreach (KladdVedlegg v in kladd.Vedlegg)
            {
                try
                {
                    filer[v.Fil] = await File.ReadAllBytesAsync(VedleggsSti(kladd, v));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lese vedlegg i kladden", feil);
                }
            }
            return filer;
        }

        /// <summary>Skriver vedleggene tilbake (etter «Angre» på Forkast).</summary>
        public static void SkrivVedlegg(Kladd kladd, Dictionary<string, byte[]> filer)
        {
            try
            {
                string mappe = VedleggsMappe(kladd);
                Directory.CreateDirectory(mappe);
                foreach (KeyValuePair<string, byte[]> f in filer)
                {
                    File.WriteAllBytes(Path.Combine(mappe, f.Key), f.Value);
                    Vedleggsvern.MerkFraInternett(Path.Combine(mappe, f.Key));
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Legge vedleggene tilbake i kladden", feil);
            }
        }

        // ---- Lokale kladder som rader i lista ----

        /// <summary>Kladden som en rad i lista (Kladd og Utboks): mottakerne som navn, emnet og starten av teksten.</summary>
        public static MessageSummary SomRad(Kladd kladd)
        {
            string til = string.Join(", ", kladd.Til.Concat(kladd.Kopi).Concat(kladd.Blindkopi).Select(a => a.Display));
            string forhand = kladd.Status switch
            {
                KladdStatus.Planlagt => "Sendes " + (kladd.SendSenere is DateTimeOffset naar ? Utsatt.Beskriv(naar) : "senere") + ". ",
                KladdStatus.Utboks when Utsending.VenterPaaDeg(kladd) => "Kanskje sendt – sendes ikke på nytt av seg selv. ",
                KladdStatus.Utboks when kladd.Usikker => "Sjekker Sendt før nytt forsøk. ",
                KladdStatus.Utboks => "Venter på nett – sendes av seg selv. ",
                KladdStatus.Venter or KladdStatus.Sender => "Sendes nå. ",
                _ => "",
            };
            return new MessageSummary
            {
                AccountId = kladd.KontoId,
                Folder = Mappeprefiks + kladd.Id.ToString("D"),
                Uid = 0,
                FromName = til.Length == 0 ? "Ingen mottaker ennå" : "Til " + til,
                FromAddress = "",
                Subject = kladd.Emne,
                RawSubject = kladd.Emne,
                Preview = forhand + kladd.EgenTekst.Replace("\n", " "),
                Date = kladd.Endret,
                IsRead = true,
                HasAttachments = kladd.Vedlegg.Any(v => v.InniTeksten == null), // bilder inni teksten er ikke vedlegg
                To = kladd.Til.ToList(),
                Cc = kladd.Kopi.ToList(),
            };
        }

        public static bool ErLokal(MessageSummary epost) => epost.Folder.StartsWith(Mappeprefiks, StringComparison.Ordinal);

        /// <summary>Kladden bak en rad i lista, eller null når raden er en vanlig e-post.</summary>
        public static Kladd? FraRad(MessageSummary epost) =>
            ErLokal(epost) && Guid.TryParse(epost.Folder.Substring(Mappeprefiks.Length), out Guid id) ? Finn(id) : null;

        // ---- Filnavn ----

        public static string TryggtFilnavn(string navn)
        {
            char[] ugyldige = Path.GetInvalidFileNameChars();
            string rent = new string((navn ?? "").Select(c => ugyldige.Contains(c) ? '_' : c).ToArray()).Trim().TrimEnd('.');
            return rent.Length == 0 ? "Vedlegg" : rent;
        }

        private static string LedigFilnavn(string mappe, string filnavn)
        {
            string sti = Path.Combine(mappe, filnavn);
            string start = Path.GetFileNameWithoutExtension(filnavn);
            string endelse = Path.GetExtension(filnavn);
            for (int n = 2; File.Exists(sti); n++)
            {
                sti = Path.Combine(mappe, start + " (" + n + ")" + endelse);
            }
            return Path.GetFileName(sti);
        }

        /// <summary>MIME-typen ut fra filendelsen (det vanligste – resten sendes som «application/octet-stream»).</summary>
        public static string Filtype(string navn) => Path.GetExtension(navn ?? "").ToLowerInvariant() switch
        {
            ".pdf" => "application/pdf",
            ".jpg" or ".jpeg" => "image/jpeg",
            ".png" => "image/png",
            ".gif" => "image/gif",
            ".webp" => "image/webp",
            ".heic" => "image/heic",
            ".bmp" => "image/bmp",
            ".txt" => "text/plain",
            ".csv" => "text/csv",
            ".htm" or ".html" => "text/html",
            ".ics" => "text/calendar",
            ".xml" => "application/xml",
            ".json" => "application/json",
            ".zip" => "application/zip",
            ".doc" => "application/msword",
            ".docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            ".xls" => "application/vnd.ms-excel",
            ".xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            ".ppt" => "application/vnd.ms-powerpoint",
            ".pptx" => "application/vnd.openxmlformats-officedocument.presentationml.presentation",
            ".odt" => "application/vnd.oasis.opendocument.text",
            ".ods" => "application/vnd.oasis.opendocument.spreadsheet",
            ".mp3" => "audio/mpeg",
            ".m4a" => "audio/mp4",
            ".mp4" => "video/mp4",
            ".mov" => "video/quicktime",
            _ => "application/octet-stream",
        };
    }
}
