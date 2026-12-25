using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// «Send senere» (som Brev på iPhone og Mac): e-posten lastes opp til brev_planlagt, og serveren sender den når
    /// tiden kommer – også når PC-en er av. Kladden står i Utboks så lenge («Sendes i morgen 08:00»). «Send nå»,
    /// «Skriv videre» og «Forkast» tar den først tilbake fra serveren, så den aldri går ut to ganger.
    /// Virker bare for kontoer som er hentet fra iPhone (serveren må ha innloggingen til kontoen).
    /// </summary>
    public static partial class Utsending
    {
        private static bool _sjekkerPlanlagte;

        /// <summary>Kan denne kontoen sende senere? Ellers en kort grunn som vises i arket Sending.</summary>
        public static string? HvorforIkkeSenere(Account? konto) =>
            konto == null ? "Velg en konto i Fra først."
            : !Kontohenting.ErInnlogget ? "Logg inn og hent kontoene for å sende senere."
            : !konto.FraServer ? "Send senere virker for kontoer som er hentet fra iPhone."
            : null;

        /// <summary>Laster e-posten opp til serveren, som sender den <paramref name="tid"/>. «Angre» i bobla tar den tilbake.</summary>
        public static async Task PlanleggAsync(Kladd kladd, DateTimeOffset tid)
        {
            if (KladdLager.Finn(kladd.Id) == null || !Sendes.Add(kladd.Id))
            {
                return;
            }
            Guid id = Guid.NewGuid();
            bool lastetOpp = false;
            try
            {
                Account konto = Epost.Finn(kladd.KontoId)
                    ?? throw new InvalidOperationException("Kontoen e-posten skulle sendes fra, finnes ikke lenger i Brev.");
                kladd.SendId = MessageComposer.NewMessageId(konto.Email);
                NullstillUsikker(kladd);
                kladd.SendFeil = null;
                kladd.Apen = false;
                OutgoingMessage melding = await ByggAsync(kladd, konto);
                string raa = MessageComposer.BuildRaw(melding);
                lastetOpp = true;
                await Kontohenting.Synk.PlanleggAsync(id, konto.Id, tid, konto.SmtpHost, konto.SmtpPort, konto.Email,
                    melding.To.Concat(melding.Cc).Concat(melding.Bcc).Select(a => a.Address), raa, kladd.SendId, kladd.Emne.Trim(),
                    !konto.ServerSavesSent);
                Planlagt(kladd, id, tid, usikker: false);
            }
            catch (Exception feil)
            {
                Logg.Feil("Send senere", feil);
                // Svaret kan ha blitt borte etter at serveren tok imot e-posten. Da må den ikke tilbake i Kladd og
                // sendes en gang til (25.12.2026): slå opp raden først.
                bool? paaServeren = lastetOpp ? await FinnesPlanlagtAsync(id) : false;
                if (paaServeren != false)
                {
                    Planlagt(kladd, id, tid, usikker: paaServeren == null);
                    return;
                }
                kladd.Status = KladdStatus.Skriver;
                kladd.SendSenere = null;
                kladd.PlanlagtId = null;
                kladd.SendFeil = "E-posten ble ikke lagt til sending senere – " + Feiltekst.Norsk(feil);
                KladdLager.Lagre(kladd);
                AapneKladd?.Invoke(kladd);
                Views.Feilbanner.Vis("Send senere", feil);
            }
            finally
            {
                Sendes.Remove(kladd.Id);
            }
        }

        private static void Planlagt(Kladd kladd, Guid id, DateTimeOffset tid, bool usikker)
        {
            kladd.Status = KladdStatus.Planlagt;
            kladd.SendSenere = tid;
            kladd.PlanlagtId = id;
            kladd.PlanlagtUsikker = usikker;
            KladdLager.Lagre(kladd);
            LagtTilSending?.Invoke(kladd);
            if (kladd.PaaminnDager > 0)
            {
                _ = FolgOppAsync(kladd, kladd.PaaminnDager, stille: true, fra: tid);
            }
            Varsle?.Invoke(usikker
                ? new Varsel("Nettet falt ut, så Brev vet ikke om e-posten er planlagt. Den ligger i Utboks, og Brev sjekker når nettet er tilbake.", Sekunder: 12)
                : new Varsel("Sendes " + Utsatt.Beskriv(tid) + " – ligger i Utboks", () => _ = AngrePlanlagtAsync(kladd), 8));
        }

        /// <summary>Ligger den planlagte e-posten på serveren? null = fikk ikke svar.</summary>
        private static async Task<bool?> FinnesPlanlagtAsync(Guid id)
        {
            await Task.Delay(TimeSpan.FromSeconds(2)); // det som var på vei, rekker å lande
            try
            {
                return (await Kontohenting.Synk.PlanlagtStatusAsync(new[] { id })).ContainsKey(id);
            }
            catch (Exception feil)
            {
                Logg.Feil("Slå opp planlagt e-post", feil);
                return null;
            }
        }

        /// <summary>Angre i bobla: e-posten tas tilbake fra serveren og åpnes i skrivevinduet igjen.</summary>
        private static async Task AngrePlanlagtAsync(Kladd kladd)
        {
            if (await TaTilbakePlanlagtAsync(kladd))
            {
                AapneKladd?.Invoke(kladd);
            }
        }

        /// <summary>
        /// Tar en planlagt e-post tilbake fra serveren, så den kan skrives videre på, sendes nå eller forkastes.
        /// True = kladden er tilbake som vanlig kladd (eller var ikke planlagt). False = den er alt sendt, eller
        /// serveren svarte ikke – da er ingenting endret, og bobla eller banneret sier hvorfor.
        /// </summary>
        public static async Task<bool> TaTilbakePlanlagtAsync(Kladd kladd)
        {
            if (kladd.Status != KladdStatus.Planlagt)
            {
                return true;
            }
            try
            {
                if (kladd.PlanlagtId is Guid id && !await Kontohenting.Synk.PlanlagtAvbrytAsync(id)
                    // Kom den aldri fram til serveren, er det ingenting å ta tilbake
                    && !(kladd.PlanlagtUsikker && !(await Kontohenting.Synk.PlanlagtStatusAsync(new[] { id })).ContainsKey(id)))
                {
                    Varsle?.Invoke(new Varsel("E-posten er allerede sendt (eller sendes akkurat nå)", Sekunder: 8));
                    _ = SjekkPlanlagteAsync();
                    return false;
                }
            }
            catch (Exception feil)
            {
                Views.Feilbanner.Vis("Send senere", feil, () => TaTilbakePlanlagtAsync(kladd));
                return false;
            }
            kladd.Status = KladdStatus.Skriver;
            kladd.SendSenere = null;
            kladd.PlanlagtId = null;
            kladd.PlanlagtUsikker = false;
            FjernPaaminnelse(kladd);
            KladdLager.Lagre(kladd);
            SendingAngret?.Invoke(kladd);
            return true;
        }

        /// <summary>«Send nå» på en planlagt e-post: tas tilbake fra serveren og sendes herfra, med «Sender · Angre» som vanlig.</summary>
        public static async Task SendPlanlagtNaaAsync(Kladd kladd)
        {
            if (await TaTilbakePlanlagtAsync(kladd))
            {
                Send(kladd);
            }
        }

        /// <summary>«Send alle nå» i Utboks: alt som venter på nett, prøves med en gang. Planlagt e-post venter til sin tid.</summary>
        public static Task SendAltIUtboksNaaAsync() => ProvUtboksAsync();

        /// <summary>Hvert minutt: har serveren sendt noe av det som var planlagt? Da er det ferdig her også.</summary>
        public static async Task SjekkPlanlagteAsync()
        {
            if (_sjekkerPlanlagte || !Kontohenting.ErInnlogget)
            {
                return;
            }
            List<Kladd> planlagte = KladdLager.Alle.Where(k => k.Status == KladdStatus.Planlagt && k.PlanlagtId != null).ToList();
            if (planlagte.Count == 0)
            {
                return;
            }
            _sjekkerPlanlagte = true;
            try
            {
                Dictionary<Guid, (string Status, string? Feil)> svar =
                    await Kontohenting.Synk.PlanlagtStatusAsync(planlagte.Select(k => k.PlanlagtId!.Value));
                foreach (Kladd kladd in planlagte)
                {
                    if (kladd.Status != KladdStatus.Planlagt || KladdLager.Finn(kladd.Id) == null || kladd.PlanlagtId is not Guid id)
                    {
                        continue;
                    }
                    if (!svar.TryGetValue(id, out (string Status, string? Feil) rad))
                    {
                        // Raden finnes ikke lenger (tatt bort et annet sted): kladden tilbake i Kladd, ingenting er sendt herfra
                        TilbakeIKladd(kladd, kladd.PlanlagtUsikker
                            ? "Serveren fikk ikke e-posten, så den er ikke planlagt. Den ligger i Kladd."
                            : "Den planlagte sendingen finnes ikke lenger på serveren. E-posten ligger i Kladd.");
                        continue;
                    }
                    if (kladd.PlanlagtUsikker)
                    {
                        kladd.PlanlagtUsikker = false; // den kom fram
                        KladdLager.Lagre(kladd);
                    }
                    if (rad.Status == "sendt" && Epost.Finn(kladd.KontoId) is Account konto)
                    {
                        kladd.PaaminnDager = 0; // Påminnelsen ble lagret da e-posten ble planlagt
                        await FerdigAsync(kladd, konto, kladd.Til.Concat(kladd.Kopi).Concat(kladd.Blindkopi), "Sendt som planlagt", lyd: false);
                    }
                    else if (rad.Status == "feil")
                    {
                        TilbakeIKladd(kladd, "Serveren fikk ikke sendt den planlagte e-posten: " + (rad.Feil ?? "ukjent feil") + ". Den ligger i Kladd.");
                    }
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Sjekke planlagt e-post", feil); // Stille: prøves igjen om et minutt
            }
            finally
            {
                _sjekkerPlanlagte = false;
            }
        }

        private static void TilbakeIKladd(Kladd kladd, string hvorfor)
        {
            kladd.Status = KladdStatus.Skriver;
            kladd.SendSenere = null;
            kladd.PlanlagtId = null;
            kladd.PlanlagtUsikker = false;
            kladd.SendFeil = hvorfor;
            FjernPaaminnelse(kladd);
            KladdLager.Lagre(kladd);
            SendingAngret?.Invoke(kladd);
            Views.Feilbanner.Vis("Send senere", "Planlagt", hvorfor);
        }
    }
}
