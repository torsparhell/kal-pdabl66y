using Microsoft.Win32;
using Windows.Data.Xml.Dom;
using Windows.UI.Notifications;

namespace Almanakk.Skjerm;

/// <summary>
/// Legger varslene i Windows sin egen kø, så de kommer også når Almanakk er lukket. Windows App SDK har ingen planlagte varsler, så
/// dette er de vanlige Windows-varslene med navnet på appen registrert for brukeren. Trykk på et varsel åpner hendelsen med almanakk://,
/// «Utsett» gjør Windows selv, og «Vis veien» åpner kartet i nettleseren.
/// </summary>
internal sealed class Varsling
{
    internal const string AppId = "TorSparhell.Almanakk";
    private const string Plass = @"Software\Classes\AppUserModelId\";
    private readonly Skall _skall;
    private readonly string _fil = Path.Combine(AppOppsett.Felles.Mapper.Data, "varsler-i-windows.json");
    private readonly ToastNotifier _windows;
    /// <summary>Sist planlagt: merke og tidspunkt.</summary>
    private Dictionary<string, long> _planlagt;

    public Varsling(Skall skall)
    {
        _skall = skall;
        RegistrerNavn(AppId, "Almanakk", Path.Combine(AppContext.BaseDirectory, @"Assets\Almanakk.ico"));
        _windows = ToastNotificationManager.CreateToastNotifier(AppId);
        try { _planlagt = File.Exists(_fil) ? System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, long>>(File.ReadAllText(_fil)) ?? [] : []; } catch (Exception f) when (f is IOException or System.Text.Json.JsonException) { _planlagt = []; }
        skall.Motor.Lager.VarslerEndret += Bytt;
        // Er lista tom fra start, sier ikke motoren fra, men gamle varsler må likevel bort
        var t = skall.DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromSeconds(20);
        t.IsRepeating = false;
        t.Tick += (_, _) => Bytt();
        t.Start();
    }

    internal static void RegistrerNavn(string id, string navn, string ikon)
    {
        using var n = Registry.CurrentUser.CreateSubKey(Plass + id);
        n.SetValue("DisplayName", navn);
        n.SetValue("IconUri", ikon);
    }

    /// <summary>Når appen avinstalleres.</summary>
    public static void Fjern()
    {
        try { var w = ToastNotificationManager.CreateToastNotifier(AppId); foreach (var s in w.GetScheduledToastNotifications()) w.RemoveFromSchedule(s); }
        catch (Exception f) { Logg.Feil("Fjerne varslene", f); }
        Registry.CurrentUser.DeleteSubKeyTree(Plass + AppId, false);
    }

    /// <summary>Merket er høyst 64 tegn, og en hendelses-id kan være lengre.</summary>
    internal static string Merke(string id) => Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(id)))[..32];

    private bool _sagt;
    private void Bytt()
    {
        try
        {
            var lager = _skall.Motor.Lager;
            var nye = lager.Varsler.Where(v => v.Naar > DateTimeOffset.Now.AddSeconds(5)).ToDictionary(v => Merke(v.Id));
            var hendelser = lager.AlleHendelser.Select(h => Merke("event-" + h.Id)).ToHashSet();
            foreach (var s in _windows.GetScheduledToastNotifications())
            {
                long naar = s.DeliveryTime.ToUnixTimeSeconds();
                if (nye.TryGetValue(s.Tag, out var v) && v.Naar.ToUnixTimeSeconds() == naar && Innhold(v).GetXml() == s.Content.GetXml()) { nye.Remove(s.Tag); continue; }
                // Et varsel Tor har utsatt, står på et annet tidspunkt enn det vi la inn. Det får stå så lenge hendelsen finnes
                if (_planlagt.TryGetValue(s.Tag, out long la) && la != naar && hendelser.Contains(s.Tag)) continue;
                _windows.RemoveFromSchedule(s);
            }
            foreach (var (merke, v) in nye) _windows.AddToSchedule(new ScheduledToastNotification(Innhold(v), v.Naar) { Tag = merke, Id = merke[..16], ExpirationTime = v.Naar.AddHours(12) });
            foreach (string borte in _planlagt.Keys.Where(k => !hendelser.Contains(k))) ToastNotificationManager.History.Remove(borte, "", AppId);
            _planlagt = lager.Varsler.ToDictionary(v => Merke(v.Id), v => v.Naar.ToUnixTimeSeconds());
            File.WriteAllText(_fil, System.Text.Json.JsonSerializer.Serialize(_planlagt));
        }
        catch (Exception f)
        {
            Logg.Feil("Legge varslene i Windows", f);
            if (_sagt) return;
            _sagt = true;
            Feilbanner.Vis("Varsler", f);
        }
    }

    internal static XmlDocument Innhold(Varsel v)
    {
        static string X(string s) => System.Security.SecurityElement.Escape(new string(s.Where(c => c >= ' ' || c is '\n' or '\t').ToArray())) ?? "";
        string lenke = "almanakk://event?id=" + Uri.EscapeDataString(v.HendelseId) + "&dato=" + v.Naar.ToUnixTimeSeconds();
        string? vei = v.Sted == null ? null : Reisetid.Kartlenke(new Hendelse { KalenderNokkel = "", HendelseId = "", Sted = v.Sted });
        var d = new XmlDocument();
        d.LoadXml($"""
            <toast launch="{X(lenke)}" activationType="protocol" scenario="reminder"><visual><binding template="ToastGeneric"><text>{X(v.Tittel)}</text><text>{X(v.Tekst)}</text></binding></visual><actions><input id="om" type="selection" defaultInput="10"><selection id="10" content="{Varsel.UtsettKnapp}"/><selection id="30" content="Om 30 min"/><selection id="60" content="Om 1 time"/></input><action activationType="system" arguments="snooze" hint-inputId="om" content="Utsett"/>{(vei == null ? "" : $"<action activationType=\"protocol\" arguments=\"{X(vei)}\" content=\"{Varsel.VeiKnapp}\"/>")}<action activationType="system" arguments="dismiss" content="Lukk"/></actions></toast>
            """.Trim());
        return d;
    }
}
