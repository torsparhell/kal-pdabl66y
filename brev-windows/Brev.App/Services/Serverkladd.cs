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
        /// <summary>Laster opp kladden (stille ved feil – den ligger trygt på PC-en og prøves igjen neste gang).</summary>
        public static async Task LagreAsync(Kladd kladd)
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
            try
            {
                OutgoingMessage melding = await Utsending.ByggAsync(kladd, konto);
                MessageSummary? ny = await Epost.Tjeneste.SaveDraftAsync(konto, melding, kladd.ServerKladd);
                // Er kladden sendt eller forkastet mens den ble lastet opp, skal kopien bort igjen
                Kladd? naa = KladdLager.Finn(kladd.Id);
                if (naa == null || naa.Status != KladdStatus.Skriver)
                {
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
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lagre kladden i Kladd på serveren", feil);
            }
        }

        /// <summary>Forkastet: serverkopien slettes når angre-fristen er ute og kladden fortsatt er borte.</summary>
        public static async Task SlettEtterAngreAsync(Kladd kladd, int sekunder)
        {
            MessageSummary? kopi = kladd.ServerKladd;
            Account? konto = Epost.Finn(kladd.KontoId);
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
