namespace Brev.Core;

/// <summary>
/// «Ikke spam» (som IkkeSpam.swift på iPhone/Mac, Tor 7.12.2026): avsendere Tor har hentet ut av Søppelpost.
/// Offentlige domener (Stortinget, kommuner, NAV …) lagres som hele domenet, alle andre som enkeltadresse.
/// Lagres i Supabase-tabellen brev_ikke_spam; Edge-funksjonen brev-spam leser den, lar e-post derfra ligge i
/// innboksen og henter den tilbake fra Søppelpost i alle kontoene.
/// </summary>
public static class IkkeSpam
{
    /// <summary>Offentlige avsendere: hele domenet regnes som trygt (også underdomener). Samme liste som iPhone.</summary>
    public static readonly string[] TryggeDomener =
    {
        "stortinget.no", "regjeringen.no", "dep.no", "kommune.no", "fylkeskommune.no", "nav.no",
        "skatteetaten.no", "politiet.no", "domstol.no", "lo.no", "banenor.no", "jernbanedirektoratet.no",
        "statsforvalteren.no", "udir.no", "helsenorge.no", "brreg.no", "altinn.no",
    };

    /// <summary>Hva regelen gjelder: domenet for offentlige avsendere («domene»), ellers adressen («adresse»).</summary>
    public static (string Nokkel, string Type) Regel(string adresse)
    {
        string a = (adresse ?? "").Trim().ToLowerInvariant();
        int at = a.LastIndexOf('@');
        string domene = at >= 0 ? a[(at + 1)..] : "";
        foreach (string trygt in TryggeDomener)
        {
            if (domene == trygt || domene.EndsWith("." + trygt, StringComparison.Ordinal))
            {
                return (trygt, "domene");
            }
        }
        return (a, "adresse");
    }
}
