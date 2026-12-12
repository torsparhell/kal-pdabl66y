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

    /// <summary>Googles «refresh token» for en Gmail-konto.</summary>
    public static string GoogleRefreshToken(Guid accountId) => $"brev.google.{accountId:D}";
}
