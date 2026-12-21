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
            Utsending.TaUtAvUtboks(kladd);
            Skrivevindu.Aapne(kladd);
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
            if (konto == null)
            {
                return;
            }
            try
            {
                MessageBody innhold = Leseren.Innhold(rad.Id) ?? await Epost.Tjeneste.FetchBodyAsync(konto, rad.Epost);
                var kladd = new Kladd
                {
                    KontoId = konto.Id,
                    Type = KladdType.Ny,
                    Til = rad.Epost.To.ToList(),
                    Kopi = rad.Epost.Cc.ToList(),
                    Emne = rad.Epost.Subject.Length > 0 ? rad.Epost.Subject : rad.Epost.RawSubject,
                    Tekst = MessageComposer.UtenGoogleOmdirigering(MessageComposer.QuoteText(innhold)),
                    Signatur = "", // Signaturen står alt i teksten
                    ServerKladd = rad.Epost,
                };
                foreach (AttachmentInfo vedlegg in innhold.Attachments)
                {
                    byte[] data = await Epost.Tjeneste.DownloadAttachmentAsync(konto, rad.Epost, vedlegg.PartId);
                    kladd.Vedlegg.Add(await KladdLager.LeggVedAsync(kladd, vedlegg.Name, data, vedlegg.ContentType));
                }
                Skrivevindu.Aapne(kladd);
            }
            catch (Exception feil)
            {
                VisHandlingsfeil("Åpne kladden", feil);
            }
        }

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

        /// <summary>Sending feilet (ikke nettet): kladden er åpnet igjen, og feilen står i banneret øverst.</summary>
        private void SendingFeilet(Kladd kladd, Exception feil)
        {
            Account? konto = Epost.Finn(kladd.KontoId);
            string tjeneste = "Sending" + (konto == null ? "" : " fra " + Epost.Navn(konto));
            Feilbanner.Vis(tjeneste, feil, () =>
            {
                Skrivevindu.LukkOgLagre(kladd.Id);
                Kladd? lagret = KladdLager.Finn(kladd.Id) ?? kladd;
                Utsending.Send(lagret);
                return Task.CompletedTask;
            });
        }
    }
}
