using System;
using Felles.Core;
using Velopack;
using Velopack.Sources;

namespace Felles.App
{
    /// <summary>
    /// Ligger en ny versjon ferdig nedlastet når appen åpnes (appen ble stoppet, eller PC-en startet på nytt), legges den
    /// inn før vinduet vises (Tor 2.1.2027). Stille: ingen vindu, lyd eller fremdriftslinje. Uten nettkall.
    /// Brukes av alle Windows-appene (Brev kompilerer inn denne fila).
    /// </summary>
    internal static class Startoppdatering
    {
        /// <summary>
        /// Sann: appen skal avslutte med en gang. Velopack legger inn versjonen og starter igjen med de samme argumentene.
        /// Kalles etter VelopackApp.Run, og bare når appen ikke alt kjører.
        /// </summary>
        public static bool LeggInn(string kilde, string merkefil, string[] args, Action<string> logg, Action<string, Exception> feil)
        {
            try
            {
                var velopack = new UpdateManager(new SimpleWebSource(kilde));
                if (!velopack.IsInstalled || velopack.UpdatePendingRestart is not VelopackAsset venter
                    || !Startforsok.Ta(merkefil, venter.Version?.ToString() ?? ""))
                {
                    return false;
                }
                logg("Legger inn " + venter.Version + " før vinduet vises (stille).");
                velopack.WaitExitThenApplyUpdates(venter, silent: true, restart: true, restartArgs: args);
                return true;
            }
            catch (Exception e)
            {
                // Appen skal alltid åpne: da står den blå knappen der i stedet
                feil("Innlegging av ny versjon ved oppstart", e);
                return false;
            }
        }
    }
}
