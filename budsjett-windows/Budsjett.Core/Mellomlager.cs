using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using Felles.Core;

namespace Budsjett.Core;

/// <summary>
/// Vern av filene på disken. Windows-appen gir en utgave som bruker DPAPI, så bare Windows-brukeren selv kan lese dem.
/// Uten vern (tester) lagres de som ren tekst.
/// </summary>
public interface IFilvern
{
    string Lukk(string tekst);
    /// <summary>Kaster når teksten ikke kan åpnes.</summary>
    string Apne(string lukket);
}

/// <summary>Lagrer ren tekst.</summary>
public sealed class UtenVern : IFilvern
{
    public string Lukk(string tekst) => tekst;
    public string Apne(string lukket) => lukket;
}

/// <summary>
/// Alt appen leser, lagres på PC-en og vises når nettet er borte. I tillegg ligger alle transaksjonene for de siste
/// 12 månedene i én fil, så de kan filtreres uten nett. Alle kall er trygge fra flere tråder.
/// </summary>
public sealed class Mellomlager
{
    /// <summary>Handlinger som bare leser: svarene kan lagres og brukes uten nett.</summary>
    public static readonly IReadOnlySet<string> Lese = new HashSet<string>
    {
        "oversikt", "kategorier", "transaksjoner", "plan", "historikk", "regler", "undergrupper", "koblinger", "skjulte_kontoer",
        "planlagte", "pengealder_historikk", "inntekter", "prognose", "prognose_historikk",
    };

    private const string AlleFil = "transaksjoner-12mnd.json";
    private readonly string _mappe;
    private readonly IFilvern _vern;
    private readonly object _laas = new();
    private IReadOnlyList<Transaksjon>? _alle;
    private bool _alleLest;
    private readonly Dictionary<string, (string Tekst, DateTimeOffset Tid)> _minne = new();
    private bool _paaDisk = true;

    public Mellomlager(string mappe, IFilvern? vern = null)
    {
        _mappe = mappe;
        _vern = vern ?? new UtenVern();
    }

    /// <summary>
    /// Av når tallene ligger på PC-programmet: ingenting av det som leses, skrives til disken, og det som lå der, slettes.
    /// DPAPI stenger bare andre Windows-brukere ute, ikke andre programmer, så et lager på disk ville vist tall uten opplåsing.
    /// </summary>
    public bool PaaDisk
    {
        get { lock (_laas) return _paaDisk; }
        set
        {
            lock (_laas)
            {
                if (_paaDisk == value) return;
                _paaDisk = value;
                SlettAlt();
            }
        }
    }

    internal static string Nokkel(string handling, JsonObject body)
    {
        var sortert = new JsonObject(body.OrderBy(p => p.Key, StringComparer.Ordinal).Select(p => KeyValuePair.Create(p.Key, p.Value?.DeepClone())));
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(handling + sortert.ToJsonString()))).ToLowerInvariant();
    }

    public void Lagre(string svar, string handling, JsonObject body)
    {
        // Søk lagres ikke: det ville blitt én fil per bokstav
        if (!string.IsNullOrEmpty((string?)body["sok"])) return;
        SkrivFil(Nokkel(handling, body) + ".json", svar);
    }

    public (JsonElement Data, DateTimeOffset Tid)? Hent(string handling, JsonObject body)
    {
        var navn = Nokkel(handling, body) + ".json";
        if (LesFil(navn) is not { } tekst) return null;
        try
        {
            using var dok = JsonDocument.Parse(tekst);
            return (dok.RootElement.Clone(), Tid(navn));
        }
        catch (JsonException) { return null; }
    }

    private DateTimeOffset Tid(string navn)
    {
        lock (_laas)
            return !_paaDisk && _minne.TryGetValue(navn, out var m) ? m.Tid : File.GetLastWriteTimeUtc(Path.Combine(_mappe, navn));
    }

    /// <summary>Tømmer lageret ved utlogging.</summary>
    public void SlettAlt()
    {
        lock (_laas)
        {
            _alle = null;
            _alleLest = true;
            _minne.Clear();
            if (!Directory.Exists(_mappe)) return;
            foreach (var f in Directory.EnumerateFiles(_mappe))
            {
                try { File.Delete(f); }
                catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* i bruk: overskrives ved neste henting */ }
            }
        }
    }

    /// <summary>Alle transaksjonene for de siste 12 månedene, eller tom liste når de ikke er hentet.</summary>
    public IReadOnlyList<Transaksjon> AlleTransaksjoner() => Alle() ?? Array.Empty<Transaksjon>();

    private IReadOnlyList<Transaksjon>? Alle()
    {
        lock (_laas)
        {
            if (_alleLest) return _alle;
            _alleLest = true;
            if (LesFil(AlleFil) is not { } tekst) return null;
            try
            {
                using var dok = JsonDocument.Parse(tekst);
                return _alle = dok.RootElement.Liste("transaksjoner", Transaksjon.Les);
            }
            catch (JsonException) { return null; }
        }
    }

    public void LagreAlle(IReadOnlyList<Transaksjon> liste)
    {
        lock (_laas)
        {
            _alle = liste;
            _alleLest = true;
            SkrivFil(AlleFil, new JsonObject { ["transaksjoner"] = new JsonArray(liste.Select(t => (JsonNode?)t.Json()).ToArray()) }.ToJsonString(Json.Valg));
        }
    }

    /// <summary>Filtrerer de lagrede transaksjonene slik serveren gjør, eller null når ingenting er lagret.</summary>
    public IReadOnlyList<Transaksjon>? Filtrer(JsonObject f)
    {
        if (Alle() is not { } alle) return null;
        return Utvalg(alle, f).OrderByDescending(t => t.Dato, StringComparer.Ordinal)
            .Skip((int?)f["offset"] ?? 0).Take((int?)f["limit"] ?? 200).ToList();
    }

    /// <summary>Radene som passer til filteret, i den rekkefølgen de står.</summary>
    internal static IEnumerable<Transaksjon> Utvalg(IEnumerable<Transaksjon> liste, JsonObject f)
    {
        if ((string?)f["konto_id"] is { } konto) liste = liste.Where(t => t.KontoId == konto);
        if ((string?)f["kategori_id"] is { } kat) liste = liste.Where(t => t.KategoriId == kat || t.Deler.Any(d => d.KategoriId == kat));
        if ((string?)f["maned"] is { Length: >= 7 } m) liste = liste.Where(t => t.Dato.StartsWith(m[..7], StringComparison.Ordinal));
        if ((string?)f["for_dato"] is { } dato) liste = liste.Where(t => string.CompareOrdinal(t.Dato, dato) < 0);
        if ((bool?)f["ikke_godkjent"] == true) liste = liste.Where(t => !t.Godkjent);
        if ((bool?)f["venter_faktura"] == true) liste = liste.Where(t => t.VenterFaktura);
        if ((bool?)f["ukategorisert"] == true) liste = liste.Where(t => t.TrengerKategori);
        if ((string?)f["sok"] is { Length: > 0 } s)
            liste = liste.Where(t => new[] { t.Motpart, t.Tekst, t.Notat }.Any(x => x?.Contains(s, StringComparison.OrdinalIgnoreCase) == true));
        return liste;
    }

    private string? LesFil(string navn)
    {
        lock (_laas)
        {
            if (!_paaDisk) return _minne.TryGetValue(navn, out var m) ? m.Tekst : null;
            try
            {
                var fil = Path.Combine(_mappe, navn);
                return File.Exists(fil) ? _vern.Apne(File.ReadAllText(fil)) : null;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or CryptographicException or FormatException) { return null; }
        }
    }

    private void SkrivFil(string navn, string tekst)
    {
        lock (_laas)
        {
            if (!_paaDisk) { _minne[navn] = (tekst, DateTimeOffset.UtcNow); return; }
            // Går det ikke å lagre (full disk), virker appen som før med nett
            try { Atomisk.Skriv(Path.Combine(_mappe, navn), _vern.Lukk(tekst)); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or CryptographicException) { }
        }
    }
}
