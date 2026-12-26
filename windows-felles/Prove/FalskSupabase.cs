using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using Felles.Core;

namespace Prove
{
    /// <summary>Later som. Alt i minnet: ingen nettverkskall, og innloggingen er borte når appen lukkes.</summary>
    internal sealed class FalskSupabase : ISupabase
    {
        public bool ErInnlogget => Konto != null;

        public string? Konto { get; private set; }

        public event EventHandler? InnloggingEndret;

        public async Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default)
        {
            await Task.Delay(600, avbryt);
            if (string.IsNullOrWhiteSpace(epost) || passord.Length == 0)
            {
                throw new SupabaseFeil("Skriv e-post og passord.", null, false);
            }
            Konto = epost.Trim();
            InnloggingEndret?.Invoke(this, EventArgs.Empty);
        }

        public Task LoggUtAsync()
        {
            Konto = null;
            InnloggingEndret?.Invoke(this, EventArgs.Empty);
            return Task.CompletedTask;
        }

        public Task<string> SendAsync(HttpMethod metode, string sti, string? json = null,
            IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default) => Task.FromResult("[]");
    }
}
