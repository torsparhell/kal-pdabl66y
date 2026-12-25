using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Brev.Core;
using Microsoft.UI.Dispatching;

namespace Brev.Win.Services
{
    /// <summary>
    /// En melding til bobla nederst i hovedvinduet. <paramref name="Angre"/> gir knappen «Angre» (eller
    /// <paramref name="Knapp"/>), og bobla står i <paramref name="Sekunder"/> sekunder.
    /// </summary>
    public sealed record Varsel(string Tekst, Action? Angre = null, int Sekunder = 6, string? Knapp = null, Action<int>? FolgOpp = null)
    {
        /// <summary>«Sender · Angre»: får sin egen boble, så noe annet du gjør imens, ikke tar bort angringen.</summary>
        public bool Sending { get; init; }
    }

    /// <summary>
    /// Sending som i Spark og Gmail: Send lukker skrivevinduet med en gang, bobla «Sender · Angre» står i
    /// noen sekunder (Innstillinger → Generelt), og så sendes e-posten. Uten nett havner den i Utboks og
    /// prøves igjen hvert minutt. Andre feil åpner kladden igjen med feilen øverst.
    /// Brøt sendingen etter at serveren hadde fått innholdet («usikker»), sjekkes Sendt (på e-postens faste
    /// Message-ID) før et nytt forsøk, så mottakeren ikke får den to ganger.
    /// Alt her kjører på vindustråden.
    /// </summary>
    public static partial class Utsending
    {
        /// <summary>Står i stedet for teksten din når svaret bygges, og byttes ut etterpå (se <see cref="Bygg"/>).</summary>
        private const string Merke = "BREVEGENTEKST7F3A9C";

        private const string Skrift = "font-family: 'Segoe UI', -apple-system, Helvetica, Arial, sans-serif";

        private static readonly Dictionary<Guid, DispatcherQueueTimer> Venter = new Dictionary<Guid, DispatcherQueueTimer>();
        private static readonly HashSet<Guid> Sendes = new HashSet<Guid>();
        private static DispatcherQueue? _traad;
        private static DispatcherQueueTimer? _utboksKlokke;

        /// <summary>Så lenge venter Brev minst etter en usikker sending før «ikke i Sendt» regnes som «ikke sendt» (Gmail bruker litt tid).</summary>
        private static readonly TimeSpan SendtVent = TimeSpan.FromMinutes(2);

        /// <summary>Så mange ganger sjekkes Sendt minst før en usikker e-post sendes på nytt.</summary>
        private const int SendtSjekkerFoerNyttForsok = 2;

        private const string SjekkerSendt = "Sjekker Sendt før nytt forsøk";

        /// <summary>
        /// Sann når en e-post er på vei ut: «Sender · Angre» står, eller den sendes akkurat nå. Da skal Brev ikke
        /// starte på nytt for å oppgradere i systemkurven. Bare fra vindustråden.
        /// </summary>
        public static bool HarArbeid => Sendes.Count > 0 || Venter.Count > 0;

        /// <summary>Meldinger til bobla i hovedvinduet.</summary>
        public static event Action<Varsel>? Varsle;

        /// <summary>Kladden skal åpnes i skrivevinduet igjen (Angre, eller sending som feilet).</summary>
        public static event Action<Kladd>? AapneKladd;

        /// <summary>Send er trykket: e-posten står i angrefristen eller sendes (telleren «Fra Claude» går ned med en gang).</summary>
        public static event Action<Kladd>? LagtTilSending;

        /// <summary>«Angre» på sendingen: e-posten sendes ikke likevel.</summary>
        public static event Action<Kladd>? SendingAngret;

        /// <summary>E-posten er levert (eller funnet i Sendt).</summary>
        public static event Action<Kladd>? Levert;

        /// <summary>Sending feilet av en annen grunn enn manglende nett (kladden er åpnet igjen).</summary>
        public static event Action<Kladd, Exception>? SendingFeilet;

        /// <summary>
        /// Starter Utboks-klokka. Det som var på vei ut da Brev ble avsluttet eller krasjet, legges i Utboks
        /// og sendes med en gang (du trykket jo Send).
        /// </summary>
        public static void Start(DispatcherQueue traad)
        {
            if (_traad != null)
            {
                return;
            }
            _traad = traad;
            _utboksKlokke = traad.CreateTimer();
            _utboksKlokke.Interval = TimeSpan.FromMinutes(1);
            _utboksKlokke.IsRepeating = true;
            _utboksKlokke.Tick += (_, _) =>
            {
                _ = ProvUtboksAsync();
                _ = SjekkPlanlagteAsync();
            };
            _ = SjekkPlanlagteAsync();
            _utboksKlokke.Start();

            bool noe = false;
            foreach (Kladd k in KladdLager.Alle.Where(k => k.Status is KladdStatus.Venter or KladdStatus.Sender))
            {
                // Stoppet Brev midt i sendingen, kan e-posten ha kommet fram: sjekk Sendt før den sendes igjen
                if (k.Status == KladdStatus.Sender && !string.IsNullOrWhiteSpace(k.SendId) && !k.Usikker)
                {
                    k.Usikker = true;
                    k.UsikkerFra = k.Endret;
                    k.SendtSjekker = 0;
                    k.SendFeil = "Brev ble avsluttet mens e-posten ble sendt.";
                }
                k.Status = KladdStatus.Utboks;
                KladdLager.Lagre(k, varsle: false);
                noe = true;
            }
            if (noe || KladdLager.Utboks.Count > 0)
            {
                _ = ProvUtboksAsync();
            }
            if (noe)
            {
                // Ikke lenger stille (gjennomgang 21.12.2026): si fra at det som var på vei ut, sendes nå
                traad.TryEnqueue(DispatcherQueuePriority.Low, () =>
                    Varsle?.Invoke(new Varsel("E-post som var på vei ut da Brev ble avsluttet, sendes nå", Sekunder: 10)));
            }
        }

        /// <summary>
        /// Sender med en gang alt som står med «Sender · Angre» (angrefristen hoppes over). Brukes når Brev
        /// avsluttes eller Windows slås av, så e-post Tor har trykket Send på ikke blir liggende
        /// (gjennomgang 21.12.2026). Bare fra vindustråden.
        /// </summary>
        public static void SendAlleNaa()
        {
            foreach (Guid id in Venter.Keys.ToList())
            {
                if (Venter.TryGetValue(id, out DispatcherQueueTimer? klokke))
                {
                    klokke.Stop();
                    Venter.Remove(id);
                }
                if (KladdLager.Finn(id) is Kladd kladd)
                {
                    _ = SendNaaAsync(kladd);
                }
            }
        }

        /// <summary>Sender det som venter, og venter selv til sendingene er ferdige (høyst <paramref name="maks"/>).</summary>
        public static async Task FullforForAvslutningAsync(TimeSpan maks)
        {
            SendAlleNaa();
            DateTime stopp = DateTime.UtcNow + maks;
            while (Sendes.Count > 0 && DateTime.UtcNow < stopp)
            {
                await Task.Delay(200);
            }
        }

        /// <summary>Send er trykket: «Sender · Angre» i noen sekunder, så sendes e-posten.</summary>
        public static void Send(Kladd kladd)
        {
            if (Sendes.Contains(kladd.Id))
            {
                return; // Alt på vei ut
            }
            // Send trykket to ganger: den første klokka stoppes, ellers sendes e-posten to ganger
            // (og Angre stopper bare den siste)
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? gammel))
            {
                gammel.Stop();
                Venter.Remove(kladd.Id);
            }
            kladd.Status = KladdStatus.Venter;
            kladd.Apen = false;
            kladd.SendFeil = null;
            // Sendt fra skrivevinduet: en ny e-post med ny Message-ID (en usikker sending som er åpnet igjen,
            // er Tors ansvar nå – han har fått beskjed om å se i Sendt, se GlemUsikker)
            kladd.SendId = null;
            NullstillUsikker(kladd);
            // Message-ID-en lages alt nå, så «Følg opp» i bobla kan peke på e-posten før den er sendt
            if (Epost.Finn(kladd.KontoId) is Account fraKonto)
            {
                kladd.SendId = MessageComposer.NewMessageId(fraKonto.Email);
            }
            KladdLager.Lagre(kladd);
            LagtTilSending?.Invoke(kladd);

            int sekunder = Math.Clamp(Innstillinger.Felles.AngreSendingSekunder, 0, 60);
            if (sekunder == 5) sekunder = 6; // gammel verdi – valgene er 6/10/20/30 som på iPhone/Mac (16.12.2026)
            if (_traad == null || sekunder == 0)
            {
                _ = SendNaaAsync(kladd);
                return;
            }

            DispatcherQueueTimer klokke = _traad.CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(sekunder);
            klokke.IsRepeating = false;
            klokke.Tick += (_, _) =>
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
                _ = SendNaaAsync(kladd);
            };
            Venter[kladd.Id] = klokke;
            klokke.Start();

            string emne = string.IsNullOrWhiteSpace(kladd.Emne) ? "" : " «" + kladd.Emne.Trim() + "»";
            Varsle?.Invoke(new Varsel("Sender" + emne, () => Angre(kladd), sekunder,
                FolgOpp: Kontohenting.ErInnlogget ? dager => _ = FolgOppAsync(kladd, dager) : null) { Sending = true });
        }

        /// <summary>
        /// «Følg opp» i bobla: påminnelse hvis ingen svarer innen <paramref name="dager"/> dager. Lagres i
        /// brev_oppfolging, den samme som «Påminn meg hvis ingen svarer» på iPhone/Mac.
        /// </summary>
        private static async Task FolgOppAsync(Kladd kladd, int dager, bool stille = false, DateTimeOffset? fra = null)
        {
            try
            {
                EmailAddress? til = kladd.Til.FirstOrDefault() ?? kladd.Kopi.FirstOrDefault();
                Guid id = Guid.NewGuid();
                string sendId = kladd.SendId ?? "";
                if (KladdLager.Finn(kladd.Id) != null)
                {
                    // Ikke levert ennå: angres sendingen, skal påminnelsen bort igjen (se FjernPaaminnelse)
                    FjernPaaminnelse(kladd);
                    kladd.PaaminnelseId = id;
                    KladdLager.Lagre(kladd, varsle: false);
                }
                await Kontohenting.Synk.LagreOppfolgingAsync(id, sendId, kladd.KontoId, kladd.Emne,
                    til?.Display ?? "", til?.Address ?? "", fra ?? DateTimeOffset.Now, (fra ?? DateTimeOffset.Now).AddDays(dager));
                if (KladdLager.Finn(kladd.Id) != null && kladd.PaaminnelseId != id)
                {
                    await PaaminnelseFerdigAsync(id); // sendingen ble angret mens påminnelsen ble lagret
                    return;
                }
                if (stille)
                {
                    return;
                }
                string navn = til?.Display ?? "mottakeren";
                Varsle?.Invoke(new Varsel(dager == 1 ? "Påminner deg i morgen hvis " + navn + " ikke svarer"
                    : "Påminner deg om " + (dager == 7 ? "en uke" : dager + " dager") + " hvis " + navn + " ikke svarer"));
            }
            catch (Exception feil)
            {
                Views.Feilbanner.Vis("Følg opp", feil, () => FolgOppAsync(kladd, dager, stille, fra));
            }
        }

        /// <summary>Sendingen er angret eller feilet: påminnelsen «ingen svar» som alt er lagret for den, tas bort.</summary>
        private static void FjernPaaminnelse(Kladd kladd)
        {
            if (kladd.PaaminnelseId is Guid id)
            {
                kladd.PaaminnelseId = null;
                _ = PaaminnelseFerdigAsync(id);
            }
        }

        private static async Task PaaminnelseFerdigAsync(Guid id)
        {
            try
            {
                await Kontohenting.Synk.RpcAsync("brev_oppfolging_ferdig",
                    new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_id"] = id.ToString("D") });
            }
            catch (Exception feil)
            {
                Views.Feilbanner.Vis("Følg opp: ta bort påminnelsen", feil, () => PaaminnelseFerdigAsync(id));
            }
        }

        /// <summary>Angre i bobla: e-posten sendes ikke, og kladden åpnes igjen.</summary>
        public static void Angre(Kladd kladd)
        {
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            else if (kladd.Status != KladdStatus.Utboks)
            {
                return; // Alt på vei – for sent å angre
            }
            kladd.Status = KladdStatus.Skriver;
            GlemUsikker(kladd);
            FjernPaaminnelse(kladd);
            KladdLager.Lagre(kladd);
            SendingAngret?.Invoke(kladd);
            AapneKladd?.Invoke(kladd);
        }

        /// <summary>Tar kladden ut av Utboks igjen (Fortsett å skrive), så den ikke sendes av seg selv.</summary>
        public static void TaUtAvUtboks(Kladd kladd)
        {
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            // Planlagt på serveren: den må tas tilbake derfra først (TaTilbakePlanlagtAsync), ellers sender serveren den likevel
            if (kladd.Status != KladdStatus.Skriver && kladd.Status != KladdStatus.Planlagt && !Sendes.Contains(kladd.Id))
            {
                kladd.Status = KladdStatus.Skriver;
                GlemUsikker(kladd);
                FjernPaaminnelse(kladd);
                KladdLager.Lagre(kladd);
                // Samtalen («Send og arkiver»), utkastet fra Claude og bilaget skal tilbake der de sto
                SendingAngret?.Invoke(kladd);
            }
        }

        /// <summary>
        /// Kladden tas tilbake til skriving: Brev sjekker ikke lenger Sendt for den. Var sendingen usikker, står
        /// det øverst i skrivevinduet at den kan være sendt.
        /// </summary>
        private static void GlemUsikker(Kladd kladd)
        {
            if (kladd.Usikker)
            {
                kladd.SendFeil = "Sendingen brøt mens e-posten ble levert, så den kan allerede være sendt. Se i Sendt før du sender den på nytt.";
            }
            NullstillUsikker(kladd);
        }

        private static void NullstillUsikker(Kladd kladd)
        {
            kladd.Usikker = false;
            kladd.UsikkerFra = null;
            kladd.SendtSjekker = 0;
        }

        /// <summary>
        /// E-posten kan være sendt, og kontoen lagrer ikke selv kopier i Sendt – da kan ikke Brev finne ut av det, og den
        /// sendes ikke på nytt før du velger det (25.12.2026: før gikk den ut en gang til etter to minutter).
        /// </summary>
        public static bool VenterPaaDeg(Kladd kladd) =>
            kladd.Status == KladdStatus.Utboks && kladd.Usikker && Epost.Finn(kladd.KontoId) is Account { ServerSavesSent: false };

        // Usikre e-poster det alt er sagt fra om i denne økta
        private static readonly HashSet<Guid> UsikkerMeldt = new HashSet<Guid>();

        private static string Usikkertjeneste(Kladd kladd) =>
            "Sending av «" + (string.IsNullOrWhiteSpace(kladd.Emne) ? "uten emne" : kladd.Emne.Trim()) + "»";

        /// <summary>Er kladden på vei ut akkurat nå (kan ikke lenger åpnes for skriving)?</summary>
        public static bool SendesNaa(Kladd kladd) => Sendes.Contains(kladd.Id);

        /// <summary>Sender alt i Utboks (hvert minutt, og med «Send nå»).</summary>
        public static async Task ProvUtboksAsync()
        {
            foreach (Kladd k in KladdLager.Utboks.Where(k => k.Status == KladdStatus.Utboks).ToList())
            {
                // Lista ble laget før forrige sending: er denne sendt («Send nå»), forkastet eller tatt ut
                // av Utboks i mellomtiden, skal den ikke sendes (igjen)
                if (k.Status != KladdStatus.Utboks || KladdLager.Finn(k.Id) == null)
                {
                    continue;
                }
                await SendNaaAsync(k, stille: true);
            }
        }

        /// <summary>Sender kladden nå.</summary>
        /// <param name="stille">Fra Utboks-klokka: ingen ny boble når nettet fortsatt mangler.</param>
        public static async Task SendNaaAsync(Kladd kladd, bool stille = false)
        {
            // Sendt eller forkastet alt (f.eks. «Send nå» fra en meny som var åpen fra før)
            if (KladdLager.Finn(kladd.Id) == null || !Sendes.Add(kladd.Id))
            {
                return;
            }
            // «Send nå» mens «Sender · Angre» står: klokka skal ikke sende den én gang til
            if (Venter.TryGetValue(kladd.Id, out DispatcherQueueTimer? klokke))
            {
                klokke.Stop();
                Venter.Remove(kladd.Id);
            }
            KladdStatus foer = kladd.Status;
            try
            {
                Account? konto = Epost.Finn(kladd.KontoId);
                if (konto == null)
                {
                    kladd.Status = KladdStatus.Skriver;
                    NullstillUsikker(kladd);
                    kladd.SendFeil = "Kontoen e-posten skulle sendes fra, finnes ikke lenger i Brev. Velg en annen konto i Fra.";
                    FjernPaaminnelse(kladd);
                    KladdLager.Lagre(kladd);
                    SendingAngret?.Invoke(kladd);
                    AapneKladd?.Invoke(kladd);
                    return;
                }

                // Kan forrige forsøk ha kommet fram? Da sjekkes Sendt først – aldri sendt blindt på nytt
                if (kladd.Usikker)
                {
                    Sjekk sjekk = await SjekkSendtAsync(kladd, konto, stille);
                    if (sjekk == Sjekk.Vent)
                    {
                        return; // Ligger i Utboks; Utboks-klokka prøver igjen om et minutt
                    }
                    if (sjekk == Sjekk.FantDen)
                    {
                        Logg.Info("Usikker sending fantes i Sendt – regnes som sendt.");
                        await FerdigAsync(kladd, konto, kladd.Til.Concat(kladd.Kopi).Concat(kladd.Blindkopi), "Sendt – fant den i Sendt", lyd: false);
                        return;
                    }
                    if (sjekk == Sjekk.VetIkke && stille)
                    {
                        MeldUsikker(kladd);
                        return; // Ligger i Utboks til du velger
                    }
                    // Ikke i Sendt etter nok sjekker og nok tid: sendes på nytt (med samme Message-ID)
                    Logg.Info("Usikker sending fantes ikke i Sendt – sendes på nytt.");
                    NullstillUsikker(kladd);
                }

                // Samme Message-ID ved alle forsøk, så e-posten kan letes opp i Sendt
                if (string.IsNullOrWhiteSpace(kladd.SendId))
                {
                    kladd.SendId = MessageComposer.NewMessageId(konto.Email);
                }
                kladd.Status = KladdStatus.Sender;
                KladdLager.Lagre(kladd);

                OutgoingMessage melding = await ByggAsync(kladd, konto);
                SendOutcome svar = await Epost.Tjeneste.SendAsync(konto, melding);

                if (!string.IsNullOrEmpty(svar.SentCopyWarning))
                {
                    Logg.Info("Sendt, men ikke lagret i Sendt.");
                }
                await FerdigAsync(kladd, konto, melding.To.Concat(melding.Cc).Concat(melding.Bcc),
                    !string.IsNullOrEmpty(svar.SentCopyWarning) ? svar.SentCopyWarning!
                        : foer == KladdStatus.Utboks ? "Sendt fra Utboks" : "Sendt",
                    lyd: true, sekunder: !string.IsNullOrEmpty(svar.SentCopyWarning) ? 12 : 6);
            }
            catch (MailException feil) when (feil.Kind == MailErrorKind.MaybeSent)
            {
                // Serveren hadde fått innholdet da forbindelsen brøt: kanskje sendt. Ikke send blindt på nytt.
                Logg.Info("Sendingen brøt etter at innholdet var levert – i Utboks, Sendt sjekkes før nytt forsøk.");
                kladd.Status = KladdStatus.Utboks;
                kladd.Usikker = true;
                kladd.UsikkerFra = DateTimeOffset.Now;
                kladd.SendtSjekker = 0;
                kladd.SendFeil = Feiltekst.Norsk(feil);
                KladdLager.Lagre(kladd);
                if (VenterPaaDeg(kladd))
                {
                    MeldUsikker(kladd);
                }
                else
                {
                    Varsle?.Invoke(new Varsel("Sendingen brøt underveis, så Brev vet ikke om e-posten kom fram. Den ligger i Utboks, og Brev sjekker Sendt før den prøves igjen.", Sekunder: 12));
                }
            }
            catch (MailException feil) when (feil.Kind == MailErrorKind.Network)
            {
                Logg.Info("Sending uten nett – lagt i Utboks.");
                bool nyIUtboks = foer != KladdStatus.Utboks;
                kladd.Status = KladdStatus.Utboks;
                kladd.SendFeil = Feiltekst.Norsk(feil);
                KladdLager.Lagre(kladd);
                if (nyIUtboks || !stille)
                {
                    Varsle?.Invoke(new Varsel("Ingen kontakt med e-postserveren. E-posten ligger i Utboks og sendes av seg selv når nettet er tilbake.", Sekunder: 12));
                }
            }
            catch (Exception feil)
            {
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Sending feilet: " + epostfeil.Kind);
                }
                else
                {
                    Logg.Feil("Sende e-post", feil);
                }
                kladd.Status = KladdStatus.Skriver;
                NullstillUsikker(kladd);
                kladd.SendFeil = feil is MailException ? Feiltekst.Norsk(feil) : "E-posten ble ikke sendt – " + Feiltekst.Norsk(feil);
                FjernPaaminnelse(kladd);
                KladdLager.Lagre(kladd);
                AapneKladd?.Invoke(kladd);
                SendingFeilet?.Invoke(kladd, feil);
            }
            finally
            {
                Sendes.Remove(kladd.Id);
            }
        }

        /// <summary>Banneret for en e-post som kanskje er sendt: du velger selv om den skal sendes på nytt.</summary>
        private static void MeldUsikker(Kladd kladd)
        {
            if (!UsikkerMeldt.Add(kladd.Id))
            {
                return;
            }
            Views.Feilbanner.Vis(Usikkertjeneste(kladd), "Kanskje sendt",
                "Forbindelsen brøt mens e-posten ble levert, så den kan være kommet fram. Den ligger i Utboks og sendes ikke på nytt av seg selv. «Prøv igjen» sender den på nytt.",
                () =>
                {
                    UsikkerMeldt.Remove(kladd.Id);
                    return VenterPaaDeg(kladd) ? SendNaaAsync(kladd) : Task.CompletedTask;
                });
        }

        /// <summary>E-posten er sendt (eller funnet i Sendt): kladden slettes, mottakerne huskes, og bobla sier fra.</summary>
        private static async Task FerdigAsync(Kladd kladd, Account konto, IEnumerable<EmailAddress> mottakere, string tekst, bool lyd, int sekunder = 6)
        {
            KladdLager.Slett(kladd);
            if (UsikkerMeldt.Remove(kladd.Id))
            {
                Views.Feilbanner.Skjul(Usikkertjeneste(kladd));
            }
            foreach (EmailAddress a in mottakere)
            {
                Adressebok.LeggSendt(a.Name, a.Address, DateTimeOffset.Now);
            }
            if (lyd)
            {
                SpillSendtLyd();
            }
            // «Påminn hvis ingen svarer» fra arket Sending: lagres først nå, så en e-post som aldri gikk, ikke gir påminnelse
            // (har du alt valgt «Følg opp» i bobla, gjelder den)
            if (kladd.PaaminnDager > 0 && kladd.PaaminnelseId == null && Kontohenting.ErInnlogget)
            {
                _ = FolgOppAsync(kladd, kladd.PaaminnDager, stille: true);
                tekst += kladd.PaaminnDager == 1 ? " · påminner deg i morgen uten svar" : " · påminner deg om " + kladd.PaaminnDager + " dager uten svar";
            }
            Varsle?.Invoke(new Varsel(tekst, Sekunder: sekunder));
            Levert?.Invoke(kladd);
            // Bilag til Fiken: merkes som sendt i databasen først når det er levert, så iPhone og Mac også ser det
            if (!string.IsNullOrWhiteSpace(kladd.FikenNokkel))
            {
                _ = MerkSendtTilFikenAsync(kladd.FikenNokkel!);
            }

            // Svaret er levert: originalen merkes som besvart på serveren (som iPhone/Mac). Stille ved feil –
            // er originalen arkivert imens, finnes den ikke lenger der den lå.
            if ((kladd.Type is KladdType.Svar or KladdType.SvarAlle)
                && kladd.Original is MessageSummary original
                && Epost.Finn(original.AccountId) is Account originalKonto)
            {
                try
                {
                    await Epost.Tjeneste.SetAnsweredAsync(originalKonto, original);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Merke originalen som besvart", feil);
                }
            }

            // Hos kontoen kladden ligger, ikke den i Fra: er Fra byttet, er nummeret en annen kladd der (25.12.2026)
            if (kladd.ServerKladd is MessageSummary kopi && Epost.Finn(kopi.AccountId) is Account kopiKonto)
            {
                try
                {
                    await Epost.Tjeneste.DeleteAsync(kopiKonto, kopi);
                }
                catch (Exception feil)
                {
                    Logg.Feil("Slette kladden på serveren etter sending", feil);
                }
            }
        }

        /// <summary>brev_fiken_sendt_merk: bilaget er levert til Fiken. Stille ved feil (står i loggen og app_feil).</summary>
        private static async Task MerkSendtTilFikenAsync(string nokkel)
        {
            try
            {
                await Kontohenting.Synk.RpcAsync("brev_fiken_sendt_merk", new System.Text.Json.Nodes.JsonObject { ["p_nokkel"] = nokkel });
            }
            catch (Exception feil)
            {
                Logg.Feil("Merke bilaget som sendt", feil);
                Feillogg.Send("Send bilag", "Bilaget er sendt, men ble ikke merket som sendt i databasen: " + Feiltekst.Norsk(feil),
                    new Dictionary<string, string> { ["feil"] = feil.ToString() });
            }
        }

        private enum Sjekk
        {
            /// <summary>E-posten ligger i Sendt – den er sendt.</summary>
            FantDen,

            /// <summary>Ikke avgjort ennå (for tidlig, eller Sendt kunne ikke sjekkes) – prøv igjen om et minutt.</summary>
            Vent,

            /// <summary>Ikke i Sendt etter minst to sjekker og minst to minutter – send på nytt.</summary>
            SendPaaNytt,

            /// <summary>Ikke i Sendt, men det er Brev selv som legger kopien der for denne kontoen – det sier ingenting.</summary>
            VetIkke,
        }

        /// <summary>
        /// Leter etter den usikre e-posten i Sendt (på Message-ID, via kontoens vanlige IMAP-forbindelse og sperre).
        /// «Ikke sendt» avgjøres først etter minst <see cref="SendtSjekkerFoerNyttForsok"/> sjekker og
        /// <see cref="SendtVent"/> etter bruddet, siden Gmail kan bruke litt tid før den dukker opp i Sendt.
        /// Kan ikke Sendt sjekkes (uten nett o.l.), venter den – den sendes aldri blindt.
        /// </summary>
        private static async Task<Sjekk> SjekkSendtAsync(Kladd kladd, Account konto, bool stille)
        {
            if (string.IsNullOrWhiteSpace(kladd.SendId))
            {
                return Sjekk.SendPaaNytt; // Ingen Message-ID å lete etter (lagret av en eldre Brev)
            }
            DateTimeOffset fra = kladd.UsikkerFra ?? kladd.Endret;
            if (konto.ServerSavesSent)
            {
                kladd.SendFeil = SjekkerSendt;
                KladdLager.Lagre(kladd);
            }

            bool funnet;
            try
            {
                funnet = await Epost.Tjeneste.IsInSentAsync(konto, kladd.SendId!, fra);
            }
            catch (Exception feil)
            {
                if (feil is MailException epostfeil)
                {
                    Logg.Info("Fikk ikke sjekket Sendt: " + epostfeil.Kind);
                }
                else
                {
                    Logg.Feil("Sjekke Sendt før nytt forsøk", feil);
                }
                kladd.SendFeil = "Fikk ikke sjekket Sendt, så e-posten venter (den sendes ikke på nytt før Sendt er sjekket): " + Feiltekst.Norsk(feil);
                KladdLager.Lagre(kladd);
                if (!stille)
                {
                    Varsle?.Invoke(new Varsel("Fikk ikke sjekket Sendt – prøver igjen om et minutt.", Sekunder: 8));
                }
                return Sjekk.Vent;
            }

            if (funnet)
            {
                return Sjekk.FantDen;
            }
            if (!konto.ServerSavesSent)
            {
                return Sjekk.VetIkke;
            }
            kladd.SendtSjekker++;
            if (kladd.SendtSjekker < SendtSjekkerFoerNyttForsok || DateTimeOffset.Now - fra < SendtVent)
            {
                kladd.SendFeil = SjekkerSendt + " – ikke funnet ennå, sjekker igjen om et minutt.";
                KladdLager.Lagre(kladd);
                if (!stille)
                {
                    Varsle?.Invoke(new Varsel(SjekkerSendt + " – sjekker igjen om et minutt.", Sekunder: 8));
                }
                return Sjekk.Vent;
            }
            return Sjekk.SendPaaNytt;
        }

        // =====================================================================
        // Bygge e-posten
        // =====================================================================

        /// <summary>
        /// Gjør kladden om til en e-post: teksten din som HTML (fet, kursiv, lister, lenker) og ren tekst,
        /// signaturen, sitatet under (når det ikke er fjernet), vedleggene og svar-hodene (In-Reply-To/References).
        /// </summary>
        public static async Task<OutgoingMessage> ByggAsync(Kladd kladd, Account konto)
        {
            var vedlegg = new List<OutgoingAttachment>();
            foreach (KladdVedlegg v in kladd.Vedlegg)
            {
                // Et bilde som er tatt ut av teksten igjen, sendes ikke (men et bilde skrivefeltet ikke kunne vise, blir vedlegg)
                bool iTeksten = v.InniTeksten != null && (kladd.Html ?? "").Contains("cid:" + v.InniTeksten, StringComparison.Ordinal);
                if (v.InniTeksten != null && !iTeksten && !v.IkkeVist)
                {
                    continue;
                }
                string sti = KladdLager.VedleggsSti(kladd, v);
                if (!File.Exists(sti))
                {
                    throw new MailException(MailErrorKind.InvalidMessage,
                        "Vedlegget «" + v.Navn + "» finnes ikke lenger på PC-en. Fjern det og legg det ved på nytt.", konto.Id);
                }
                vedlegg.Add(new OutgoingAttachment(v.Navn, v.Type, await File.ReadAllBytesAsync(sti), iTeksten ? v.InniTeksten : null));
            }
            return Bygg(kladd, konto, vedlegg);
        }

        /// <summary>Selve oppbyggingen (uten fillesing).</summary>
        public static OutgoingMessage Bygg(Kladd kladd, Account konto, IReadOnlyList<OutgoingAttachment> vedlegg)
        {
            string tekst = (kladd.Tekst ?? "").Replace("\r\n", "\n").Replace('\r', '\n').TrimEnd();
            string html = string.IsNullOrWhiteSpace(kladd.Html) ? MessageComposer.TextToHtml(tekst) : kladd.Html;
            IEnumerable<string> egne = Epost.Alle.Select(k => k.Email).Where(e => !string.IsNullOrWhiteSpace(e));

            MessageBody? sitat = null;
            if (!kladd.SitatFjernet && kladd.Original != null
                && (!string.IsNullOrWhiteSpace(kladd.OriginalHtml) || !string.IsNullOrWhiteSpace(kladd.OriginalTekst)))
            {
                sitat = new MessageBody { Html = kladd.OriginalHtml, Text = kladd.OriginalTekst };
            }

            OutgoingMessage melding;
            if (kladd.Original != null && kladd.Type is KladdType.Svar or KladdType.SvarAlle)
            {
                melding = MessageComposer.CreateReply(konto, kladd.Original, sitat, kladd.Type == KladdType.SvarAlle, egne, Merke);
            }
            else if (kladd.Original != null && kladd.Type == KladdType.Videresend && sitat != null)
            {
                melding = MessageComposer.CreateForward(konto, kladd.Original, sitat, Merke);
            }
            else
            {
                melding = MessageComposer.CreateNew(konto);
            }

            string tekstdel = string.IsNullOrEmpty(melding.TextBody) || !melding.TextBody.Contains(Merke, StringComparison.Ordinal)
                ? tekst
                : melding.TextBody.Replace(Merke, tekst);
            string htmldel = kladd.HelHtml && !string.IsNullOrWhiteSpace(kladd.Html) ? kladd.Html
                : !string.IsNullOrEmpty(melding.HtmlBody) && melding.HtmlBody!.Contains(Merke, StringComparison.Ordinal)
                ? melding.HtmlBody.Replace(Merke, html)
                : "<div style=\"" + Skrift + "\">" + html + "</div>";

            return melding with
            {
                From = new EmailAddress(konto.DisplayName, konto.Email),
                To = kladd.Til.ToList(),
                Cc = kladd.Kopi.ToList(),
                Bcc = kladd.Blindkopi.ToList(),
                Subject = kladd.Emne.Trim(),
                TextBody = tekstdel,
                HtmlBody = htmldel,
                Attachments = vedlegg,
                // Kladd fra serveren: svaret skal fortsatt høre til samtalen
                InReplyTo = melding.InReplyTo ?? kladd.SvarPaa,
                References = melding.References.Count > 0 || kladd.Referanser == null ? melding.References : kladd.Referanser,
                MessageId = kladd.SendId,
                Important = kladd.Viktig,
                ReadReceipt = kladd.Lesekvittering,
                ExtraHeaders = kladd.Hoder,
            };
        }

        // =====================================================================
        // Lyd
        // =====================================================================

        private const uint SND_ASYNC = 0x0001;
        private const uint SND_NODEFAULT = 0x0002;
        private const uint SND_ALIAS = 0x00010000;

        [DllImport("winmm.dll", CharSet = CharSet.Unicode, SetLastError = false)]
        private static extern bool PlaySound(string? pszSound, IntPtr hmod, uint fdwSound);

        /// <summary>Windows' egen varsellyd når e-posten faktisk er sendt (som Brev på iPhone og Mac).</summary>
        private static void SpillSendtLyd()
        {
            try
            {
                PlaySound("Notification.Default", IntPtr.Zero, SND_ALIAS | SND_ASYNC | SND_NODEFAULT);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lyd ved sending", feil);
            }
        }
    }
}
