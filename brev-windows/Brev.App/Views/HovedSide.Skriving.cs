using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;

namespace Brev.Win.Views
{
    /// <summary>
    /// Hovedsiden: skriving – Ny e-post, Svar, Svar alle, Videresend, kladder og Utboks.
    /// Selve skrivevinduet er <see cref="Skrivevindu"/>; sendingen er <see cref="Utsending"/>.
    /// </summary>
    public sealed partial class HovedSide
    {
        /// <summary>
        /// Ny e-post (C, Ctrl+N eller den blå knappen) står alltid fra kasserer-kontoen, uansett hvilken postkasse som
        /// vises (som iPhone/Mac, Tor 16.12.2026: «standard avsender må alltid være kasserer»). Finnes den ikke: kontoen i
        /// postkassen som vises, ellers den første. Svar går fortsatt fra kontoen e-posten kom til.
        /// </summary>
        internal void NyEpost()
        {
            Account? konto = Epost.Alle.FirstOrDefault(k => k.Email.StartsWith("kasserer@", StringComparison.OrdinalIgnoreCase))
                ?? (_postkasse.KontoId is Guid id ? Epost.Finn(id) : null) ?? Epost.Alle.FirstOrDefault();
            if (konto == null)
            {
                InnstillingerVindu.Vis(InnstillingerDel.Kontoer, leggTil: true);
                return;
            }
            Skrivevindu.Aapne(new Kladd { KontoId = konto.Id, Type = KladdType.Ny });
        }

        /// <summary>
        /// Svar, Svar alle eller Videresend: fra kontoen e-posten kom til, med originalen sitert under teksten.
        /// Ved videresending følger vedleggene med (de hentes først og kan fjernes i skrivevinduet).
        /// </summary>
        internal async Task SkrivSvarAsync(EpostRad rad, KladdType type, string? tekst = null)
        {
            // Dobbelttrykk på Svar mens originalen hentes skal ikke gi to skrivevinduer (gjennomgang 21.12.2026)
            if (_skriverSvar)
            {
                return;
            }
            _skriverSvar = true;
            try
            {
                await SkrivSvarUtenSperreAsync(rad, type, tekst);
            }
            finally
            {
                _skriverSvar = false;
            }
        }

        private bool _skriverSvar;

        private async Task SkrivSvarUtenSperreAsync(EpostRad rad, KladdType type, string? tekst)
        {
            if (KladdLager.ErLokal(rad.Epost))
            {
                return;
            }
            Account? konto = Epost.Finn(rad.Epost.AccountId) ?? Epost.Alle.FirstOrDefault();
            if (konto == null)
            {
                return;
            }

            MessageBody? innhold = Leseren.Innhold(rad.Id) ?? Lesevindu.Innhold(rad.Id);
            if (innhold == null)
            {
                try
                {
                    VisBoble("Henter e-posten du svarer på", angre: false);
                    innhold = await Epost.Tjeneste.FetchBodyAsync(konto, rad.Epost);
                    Boble.Skjul();
                }
                catch (Exception feil)
                {
                    Boble.Skjul();
                    // Feilbanneret (Tor 13.12.2026); svaret åpnes likevel, bare uten sitat
                    Feilbanner.Vis("Svar: henting av originalen (blir ikke sitert)", feil);
                }
            }

            IEnumerable<string> egne = Epost.Alle.Select(k => k.Email).Where(e => !string.IsNullOrWhiteSpace(e));
            OutgoingMessage mal = type == KladdType.Videresend
                ? MessageComposer.CreateForward(konto, rad.Epost, innhold)
                : MessageComposer.CreateReply(konto, rad.Epost, innhold, type == KladdType.SvarAlle, egne);

            var kladd = new Kladd
            {
                KontoId = konto.Id,
                Type = type,
                Til = mal.To.ToList(),
                Kopi = mal.Cc.ToList(),
                Emne = mal.Subject,
                Original = rad.Epost,
                OriginalHtml = innhold?.Html,
                OriginalTekst = innhold == null ? null : MessageComposer.QuoteText(innhold),
                // Stemmeknappen: teksten Claude skrev ut fra det du sa
                Tekst = tekst ?? "",
            };

            if (type == KladdType.Videresend && innhold != null && innhold.Attachments.Count > 0)
            {
                foreach (AttachmentInfo vedlegg in innhold.Attachments)
                {
                    try
                    {
                        byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                        kladd.Vedlegg.Add(await KladdLager.LeggVedAsync(kladd, vedlegg.Name, data, vedlegg.ContentType));
                    }
                    catch (Exception feil)
                    {
                        Feilbanner.Vis("Videresending: vedlegget «" + vedlegg.Name + "» er ikke lagt ved", feil);
                    }
                }
            }
            Skrivevindu.Aapne(kladd);
        }

        /// <summary>Åpner kladden i skrivevinduet igjen (Kladd, Utboks, Angre, sending som feilet).</summary>
        internal void FortsettKladd(Kladd kladd)
        {
            if (Utsending.SendesNaa(kladd))
            {
                VisBoble("E-posten sendes akkurat nå", angre: false);
                return;
            }
            if (kladd.Status == KladdStatus.Planlagt)
            {
                _ = FortsettPlanlagtAsync(kladd); // Tas tilbake fra serveren først, så den ikke sendes mens Tor skriver
                return;
            }
            Utsending.TaUtAvUtboks(kladd);
            Skrivevindu.Aapne(kladd);
        }

        private async Task FortsettPlanlagtAsync(Kladd kladd)
        {
            if (await Utsending.TaTilbakePlanlagtAsync(kladd))
            {
                Skrivevindu.Aapne(kladd);
            }
        }

        /// <summary>
        /// En kladd fra Kladd-mappa på serveren: teksten, mottakerne og vedleggene hentes inn i skrivevinduet.
        /// Den på serveren slettes når e-posten er sendt.
        /// </summary>
        private async Task FortsettServerkladdAsync(EpostRad rad)
        {
            Kladd? finnes = KladdLager.Alle.FirstOrDefault(k => k.ServerKladd?.Id == rad.Id);
            if (finnes != null)
            {
                FortsettKladd(finnes);
                return;
            }
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            if (konto == null || !_apnerServerkladd.Add(rad.Id))
            {
                return; // Alt på vei opp (dobbeltklikk): ikke to skrivevinduer på samme kladd
            }
            try
            {
                // Hele kladden, ikke bare det leseren viser: blindkopi, svarhodene, HTML-en og bildene skal med videre
                Kladdinnhold innhold = await Epost.Tjeneste.FetchDraftAsync(konto, rad.Epost);
                var kladd = new Kladd
                {
                    KontoId = konto.Id,
                    Type = KladdType.Ny,
                    Til = innhold.To.ToList(),
                    Kopi = innhold.Cc.ToList(),
                    Blindkopi = innhold.Bcc.ToList(),
                    Emne = rad.Epost.Subject.Length > 0 ? rad.Epost.Subject : rad.Epost.RawSubject,
                    Tekst = MessageComposer.UtenGoogleOmdirigering(MessageComposer.QuoteText(new MessageBody { Html = innhold.Html, Text = innhold.Text })),
                    Signatur = "", // Signaturen står alt i teksten
                    ServerKladd = rad.Epost,
                    Urort = true,
                    ServerHtml = innhold.Html,
                    SvarPaa = innhold.InReplyTo,
                    Referanser = innhold.References.ToList(),
                    Viktig = innhold.Important,
                    Lesekvittering = innhold.ReadReceipt,
                    Hoder = innhold.ExtraHeaders.Count > 0 ? new Dictionary<string, string>(innhold.ExtraHeaders) : null,
                };
                var bilder = new Dictionary<string, RtfBilde>(StringComparer.Ordinal);
                foreach (OutgoingAttachment vedlegg in innhold.Attachments)
                {
                    KladdVedlegg lagt = await KladdLager.LeggVedAsync(kladd, vedlegg.FileName, vedlegg.Data, vedlegg.ContentType);
                    kladd.Vedlegg.Add(lagt);
                    if (vedlegg.ContentId == null)
                    {
                        continue;
                    }
                    lagt.InniTeksten = vedlegg.ContentId;
                    if (vedlegg.ContentType is not ("image/png" or "image/jpeg") || Bildemaal.Les(vedlegg.Data) is not (int bredde, int hoyde))
                    {
                        lagt.IkkeVist = true;
                        continue;
                    }
                    // Hvert bilde i kladden har sin egen størrelse – slik kjennes det igjen i teksten (se RikTekst)
                    int vis = Math.Min(HtmlTilRtf.OppgittBredde(innhold.Html ?? "", vedlegg.ContentId) ?? bredde, 560);
                    int visHoyde = Math.Max(1, (int)Math.Round((double)hoyde * vis / bredde));
                    while (visHoyde > 1 && bilder.Values.Any(b => b.Bredde == vis && b.Hoyde == visHoyde))
                    {
                        visHoyde--;
                    }
                    lagt.Bredde = vis;
                    lagt.Hoyde = visHoyde;
                    bilder[vedlegg.ContentId] = new RtfBilde(vedlegg.Data, vedlegg.ContentType, vis, visHoyde);
                }
                try
                {
                    kladd.Rtf = HtmlTilRtf.Lag(innhold.Html, bilder) ?? "";
                }
                catch (Exception feil)
                {
                    Logg.Feil("Gjøre kladden fra serveren om til formatert tekst", feil); // Da vises den som ren tekst
                }
                Skrivevindu.Aapne(kladd);
            }
            catch (Exception feil)
            {
                VisHandlingsfeil("Åpne kladden", feil);
            }
            finally
            {
                _apnerServerkladd.Remove(rad.Id);
            }
        }

        /// <summary>Kladder fra serveren som hentes akkurat nå.</summary>
        private readonly HashSet<string> _apnerServerkladd = new HashSet<string>(StringComparer.Ordinal);

        /// <summary>
        /// Forkast: kladden slettes og vinduet lukkes med en gang, uten spørsmål. «Angre» i bobla (eller Ctrl+Z)
        /// legger den tilbake, med vedleggene.
        /// </summary>
        internal void ForkastKladd(Kladd kladd) => _ = ForkastKladdAsync(kladd);

        /// <summary>Skrivevinduet er lukket med X: «Kladd lagret» med «Forkast» i bobla (som iPhone og Mac).</summary>
        internal void VisKladdLagret(Kladd kladd)
        {
            string emne = string.IsNullOrWhiteSpace(kladd.Emne) ? "" : " «" + kladd.Emne.Trim() + "»";
            Boble.Vis("Kladd lagret" + emne, () => ForkastKladd(kladd), 6, "Forkast");
        }

        private async Task ForkastKladdAsync(Kladd kladd)
        {
            if (Utsending.SendesNaa(kladd))
            {
                VisBoble("E-posten sendes akkurat nå", angre: false);
                return;
            }
            // Planlagt («Send senere»): tas tilbake fra serveren før den forkastes. Er den alt sendt, står det i bobla.
            if (!await Utsending.TaTilbakePlanlagtAsync(kladd))
            {
                return;
            }
            Utsending.TaUtAvUtboks(kladd);
            bool varApen = Skrivevindu.LukkUtenLagring(kladd.Id);
            Dictionary<string, byte[]> filer = await KladdLager.LesVedleggAsync(kladd);
            KladdLager.Slett(kladd);

            Boble.Vis("Kladden er forkastet", () =>
            {
                KladdLager.SkrivVedlegg(kladd, filer);
                kladd.Status = KladdStatus.Skriver;
                KladdLager.Lagre(kladd);
                if (varApen)
                {
                    Skrivevindu.Aapne(kladd);
                }
            }, 10);
            _ = Serverkladd.SlettEtterAngreAsync(kladd, 10);
        }

        // ---- «Fra Claude»: telleren og poengene når et utkast sendes (som iPhone/Mac 18.12.2026) ----

        /// <summary>Utkast fra Claude som er på vei ut: kladdens id → utkastet og plassen det hadde i lista.</summary>
        private readonly Dictionary<Guid, (ClaudeUtkastRad Utkast, int Plass)> _claudeSendes = new Dictionary<Guid, (ClaudeUtkastRad Utkast, int Plass)>();

        /// <summary>Send er trykket på et utkast fra Claude: ut av lista og telleren med en gang, før angrefristen er ute.</summary>
        private void ClaudeUtkastSendes(Kladd kladd)
        {
            if (_claudeSendes.ContainsKey(kladd.Id) || kladd.ServerKladd is not MessageSummary serverkladd)
            {
                return;
            }
            string konto = Epost.Finn(kladd.KontoId)?.Email ?? "";
            List<ClaudeUtkastRad> liste = _claudeUtkast.ToList();
            int plass = liste.FindIndex(u => u.Passer(konto, serverkladd));
            if (plass < 0)
            {
                return;
            }
            _claudeSendes[kladd.Id] = (liste[plass], plass);
            liste.RemoveAt(plass);
            _claudeUtkast = liste;
            OppdaterFraClaudePunkt();
            if (_postkasse.Type == PostkasseType.FraClaude)
            {
                VisListe();
            }
        }

        /// <summary>«Angre» på sendingen: utkastet tilbake på samme plass.</summary>
        private void ClaudeUtkastAngret(Kladd kladd)
        {
            if (!_claudeSendes.Remove(kladd.Id, out (ClaudeUtkastRad Utkast, int Plass) sendes))
            {
                return;
            }
            List<ClaudeUtkastRad> liste = _claudeUtkast.ToList();
            if (!liste.Any(u => u.Id == sendes.Utkast.Id))
            {
                liste.Insert(Math.Min(sendes.Plass, liste.Count), sendes.Utkast);
            }
            _claudeUtkast = liste;
            OppdaterFraClaudePunkt();
            if (_postkasse.Type == PostkasseType.FraClaude)
            {
                VisListe();
            }
        }

        /// <summary>Utkastet er levert: ferdig på alle enhetene, og 10 poeng som for et svar (Tor 18.12.2026).</summary>
        private void ClaudeUtkastLevert(Kladd kladd)
        {
            if (_claudeSendes.Remove(kladd.Id, out (ClaudeUtkastRad Utkast, int Plass) sendes))
            {
                _ = ClaudeUtkastFerdigAsync(kladd, sendes.Utkast);
            }
        }

        private static async Task ClaudeUtkastFerdigAsync(Kladd kladd, ClaudeUtkastRad utkast)
        {
            try
            {
                await Kontohenting.Synk.ClaudeUtkastFerdigAsync(utkast.Id);
                EmailAddress? til = kladd.Til.FirstOrDefault() ?? kladd.Kopi.FirstOrDefault();
                string emne = string.IsNullOrWhiteSpace(kladd.Emne) ? "(uten emne)" : kladd.Emne.Trim();
                await Kontohenting.Synk.PoengAsync("svar", kladd.SendId, "Sendte " + (til?.Display ?? "") + ": " + emne);
            }
            catch (Exception feil)
            {
                // Stille: e-posten er sendt. Lista rettes ved neste henting, og feilen ligger i loggen
                Logg.Feil("Melde utkastet fra Claude som sendt", feil);
            }
        }

        /// <summary>Sending feilet (ikke nettet): kladden er åpnet igjen, og feilen står i banneret øverst.</summary>
        private void SendingFeilet(Kladd kladd, Exception feil)
        {
            Account? konto = Epost.Finn(kladd.KontoId);
            string tjeneste = "Sending" + (konto == null ? "" : " fra " + Epost.Navn(konto));
            _sendingFeilet[kladd.Id] = tjeneste;
            Feilbanner.Vis(tjeneste, feil, () =>
            {
                Skrivevindu.LukkOgLagre(kladd.Id);
                // Sendt, planlagt eller forkastet siden: da er det ingenting å prøve igjen
                if (KladdLager.Finn(kladd.Id) is Kladd lagret && lagret.Status == KladdStatus.Skriver)
                {
                    Utsending.Send(lagret);
                }
                return Task.CompletedTask;
            });
        }

        /// <summary>Kladdene som ikke lot seg sende, og banneret hver av dem står i.</summary>
        private readonly Dictionary<Guid, string> _sendingFeilet = new Dictionary<Guid, string>();

        /// <summary>Banneret går bort når e-posten er sendt på nytt, planlagt eller forkastet – ellers kunne «Prøv igjen» sende den to ganger.</summary>
        private void RyddSendingsbannere()
        {
            foreach (Guid id in _sendingFeilet.Keys.Where(id => KladdLager.Finn(id)?.Status != KladdStatus.Skriver).ToList())
            {
                _sendingFeilet.Remove(id, out string? tjeneste);
                if (tjeneste != null && !_sendingFeilet.ContainsValue(tjeneste)) // En annen e-post kan ha tatt over raden
                {
                    Feilbanner.Skjul(tjeneste);
                }
            }
        }
    }
}
