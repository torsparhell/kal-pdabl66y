using System.Globalization;
using System.Text;

namespace Almanakk.Core;

/// <summary>
/// All dato- og ukeregning (CalendarMath i Swift): norsk kalender, mandag først og ISO-uker. Et tidspunkt er alltid
/// <see cref="DateTimeOffset"/>, og dager og klokkeslett regnes i <see cref="Sone"/>, så sommertid blir riktig.
/// </summary>
public static class Tid
{
    /// <summary>Tidssonen appen viser i. PC-ens sone; testene bruker Europe/Oslo.</summary>
    public static TimeZoneInfo Sone { get; set; } = TimeZoneInfo.Local;

    /// <summary>Navnet Google og ICS bruker («Europe/Oslo»), også når Windows kaller den «W. Europe Standard Time».</summary>
    public static string SoneNavn =>
        Sone.HasIanaId ? Sone.Id : TimeZoneInfo.TryConvertWindowsIdToIanaId(Sone.Id, out var iana) ? iana : "Europe/Oslo";

    public static DateTime Lokal(DateTimeOffset d) => TimeZoneInfo.ConvertTime(d, Sone).DateTime;

    /// <summary>
    /// Klokkeslettet på urskiven → tidspunkt. Finnes det ikke (timen som hoppes over om våren), flyttes det en time fram.
    /// Finnes det to ganger (om høsten), brukes det første.
    /// </summary>
    public static DateTimeOffset FraLokal(DateTime l, TimeZoneInfo? sone = null)
    {
        sone ??= Sone;
        l = DateTime.SpecifyKind(l, DateTimeKind.Unspecified);
        if (sone.IsInvalidTime(l))
        {
            var foer = sone.GetUtcOffset(l.AddHours(-3));
            return TimeZoneInfo.ConvertTime(new DateTimeOffset(l, foer), sone);
        }
        var avvik = sone.IsAmbiguousTime(l) ? sone.GetAmbiguousTimeOffsets(l).Max() : sone.GetUtcOffset(l);
        return new DateTimeOffset(l, avvik);
    }

    public static DateTimeOffset Paa(int aar, int maaned, int dag, int time = 0, int minutt = 0, int sekund = 0) =>
        FraLokal(new DateTime(aar, maaned, dag, time, minutt, sekund));

    public static DateTimeOffset DagStart(DateTimeOffset d) => FraLokal(Lokal(d).Date);

    public static DateTimeOffset LeggTilDager(DateTimeOffset d, int n) => n == 0 ? d : FraLokal(Lokal(d).AddDays(n));
    public static DateTimeOffset LeggTilMaaneder(DateTimeOffset d, int n) => n == 0 ? d : FraLokal(Lokal(d).AddMonths(n));
    public static DateTimeOffset LeggTilAar(DateTimeOffset d, int n) => n == 0 ? d : FraLokal(Lokal(d).AddYears(n));

    /// <summary>Hele kalenderdager fra a til b (uavhengig av at et døgn kan ha 23 eller 25 timer).</summary>
    public static int DagerMellom(DateTimeOffset a, DateTimeOffset b) => (Lokal(b).Date - Lokal(a).Date).Days;

    public static bool SammeDag(DateTimeOffset a, DateTimeOffset b) => Lokal(a).Date == Lokal(b).Date;
    public static bool SammeMaaned(DateTimeOffset a, DateTimeOffset b)
    {
        DateTime x = Lokal(a), y = Lokal(b);
        return x.Year == y.Year && x.Month == y.Month;
    }

    public static DateTimeOffset MaanedStart(DateTimeOffset d)
    {
        var l = Lokal(d);
        return Paa(l.Year, l.Month, 1);
    }

    public static DateTimeOffset Mandag(DateTimeOffset d)
    {
        var l = Lokal(d).Date;
        return FraLokal(l.AddDays(-Ukedagsindeks(l)));
    }

    /// <summary>0 = mandag … 6 = søndag.</summary>
    public static int Ukedagsindeks(DateTimeOffset d) => Ukedagsindeks(Lokal(d));
    internal static int Ukedagsindeks(DateTime l) => ((int)l.DayOfWeek + 6) % 7;

    public static int Ukenummer(DateTimeOffset d) => ISOWeek.GetWeekOfYear(Lokal(d));
    public static int Dagtall(DateTimeOffset d) => Lokal(d).Day;
    public static string MaanedNokkel(DateTimeOffset d) => Lokal(d).ToString("yyyy-MM", CultureInfo.InvariantCulture);

    /// <summary>Dagen med dette klokkeslettet på urskiven.</summary>
    public static DateTimeOffset Kl(DateTimeOffset dag, int time, int minutt = 0) =>
        FraLokal(Lokal(dag).Date.AddHours(time).AddMinutes(minutt));

    /// <summary>
    /// Timer etter midnatt (0–24) slik det står på urskiven. Timelinjene tegnes med 24 like timer, så døgnene klokka stilles
    /// må regnes etter klokka og ikke sekunder siden midnatt.
    /// </summary>
    public static double Klokketimer(DateTimeOffset d, DateTimeOffset dagStart)
    {
        if (d <= dagStart) return 0;
        if (d >= LeggTilDager(dagStart, 1)) return 24;
        return Lokal(d).TimeOfDay.TotalHours;
    }

    /// <summary>Tidspunktet på dagen, med minutter etter midnatt etter urskiven.</summary>
    public static DateTimeOffset Klokkeslett(int minutter, DateTimeOffset dagStart)
    {
        int m = Math.Clamp(minutter, 0, 24 * 60 - 1);
        return Kl(dagStart, m / 60, m % 60);
    }

    public static DateTimeOffset Min(DateTimeOffset a, DateTimeOffset b) => a < b ? a : b;
    public static DateTimeOffset Maks(DateTimeOffset a, DateTimeOffset b) => a > b ? a : b;
}

/// <summary>Norske dato- og klokketekster, skrevet likt på alle PC-er uansett språk i Windows.</summary>
public static class Norsk
{
    public static readonly string[] Ukedager = ["mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag", "søndag"];
    public static readonly string[] UkedagerKort = ["man.", "tir.", "ons.", "tor.", "fre.", "lør.", "søn."];
    /// <summary>Én bokstav per dag, slik Tor vil ha det i måneden.</summary>
    public static readonly string[] Ukedagsbokstaver = ["M", "T", "O", "T", "F", "L", "S"];
    public static readonly string[] Maaneder =
        ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"];
    public static readonly string[] MaanederKort =
        ["jan.", "feb.", "mars", "apr.", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des."];

    /// <summary>Datomønstre som i Swift: EEEE EEE d dd MMMM MMM LLLL LLL MM yyyy HH mm ss, og 'tekst' i enkle hermetegn.</summary>
    public static string Dato(DateTimeOffset d, string moenster) => Dato(Tid.Lokal(d), moenster);

    public static string Dato(DateTime l, string moenster)
    {
        var ut = new StringBuilder();
        for (int i = 0; i < moenster.Length;)
        {
            char c = moenster[i];
            if (c == '\'')
            {
                int slutt = moenster.IndexOf('\'', i + 1);
                if (slutt < 0) slutt = moenster.Length;
                ut.Append(moenster, i + 1, slutt - i - 1);
                i = slutt + 1;
                continue;
            }
            if (!char.IsAsciiLetter(c)) { ut.Append(c); i++; continue; }
            int n = 1;
            while (i + n < moenster.Length && moenster[i + n] == c) n++;
            i += n;
            ut.Append((c, n) switch
            {
                ('E', 4) => Ukedager[Tid.Ukedagsindeks(l)],
                ('E', _) => UkedagerKort[Tid.Ukedagsindeks(l)],
                ('M' or 'L', 4) => Maaneder[l.Month - 1],
                ('M', 3) => MaanederKort[l.Month - 1],
                ('L', 3) => MaanederKort[l.Month - 1].TrimEnd('.'),
                ('M' or 'L', _) => l.Month.ToString(n == 2 ? "00" : "0", CultureInfo.InvariantCulture),
                ('d', _) => l.Day.ToString(n == 2 ? "00" : "0", CultureInfo.InvariantCulture),
                ('y', _) => l.Year.ToString("0000", CultureInfo.InvariantCulture),
                ('H', _) => l.Hour.ToString(n == 2 ? "00" : "0", CultureInfo.InvariantCulture),
                ('m', _) => l.Minute.ToString("00", CultureInfo.InvariantCulture),
                ('s', _) => l.Second.ToString("00", CultureInfo.InvariantCulture),
                _ => new string(c, n),
            });
        }
        return ut.ToString();
    }

    public static string Klokke(DateTimeOffset d) => Dato(d, "HH:mm");

    public static string StorForst(string s) => s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s[1..];

    /// <summary>«3 dager», «1 dag».</summary>
    public static string Antall(int n, string en, string flere) => n + " " + (n == 1 ? en : flere);

    /// <summary>Små bokstaver uten aksenter («Café» → «cafe»), men æ, ø og å beholdes ikke som egne aksenttegn: å → a som i Swift.</summary>
    public static string Foldet(string s)
    {
        var ut = new StringBuilder(s.Length);
        foreach (char c in s.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark) ut.Append(char.ToLowerInvariant(c));
        return ut.ToString().Normalize(NormalizationForm.FormC);
    }
}
