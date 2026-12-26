using System.Globalization;

namespace Budsjett.Core;

/// <summary>Klokka og ventetiden, så testene kan styre dem.</summary>
public interface IKlokke
{
    DateTimeOffset Naa { get; }
    Task Vent(TimeSpan tid, CancellationToken avbryt = default);
}

/// <summary>PC-ens klokke.</summary>
public sealed class Systemklokke : IKlokke
{
    public DateTimeOffset Naa => DateTimeOffset.UtcNow;
    public Task Vent(TimeSpan tid, CancellationToken avbryt = default) => Task.Delay(tid, avbryt);
}

/// <summary>
/// Datoer i budsjettet. En budsjettmåned er alltid norsk tid: med PC-ens tidssone ville pengene blitt fordelt i feil måned
/// når Tor er i utlandet. En måned er en <see cref="DateOnly"/> med dag 1.
/// </summary>
public static class Dato
{
    /// <summary>Norsk tid. Windows kjenner IANA-navnet fra versjon 1903; det gamle navnet er reserve.</summary>
    public static readonly TimeZoneInfo Oslo = FinnOslo();

    private static TimeZoneInfo FinnOslo()
    {
        foreach (var navn in new[] { "Europe/Oslo", "W. Europe Standard Time" })
        {
            try { return TimeZoneInfo.FindSystemTimeZoneById(navn); }
            catch (Exception e) when (e is TimeZoneNotFoundException or InvalidTimeZoneException) { }
        }
        return TimeZoneInfo.Local;
    }

    public static DateTime Norsk(DateTimeOffset t) => TimeZoneInfo.ConvertTime(t, Oslo).DateTime;
    public static DateOnly Dag(DateTimeOffset t) => DateOnly.FromDateTime(Norsk(t));
    public static DateOnly Maned(DateTimeOffset t) => ForsteIManed(Dag(t));
    public static DateOnly ForsteIManed(DateOnly d) => new(d.Year, d.Month, 1);

    /// <summary>Hele måneder fra måneden <paramref name="fra"/> ligger i, til måneden <paramref name="til"/> ligger i.</summary>
    public static int ManederTil(DateOnly fra, DateOnly til) => (til.Year - fra.Year) * 12 + til.Month - fra.Month;

    public static string Iso(DateOnly d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    /// <summary>Datoen i «2026-12-05» eller «2026-12-05T10:00:00Z» (de ti første tegnene), eller null.</summary>
    public static DateOnly? Les(string? s) =>
        s is { Length: >= 10 } && DateOnly.TryParseExact(s.AsSpan(0, 10), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d) ? d : null;

    /// <summary>Et tidspunkt fra serveren, med eller uten desimaler på sekundene. Bare en dato gir midnatt norsk tid.</summary>
    public static DateTimeOffset? LesTid(string? s)
    {
        if (string.IsNullOrWhiteSpace(s)) return null;
        if (s.Length <= 10) return Les(s) is { } d ? Midnatt(d) : null;
        return DateTimeOffset.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var t) ? t
            : Les(s) is { } bareDag ? Midnatt(bareDag) : null;
    }

    /// <summary>Klokkeslettet på dagen, norsk tid.</summary>
    public static DateTimeOffset Kl(DateOnly d, int time)
    {
        var lokal = d.ToDateTime(new TimeOnly(time, 0));
        return new DateTimeOffset(lokal, Oslo.GetUtcOffset(lokal));
    }

    private static DateTimeOffset Midnatt(DateOnly d) => Kl(d, 0);
}
