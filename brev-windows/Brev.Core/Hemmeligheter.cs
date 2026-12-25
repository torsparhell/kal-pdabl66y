using System.Collections.Concurrent;

namespace Brev.Core;

/// <summary>
/// Trygt lager for passord og Google-nøkler. Windows-appen leverer den ekte utgaven
/// (f.eks. Windows Credential Manager); <see cref="InMemorySecretStore"/> brukes i tester.
/// </summary>
public interface ISecretStore
{
    /// <summary>Verdien for nøkkelen, eller null når den ikke finnes.</summary>
    string? Get(string key);
    void Set(string key, string value);
    void Delete(string key);
}

/// <summary>Lager som bare lever i minnet (til tester).</summary>
public sealed class InMemorySecretStore : ISecretStore
{
    private readonly ConcurrentDictionary<string, string> _values = new(StringComparer.Ordinal);

    public string? Get(string key) => _values.TryGetValue(key, out var value) ? value : null;
    public void Set(string key, string value) => _values[key] = value;
    public void Delete(string key) => _values.TryRemove(key, out _);
}

/// <summary>Nøkkelnavnene Brev bruker i <see cref="ISecretStore"/>.</summary>
public static class SecretKeys
{
    /// <summary>Passordet til en IMAP-konto.</summary>
    public static string Password(Guid accountId) => $"brev.passord.{accountId:D}";

    /// <summary>
    /// Passordet serveren (iPhone) hadde da du skrev inn et nytt på PC-en. Står det samme der fortsatt, er det det
    /// gamle, og det nye skal ikke skrives over.
    /// </summary>
    public static string GammeltServerpassord(Guid accountId) => $"brev.passord-server.{accountId:D}";

    /// <summary>
    /// Passordet som lå på PC-en før du begynte å prøve nye, til ett av dem virker. Må overleve at Brev startes på nytt.
    /// </summary>
    public static string PassordFoerForsok(Guid accountId) => $"brev.passord-foer.{accountId:D}";

    /// <summary>Googles «refresh token» for en Gmail-konto.</summary>
    public static string GoogleRefreshToken(Guid accountId) => $"brev.google.{accountId:D}";

    /// <summary>
    /// Tar imot passordet fra kontosynken. Gir true når det er byttet. Har du skrevet inn et nyere passord her på
    /// PC-en, beholdes det til serveren får et annet enn det gamle.
    /// </summary>
    public static bool TaImotPassord(ISecretStore lager, Guid accountId, string fraServer)
    {
        var her = lager.Get(Password(accountId));
        var gammelt = lager.Get(GammeltServerpassord(accountId));
        if (her == fraServer || (gammelt != null && gammelt != fraServer))
        {
            if (gammelt != null) lager.Delete(GammeltServerpassord(accountId));
            if (her == fraServer) return false;
        }
        else if (gammelt != null)
        {
            return false;
        }
        lager.Set(Password(accountId), fraServer);
        return true;
    }

    /// <summary>Et nytt passord skrevet inn på PC-en for en konto fra iPhone: husker det gamle fra serveren.</summary>
    public static void HuskGammelt(ISecretStore lager, Guid accountId, string? forrige)
    {
        if (!string.IsNullOrEmpty(forrige) && lager.Get(GammeltServerpassord(accountId)) == null)
            lager.Set(GammeltServerpassord(accountId), forrige);
    }
}

/// <summary>
/// Husker passordet som gjaldt før du begynte å prøve nye. Skriver du feil først og riktig etterpå, er det forrige
/// forsøket ikke det gamle passordet fra serveren – og da skrev kontosynken over det riktige (25.12.2026).
/// </summary>
public sealed class Passordforsok
{
    private readonly ISecretStore _lager;

    public Passordforsok(ISecretStore lager) => _lager = lager;

    /// <summary>Et nytt passord prøves. <paramref name="forrige"/> er det som lå på PC-en rett før.</summary>
    public void Prov(Guid accountId, string? forrige, string nytt)
    {
        if (!string.IsNullOrEmpty(forrige) && forrige != nytt && _lager.Get(SecretKeys.PassordFoerForsok(accountId)) == null)
            _lager.Set(SecretKeys.PassordFoerForsok(accountId), forrige);
    }

    /// <summary>Passordet virket: gir det som gjaldt før det første forsøket, eller null når ingenting er byttet.</summary>
    public string? Virket(Guid accountId)
    {
        var foer = _lager.Get(SecretKeys.PassordFoerForsok(accountId));
        if (foer != null) Glem(accountId);
        return foer;
    }

    /// <summary>Kontosynken satte passordet: forsøkene før det gjelder ikke lenger.</summary>
    public void Glem(Guid accountId) => _lager.Delete(SecretKeys.PassordFoerForsok(accountId));
}
