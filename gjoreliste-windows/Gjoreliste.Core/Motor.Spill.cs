using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Gjoreliste.Core;

/// <summary>Et spill eller eksperiment i innstillingene. Auto, På eller Av.</summary>
public sealed record Eksperiment(string Nokkel, string Navn, string Forklaring, bool Tilfeldig = false)
{
    public static readonly Eksperiment Dagsmal = new("dagsmal", "Dagsmål: mer ut enn inn",
        "Dagsmålet følger typen dag, for eksempel kontordag, togdag eller helg. Det øker litt etter en dag du når det, og går aldri ned. Gjort og strøket teller likt. Av: 100 poeng som før.");
    public static readonly Eksperiment Ajour = new("ajour", "Ajour-dato",
        "Datoen du blir ajour med alt i tempoet ditt den siste uka (unna minus nye, de nyeste dagene veier mest). Vokser bunken, står det hvor mange flere du må gjøre om dagen for at den skal slutte å vokse. Hver oppgave du gjør eller stryker flytter den nærmere.");
    public static readonly Eksperiment Gull = new("gull", "Gull ×3", "Av og til gir en oppgave tredobbelt poeng, omtrent hver åttende.", true);
    public static readonly Eksperiment Sortering = new("sortering", "Sorteringsrunde",
        "Nye oppgaver fra Claude sorteres som kort: behold, ikke nå eller stryk. 20 om gangen.");
    public static readonly Eksperiment Merke = new("merke", "Merke på ikonet",
        "Et lite tall på app-ikonet med hvor mange oppgaver som er igjen til dagsmålet. Det synker for hver oppgave og forsvinner når målet er nådd. Krever at dagsmålet er på.");

    public static readonly IReadOnlyList<Eksperiment> Alle = new[] { Dagsmal, Ajour, Gull, Sortering, Merke };

    /// <summary>Første setning. Resten vises når du ber om den.</summary>
    public string Kort => Forklaring.IndexOf(". ", StringComparison.Ordinal) is int i and >= 0 ? Forklaring[..(i + 1)] : Forklaring;
}

/// <summary>Alt toppen viser.</summary>
/// <param name="Poeng">Det store tallet.</param>
/// <param name="Gjort">Antall gjort i dag.</param>
/// <param name="Verdi">Hvor langt mot målet.</param>
/// <param name="Mal">Målet. 0 når dagens mål ikke er hentet ennå.</param>
/// <param name="Undertekst">«5 av 23 oppgaver» ved siden av tallet.</param>
/// <param name="Linje">Linja under strekningen.</param>
/// <param name="Andel">Stripa, 0 til 1.</param>
/// <param name="Nadd">Vis det grønne kortet «Dagsmålet er nådd!» i stedet.</param>
public sealed record Toppbilde(int Poeng, int Gjort, int Verdi, int Mal, string Undertekst, string Linje, double Andel, bool Nadd);

/// <summary>«Dagens hjemmeting» slik den skal tegnes.</summary>
/// <param name="Sammenlagt">Teksten på knappen som viser dem, når de er lagt sammen.</param>
/// <param name="Andre">Teksten på knappen som blar videre, eller null.</param>
public sealed record Hjemmedel(IReadOnlyList<Oppgave> Rader, string? Sammenlagt, string? Andre);

/// <summary>Spørsmålet som dukker opp etter en hendelse i et spill. Ja eller nei.</summary>
public sealed record Sporsmal(Eksperiment Om, string Tekst);

public enum Trend { Ukjent, Naermere, Lik, Lenger }

public sealed record SidenSistRad(string Nokkel, string Tittel, int Poeng, string Kilde, string? OppgaveId);

/// <summary>Poengene som kom mens Tor var borte. Ny = vis linja og tell opp fra Fra. Ellers brikken «Siden sist +N».</summary>
public sealed record SidenSist(string Dag, int Fra, int Til, IReadOnlyList<string> Kilder, bool Ny, IReadOnlyList<SidenSistRad> Rader)
{
    public int Pluss => Til - Fra;
    public string Tekst => "+" + Pluss + " fra " + (Kilder.Count == 0 ? "andre apper" : Core.Tekst.Oppramsing(Kilder)) + " mens du var borte";
}

/// <summary>Hvordan et spill virker, til «Målinger» i innstillingene.</summary>
public sealed record Spillstatistikk(int Opp, int Ned, int Ignorert, int Utlost, IReadOnlyList<int> Siste, double? Fortsatte, double? Vanlig,
    int DagerPaa, int DagerAv, double? SnittPaa, double? SnittAv);

// Dagsmål, ajour, spill, målinger, «Siden sist» og hjemme-ringen.
public sealed partial class Motor
{
    private const string StartSpill = "2026-12-03";
    private const string Kjedebonus = "Hele kjeden: ";
    private const int MalUtenDagsmal = 100;
    private static readonly Regex Tallet = new("[0-9]+", RegexOptions.CultureInvariant);

    private readonly Dictionary<string, (int N, int P)> _statistikk = new();
    private readonly Dictionary<string, int> _netto = new();
    private int _statistikkVersjon = -1;
    private string _statistikkDag = "";
    private List<SpillHendelse> _spill = new();
    private int _hjemmeForskyv;

    public Sporsmal? Sporsmal { get; private set; }
    public SidenSist? SidenSist { get; private set; }
    internal IReadOnlyList<SpillHendelse> Spillogg => _spill;

    private static bool Har(string id, params string[] start) => start.Any(s => id.StartsWith(s, StringComparison.Ordinal));
    /// <summary>Bonuspoeng som ikke er «noe gjort».</summary>
    private static bool BareBonus(string id) => Har(id, "spill-", "utsatt-", "brev-arkiv-", "brev-tom-", "hjemme-");

    // ---- På eller av ----

    /// <summary>auto, pa eller av.</summary>
    public string Modus(Eksperiment e) => Innstillinger.Spill(e.Nokkel);

    public bool Aktiv(Eksperiment e) => Aktiv(e, IDag);

    /// <summary>I Auto er gull på omtrent sju av ti dager, likt på alle enhetene. De andre er alltid på.</summary>
    internal bool Aktiv(Eksperiment e, string dag)
    {
        string m = Modus(e);
        if (m == "av") return false;
        if (m == "pa" || !e.Tilfeldig) return true;
        ulong h = 5381;
        foreach (byte b in System.Text.Encoding.UTF8.GetBytes(dag + "-" + e.Nokkel)) h = unchecked(h * 33 + b);
        return h % 10 < 7;
    }

    // ---- Statistikk per dag ----

    private void SjekkMinne()
    {
        if (_statistikkVersjon == _versjon && _statistikkDag == IDag) return;
        _statistikk.Clear();
        _netto.Clear();
        (_statistikkVersjon, _statistikkDag) = (_versjon, IDag);
    }

    /// <summary>Hvor mange ganger oppgaven ble gjort den dagen.</summary>
    private int Ganger(Oppgave t, string dag)
    {
        IReadOnlyList<string> logg = t.Logg;
        int k = 0;
        foreach (string l in logg) if (l == dag) k++;
        return k == 0 && t.Gjort && _tid.LokalDag(t.GjortTid) == dag ? 1 : k;
    }

    /// <summary>Antall gjort og poeng en dag.</summary>
    public (int Antall, int Poeng) Statistikk(string dag)
    {
        SjekkMinne();
        if (_statistikk.TryGetValue(dag, out var kjent)) return kjent;
        int n = 0, p = 0;
        foreach (Oppgave t in _oppgaver)
        {
            int k = Ganger(t, dag);
            if (k > 0) { n += k; p += k * Poeng(t); }
        }
        foreach (Ventende v in _ventende)
        {
            int k = v.Logg.Count(l => l == dag);
            n += k;
            p += k * 10;
        }
        foreach (Poengrad w in _poeng)
        {
            if (w.Dag != dag) continue;
            if (!BareBonus(w.Id)) n++;
            p += w.Poeng;
        }
        return _statistikk[dag] = (n, p);
    }

    /// <summary>Beste dag (poeng) de sju dagene før i dag.</summary>
    public int UkasBeste() => Enumerable.Range(1, 7).Max(i => Statistikk(_tid.Legg(IDag, -i)).Poeng);

    /// <summary>
    /// Ting gjort i de andre appene. Antall er hvor mange («Arkiverte 41 e-poster» teller 41), Rader er hvor mange av dem
    /// Statistikk alt teller som gjort.
    /// </summary>
    public (int Antall, int Rader) AndreTing(string dag)
    {
        int antall = 0, rader = 0;
        foreach (Poengrad w in _poeng)
        {
            if (w.Dag != dag || Har(w.Id, "spill-", "utsatt-", "chore-", "brev-tom-", "hjemme-")) continue;
            int k = 1;
            if (Har(w.Id, "brev-arkiv-", "teller-") && int.TryParse(Tallet.Match(w.Tittel ?? "").Value, out int tall)) k = Math.Max(1, tall);
            antall += k;
            if (!BareBonus(w.Id)) rader++;
        }
        return (antall, rader);
    }

    /// <summary>«40 gjøremål gjort og 49 andre ting».</summary>
    public string GjortLinje(string? dag = null)
    {
        dag ??= IDag;
        var (antall, rader) = AndreTing(dag);
        string s = Math.Max(0, Statistikk(dag).Antall - rader) + " gjøremål gjort";
        return antall > 0 ? s + " og " + antall + " andre ting" : s;
    }

    // ---- Dagsmålet ----

    /// <summary>
    /// Dagen en ny oppgave teller som inn. Kom den etter at dagsmålet var nådd, teller den som neste dags, så målet ikke
    /// flytter seg jo mer som blir gjort.
    /// </summary>
    private string? Tellerdag(string? tidspunkt)
    {
        if (_tid.LokalDag(tidspunkt) is not string d) return null;
        return _nadd.TryGetValue(d, out string? k) && _tid.Les(tidspunkt) is DateTimeOffset t && _tid.Les(k) is DateTimeOffset nadd && t >= nadd
            ? _tid.Legg(d, 1) : d;
    }

    internal int InnPaaDag(string dag) => _oppgaver.Count(t => !ErHusarbeid(t) && t.Opphav != "oppdelt" && Tellerdag(t.Laget) == dag);

    /// <summary>Husarbeid gjort en dag. Bonusen for en hel kjede er poeng, ikke noe gjort.</summary>
    internal int HusarbeidGjort(string dag)
    {
        HashSet<string> bonus = _husarbeid.Where(h => h.Slag == "bonus").Select(h => "chore-" + h.Id).ToHashSet();
        return _poeng.Count(w => w.Dag == dag && Har(w.Id, "chore-") && !bonus.Contains(w.Id) && !(w.Tittel ?? "").StartsWith(Kjedebonus, StringComparison.Ordinal))
            + _oppgaver.Where(ErHusarbeid).Sum(t => Ganger(t, dag));
    }

    /// <summary>Gjøremål gjort eller strøket, og svar i Brev.</summary>
    internal int LukketEkte(string dag)
    {
        int n = _poeng.Count(w => w.Dag == dag && Har(w.Id, "brev-svar-"));
        foreach (Oppgave t in _oppgaver)
        {
            if (ErHusarbeid(t)) continue;
            int k = Ganger(t, dag);
            n += k == 0 && t.Stroket && _tid.LokalDag(t.GjortTid) == dag ? 1 : k;
        }
        return n;
    }

    /// <summary>Poeng fra andre apper samles til hele oppgaver, som på serveren.</summary>
    private int LoseOppgaver(string dag) =>
        _poeng.Where(w => w.Dag == dag && !Har(w.Id, "spill-", "utsatt-", "brev-svar-", "chore-", "hjemme-")).Sum(w => Math.Max(0, w.Poeng))
        / Math.Max(1, Plan?.PoengPerOppgave ?? 35);

    /// <summary>Alt som er unna i dagsmålet den dagen.</summary>
    internal int Lukket(string dag) =>
        LukketEkte(dag) + LoseOppgaver(dag) + HusarbeidGjort(dag) + _poeng.Count(w => w.Dag == dag && Har(w.Id, "utsatt-"));

    /// <summary>Dagsmålet etter dagens plan fra serveren. Null når planen for i dag ikke er hentet; det gjettes aldri.</summary>
    public int? DagsmalIDag => Plan is DagsmalPlan p && p.Dag == IDag
        ? Math.Min(p.Maks ?? 20, Math.Max(p.Min ?? 6, InnPaaDag(IDag) + (p.Ned ?? 0))) + (p.Lose ?? 0) : null;

    /// <summary>Toppen. Er målet nådd, vises det grønne kortet med GjortLinje og AjourLinje.</summary>
    public Toppbilde Topp()
    {
        var (n, p) = Statistikk(IDag);
        if (!Aktiv(Eksperiment.Dagsmal))
        {
            int neste = (p / 25 + 1) * 25;
            return new Toppbilde(p, n, p, MalUtenDagsmal, p >= MalUtenDagsmal ? "Dagsmålet er nådd" : MalUtenDagsmal - p + " til dagsmålet",
                neste >= MalUtenDagsmal ? Math.Max(0, MalUtenDagsmal - p) + " poeng igjen til målet." : "Neste stasjon om " + (neste - p) + " poeng.",
                Math.Min(1, p / (double)MalUtenDagsmal), p >= MalUtenDagsmal);
        }
        if (DagsmalIDag is not int mal) return new Toppbilde(p, n, 0, 0, n + " gjort i dag", n + " gjort i dag.", 0, false);
        int l = Lukket(IDag);
        bool nadd = l >= mal;
        string igjen = nadd ? "Dagsmålet er nådd." : Tekst.Antall(mal - l, "oppgave", "oppgaver") + " til dagsmålet.";
        return new Toppbilde(p, n, l, mal, l + " av " + mal + " oppgaver", igjen, Math.Min(1, l / (double)Math.Max(1, mal)), nadd);
    }

    /// <summary>Tallet på ikonet: igjen til dagsmålet. 0 = ikke noe merke.</summary>
    public int Merketall => Plakat == null && Aktiv(Eksperiment.Merke) && Aktiv(Eksperiment.Dagsmal) && DagsmalIDag is int m ? Math.Max(0, m - Lukket(IDag)) : 0;

    // ---- Ajour ----

    private bool TellerIAjour(Oppgave t) => t.Apen && !ErHusarbeid(t) && t.Gjentas == null && !ErLangtBort(t);
    private int ApneGjoremal => _oppgaver.Count(t => TellerIAjour(t) && !Etter(Tellerdag(t.Laget) ?? IDag, IDag));
    private int EtterMal => _oppgaver.Count(t => TellerIAjour(t) && Etter(Tellerdag(t.Laget) ?? IDag, IDag));

    private int Netto(string dag)
    {
        SjekkMinne();
        if (_netto.TryGetValue(dag, out int kjent)) return kjent;
        int bort = _oppgaver.Count(t => t.LangBort == dag);
        int tilbake = Etter(dag, IDag) ? 0 : _oppgaver.Count(t =>
            t.LangTil == dag && !(!t.Apen && _tid.LokalDag(t.GjortTid) is string l && string.CompareOrdinal(l, dag) < 0));
        return _netto[dag] = LukketEkte(dag) + HusarbeidGjort(dag) + bort - InnPaaDag(dag) - tilbake;
    }

    /// <summary>Hvor mye bunken går ned per dag. De nyeste dagene veier mest, og i dag teller med en gang.</summary>
    private double NettoPerDag()
    {
        double sum = 7.0 * Netto(IDag);
        for (int i = 1; i <= 7; i++) sum += (8 - i) * (double)Netto(_tid.Legg(IDag, -i));
        return sum / 28;
    }

    private string? Ajourdato(int apne, int ekstra, double netto)
    {
        int igjen = Math.Max(0, apne - ekstra);
        if (igjen == 0) return IDag;
        double fart = netto + 7.0 * ekstra / 28;
        return fart > 0 ? _tid.Legg(IDag, (int)Math.Min(3_000_000, Math.Ceiling(igjen / fart))) : null;
    }

    public string? Ajourdato() => Ajourdato(ApneGjoremal, 0, NettoPerDag());

    /// <summary>Når bunken vokser: hvor mange flere om dagen som skal til for at den slutter med det.</summary>
    private int AjourMangler() => Math.Max(1, (int)Math.Ceiling(-NettoPerDag() - 1e-9));

    private string Kortdato(string iso) => Tekst.KortDato(_tid.Dag(iso));

    /// <summary>«Ajour 21. des».</summary>
    public string AjourTekst()
    {
        if (ApneGjoremal == 0) return "Ajour!";
        return Ajourdato() is string d ? "Ajour " + Kortdato(d) : "Ajour: " + AjourMangler() + " til om dagen";
    }

    /// <summary>Nederst i det grønne kortet når målet er nådd.</summary>
    public string AjourLinje()
    {
        if (!Aktiv(Eksperiment.Ajour)) return "Alt etter målet er bonus. Ta fri, eller ta én til.";
        int apne = ApneGjoremal;
        if (apne == 0) return "Du er ajour med alt.";
        double netto = NettoPerDag();
        if (Ajourdato(apne, 0, netto) is not string d) return "Du må gjøre " + AjourMangler() + " til om dagen for å komme ajour.";
        if (!Etter(d, IDag)) return "Du er ajour med alt.";
        string s = "Ajour " + Kortdato(d) + ".";
        for (int k = 1; k <= apne; k++)
        {
            if (Ajourdato(apne, k, netto) is not string ny || !Etter(d, ny)) continue;
            return s + " Gjør " + Tekst.Antall(k + EtterMal, "oppgave", "oppgaver") + " til i dag for å bli ajour " + Kortdato(ny) + " i stedet.";
        }
        return s;
    }

    /// <summary>Pila ved ajour-datoen: mot datoen for tre dager siden, eller den nærmeste vi har.</summary>
    public Trend AjourTrend()
    {
        if (ApneGjoremal == 0 || Ajourdato() is not string naa) return Trend.Ukjent;
        Dictionary<string, string> hist = Kart(_lokalt.Node("ajourHist"));
        foreach (int i in new[] { 3, 2, 1, 4, 5, 6, 7 })
        {
            if (!hist.TryGetValue(_tid.Legg(IDag, -i), out string? for_)) continue;
            int d = _tid.Diff(naa, for_);
            return d >= 1 ? Trend.Lenger : d <= -1 ? Trend.Naermere : Trend.Lik;
        }
        return Trend.Lik;
    }

    /// <summary>Etter hver endring: dagens ajour-dato huskes, og øyeblikket dagsmålet ble nådd.</summary>
    private void EtterEndring()
    {
        string iDag = IDag;
        if (Aktiv(Eksperiment.Dagsmal) && !_nadd.ContainsKey(iDag) && DagsmalIDag is int m && Lukket(iDag) >= m)
        {
            _nadd[iDag] = _tid.NaaIso();
            LagreNadd();
            _versjon++;
        }
        if (ApneGjoremal == 0 || Ajourdato() is not string d) return;
        Dictionary<string, string> hist = Kart(_lokalt.Node("ajourHist"));
        if (hist.GetValueOrDefault(iDag) == d) return;
        hist[iDag] = d;
        string grense = _tid.Legg(iDag, -10);
        var o = new JsonObject();
        foreach (var (k, v) in hist) if (string.CompareOrdinal(k, grense) >= 0) o[k] = v;
        _lokalt.Sett("ajourHist", o);
    }

    // ---- Poeng ved siden av ----

    private void GiPoeng(string id, int poeng, string tekst, string kilde)
    {
        _poeng.Add(Poengrad.Ny(id, IDag, poeng, tekst, kilde, _tid.NaaIso()));
        Ny();
        IKo(VentendeOp.SettInn("wins", id, Json.Objekt(("id", id), ("t", tekst), ("d", IDag), ("pts", poeng), ("src", kilde))));
    }

    private void FjernPoeng(string id)
    {
        if (_poeng.RemoveAll(p => p.Id == id) == 0) return;
        Ny();
        IKo(VentendeOp.Slett("wins", id));
    }

    /// <summary>
    /// Å legge bort minst to dager teller i dagsmålet og gir en tredel av poengene, én gang per oppgave per dag.
    /// Gir id-en på poengene, så angre kan ta dem bort.
    /// </summary>
    private string? UtsattPoeng(Oppgave t, string til)
    {
        if (ErHusarbeid(t) || _tid.Diff(til, IDag) < 2) return null;
        string id = "utsatt-" + t.Id + "-" + IDag;
        if (_poeng.Any(p => p.Id == id)) return null;
        GiPoeng(id, Math.Max(1, Poeng(t) / 3), "Lagt bort: " + t.Tittel, "utsatt");
        return id;
    }

    /// <summary>Kalles før oppgaven lukkes. Gull gir en bonusrad; spørsmålene kommer litt etterpå.</summary>
    private (string? Tekst, string? PoengId) SpillVedLukk(Oppgave t, bool gjort)
    {
        int bonus = 0;
        if (gjort && !ErHusarbeid(t) && Aktiv(Eksperiment.Gull) && _oppsett.Tilfeldig() < 0.12)
        {
            bonus = Poeng(t) * 2;
            LoggSpill(Eksperiment.Gull, "utlost", bonus, t.Id);
            SporSenere(Eksperiment.Gull, "Gull ×3 på den! Ga det deg lyst til å ta flere?");
        }
        if (Aktiv(Eksperiment.Dagsmal) && Lukket(IDag) + 1 == DagsmalIDag)
            SporSenere(Eksperiment.Dagsmal, "Dagsmålet er nådd. Hjalp «mer ut enn inn» deg i dag?", 1);
        else if (Aktiv(Eksperiment.Merke) && Aktiv(Eksperiment.Dagsmal) && _oppsett.Tilfeldig() < 0.3)
            SporSenere(Eksperiment.Merke, "Hjelper tallet på ikonet deg, eller maser det?", 1);
        else if (Aktiv(Eksperiment.Ajour))
            SporSenere(Eksperiment.Ajour, "Gir ajour-datoen deg driv, eller stresser den?", 0.25);
        if (bonus == 0) return (null, null);
        string id = "spill-" + Uuid(), tekst = "Gull ×3 +" + bonus;
        GiPoeng(id, bonus, tekst, "spill");
        return (tekst, id);
    }

    // ---- Logg og spørsmål ----

    private void LoggSpill(Eksperiment e, string hendelse, int? verdi = null, string? oppgave = null, JsonObject? data = null)
    {
        string id = "s" + Uuid()[..18];
        JsonObject f = Json.Objekt(("id", id), ("at", _tid.NaaIso()), ("dag", IDag), ("eksperiment", e.Nokkel), ("hendelse", hendelse),
            ("verdi", verdi), ("task_id", oppgave), ("data", data));
        _spill.Add(SpillHendelse.Ny(f));
        IKo(VentendeOp.SettInn("spill_logg", id, f));
    }

    /// <summary>Høyst én gang per spill per dag, og tre spørsmål om dagen. Vises 10 sekunder når angre-boblen er borte.</summary>
    private void SporSenere(Eksperiment e, string tekst, double sjanse = 0.6)
    {
        List<SpillHendelse> iDag = _spill.Where(h => h.Dag == IDag).ToList();
        if (Sporsmal != null || iDag.Any(h => h.Eksperiment == e.Nokkel && h.Slag is "spurt" or "svar") || iDag.Count(h => h.Slag == "spurt") >= 3
            || _oppsett.Tilfeldig() >= sjanse) return;
        var s = new Sporsmal(e, tekst);
        Om(TimeSpan.FromSeconds(3.4), () =>
        {
            if (Sporsmal != null) return;
            Sporsmal = s;
            LoggSpill(e, "spurt");
            Meld();
            Om(TimeSpan.FromSeconds(10), () =>
            {
                if (!ReferenceEquals(Sporsmal, s)) return;
                Sporsmal = null;
                LoggSpill(e, "ignorert");
                Meld();
            });
        });
    }

    public void Svar(bool ja)
    {
        if (Sporsmal is not Sporsmal s) return;
        Sporsmal = null;
        LoggSpill(s.Om, "svar", ja ? 1 : -1);
        Meld();
    }

    public void LukkSporsmal()
    {
        Sporsmal = null;
        Meld();
    }

    /// <summary>Når vinduet hentes fram mens ikonet har et tall. Høyst hver halvtime.</summary>
    private void LoggMerke()
    {
        int n = Merketall;
        double naa = _tid.Naa.ToUnixTimeSeconds();
        if (n == 0 || naa - (_lokalt.Tall("merkeLogget") ?? 0) <= 1800) return;
        _lokalt.Sett("merkeLogget", naa);
        LoggSpill(Eksperiment.Merke, "utlost", n);
    }

    public Spillstatistikk Maling(Eksperiment e)
    {
        List<SpillHendelse> logg = _spill.Where(h => h.Eksperiment == e.Nokkel).ToList();
        var perDag = new SortedDictionary<string, int>(StringComparer.Ordinal);
        foreach (SpillHendelse h in logg.Where(h => h.Slag == "svar").OrderBy(h => h.Naar, StringComparer.Ordinal)) perDag[h.Dag] = h.Verdi ?? 0;
        List<DateTimeOffset> tider = _oppgaver.Where(t => !t.Apen).Select(t => _tid.Les(t.GjortTid)).Where(t => t != null).Select(t => t!.Value).OrderBy(t => t).ToList();

        // Ble noe mer gjort innen ti minutter?
        bool Fulgt(DateTimeOffset d)
        {
            DateTimeOffset fra = d.AddSeconds(5);
            int lo = 0, hi = tider.Count;
            while (lo < hi) { int m = (lo + hi) / 2; if (tider[m] <= fra) lo = m + 1; else hi = m; }
            return lo < tider.Count && tider[lo] <= d.AddMinutes(10);
        }
        double? Andel(List<DateTimeOffset> l) => l.Count == 0 ? null : l.Count(Fulgt) / (double)l.Count;

        List<SpillHendelse> utlost = logg.Where(h => h.Slag is "utlost" or "runde").ToList();
        DateTimeOffset start = _tid.Les(StartSpill + "T00:00:00Z")!.Value.AddDays(-14);
        List<int> paa = new(), av = new();
        if (e.Tilfeldig)
            for (string d = StartSpill; string.CompareOrdinal(d, IDag) < 0; d = _tid.Legg(d, 1)) (Aktiv(e, d) ? paa : av).Add(Lukket(d));
        return new Spillstatistikk(
            logg.Count(h => h.Slag == "svar" && h.Verdi > 0), logg.Count(h => h.Slag == "svar" && !(h.Verdi > 0)),
            logg.Count(h => h.Slag == "ignorert"), utlost.Count, perDag.Values.TakeLast(10).ToList(),
            Andel(utlost.Select(h => _tid.Les(h.Naar)).Where(t => t != null).Select(t => t!.Value).ToList()), Andel(tider.Where(t => t >= start).ToList()),
            paa.Count, av.Count, paa.Count == 0 ? null : paa.Average(), av.Count == 0 ? null : av.Average());
    }

    // ---- Siden sist ----

    private static string Poengkilde(string id) =>
        Har(id, "regnskap") ? "Regnskap" : Har(id, "brev") ? "Brev" : Har(id, "teller-fiken") ? "Fiken" : Har(id, "teller-") ? "innboksene"
        : Har(id, "chore-", "tody-", "kjede-", "hjemme-") ? "husarbeid" : EgenKilde;

    private const string EgenKilde = "Gjøreliste";

    /// <summary>Alt som har gitt poeng i dag, med en nøkkel som er lik fra gang til gang.</summary>
    private Dictionary<string, SidenSistRad> Bidrag()
    {
        string dag = IDag;
        var b = new Dictionary<string, SidenSistRad>();
        void Legg(string nokkel, string tittel, int poeng, string kilde, string? oppgave) => b[nokkel] = new(nokkel, tittel, poeng, kilde, oppgave);
        foreach (Oppgave t in _oppgaver)
        {
            int k = Ganger(t, dag);
            if (k == 0) continue;
            string kilde = t.Opphav == "paaminnelser" || t.PaminnelseId != null ? "Påminnelser" : t.GjortAv == "regnskap" ? "Regnskap" : Poengkilde(t.Id);
            Legg("t:" + t.Id + ":" + k, t.Tittel, k * Poeng(t), kilde, t.Id);
        }
        foreach (Ventende v in _ventende)
        {
            int k = v.Logg.Count(l => l == dag);
            if (k > 0) Legg("v:" + v.Id + ":" + k, v.Hva ?? v.Hvem ?? "Venter", k * 10, EgenKilde, null);
        }
        foreach (Poengrad w in _poeng)
            if (w.Dag == dag) Legg("w:" + w.Id, w.Tittel ?? Poengkilde(w.Id), w.Poeng, Poengkilde(w.Id), null);
        return b;
    }

    /// <summary>
    /// Vinduet er hentet fram og lista hentet. Alt som har gitt poeng siden sist, og som ikke ble gjort her, er nytt.
    /// </summary>
    public void SjekkSidenSist()
    {
        LoggMerke();
        Dictionary<string, SidenSistRad> alle = Bidrag();
        string? settDag = _lokalt.Str("sidenSistDag");
        HashSet<string> sett = settDag == IDag ? Strenger(_lokalt.Node("sidenSistSett")) : new();
        // Første gang er det Tor har gjort i lista i dag, ikke «mens du var borte»
        List<SidenSistRad> nye = alle.Values.Where(r => r.Poeng > 0 && !sett.Contains(r.Nokkel) && !(settDag == null && r.Kilde == EgenKilde)).ToList();
        int sum = nye.Sum(r => r.Poeng);
        if (sum > 0)
        {
            int p = Statistikk(IDag).Poeng;
            SidenSist = new SidenSist(IDag, Math.Max(0, p - sum), p,
                nye.GroupBy(r => r.Kilde).OrderByDescending(g => g.Sum(r => r.Poeng)).ThenBy(g => g.Key, StringComparer.Ordinal).Select(g => g.Key).ToList(),
                true, nye.OrderByDescending(r => r.Poeng).ThenBy(r => r.Tittel, StringComparer.Ordinal).ToList());
        }
        else if (!(SidenSist is { Ny: true } s && s.Dag == IDag))
        {
            SidenSist = LesSidenSist() is SidenSist f && f.Dag == IDag ? f with { Ny = false } : null;
        }
        LagreSidenSist(alle.Keys);
        Meld();
    }

    /// <summary>Alt som har gitt poeng nå, er sett. Kalles når vinduet legges bort, så egne avkryssinger ikke kommer som nye.</summary>
    public void MerkSidenSistSett()
    {
        if (SidenSist is { Ny: true } s) SidenSist = s with { Ny = false };
        LagreSidenSist(Bidrag().Keys);
    }

    private void LagreSidenSist(IEnumerable<string> sett)
    {
        _lokalt.Sett("sidenSistDag", IDag);
        _lokalt.Sett("sidenSistSett", Json.Liste(sett));
        if (SidenSist is not SidenSist s) return;
        var rader = new JsonArray();
        foreach (SidenSistRad r in s.Rader)
            rader.Add(Json.Objekt(("id", r.Nokkel), ("tittel", r.Tittel), ("pts", r.Poeng), ("kilde", r.Kilde), ("oppgave", r.OppgaveId)));
        _lokalt.Sett("sidenSistVist", Json.Objekt(("dag", s.Dag), ("fra", s.Fra), ("til", s.Til), ("kilder", Json.Liste(s.Kilder)), ("ny", s.Ny), ("rader", rader)));
    }

    private SidenSist? LesSidenSist()
    {
        if (_lokalt.Node("sidenSistVist") is not JsonObject o || Json.Str(o["dag"]) is not string dag) return null;
        var rader = new List<SidenSistRad>();
        if (o["rader"] is JsonArray a)
            foreach (JsonNode? n in a)
                if (n is JsonObject r) rader.Add(new(Json.Str(r["id"]) ?? "", Json.Str(r["tittel"]) ?? "", Json.Heltall(r["pts"]) ?? 0, Json.Str(r["kilde"]) ?? "", Json.Str(r["oppgave"])));
        return new SidenSist(dag, Json.Heltall(o["fra"]) ?? 0, Json.Heltall(o["til"]) ?? 0, Strenger(o["kilder"]).ToList(), Json.Bool(o["ny"]) == true, rader);
    }

    private static HashSet<string> Strenger(JsonNode? n) => n is JsonArray a ? a.Select(Json.Str).Where(s => s != null).Select(s => s!).ToHashSet() : new();

    // ---- Hjemme ----

    /// <summary>
    /// Hjemme-ringen: husarbeid gjort i lista mot dagens mål. Knappene for oppvask, klesvask og søppel teller ikke her.
    /// </summary>
    public (int Gjort, int Mal) HjemmeStatus()
    {
        string dag = IDag;
        int gjort = _oppgaver.Where(t => ErHusarbeid(t) && !Har(t.Id, "kjede-") && !Kjeder.TodyUtenFontene.Contains(t.Id)).Sum(t => Ganger(t, dag));
        return (gjort, Math.Max(1, _hjemmeMal?.ForDag(dag) ?? _hjemmeMal?.Standard ?? 1));
    }

    /// <summary>«Dagens hjemmeting»: 2–3 husarbeid øverst til ringen er full.</summary>
    public IReadOnlyList<Oppgave> DagensHjemmeting()
    {
        if (Innstillinger.Samlet) return Array.Empty<Oppgave>();
        var (gjort, mal) = HjemmeStatus();
        IReadOnlyList<Oppgave> alle = Husarbeidsliste();
        int k = Math.Min(alle.Count, Math.Clamp(mal - gjort, 2, 3));
        if (gjort >= mal || k == 0) return Array.Empty<Oppgave>();
        int start = (int)((long)_hjemmeForskyv * k % alle.Count);
        return Enumerable.Range(0, k).Select(i => alle[(start + i) % alle.Count]).ToList();
    }

    private bool _visHjemmeLikevel;

    /// <summary>
    /// «Dagens hjemmeting» slik den skal tegnes, som på Mac. Er Tor i møte eller på kontoret, er den lagt sammen til ett trykk.
    /// </summary>
    public Hjemmedel Hjemmedel()
    {
        IReadOnlyList<Oppgave> rader = DagensHjemmeting();
        if (rader.Count > 0 && BorteNa && !_visHjemmeLikevel) return new(Array.Empty<Oppgave>(), "Vis " + rader.Count + " hjemmeting – du er borte nå", null);
        return new(rader, null, rader.Count > 0 && Husarbeidsliste().Count > rader.Count ? "Vis " + rader.Count + " andre" : null);
    }

    /// <summary>Viser hjemmetingene på samme sted selv om Tor er borte. Gjelder til han er tilbake.</summary>
    public void VisHjemmeLikevel()
    {
        _visHjemmeLikevel = true;
        Meld();
    }

    /// <summary>«Vis N andre» blar videre i husarbeidet på samme sted.</summary>
    public void VisAndreHjemmeting()
    {
        _hjemmeForskyv++;
        Meld();
    }
}
