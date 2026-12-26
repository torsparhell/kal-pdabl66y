using System.Globalization;
using System.Text.RegularExpressions;

namespace Gjoreliste.Core;

/// <summary>Klokka og tidssonen. Byttes ut i testene.</summary>
public interface IKlokke
{
    DateTimeOffset Naa { get; }
    TimeZoneInfo Sone { get; }
}

/// <summary>PC-ens egen klokke og tidssone.</summary>
public sealed class Systemklokke : IKlokke
{
    public DateTimeOffset Naa => DateTimeOffset.UtcNow;
    public TimeZoneInfo Sone => TimeZoneInfo.Local;
}

/// <summary>
/// Datoer som «yyyy-MM-dd» i lokal tid, slik databasen og de andre appene bruker dem. Slike datoer kan sammenlignes som
/// tekst. En ugyldig dato leses som i dag, som i Swift-koden.
/// </summary>
public sealed class Tid
{
    /// <summary>«På ubestemt tid».</summary>
    public const string Ubestemt = "9999-12-31";

    private static readonly string[] Ukedag = { "søn", "man", "tir", "ons", "tor", "fre", "lør" };
    private static readonly string[] UkedagLang = { "søndag", "mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag" };
    private static readonly string[] Maaned =
        { "januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember" };
    private static readonly Regex Brok = new(@"[.,]\d+", RegexOptions.CultureInvariant);

    private readonly IKlokke _klokke;
    private readonly Dictionary<string, DateTimeOffset?> _lest = new(StringComparer.Ordinal);

    public Tid(IKlokke klokke) => _klokke = klokke;

    public DateTimeOffset Naa => _klokke.Naa;
    public string IDag => Iso(_klokke.Naa);

    /// <summary>Den lokale datoen til et tidspunkt.</summary>
    public string Iso(DateTimeOffset t) => Skriv(DateOnly.FromDateTime(Lokal(t).DateTime));

    public DateTimeOffset Lokal(DateTimeOffset t) => TimeZoneInfo.ConvertTime(t, _klokke.Sone);

    /// <summary>Tidspunktet for et lokalt klokkeslett. Hopper klokka over det (sommertid), brukes timen etter.</summary>
    public DateTimeOffset Lokalt(string dag, int time, int minutt)
    {
        DateTime d = Dag(dag).ToDateTime(new TimeOnly(Math.Clamp(time, 0, 23), Math.Clamp(minutt, 0, 59)));
        if (_klokke.Sone.IsInvalidTime(d)) d = d.AddHours(1);
        return new DateTimeOffset(d, _klokke.Sone.GetUtcOffset(d));
    }

    public DateOnly Dag(string? s) => Prov(s) ?? DateOnly.FromDateTime(Lokal(_klokke.Naa).DateTime);

    public static DateOnly? Prov(string? s) =>
        s is { Length: >= 10 } && DateOnly.TryParseExact(s.AsSpan(0, 10), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateOnly d) ? d : null;

    public static string Skriv(DateOnly d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    public string Legg(string dag, int dager)
    {
        long n = (long)Dag(dag).DayNumber + dager;
        return Skriv(DateOnly.FromDayNumber((int)Math.Clamp(n, 0, DateOnly.MaxValue.DayNumber)));
    }

    /// <summary>Dager fra b til a.</summary>
    public int Diff(string a, string b) => Dag(a).DayNumber - Dag(b).DayNumber;

    /// <summary>«i dag», «i morgen» eller «tir 5.1».</summary>
    public string Navn(string dag)
    {
        int k = Diff(dag, IDag);
        if (k <= 0) return "i dag";
        if (k == 1) return "i morgen";
        DateOnly d = Dag(dag);
        return Ukedag[(int)d.DayOfWeek] + " " + d.Day + "." + d.Month;
    }

    /// <summary>«tir 5.1», med år når det ikke er i år.</summary>
    public string Kort(string dag)
    {
        DateOnly d = Dag(dag);
        string aar = d.Year != Dag(IDag).Year ? "." + d.Year : "";
        return Ukedag[(int)d.DayOfWeek] + " " + d.Day + "." + d.Month + aar;
    }

    /// <summary>«tirsdag 5. januar».</summary>
    public string Lang(string dag)
    {
        DateOnly d = Dag(dag);
        return UkedagLang[(int)d.DayOfWeek] + " " + d.Day + ". " + Maaned[d.Month - 1];
    }

    /// <summary>«tir 5.1. kl. 08:30».</summary>
    public string MedKlokke(DateTimeOffset t)
    {
        DateTimeOffset l = Lokal(t);
        return Ukedag[(int)l.DayOfWeek] + " " + l.Day + "." + l.Month + ". kl. " + Kl(t);
    }

    /// <summary>«08:30».</summary>
    public string Kl(DateTimeOffset t) => Lokal(t).ToString("HH:mm", CultureInfo.InvariantCulture);

    public string NaaIso() => IsoTid(_klokke.Naa);

    /// <summary>Tidspunktet slik appene skriver det: «2026-12-26T10:00:00Z».</summary>
    public static string IsoTid(DateTimeOffset t) => t.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);

    /// <summary>
    /// Leser et fullt tidspunkt med tidssone, med eller uten brøkdeler. Bare en dato gir null, som i Swift-koden.
    /// </summary>
    public DateTimeOffset? Les(string? s)
    {
        if (string.IsNullOrEmpty(s)) return null;
        if (_lest.TryGetValue(s, out DateTimeOffset? kjent)) return kjent;
        DateTimeOffset? svar = null;
        string t = Brok.Replace(s, "", 1);
        // «+00» fra databasen er også en gyldig sone
        if (t.Length >= 3 && (t[^3] == '+' || t[^3] == '-') && t.Contains(':')) t += ":00";
        if (t.Length >= 20 && (t[10] == 'T' || t[10] == ' ')
            && DateTimeOffset.TryParseExact(t.Remove(10, 1).Insert(10, "T"), new[] { "yyyy-MM-dd'T'HH:mm:ssK", "yyyy-MM-dd'T'HH:mm:sszzz" },
                CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out DateTimeOffset r))
            svar = r;
        if (_lest.Count > 20000) _lest.Clear();
        _lest[s] = svar;
        return svar;
    }

    /// <summary>Den lokale dagen et tidspunkt fra databasen hører til. Bare en dato gir datoen selv.</summary>
    public string? LokalDag(string? tidspunkt)
    {
        if (string.IsNullOrEmpty(tidspunkt)) return null;
        return Les(tidspunkt) is DateTimeOffset t ? Iso(t) : tidspunkt[..Math.Min(10, tidspunkt.Length)];
    }

    /// <summary>Et tall rundet bort fra null, som Swift gjør det.</summary>
    internal static int Rund(double v) => (int)Math.Round(v, MidpointRounding.AwayFromZero);

    internal static string For10(string s) => s.Length > 10 ? s[..10] : s;
}
