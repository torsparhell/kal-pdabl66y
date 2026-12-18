using System.Text.Json;

namespace Brev.Core;

/// <summary>Hva et valg fra Claude gjør når Tor klikker på det («✦ Hva gjør vi med denne?», Tor 18.12.2026).</summary>
public enum ClaudeValgType
{
    /// <summary>Åpner et utkast i skrivevinduet. Sendes aldri av seg selv.</summary>
    Utkast,
    Arkiver,
    /// <summary>La e-posten ligge og forbered den til i morgen (lagres som hint).</summary>
    IMorgen,
    /// <summary>Lager et gjøremål i Gjøreliste.</summary>
    Gjoremal,
    /// <summary>Et nytt nivå med valg (tone, hvem, hva først).</summary>
    Neste,
    /// <summary>Ukjent type – vises, men gjør ingenting.</summary>
    Annet,
}

/// <summary>Ett valg Claude ga. <see cref="Neste"/> er det neste nivået når <see cref="Type"/> er Neste.</summary>
public sealed record ClaudeValg(
    string Tittel,
    string Beskrivelse,
    ClaudeValgType Type,
    string? Tekst = null,
    bool SvarAlle = false,
    string? GjoremalTittel = null,
    string? GjoremalTekst = null,
    string? Hint = null,
    ClaudeNiva? Neste = null);

/// <summary>Ett nivå: en linje med hva det gjelder, og valgene.</summary>
public sealed record ClaudeNiva(string Les, IReadOnlyList<ClaudeValg> Valg);

/// <summary>Svaret fra Edge-funksjonen brev-si.</summary>
public sealed record ClaudeSvar(
    string Id,
    string Les,
    IReadOnlyList<string> Grunnlag,
    IReadOnlyList<ClaudeValg> Valg,
    IReadOnlyList<string> Hint,
    double Sekunder,
    string Modell = "opus")
{
    /// <summary>Modellnavnet slik Tor ser det («Opus», «Sonnet», «Haiku»).</summary>
    public string ModellNavn => Modell switch { "sonnet" => "Sonnet", "haiku" => "Haiku", _ => "Opus" };

    /// <summary>Leser JSON-en fra brev-si. Valg uten tittel hoppes over. Testes i Brev.Core.Tests.</summary>
    public static ClaudeSvar FraJson(string json)
    {
        using var dok = JsonDocument.Parse(json);
        var r = dok.RootElement;
        var valg = LesValg(r, 0);
        if (valg.Count == 0)
        {
            throw new KontosynkException(KontosynkFeilType.Server, "Claude ga ingen valg. Prøv igjen.", 200);
        }
        return new ClaudeSvar(
            Tekst(r, "id") ?? "",
            Tekst(r, "les") ?? "",
            Liste(r, "grunnlag"),
            valg,
            Liste(r, "hint"),
            r.TryGetProperty("sekunder", out var s) && s.ValueKind == JsonValueKind.Number ? s.GetDouble() : 0,
            Tekst(r, "modell") ?? "opus");
    }

    private static List<ClaudeValg> LesValg(JsonElement rot, int dybde)
    {
        var ut = new List<ClaudeValg>();
        if (!rot.TryGetProperty("valg", out var liste) || liste.ValueKind != JsonValueKind.Array) return ut;
        foreach (var v in liste.EnumerateArray())
        {
            var tittel = (Tekst(v, "tittel") ?? "").Trim();
            if (tittel.Length == 0) continue;
            var type = (Tekst(v, "type") ?? "") switch
            {
                "utkast" => ClaudeValgType.Utkast,
                "arkiver" => ClaudeValgType.Arkiver,
                "i_morgen" => ClaudeValgType.IMorgen,
                "gjoremal" => ClaudeValgType.Gjoremal,
                "neste" => ClaudeValgType.Neste,
                _ => ClaudeValgType.Annet,
            };
            ClaudeNiva? neste = null;
            if (type == ClaudeValgType.Neste && dybde < 2 && v.TryGetProperty("neste", out var n) && n.ValueKind == JsonValueKind.Object)
            {
                var under = LesValg(n, dybde + 1);
                if (under.Count > 0) neste = new ClaudeNiva(Tekst(n, "les") ?? "", under);
            }
            if (type == ClaudeValgType.Neste && neste == null) continue;
            if (type == ClaudeValgType.Utkast && string.IsNullOrWhiteSpace(Tekst(v, "tekst"))) continue;
            ut.Add(new ClaudeValg(
                tittel,
                Tekst(v, "beskrivelse") ?? "",
                type,
                Tekst(v, "tekst"),
                v.TryGetProperty("svar_alle", out var sa) && sa.ValueKind == JsonValueKind.True,
                Tekst(v, "t"),
                Tekst(v, "w"),
                Tekst(v, "hint"),
                neste));
        }
        return ut;
    }

    private static string? Tekst(JsonElement r, string navn) =>
        r.ValueKind == JsonValueKind.Object && r.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;

    private static IReadOnlyList<string> Liste(JsonElement r, string navn) =>
        r.TryGetProperty(navn, out var v) && v.ValueKind == JsonValueKind.Array
            ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!).Where(x => x.Trim().Length > 0).ToList()
            : Array.Empty<string>();
}
