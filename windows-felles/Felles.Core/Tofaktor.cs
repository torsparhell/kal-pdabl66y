using System;
using System.Collections.Generic;
using System.Text.Json;

namespace Felles.Core;

/// <summary>
/// Tofaktor (Tor 29.12.2026): leser svarene fra innloggingstjenesten. Riktig passord på en konto med kode-app er bare en
/// halv innlogging. Kompileres også inn i Brev.Core (lenket fil), så reglene står ett sted.
/// </summary>
internal static class Tofaktor
{
    public const string FeilKode = "Feil kode. Prøv igjen.";
    public const string ForMange = "For mange forsøk. Vent litt og prøv igjen.";
    public const string Utgatt = "Innloggingen har gått ut. Logg inn på nytt.";
    public const string SkrivKoden = "Skriv koden fra Proton Authenticator for å logge inn.";

    /// <summary>Er økta bekreftet med kode (aal2) eller passkey?</summary>
    public static bool Bekreftet(string? tilgang)
    {
        string[] deler = (tilgang ?? "").Split('.');
        if (deler.Length != 3) return false;
        try
        {
            string s = deler[1].Replace('-', '+').Replace('_', '/');
            using var json = JsonDocument.Parse(Convert.FromBase64String(s.PadRight(s.Length + (4 - s.Length % 4) % 4, '=')));
            JsonElement rot = json.RootElement;
            if (Felt(rot, "aal") == "aal2") return true;
            if (rot.ValueKind != JsonValueKind.Object || !rot.TryGetProperty("amr", out var amr) || amr.ValueKind != JsonValueKind.Array) return false;
            foreach (JsonElement a in amr.EnumerateArray())
            {
                if (Felt(a, "method") == "passkey") return true;
            }
        }
        catch (Exception feil) when (feil is FormatException or JsonException)
        {
            // Ikke en lesbar nøkkel: regnes som ubekreftet
        }
        return false;
    }

    /// <summary>Kode-appene et token-svar må bekreftes med. Tom = innloggingen er ferdig (bekreftet, eller konto uten kode-app).</summary>
    public static IReadOnlyList<string> Mangler(JsonElement svar)
    {
        var ut = new List<string>();
        if (svar.ValueKind != JsonValueKind.Object || Bekreftet(Felt(svar, "access_token"))) return ut;
        if (!svar.TryGetProperty("user", out var bruker) || bruker.ValueKind != JsonValueKind.Object
            || !bruker.TryGetProperty("factors", out var faktorer) || faktorer.ValueKind != JsonValueKind.Array) return ut;
        foreach (JsonElement f in faktorer.EnumerateArray())
        {
            if (Felt(f, "status") == "verified" && Felt(f, "factor_type") == "totp" && Felt(f, "id") is string id) ut.Add(id);
        }
        return ut;
    }

    public static string UtfordringSti(string faktor) => "auth/v1/factors/" + Uri.EscapeDataString(faktor) + "/challenge";
    public static string BekreftSti(string faktor) => "auth/v1/factors/" + Uri.EscapeDataString(faktor) + "/verify";

    /// <summary>Id-en i svaret på utfordringen, eller null.</summary>
    public static string? UtfordringId(string tekst)
    {
        try
        {
            using var json = JsonDocument.Parse(tekst);
            return Felt(json.RootElement, "id");
        }
        catch (JsonException)
        {
            return null;
        }
    }

    public static string KodeInnhold(string utfordring, string kode) =>
        JsonSerializer.Serialize(new Dictionary<string, string> { ["challenge_id"] = utfordring, ["code"] = kode });

    private static string? Felt(JsonElement e, string navn) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
}
