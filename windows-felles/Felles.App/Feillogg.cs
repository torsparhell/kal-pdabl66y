using System.Collections.Generic;
using System.Threading.Tasks;
using Felles.Core;

namespace Felles.App
{
    /// <summary>
    /// Sender feil til Supabase-tabellen app_feil med appens navn og «windows» (<see cref="Feilko"/> i Felles.Core), så
    /// Claude finner dem. Kan kalles fra alle tråder og kaster aldri. Feilbanneret kaller den selv.
    /// </summary>
    public static class Feillogg
    {
        private static readonly object Laas = new object();
        private static Feilko? _ko;

        private static Feilko? Ko
        {
            get
            {
                AppOppsett oppsett = AppOppsett.Felles;
                if (!oppsett.SendFeil)
                {
                    return null;
                }
                lock (Laas)
                {
                    return _ko ??= new Feilko(oppsett.FeilApp, oppsett.Mapper.VentendeFeil, () => UpdateService.Felles.DenneVersjonen,
                        ct => Appvert.Supabase is SupabaseKlient klient ? klient.TilgangEllerNullAsync(ct) : Task.FromResult<string?>(null));
                }
            }
        }

        public static void Send(string sted, string melding, IReadOnlyDictionary<string, string>? detaljer = null) =>
            Ko?.Send(sted, melding, detaljer);

        public static Task SendLagredeAsync() => Ko?.SendLagredeAsync() ?? Task.CompletedTask;
    }
}
