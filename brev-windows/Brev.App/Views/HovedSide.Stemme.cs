using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;

namespace Brev.Win.Views
{
    /// <summary>
    /// Stemmeknappen (Tor 16.12.2026, skisse godkjent): trykk mikrofonen (eller Ctrl+M) med en e-post åpen og snakk.
    /// Talen blir tekst på PC-en (NB-Whisper). Korte kommandoer («arkiver», «slett», «neste», «lag gjøremål») gjøres
    /// med en gang med Angre i bobla. Alt annet går til Claude sammen med e-posten, og svaret åpner i skrivevinduet –
    /// ingenting sendes før du trykker Send.
    /// </summary>
    public sealed partial class HovedSide
    {
        private CancellationTokenSource? _stemme;

        /// <summary>Lytter og gjør det du sier, med <paramref name="rad"/> som e-posten det gjelder.</summary>
        internal async Task StemmeAsync(EpostRad rad)
        {
            // Trykk mens Brev lytter = stopp
            if (_stemme != null)
            {
                _stemme.Cancel();
                return;
            }
            using var avbryt = new CancellationTokenSource();
            _stemme = avbryt;
            void Avbryt() => avbryt.Cancel();
            try
            {
                if (!Stemme.ModellFinnes)
                {
                    Boble.Vis("Laster ned norsk tale (ca. 0,5 GB, bare første gang)", Avbryt, 600, "Avbryt");
                    await Stemme.LastNedModellAsync(p => DispatcherQueue.TryEnqueue(() =>
                        Boble.Vis("Laster ned norsk tale: " + p + " %", Avbryt, 600, "Avbryt")), avbryt.Token);
                }

                Boble.Vis("Lytter. Snakk, så stopper Brev når du tar en pause", Avbryt, 120, "Avbryt");
                byte[] lyd = await Stemme.TaOppAsync(avbryt.Token);
                if (lyd.Length == 0)
                {
                    // Lagres i app_feil, så Claude ser hver mikrofon og hvilket nivå den ga
                    Feillogg.Send("Stemme: hørte ingenting", "Ingen mikrofon ga lyd",
                        new Dictionary<string, string> { ["mikrofoner"] = Stemme.AlleMikrofoner, ["standard"] = Stemme.Standardmikrofon() });
                    Boble.Vis("Hørte ingenting fra noen av mikrofonene. Prøv igjen og snakk litt nærmere.", null, 12);
                    return;
                }

                Leseren.StemmeArbeider(true);
                Boble.Vis("Gjør talen om til tekst", Avbryt, 120, "Avbryt");
                string tale = await Stemme.GjenkjennAsync(lyd, avbryt.Token);
                if (string.IsNullOrWhiteSpace(tale))
                {
                    Boble.Vis("Fikk ikke tak i hva du sa. Prøv igjen.", null, 6);
                    return;
                }

                switch (Stemmekommando.Tolk(tale))
                {
                    case Stemmehandling.Arkiver:
                        await FlyttAsync(rad, MoveKind.Archive);
                        return;
                    case Stemmehandling.Slett:
                        await FlyttAsync(rad, MoveKind.Delete);
                        return;
                    case Stemmehandling.Neste:
                        GaaTilNeste();
                        Boble.Skjul();
                        return;
                    case Stemmehandling.Avbryt:
                        Boble.Skjul();
                        return;
                    case Stemmehandling.Gjoremal:
                        await LagGjoremalAsync(rad);
                        return;
                }

                if (!Kontohenting.ErInnlogget)
                {
                    Boble.Vis("Logg inn, så kan Claude skrive svaret. Du sa: «" + tale + "»", () => InnstillingerVindu.Vis(InnstillingerDel.Kontoer), 12, "Logg inn");
                    return;
                }

                Boble.Vis("Skriver svaret: «" + tale + "»", Avbryt, 120, "Avbryt");
                string tekst = await Kontohenting.Synk.StemmeAsync("svar", tale, await EpostTilClaudeAsync(rad), null, KontoNavn(rad), avbryt.Token);
                Boble.Skjul();
                await SkrivSvarAsync(rad, KladdType.Svar, tekst);
            }
            catch (OperationCanceledException)
            {
                Boble.Vis("Avbrutt", null, 3);
            }
            catch (KontosynkException feil)
            {
                Boble.Skjul();
                Feilbanner.Vis("Stemme: Claude", feil.Kode > 0 ? "HTTP " + feil.Kode : feil.Type.ToString(), Feiltekst.Norsk(feil), () => StemmeAsync(rad), feil);
            }
            catch (Exception feil)
            {
                Boble.Skjul();
                Feilbanner.Vis("Stemme", Feilbanner.Kode(feil),
                    "Stemmeknappen feilet: " + Feiltekst.Norsk(feil) + " (mikrofon, nedlasting eller talegjenkjenning).", () => StemmeAsync(rad), feil);
            }
            finally
            {
                Leseren.StemmeArbeider(false);
                _stemme = null;
            }
        }

        /// <summary>E-posten Claude skal svare på: avsender, mottakere, emne og teksten (uten HTML).</summary>
        private async Task<JsonObject> EpostTilClaudeAsync(EpostRad rad)
        {
            MessageSummary e = rad.Epost;
            MessageBody? innhold = Leseren.Innhold(rad.Id) ?? Lesevindu.Innhold(rad.Id);
            if (innhold == null && Epost.Finn(e.AccountId) is Account konto)
            {
                try
                {
                    innhold = await Epost.Tjeneste.FetchBodyAsync(konto, e);
                }
                catch (Exception feil)
                {
                    Logg.Info("Stemme: hente e-posten: " + feil.GetType().Name);
                }
            }
            string tekst = innhold == null ? e.Preview
                : !string.IsNullOrWhiteSpace(innhold.Text) ? innhold.Text! : Forhandsvisning.FraHtml(innhold.Html);
            static string Navn(EmailAddress a) => string.IsNullOrWhiteSpace(a.Name) ? a.Address : a.Name + " <" + a.Address + ">";
            return new JsonObject
            {
                ["fra"] = string.IsNullOrWhiteSpace(e.FromName) ? e.FromAddress : e.FromName + " <" + e.FromAddress + ">",
                ["til"] = string.Join(", ", e.To.Concat(e.Cc).Select(Navn)),
                ["emne"] = e.Subject,
                ["dato"] = e.Date.ToLocalTime().ToString("d. MMMM yyyy 'kl.' HH:mm", new System.Globalization.CultureInfo("nb-NO")),
                ["tekst"] = tekst.Length > 12000 ? tekst[..12000] : tekst,
            };
        }

        private static string? KontoNavn(EpostRad rad)
        {
            Account? konto = Epost.Finn(rad.Epost.AccountId);
            return konto == null ? null : (konto.DisplayName + " <" + konto.Email + ">").Trim();
        }

        private bool _lagerGjoremal;

        /// <summary>«Lag gjøremål» med sperre: dobbelttrykk (knapp eller stemme) lager bare ett (gjennomgang 21.12.2026).</summary>
        private async Task LagGjoremalAsync(EpostRad rad)
        {
            if (_lagerGjoremal)
            {
                return;
            }
            _lagerGjoremal = true;
            try
            {
                await LagGjoremalUtenSperreAsync(rad);
            }
            finally
            {
                _lagerGjoremal = false;
            }
        }

        /// <summary>«Lag gjøremål»: gjøremål i Gjøreliste med emnet som tittel, og Angre i bobla.</summary>
        private async Task LagGjoremalUtenSperreAsync(EpostRad rad)
        {
            if (!Kontohenting.ErInnlogget)
            {
                Boble.Vis("Logg inn for å lage gjøremål", () => InnstillingerVindu.Vis(InnstillingerDel.Kontoer), 8, "Logg inn");
                return;
            }
            MessageSummary e = rad.Epost;
            string tittel = string.IsNullOrWhiteSpace(e.Subject) ? "E-post fra " + e.FromDisplay : e.Subject;
            string beskrivelse = "HVA DU GJØR: Se på e-posten fra " + e.FromDisplay + " og gjør det den ber om."
                + (string.IsNullOrWhiteSpace(e.MessageId) ? "" : "\n• Message-ID: " + e.MessageId);
            // E-posten som kilde, som på iPhone/Mac: da finner ✦-knappen i leseren gjøremålet igjen
            System.Text.Json.Nodes.JsonObject? kilde = string.IsNullOrWhiteSpace(e.MessageId) ? null : new System.Text.Json.Nodes.JsonObject
            {
                ["k"] = "e-post",
                ["t"] = "«" + tittel + "»",
                ["mid"] = e.MessageId!.Trim().StartsWith('<') ? e.MessageId.Trim() : "<" + e.MessageId.Trim() + ">",
                ["who"] = e.FromDisplay,
                ["at"] = e.Date.ToLocalTime().ToString("d.M 'kl.' HH:mm", System.Globalization.CultureInfo.GetCultureInfo("nb-NO")),
                ["konto"] = Epost.Finn(e.AccountId)?.Email,
            };
            string id = await Kontohenting.Synk.LagGjoremalAsync(tittel, beskrivelse, kilde);
            Boble.Vis("Gjøremål laget: " + tittel, () => _ = SlettGjoremalAsync(id), 8);
            Leseren.OppdaterGjoremal();
        }

        /// <summary>✦-knappen i leseren: «Lag gjøremål». Feil står i banneret med «Prøv igjen».</summary>
        private async Task LagGjoremalFraLeserAsync(EpostRad rad)
        {
            try
            {
                await LagGjoremalAsync(rad);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Lag gjøremål", feil, () => LagGjoremalFraLeserAsync(rad));
            }
        }

        private static async Task SlettGjoremalAsync(string id)
        {
            try
            {
                await Kontohenting.Synk.SlettGjoremalAsync(id);
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Gjøremål: angre", Feilbanner.Kode(feil), "Gjøremålet kunne ikke fjernes: " + Feiltekst.Norsk(feil), () => SlettGjoremalAsync(id), feil);
            }
        }

        /// <summary>«Neste»: velger neste e-post i lista.</summary>
        private void GaaTilNeste()
        {
            int i = Liste.SelectedIndex;
            if (i >= 0 && i + 1 < Liste.Items.Count)
            {
                Liste.SelectedIndex = i + 1;
                Liste.ScrollIntoView(Liste.SelectedItem);
            }
        }
    }
}
