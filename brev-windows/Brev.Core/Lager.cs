using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Data.Sqlite;

namespace Brev.Core;

/// <summary>
/// Det lokale lageret (som iPhone/Mac 21.12.2026): de nyeste e-postene per konto ligger på PC-en med hode og tekst,
/// så søket finner dem med en gang – også ord som bare står i teksten. Én SQLite-fil. En e-post kjennes igjen på
/// Message-ID, så den finnes igjen etter at den er flyttet til en annen mappe.
/// Alle kall er trygge fra flere tråder (én forbindelse, én om gangen).
/// </summary>
public sealed class EpostLager : IDisposable
{
    /// <summary>Hvor mye tekst som tas vare på per e-post (søket trenger ikke mer).</summary>
    public const int MaksTekst = 60_000;

    /// <summary>HTML større enn dette lagres ikke (da hentes e-posten fra serveren når den åpnes).</summary>
    public const int MaksHtml = 400_000;

    private readonly object _laas = new();
    private readonly SqliteConnection _db;

    public EpostLager(string fil)
    {
        var mappe = Path.GetDirectoryName(fil);
        if (!string.IsNullOrEmpty(mappe)) Directory.CreateDirectory(mappe);
        _db = new SqliteConnection(new SqliteConnectionStringBuilder { DataSource = fil }.ToString());
        _db.Open();
        Kjor("pragma journal_mode=wal");
        Kjor("pragma synchronous=normal");
        Kjor(@"create table if not exists epost(
                 konto text not null,
                 mid text not null,
                 dato integer not null,
                 hode text not null,
                 sok text not null,
                 tekst text,
                 html text,
                 primary key(konto, mid)) without rowid");
        Kjor("create index if not exists epost_dato on epost(konto, dato desc)");
    }

    public void Dispose()
    {
        lock (_laas) _db.Dispose();
    }

    private void Kjor(string sql)
    {
        using var k = _db.CreateCommand();
        k.CommandText = sql;
        k.ExecuteNonQuery();
    }

    /// <summary>Nøkkelen e-posten lagres under: Message-ID, ellers mappe og UID.</summary>
    public static string Nokkel(MessageSummary m) =>
        !string.IsNullOrEmpty(m.MessageId) ? m.MessageId! : "uid:" + m.Folder + ":" + m.UidValidity + ":" + m.Uid;

    private static string Sokefelt(MessageSummary m, string? tekst) =>
        string.Join(" ",
            m.Subject, m.RawSubject, m.FromName, m.FromAddress,
            string.Join(" ", m.To.Concat(m.Cc).Select(a => a.Name + " " + a.Address)),
            m.Preview, tekst ?? "").ToLowerInvariant();

    /// <summary>
    /// Legger inn hodene (emne, fra, til, dato, mappe og UID). Tekst som alt er lagret, beholdes. Ligger e-posten
    /// nå i en annen mappe enn sist, er det den nye plassen som gjelder.
    /// </summary>
    public void LagreHoder(IEnumerable<MessageSummary> eposter)
    {
        lock (_laas)
        {
            using var t = _db.BeginTransaction();
            using var finn = _db.CreateCommand();
            finn.Transaction = t;
            finn.CommandText = "select tekst from epost where konto=$k and mid=$m";
            var fk = finn.Parameters.Add("$k", SqliteType.Text);
            var fm = finn.Parameters.Add("$m", SqliteType.Text);

            using var sett = _db.CreateCommand();
            sett.Transaction = t;
            sett.CommandText = @"insert into epost(konto, mid, dato, hode, sok) values($k, $m, $d, $h, $s)
                                 on conflict(konto, mid) do update set dato=excluded.dato, hode=excluded.hode, sok=excluded.sok";
            var sk = sett.Parameters.Add("$k", SqliteType.Text);
            var sm = sett.Parameters.Add("$m", SqliteType.Text);
            var sd = sett.Parameters.Add("$d", SqliteType.Integer);
            var sh = sett.Parameters.Add("$h", SqliteType.Text);
            var ss = sett.Parameters.Add("$s", SqliteType.Text);

            foreach (var m in eposter)
            {
                if (m.IsDraft) continue;
                var konto = m.AccountId.ToString("N");
                var mid = Nokkel(m);
                fk.Value = konto;
                fm.Value = mid;
                var tekst = finn.ExecuteScalar() as string;
                sk.Value = konto;
                sm.Value = mid;
                sd.Value = m.Date.ToUnixTimeSeconds();
                sh.Value = JsonSerializer.Serialize(m);
                ss.Value = Sokefelt(m, tekst);
                sett.ExecuteNonQuery();
            }
            t.Commit();
        }
    }

    /// <summary>Lagrer teksten (og HTML-en når den ikke er for stor) til en e-post.</summary>
    public void LagreTekst(MessageSummary m, string? tekst, string? html)
    {
        var ren = RenTekst(tekst, html);
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            k.CommandText = @"insert into epost(konto, mid, dato, hode, sok, tekst, html) values($k, $m, $d, $h, $s, $t, $x)
                              on conflict(konto, mid) do update set sok=excluded.sok, tekst=excluded.tekst, html=excluded.html";
            k.Parameters.AddWithValue("$k", m.AccountId.ToString("N"));
            k.Parameters.AddWithValue("$m", Nokkel(m));
            k.Parameters.AddWithValue("$d", m.Date.ToUnixTimeSeconds());
            k.Parameters.AddWithValue("$h", JsonSerializer.Serialize(m));
            k.Parameters.AddWithValue("$s", Sokefelt(m, ren));
            k.Parameters.AddWithValue("$t", ren);
            k.Parameters.AddWithValue("$x", html != null && html.Length <= MaksHtml ? html : (object)DBNull.Value);
            k.ExecuteNonQuery();
        }
    }

    /// <summary>Nøklene til e-postene hos kontoen som alt har teksten lagret.</summary>
    public HashSet<string> MedTekst(Guid konto)
    {
        var ut = new HashSet<string>(StringComparer.Ordinal);
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            k.CommandText = "select mid from epost where konto=$k and tekst is not null";
            k.Parameters.AddWithValue("$k", konto.ToString("N"));
            using var les = k.ExecuteReader();
            while (les.Read()) ut.Add(les.GetString(0));
        }
        return ut;
    }

    /// <summary>Teksten og HTML-en som er lagret for e-posten, eller null når den ikke er lagret.</summary>
    public (string? Tekst, string? Html)? Innhold(MessageSummary m)
    {
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            k.CommandText = "select tekst, html from epost where konto=$k and mid=$m and tekst is not null";
            k.Parameters.AddWithValue("$k", m.AccountId.ToString("N"));
            k.Parameters.AddWithValue("$m", Nokkel(m));
            using var les = k.ExecuteReader();
            if (!les.Read()) return null;
            return (les.IsDBNull(0) ? null : les.GetString(0), les.IsDBNull(1) ? null : les.GetString(1));
        }
    }

    /// <summary>
    /// Søker i lageret: nyeste først, høyst <paramref name="maks"/> treff. <paramref name="kontoer"/> = bare disse
    /// kontoene (null = alle).
    /// </summary>
    public List<MessageSummary> Sok(Sokesporsmal sporsmal, int maks = 200, IReadOnlyCollection<Guid>? kontoer = null)
    {
        var ut = new List<MessageSummary>();
        if (sporsmal.ErTomt) return ut;
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            var hvor = new List<string>();
            var i = 0;
            foreach (var verdi in sporsmal.AlleVerdier())
            {
                var navn = "$v" + i++;
                hvor.Add("sok like " + navn + " escape '\\'");
                k.Parameters.AddWithValue(navn, "%" + verdi.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_") + "%");
            }
            k.CommandText = "select hode, tekst from epost where " + string.Join(" and ", hvor) + " order by dato desc limit 2000";
            using var les = k.ExecuteReader();
            while (les.Read() && ut.Count < maks)
            {
                MessageSummary? m;
                try
                {
                    m = JsonSerializer.Deserialize<MessageSummary>(les.GetString(0));
                }
                catch (JsonException)
                {
                    continue;
                }
                if (m == null || (kontoer != null && !kontoer.Contains(m.AccountId))) continue;
                var tekst = les.IsDBNull(1) ? null : les.GetString(1);
                if (!sporsmal.Passer(m, tekst?.ToLowerInvariant())) continue;
                // Hentet uten forhåndsvisning (bare hodet): vis starten av den lagrede teksten i lista
                if (m.Preview.Length == 0 && !string.IsNullOrEmpty(tekst))
                    m = m with { Preview = tekst.Length > Forhandsvisning.MaksLengde ? tekst[..Forhandsvisning.MaksLengde] : tekst };
                ut.Add(m);
            }
        }
        return ut;
    }

    /// <summary>Beholder de <paramref name="antall"/> nyeste hos kontoen og sletter resten.</summary>
    public void Behold(Guid konto, int antall)
    {
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            k.CommandText = @"delete from epost where konto=$k and mid not in
                              (select mid from epost where konto=$k order by dato desc limit $n)";
            k.Parameters.AddWithValue("$k", konto.ToString("N"));
            k.Parameters.AddWithValue("$n", antall);
            k.ExecuteNonQuery();
        }
    }

    /// <summary>Sletter alt som hører til kontoer som ikke finnes lenger.</summary>
    public void BeholdKontoer(IReadOnlyCollection<Guid> finnes)
    {
        lock (_laas)
        {
            var kjente = new List<string>();
            using (var k = _db.CreateCommand())
            {
                k.CommandText = "select distinct konto from epost";
                using var les = k.ExecuteReader();
                while (les.Read()) kjente.Add(les.GetString(0));
            }
            var behold = new HashSet<string>(finnes.Select(g => g.ToString("N")));
            foreach (var konto in kjente.Where(k => !behold.Contains(k)))
            {
                using var slett = _db.CreateCommand();
                slett.CommandText = "delete from epost where konto=$k";
                slett.Parameters.AddWithValue("$k", konto);
                slett.ExecuteNonQuery();
            }
        }
    }

    /// <summary>Hvor mange e-poster som ligger i lageret, og hvor mange av dem som har teksten.</summary>
    public (int Alle, int MedTekst) Antall()
    {
        lock (_laas)
        {
            using var k = _db.CreateCommand();
            k.CommandText = "select count(*), count(tekst) from epost";
            using var les = k.ExecuteReader();
            return les.Read() ? (les.GetInt32(0), les.GetInt32(1)) : (0, 0);
        }
    }

    // ---- Tekst fra HTML ----

    private static readonly TimeSpan Tidsgrense = TimeSpan.FromSeconds(2);
    private static readonly Regex Blokker = new(@"<(style|script|head)\b[^>]*>.*?(</\1\s*>|$)|<!--.*?(-->|$)",
        RegexOptions.IgnoreCase | RegexOptions.Singleline | RegexOptions.CultureInvariant, Tidsgrense);
    private static readonly Regex Tagg = new(@"<[^>]*>", RegexOptions.CultureInvariant, Tidsgrense);
    private static readonly Regex Luft = new(@"\s+", RegexOptions.CultureInvariant, Tidsgrense);

    /// <summary>Teksten i e-posten til søk: tekstdelen når den finnes, ellers HTML-en uten tagger. Aldri null.</summary>
    public static string RenTekst(string? tekst, string? html)
    {
        var ren = tekst;
        if (string.IsNullOrWhiteSpace(ren) && !string.IsNullOrEmpty(html))
        {
            try
            {
                var kuttet = html.Length > MaksHtml * 2 ? html[..(MaksHtml * 2)] : html;
                ren = WebUtility.HtmlDecode(Tagg.Replace(Blokker.Replace(kuttet, " "), " "));
            }
            catch (RegexMatchTimeoutException)
            {
                ren = "";
            }
        }
        ren ??= "";
        try
        {
            ren = Luft.Replace(ren, " ").Trim();
        }
        catch (RegexMatchTimeoutException)
        {
            ren = ren.Trim();
        }
        return ren.Length > MaksTekst ? ren[..MaksTekst] : ren;
    }
}
