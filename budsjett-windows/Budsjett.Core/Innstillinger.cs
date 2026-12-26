namespace Budsjett.Core;

/// <summary>
/// Det appen husker mellom oppstartene. Lagres med <see cref="Felles.Core.Innstillingsfil{T}"/>. Ingen tall fra budsjettet
/// og ingen passord ligger her.
/// </summary>
public sealed class Innstillinger
{
    /// <summary>E-posten fra siste innlogging, så den står ferdig utfylt.</summary>
    public string? Epost { get; set; }
    /// <summary>Måneden Tor så på sist (yyyy-MM-dd).</summary>
    public string? Maned { get; set; }
    /// <summary>Siden Tor så på sist, for eksempel «plan» eller «konto:» og kontoens id.</summary>
    public string? Side { get; set; }
    /// <summary>Var det «denne måneden» da? Da åpnes den nye etter et månedsskifte.</summary>
    public bool ManedVarNaa { get; set; } = true;
    public DateTimeOffset? Forhandshentet { get; set; }
    /// <summary>Gruppene som er foldet sammen, med navnet fra serveren. Kredittkortene er foldet fra start.</summary>
    public List<string> Sammenslatte { get; set; } = new() { BudsjettSide.Kortgruppe };
    /// <summary>«Over tid»: de fem største kategoriene i stedet for én samlet linje.</summary>
    public bool FemStorste { get; set; }
}
