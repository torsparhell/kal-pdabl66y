using System.Net.Http;
using Felles.Core;

namespace Budsjett.Core.Pc;

/// <summary>
/// Sender budsjettkallene til PC-programmet når tallene ligger der. Innloggingen og feilloggen går til Supabase som før,
/// så <see cref="Lager"/> og sidene er uendret.
/// </summary>
public sealed class PcSupabase : ISupabase
{
    private const string Rot = "functions/v1/budsjett/";
    private readonly ISupabase _sky;
    private readonly PcKlient _pc;

    public PcSupabase(ISupabase sky, PcKlient pc)
    {
        _sky = sky;
        _pc = pc;
    }

    /// <summary>Kobles rett etter at <see cref="Lager"/> er laget: når PC-en tar over, fjernes tallene på disken.</summary>
    public static void Koble(Lager lager, PcKlient pc)
    {
        void Av()
        {
            lager.Api.Lager.PaaDisk = false;
            lager.Innstillinger.Forhandshentet = null;
        }
        pc.TattIBruk += Av;
        lager.TallPaPc = () => pc.IBruk;
        if (pc.IBruk) Av();
    }

    public bool ErInnlogget => _sky.ErInnlogget;
    public string? Konto => _sky.Konto;
    public event EventHandler? InnloggingEndret { add => _sky.InnloggingEndret += value; remove => _sky.InnloggingEndret -= value; }
    public Task LoggInnAsync(string epost, string passord, CancellationToken avbryt = default) => _sky.LoggInnAsync(epost, passord, avbryt);
    public bool VenterPaaKode => _sky.VenterPaaKode;
    public Task BekreftKodeAsync(string kode, CancellationToken avbryt = default) => _sky.BekreftKodeAsync(kode, avbryt);
    public void AvbrytKode() => _sky.AvbrytKode();

    public async Task LoggUtAsync()
    {
        // Logger han ut av appen, skal budsjettet også låses
        try { await _pc.LaasAsync().ConfigureAwait(false); }
        catch (PcFeil) { /* PC-en låser av seg selv */ }
        await _sky.LoggUtAsync().ConfigureAwait(false);
    }

    public async Task<string> SendAsync(HttpMethod metode, string sti, string? json = null,
        IReadOnlyDictionary<string, string>? hoder = null, CancellationToken avbryt = default)
    {
        if (sti.StartsWith(Rot, StringComparison.Ordinal) && await _pc.ViaPcAsync(avbryt).ConfigureAwait(false))
        {
            // Spørsmålet «er noe endret?» går av seg selv mens vinduet vises, så det har sin egen dør som ikke holder
            // budsjettet åpent
            if (sti == Rot + "stempel") return await _pc.StempelAsync(avbryt).ConfigureAwait(false);
            return await _pc.KallAsync(sti[Rot.Length..], json, avbryt).ConfigureAwait(false);
        }
        return await _sky.SendAsync(metode, sti, json, hoder, avbryt).ConfigureAwait(false);
    }
}
