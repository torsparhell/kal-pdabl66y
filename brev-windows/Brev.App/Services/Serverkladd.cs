using System;
using System.Threading.Tasks;
using Brev.Core;

namespace Brev.Win.Services
{
    /// <summary>
    /// Kladder lagret tilbake til Kladd-mappa på serveren (som Brev på iPhone/Mac), så en kladd skrevet på PC-en
    /// også finnes på telefonen. Kladden på PC-en er fortsatt fasit; serverkopien byttes ut hver gang skrivevinduet
    /// lukkes, og slettes når kladden sendes (Utsending) eller forkastes.
    /// </summary>
    public static class Serverkladd
    {
        // Én opplasting om gangen per kladd (bare fra vindustråden): kommer det en ny mens en pågår, kjøres den
        // etterpå. Ellers ville to opplastinger samtidig gitt to kopier i Kladd på serveren.
        private static readonly System.Collections.Generic.HashSet<Guid> Lagrer = new System.Collections.Generic.HashSet<Guid>();
        private static readonly System.Collections.Generic.HashSet<Guid> Igjen = new System.Collections.Generic.HashSet<Guid>();

        /// <summary>
        /// Laster opp kladden (stille ved feil – den ligger trygt på PC-en og prøves igjen neste gang). Kalles mens
        /// du skriver (Skrivevindu, som iPhone/Mac 21.12.2026) og når skrivevinduet lukkes.
        /// </summary>
        public static async Task LagreAsync(Kladd kladd)
        {
            if (!Lagrer.Add(kladd.Id))
            {
                Igjen.Add(kladd.Id);
                return;
            }
            try
            {
                do
                {
                    Igjen.Remove(kladd.Id);
                    await LagreEnGangAsync(kladd);
                }
                while (Igjen.Contains(kladd.Id));
            }
            finally
            {
                Lagrer.Remove(kladd.Id);
                Igjen.Remove(kladd.Id);
            }
        }

        private static async Task LagreEnGangAsync(Kladd kladd)
        {
            if (kladd.ErTom || kladd.Status != KladdStatus.Skriver)
            {
                return;
            }
            Account? konto = Epost.Finn(kladd.KontoId);
            if (konto == null)
            {
                return;
            }
            MessageSummary? forrige = kladd.ServerKladd;
            try
            {
                kladd.EndretSidenServer = false; // skriver du videre mens den lastes opp, settes den igjen
                OutgoingMessage melding = await Utsending.ByggAsync(kladd, konto);
                // Startet kladden på iPhone eller Mac: samme nøkkel, men ny revisjon, så de ser at PC-en har skrevet videre
                melding = melding with { ExtraHeaders = Kladdnokkel.TilKladd(kladd.Hoder) };
                MessageSummary? ny = await Epost.Tjeneste.SaveDraftAsync(konto, melding, kladd.ServerKladd);
                // Er kladden sendt eller forkastet mens den ble lastet opp, skal kopien bort igjen
                Kladd? naa = KladdLager.Finn(kladd.Id);
                if (naa == null || naa.Status != KladdStatus.Skriver)
                {
                    if (naa != null && ny != null)
                    {
                        // Send ble trykket imens. Angrer du, ligger kladden bare på PC-en: da må den opp igjen når
                        // skrivevinduet lukkes. Den forrige kopien er alt byttet ut med den som slettes her.
                        naa.EndretSidenServer = true;
                        if (forrige == null || forrige.AccountId == konto.Id)
                        {
                            naa.ServerKladd = null;
                        }
                        KladdLager.Lagre(naa, varsle: false);
                    }
                    if (ny != null)
                    {
                        await Epost.Tjeneste.DeleteAsync(konto, ny);
                    }
                    return;
                }
                if (ny != null)
                {
                    naa.ServerKladd = ny;
                    KladdLager.Lagre(naa);
                    // Fra er byttet til en annen konto: kopien hos den gamle kontoen skal ikke bli liggende
                    if (forrige != null && forrige.AccountId != konto.Id && Epost.Finn(forrige.AccountId) is Account gammelKonto)
                    {
                        await Epost.Tjeneste.DeleteAsync(gammelKonto, forrige);
                    }
                }
            }
            catch (Exception feil)
            {
                if (ReferenceEquals(kladd.ServerKladd, forrige))
                {
                    kladd.EndretSidenServer = true;
                }
                Logg.Feil("Lagre kladden i Kladd på serveren", feil);
            }
        }

        /// <summary>Forkastet: serverkopien slettes når angre-fristen er ute og kladden fortsatt er borte.</summary>
        public static async Task SlettEtterAngreAsync(Kladd kladd, int sekunder)
        {
            MessageSummary? kopi = kladd.ServerKladd;
            // Kontoen kopien ligger hos, ikke den i Fra: er Fra byttet, er nummeret en annen kladd der
            Account? konto = kopi == null ? null : Epost.Finn(kopi.AccountId);
            if (kopi == null || konto == null)
            {
                return;
            }
            await Task.Delay(TimeSpan.FromSeconds(sekunder + 1));
            if (KladdLager.Finn(kladd.Id) != null)
            {
                return; // Angret
            }
            try
            {
                await Epost.Tjeneste.DeleteAsync(konto, kopi);
            }
            catch (Exception feil)
            {
                Logg.Feil("Slette forkastet kladd på serveren", feil);
            }
        }
    }
}
