namespace Almanakk.Core;

/// <summary>Svaret på en møteinvitasjon.</summary>
public enum Motesvar { Ja, Kanskje, Nei }

public static class MotesvarUtvidelser
{
    public static readonly IReadOnlyList<Motesvar> Alle = [Motesvar.Ja, Motesvar.Kanskje, Motesvar.Nei];

    public static string Tittel(this Motesvar s) => s.ToString();
    public static string Kode(this Motesvar s) => s switch { Motesvar.Ja => "accepted", Motesvar.Kanskje => "tentative", _ => "declined" };

    /// <summary>Tor som gjest (ikke arrangør), eller null.</summary>
    public static Deltaker? MegSomGjest(this Hendelse h) => h.Deltakere.FirstOrDefault(d => d.Meg && !d.Arrangor);

    public static Motesvar? MittSvar(this Hendelse h) => h.MegSomGjest()?.Status switch
    {
        "accepted" => Motesvar.Ja, "tentative" => Motesvar.Kanskje, "declined" => Motesvar.Nei, _ => null,
    };

    /// <summary>«Invitert av Kari Eksempel», eller null.</summary>
    public static string? InvitertAv(this Hendelse h) =>
        h.Deltakere.FirstOrDefault(d => d.Arrangor && !d.Meg) is { } a ? "Invitert av " + a.Visningsnavn : null;
}
