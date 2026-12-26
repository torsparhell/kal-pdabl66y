using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace Felles.Core;

/// <summary>Det talen ble tolket som. <paramref name="Resten"/> er ordene «*» sto for, slik de ble sagt.</summary>
public sealed record Talevalg(string Navn, string Resten);

/// <summary>
/// Tolker talte norske kommandoer på PC-en (gratis, med en gang). Appen registrerer kommandoer med uttrykk; alt som ikke
/// passer, går til <see cref="Fritekst"/> (vanligvis Claude eller et nytt gjøremål).
///
/// Et uttrykk må passe hele setningen, så et diktat som begynner med «slett» aldri sletter noe. Slutter uttrykket på «*»,
/// tar det imot resten av setningen: «søk etter *». Fyllord («den», «bare») overses, og «takk» og «nå» godtas til slutt.
/// </summary>
/// <example>
/// <code>
/// var tale = new Talekommandoer("oppgaven", "gjøremålet")
///     .Legg("ferdig", _ => FerdigAsync(), "ferdig", "kryss av")
///     .Legg("søk", r => SokAsync(r), "søk etter *", "finn *")
///     .Legg("avbryt", _ => Skjul(), Talekommandoer.Avbrytord)
///     .Fritekst(t => NyttGjoremalAsync(t));
/// await tale.UtforAsync("Kryss av den, takk.");
/// </code>
/// </example>
public sealed class Talekommandoer
{
    /// <summary>Vanlige ord for å avbryte.</summary>
    public static readonly string[] Avbrytord = { "avbryt", "glem det", "stopp" };

    private static readonly string[] VanligFyll = { "den", "denne", "et", "en", "bare" };
    private static readonly HashSet<string> Hoflighet = new(StringComparer.Ordinal) { "takk", "nå" };

    private readonly HashSet<string> _fyll;
    private readonly List<Uttrykk> _uttrykk = new();
    private readonly Dictionary<string, Func<string, Task>> _handlinger = new(StringComparer.Ordinal);
    private Func<string, Task>? _fritekst;

    private sealed record Uttrykk(string Navn, string[] Ord, bool TarResten);

    /// <param name="fyllord">Appens egne ord som kan stå i en kommando uten å endre den, for eksempel «oppgaven».</param>
    public Talekommandoer(params string[] fyllord)
    {
        _fyll = VanligFyll.Concat(fyllord.Select(Rens)).Where(o => o.Length > 0).ToHashSet(StringComparer.Ordinal);
    }

    /// <summary>Registrerer en kommando. <paramref name="handling"/> får ordene «*» sto for (tom uten «*»).</summary>
    public Talekommandoer Legg(string navn, Func<string, Task> handling, params string[] uttrykk)
    {
        if (uttrykk.Length == 0) throw new ArgumentException("Kommandoen trenger minst ett uttrykk.", nameof(uttrykk));
        foreach (string u in uttrykk)
        {
            string[] biter = Del(u);
            bool tar = biter.Length > 0 && biter[^1] == "*";
            // Er alle ordene i et uttrykk fyllord («av»), kan det aldri kjennes igjen
            string[] ord = (tar ? biter[..^1] : biter).Select(Rens).Where(o => o.Length > 0 && !_fyll.Contains(o)).ToArray();
            if (ord.Length == 0) throw new ArgumentException("Uttrykket «" + u + "» har bare fyllord.", nameof(uttrykk));
            _uttrykk.Add(new Uttrykk(navn, ord, tar));
        }
        _handlinger[navn] = handling;
        return this;
    }

    /// <summary>Tar imot alt som ikke er en kommando, slik det ble sagt.</summary>
    public Talekommandoer Fritekst(Func<string, Task> handling)
    {
        _fritekst = handling;
        return this;
    }

    /// <summary>Kommandoen som ble sagt, eller null når det er fritekst.</summary>
    public Talevalg? Tolk(string? tale)
    {
        string[] sagt = Del(tale);
        string[] ord = sagt.Select(Rens).ToArray();

        // Hele setningen først
        string[] kjerne = ord.Where(o => o.Length > 0 && !_fyll.Contains(o)).ToArray();
        int slutt = kjerne.Length;
        // «takk» og «nå» godtas bare ETTER et kommandoord, aldri alene: «nei takk» er ikke en kommando
        while (slutt > 1 && Hoflighet.Contains(kjerne[slutt - 1])) slutt--;
        Uttrykk? hel = _uttrykk.FirstOrDefault(u => !u.TarResten && u.Ord.AsSpan().SequenceEqual(kjerne))
            ?? _uttrykk.FirstOrDefault(u => !u.TarResten && u.Ord.AsSpan().SequenceEqual(kjerne.AsSpan(0, slutt)));
        if (hel != null) return new Talevalg(hel.Navn, "");

        // Så de som tar imot resten. Lengste uttrykk vinner: «legg til i handlelista *» foran «legg til *»
        foreach (Uttrykk u in _uttrykk.Where(u => u.TarResten).OrderByDescending(u => u.Ord.Length))
        {
            int i = 0, treff = 0;
            for (; i < ord.Length && treff < u.Ord.Length; i++)
            {
                if (ord[i] == u.Ord[treff]) treff++;
                else if (ord[i].Length > 0 && !_fyll.Contains(ord[i])) break;
            }
            if (treff < u.Ord.Length) continue;
            string resten = string.Join(' ', sagt[i..]).Trim().TrimStart(',', ':', '-', '–').TrimEnd('.', ' ').Trim();
            if (resten.Any(char.IsLetterOrDigit)) return new Talevalg(u.Navn, resten);
        }
        return null;
    }

    /// <summary>Gjør kommandoen, eller sender teksten til fritekst. Gir valget, eller null når det ble fritekst.</summary>
    public async Task<Talevalg?> UtforAsync(string tale)
    {
        Talevalg? valg = Tolk(tale);
        if (valg != null) await _handlinger[valg.Navn](valg.Resten);
        else if (_fritekst != null && !string.IsNullOrWhiteSpace(tale)) await _fritekst(tale.Trim());
        return valg;
    }

    private static string[] Del(string? tekst) =>
        (tekst ?? "").Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);

    /// <summary>Små bokstaver uten tegn: «E-posten,» → «eposten».</summary>
    private static string Rens(string ord) => string.Concat(ord.Where(char.IsLetterOrDigit)).ToLowerInvariant();
}
