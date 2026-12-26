using System.Text.Json.Nodes;

namespace Gjoreliste.Core;

/// <summary>
/// Innstillingene for lista, felles for alle enhetene (config-raden «gjoreliste-innstillinger»). Felt appen ikke kjenner,
/// beholdes når den lagres.
/// </summary>
public sealed class Innstillinger : Rad
{
    /// <summary>Kildene som har egen standard for prioritet.</summary>
    public static readonly IReadOnlyList<(string Nokkel, string Navn)> Kilder = new[]
    {
        ("egen", "Egne (app, nettside, Påminnelser)"), ("epost", "E-post"), ("signal", "Signal"), ("whatsapp", "WhatsApp"),
        ("claude", "Chat med Claude"), ("dokument", "Dokumenter"), ("tody", "Husarbeid (Tody)"), ("annet", "Annet"),
    };

    /// <summary>Delene av poengene som kan få mer eller mindre vekt.</summary>
    public static readonly IReadOnlyList<(string Nokkel, string Navn)> Deler = new[]
    {
        ("frist", "Frist"), ("hast", "Claudes vurdering av hast"), ("venting", "Hvor lenge den har ventet"),
    };

    public static Innstillinger Les(JsonNode? n) => LesObjekt<Innstillinger>(n) ?? new Innstillinger();

    public Innstillinger Med(Action<Innstillinger> endre) => Kopi(this, endre);

    /// <summary>Så mange oppgaver vises før «Vis 5 til» (3–15).</summary>
    public int Antall { get => I("antall") ?? 12; set => Sett("antall", Math.Clamp(value, 3, 15)); }
    /// <summary>Husarbeid i samme liste som gjøremålene.</summary>
    public bool Samlet { get => B("tody_samlet") == true; set => Sett("tody_samlet", value); }
    /// <summary>«tavle» (Poengtavla) eller «strekning» (Dagens strekning).</summary>
    public string Topp { get => S("topp") ?? "tavle"; set => Sett("topp", value); }
    /// <summary>Første gjøremål vises stort med hele teksten.</summary>
    public bool ForsteStor { get => B("forste_stor") == true; set => Sett("forste_stor", value); }
    public bool Innbokser { get => B("innbokser") == true; set => Sett("innbokser", value); }
    public PlakatValg Plakat { get => LesObjekt<PlakatValg>(J["plakat"]) ?? new PlakatValg(); set => Sett("plakat", value.TilJson()); }

    public int Standard(string kilde) => Json.Heltall((J["standard"] as JsonObject)?[kilde]) ?? 3;
    public double Vekt(string del) => Json.Tall((J["vekt"] as JsonObject)?[del]) ?? 1;
    /// <summary>auto, pa eller av.</summary>
    public string Spill(string eksperiment) => Json.Str((J["spill"] as JsonObject)?[eksperiment]) ?? "auto";

    public void SettStandard(string kilde, int viktighet) => SettI("standard", kilde, viktighet);
    public void SettVekt(string del, double vekt) => SettI("vekt", del, vekt);
    public void SettSpill(string eksperiment, string modus) => SettI("spill", eksperiment, modus);

    private void SettI(string gruppe, string nokkel, JsonNode verdi)
    {
        var o = (J[gruppe] as JsonObject)?.DeepClone() as JsonObject ?? new JsonObject();
        o[nokkel] = verdi;
        Sett(gruppe, o);
    }
}

/// <summary>Plakaten som dekker gjøremålene på en fridag eller i ferien.</summary>
public sealed record Plakat(string Nokkel, string Tittel);

/// <summary>En dag som kan ha plakat. Dato er «MM-dd», tom for bursdagen, som bare ligger i databasen.</summary>
public sealed record PlakatDag(string Nokkel, string Navn, string Dato, string Tittel)
{
    public static readonly IReadOnlyList<PlakatDag> Alle = new[]
    {
        new PlakatDag("julaften", "Julaften", "12-24", "God jul!"),
        new PlakatDag("juledag", "1. juledag", "12-25", "God jul!"),
        new PlakatDag("nyttarsaften", "Nyttårsaften", "12-31", "Godt nyttår!"),
        new PlakatDag("nyttarsdag", "1. nyttårsdag", "01-01", "Godt nytt år!"),
        new PlakatDag("mai1", "1. mai", "05-01", "God 1. mai!"),
        new PlakatDag("mai17", "17. mai", "05-17", "God 17. mai!"),
        new PlakatDag("bursdag", "Bursdagen din", "", "Gratulerer med dagen!"),
    };
}

public sealed class PlakatValg : Rad
{
    public PlakatValg Med(Action<PlakatValg> endre) => Kopi(this, endre);

    public bool Feriemodus { get => B("feriemodus") == true; set => Sett("feriemodus", value); }
    /// <summary>Dagene som er slått av.</summary>
    public IReadOnlyList<string> Av { get => Strenger("av"); set => Sett("av", Json.Liste(value)); }
    /// <summary>«MM-dd».</summary>
    public string Bursdag { get => S("bursdag") ?? ""; set => Sett("bursdag", value); }
    /// <summary>Datoen plakaten sist ble tatt ned.</summary>
    public string Nede { get => S("nede") ?? ""; set => Sett("nede", value); }

    /// <summary>Plakaten som hører til datoen, også om den er tatt ned. Fridagen går foran ferien.</summary>
    public Plakat? Dagen(string iso)
    {
        string md = iso.Length > 5 ? iso[5..] : "";
        IReadOnlyList<string> av = Av;
        foreach (PlakatDag d in PlakatDag.Alle)
        {
            string dato = d.Nokkel == "bursdag" ? Bursdag : d.Dato;
            if (dato.Length > 0 && dato == md && !av.Contains(d.Nokkel)) return new Plakat(d.Nokkel, d.Tittel);
        }
        return Feriemodus ? new Plakat("ferie", "God ferie!") : null;
    }

    public Plakat? Oppe(string iso) => Nede == iso ? null : Dagen(iso);
}

/// <summary>Tors prioritet. Lagres i tasks.imp som 1, 3 eller 5; eldre 2 og 4 leses som dempet og hevet.</summary>
public enum Prioritet
{
    Dempet = 1,
    Normal = 3,
    Hevet = 5,
}

/// <summary>Valgene for gjentakelse, like på alle plattformene.</summary>
public static class Gjentakelse
{
    public static readonly IReadOnlyList<(int Dager, string Navn)> Valg = new[]
    {
        (1, "Hver dag"), (2, "Annenhver dag"), (7, "Hver uke"), (14, "Annenhver uke"), (30, "Hver måned"), (91, "Hvert kvartal"), (365, "Hvert år"),
    };

    public static string Navn(int dager)
    {
        foreach (var (d, navn) in Valg) if (d == dager) return navn;
        return "Hver " + dager + ". dag";
    }
}
