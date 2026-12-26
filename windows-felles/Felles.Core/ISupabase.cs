using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace Felles.Core
{
    /// <summary>
    /// Kontrakten appene koder mot. Alt nettverk går gjennom denne, så motoren kan testes uten nett
    /// og uten Tors ekte data. Den ekte utgaven er SupabaseKlient i samme prosjekt.
    /// </summary>
    public interface ISupabase
    {
        bool ErInnlogget { get; }

        /// <summary>E-posten til den innloggede kontoen, eller null.</summary>
        string? Konto { get; }

        event EventHandler? InnloggingEndret;

        Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default);

        Task LoggUtAsync();

        /// <summary>
        /// Sti er relativ til prosjektet, for eksempel «rest/v1/tasks?select=*», «rest/v1/rpc/navn» eller
        /// «functions/v1/budsjett». Nøkkel og token legges på her og fornyes ved behov. Returnerer svaret som tekst.
        /// Kaster <see cref="SupabaseFeil"/> ved feilstatus og når nettet mangler.
        /// </summary>
        Task<string> SendAsync(HttpMethod metode, string sti, string? json = null,
            IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default);
    }

    /// <summary>Feil fra serveren eller nettet. UtenNett = kan legges i kø og prøves igjen.</summary>
    public sealed class SupabaseFeil : Exception
    {
        public SupabaseFeil(string melding, int? status, bool utenNett, string? raa = null, Exception? indre = null)
            : base(melding, indre)
        {
            Status = status;
            UtenNett = utenNett;
            Raa = raa;
        }

        public int? Status { get; }

        public bool UtenNett { get; }

        /// <summary>
        /// Kallet er ikke utført på serveren: innloggingen måtte fornyes først, og det gikk ikke. Da er det trygt å prøve igjen,
        /// også for det som ikke tåler å gjøres to ganger. UtenNett alene sier ikke det: 502–504 kan komme etter at endringen er lagret.
        /// </summary>
        public bool IkkeSendt { get; init; }

        /// <summary>Svaret fra serveren uendret, til feilloggen.</summary>
        public string? Raa { get; }
    }
}
