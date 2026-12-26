using System.Text.Json.Nodes;

namespace Gjoreliste.Core;

/// <summary>En oppgave (tabellen tasks).</summary>
public sealed class Oppgave : Rad
{
    private IReadOnlyList<string>? _logg;

    /// <summary>Leser en rad. Null når id eller tittel mangler, så én ødelagt rad aldri stopper lista.</summary>
    public static Oppgave? Les(JsonNode? n) =>
        LesObjekt<Oppgave>(n) is Oppgave t && t.S("id") is { Length: > 0 } && t.S("t") != null ? t : null;

    /// <summary>En kopi der noe er endret.</summary>
    internal Oppgave Med(Action<Oppgave> endre) => Kopi(this, endre);

    /// <summary>Raden med feltene lagt oppå. Null i et felt tar det bort.</summary>
    internal Oppgave MedFelter(JsonObject felter) => Kopi(this, n =>
    {
        foreach (var (k, v) in felter) n.Sett(k, v);
        n._logg = null;
    });

    internal JsonNode? Felt(string k) => J[k];

    public string Id { get => S("id") ?? ""; internal set => Sett("id", value); }
    public string Tittel { get => S("t") ?? ""; internal set => Sett("t", value); }
    public string? Notat { get => S("w"); internal set => Sett("w", value); }
    /// <summary>Kort navn på anropsskjermen når den ringer.</summary>
    public string? Ringtittel => S("ringtittel");
    public string? Prosjekt { get => S("p"); internal set => Sett("p", value); }
    public string? Kontekst { get => S("c"); internal set => Sett("c", value); }
    public int? Minutter { get => I("m"); internal set => Sett("m", value); }
    public int? Hastegrad { get => I("i"); internal set => Sett("i", value); }
    public string? Dag { get => S("d"); internal set => Sett("d", value); }
    public string? Start { get => S("s"); internal set => Sett("s", value); }
    /// <summary>Antall dager mellom hver gang, eller null.</summary>
    public int? Gjentas { get => I("e"); internal set => Sett("e", value); }
    public string? Mote => S("mt");
    public string? Etter => S("after");
    public IReadOnlyList<Lenke> Lenker => Rader<Lenke>("docs");
    public IReadOnlyList<Kilde> Kilder => Rader<Kilde>("src");
    public bool Gjort { get => B("done") == true; internal set => Sett("done", value); }
    public string? GjortTid { get => S("done_at"); internal set => Sett("done_at", value); }
    public bool Stroket { get => B("dropped") == true; internal set => Sett("dropped", value); }
    /// <summary>Verken gjort eller strøket.</summary>
    public bool Apen => !Gjort && !Stroket;
    public string? BortTil { get => S("snooze"); internal set => Sett("snooze", value); }
    public int? Stjerne { get => I("star"); internal set => Sett("star", value); }
    public string? GittTil { get => S("deleg"); internal set => Sett("deleg", value); }
    public string? GittDag { get => S("deleg_at"); internal set => Sett("deleg_at", value); }
    public string? PurrDag { get => S("deleg_purr"); internal set => Sett("deleg_purr", value); }
    /// <summary>Dagene en gjentakende oppgave er gjort.</summary>
    public IReadOnlyList<string> Logg
    {
        get => _logg ??= Strenger("log");
        internal set { Sett("log", Json.Liste(value)); _logg = null; }
    }
    public string? Neste { get => S("next"); internal set => Sett("next", value); }
    public bool NyUsortert { get => B("needs_triage") == true; internal set => Sett("needs_triage", value); }
    /// <summary>Venter på sorteringsrunden.</summary>
    public bool Sorteres { get => B("sorteres") == true; internal set => Sett("sorteres", value); }
    public string? PaminnelseId => S("reminder_id");
    public string? Laget { get => S("created_at"); internal set => Sett("created_at", value); }
    public IReadOnlyList<Ukeforslag> Uker => Rader<Ukeforslag>("weeks");
    /// <summary>«HH:mm»: vises ikke før dette klokkeslettet den dagen den skal gjøres.</summary>
    public string? Kl { get => S("kl"); internal set => Sett("kl", value); }
    public string? Opphav { get => S("origin"); internal set => Sett("origin", value); }
    /// <summary>Tors viktighet 1–5. Null = standard for kilden.</summary>
    public int? Viktighet { get => I("imp"); internal set => Sett("imp", value); }
    /// <summary>Ekte frist, ikke planlagt dag.</summary>
    public string? Frist => S("frist");
    public IReadOnlyDictionary<string, double> Juster
    {
        get
        {
            var ut = new Dictionary<string, double>(StringComparer.Ordinal);
            if (J["score_juster"] is JsonObject o) foreach (var (k, v) in o) if (Json.Tall(v) is double d) ut[k] = d;
            return ut;
        }
        internal set
        {
            if (value.Count == 0) { Sett("score_juster", null); return; }
            var o = new JsonObject();
            foreach (var (k, v) in value) o[k] = v;
            Sett("score_juster", o);
        }
    }
    /// <summary>Claudes vurdering av hast, 0–20.</summary>
    public int? Hast => I("hast");
    public Sted? Sted => LesObjekt<Sted>(J["sted"]);
    public Hjelp? Hjelp { get => LesObjekt<Hjelp>(J["hjelp"]); internal set => Sett("hjelp", value?.TilJson()); }
    /// <summary>«regnskap» når serveren krysset av fordi fakturaen er sendt.</summary>
    public string? GjortAv => S("gjort_av");
    public IReadOnlyList<Vedlegg> Vedlegg
    {
        get => Rader<Vedlegg>("vedlegg");
        internal set => Sett("vedlegg", value.Count == 0 ? null : Json.Liste(value));
    }
    /// <summary>uviktig, feil eller ikke_flere.</summary>
    public string? StrykGrunn { get => S("stryk_grunn"); internal set => Sett("stryk_grunn", value); }
    public string? LangBort { get => S("lang_bort"); internal set => Sett("lang_bort", value); }
    public string? LangTil { get => S("lang_til"); internal set => Sett("lang_til", value); }
    /// <summary>Hvorfor den er lagt bort, skrevet av Claude.</summary>
    public string? BortGrunn { get => S("snooze_grunn"); internal set => Sett("snooze_grunn", value); }
    /// <summary>Oppgaven steget er delt ut fra.</summary>
    public string? KjedeId { get => S("kjede_id"); internal set => Sett("kjede_id", value); }
    public int? Steg { get => I("steg"); internal set => Sett("steg", value); }
    public int? StegAv { get => I("steg_av"); internal set => Sett("steg_av", value); }
    public int? HastMaks => I("hast_maks");
    public IReadOnlyList<Forslag> Forslag
    {
        get => Rader<Forslag>("forslag");
        internal set => Sett("forslag", Json.Liste(value));
    }
    public Avtale? Avtale { get => LesObjekt<Avtale>(J["avtale"]); internal set => Sett("avtale", value?.TilJson()); }
    public IkkeNaaForslag? IkkeNaaForslag => LesObjekt<IkkeNaaForslag>(J["ikke_naa_forslag"]);
    /// <summary>«Ring meg når jeg drar hjemmefra». Samtalen kommer på iPhonen.</summary>
    public bool Ring { get => B("ring") == true; internal set => Sett("ring", value); }
}

/// <summary>Hvor oppgaven kommer fra.</summary>
public sealed class Kilde : Rad
{
    public string? Slag => S("k");
    public string? Naar => S("at");
    public string? Hvem => S("who");
    public string? Sitat => S("q");
    public string? Tittel => S("t");
    public string? Url => S("url");
    /// <summary>Message-ID-en til e-posten.</summary>
    public string? MeldingId => S("mid");
}

public sealed class Lenke : Rad
{
    public string? Tittel => S("t");
    public string? Url => S("url");
}

public sealed class Ukeforslag : Rad
{
    public string? Tittel => S("title");
    public string? Notat => S("note");
    public IReadOnlyList<Ukedag> Dager => Rader<Ukedag>("days");
}

public sealed class Ukedag : Rad
{
    public string Dag => S("d") ?? "";
    public bool Merket => B("mark") == true;
    public IReadOnlyList<Ukepunkt> Punkter => Rader<Ukepunkt>("items");
}

public sealed class Ukepunkt : Rad
{
    public string Tittel => S("t") ?? "";
    public string? Slag => S("k");
}

/// <summary>«Etter styremøtet»: et tidspunkt Claude har foreslått i «Ikke nå».</summary>
public sealed class IkkeNaaForslag : Rad
{
    public string? Navn => S("tekst");
    public string? Til => S("til");
}

/// <summary>Et bilde eller en PDF i Storage-bøtta «gjoreliste».</summary>
public sealed class Vedlegg : Rad
{
    internal static Vedlegg Ny(string navn, string sti, bool pdf) =>
        Lag<Vedlegg>(Json.Objekt(("n", navn), ("sti", sti), ("type", pdf ? "pdf" : "bilde")));

    public string Navn => S("n") ?? "";
    public string Sti => S("sti") ?? "";
    public bool ErPdf => S("type") == "pdf" || Sti.EndsWith(".pdf", StringComparison.OrdinalIgnoreCase);
}

public sealed class Sted : Rad
{
    public string? Navn => S("navn");
    public double? Bredde => D("lat");
    public double? Lengde => D("lon");
    public double? Radius => D("radius");
}

// ---- Trinnvis hjelp fra Claude ----

public sealed class Hjelp : Rad
{
    internal static Hjelp Ny(string status, string knapp, IEnumerable<HjelpSteg> steg, string bestilt, string? giTil, string? opprinnelig)
    {
        var h = Lag<Hjelp>(Json.Objekt(("status", status), ("knapp", knapp), ("steg", Json.Liste(steg)), ("bestilt", bestilt)));
        h.Sett("gi_til", giTil);
        h.Sett("opprinnelig", opprinnelig);
        return h;
    }

    internal Hjelp Med(Action<Hjelp> endre) => Kopi(this, endre);

    /// <summary>ny, bestilt, klar eller selv.</summary>
    public string? Status { get => S("status"); internal set => Sett("status", value); }
    public string? Knapp => S("knapp");
    public IReadOnlyList<HjelpSteg> Steg { get => Rader<HjelpSteg>("steg"); internal set => Sett("steg", Json.Liste(value)); }
    public string? ResultatTekst => Json.Str((J["resultat"] as JsonObject)?["tekst"]);
    public string? ResultatLenke => Json.Str((J["resultat"] as JsonObject)?["lenke"]);
    public string? Bestilt { get => S("bestilt"); internal set => Sett("bestilt", value); }
    public string? GiTil => S("gi_til");
    public string? Opprinnelig => S("opprinnelig");
}

public sealed class HjelpSteg : Rad
{
    internal static HjelpSteg Ny(string id, string tittel, string tekst, params HjelpValg[] valg)
    {
        var s = Lag<HjelpSteg>(Json.Objekt(("id", id), ("tittel", tittel), ("tekst", tekst), ("pa", true), ("fast", true)));
        if (valg.Length > 0) s.Sett("valg", Json.Liste(valg));
        return s;
    }

    internal HjelpSteg Med(Action<HjelpSteg> endre) => Kopi(this, endre);

    public string Id => S("id") ?? "";
    public string Tittel => S("tittel") ?? "";
    public string? Forklaring => S("tekst");
    /// <summary>Kan ikke slås av.</summary>
    public bool Fast => B("fast") == true;
    /// <summary>Flere valg kan være på samtidig.</summary>
    public bool Flere => B("flere") == true;
    public bool Paa { get => Fast || B("pa") != false; internal set => Sett("pa", value); }
    public IReadOnlyList<HjelpValg> Valg { get => Rader<HjelpValg>("valg"); internal set => Sett("valg", Json.Liste(value)); }
}

public sealed class HjelpValg : Rad
{
    internal static HjelpValg Ny(string id, string tittel, bool valgt) =>
        Lag<HjelpValg>(Json.Objekt(("id", id), ("tittel", tittel), ("valgt", valgt)));

    internal HjelpValg Med(Action<HjelpValg> endre) => Kopi(this, endre);

    public string Id => S("id") ?? "";
    public string Tittel => S("tittel") ?? "";
    public string? Forklaring => S("tekst");
    public string? Bilde => S("bilde");
    public bool Valgt { get => B("valgt") == true; internal set => Sett("valgt", value); }
}

// ---- Forslag, steg og avtale ----

/// <summary>Ett forslag fra Claude: epost, ring, lenke, dokument, oppgave, del_opp eller annet.</summary>
public sealed class Forslag : Rad
{
    internal static Forslag Les(JsonObject o) => Lag<Forslag>(o);
    internal Forslag Med(Action<Forslag> endre) => Kopi(this, endre);

    public string Id { get => S("id") ?? ""; internal set => Sett("id", value); }
    public string? Type => S("type");
    public string Tittel => S("tittel") ?? "";
    public string? Hvorfor => S("hvorfor");
    public string? Utkast => S("utkast");
    public string? Til => S("til");
    public string? Emne => S("emne");
    public string? Lenke => S("lenke");
    public string? Telefon => S("tlf");
    public string? Navn => S("navn");
    public string? Knapp => S("knapp");
    public IReadOnlyList<StegPlan> Steg => Rader<StegPlan>("steg");
    /// <summary>ny, apnet, godkjent, avvist, del_opp eller utfort.</summary>
    public string? Status { get => S("status"); internal set => Sett("status", value); }
    public string? Notat { get => S("notat"); internal set => Sett("notat", value); }
    public string? SvarTid { get => S("svar_at"); internal set => Sett("svar_at", value); }
}

/// <summary>Ett steg i en ferdig oppdeling.</summary>
public sealed class StegPlan : Rad
{
    public string Tittel => S("t") ?? "";
    public string? Notat => S("w");
    public int? Minutter => I("m");
    public string? Kontekst => S("c");
    internal JsonNode? ForslagJson => J["forslag"];
}

public sealed class Avtale : Rad
{
    internal Avtale Med(Action<Avtale> endre) => Kopi(this, endre);

    public string Dato => S("dato") ?? "";
    public IReadOnlyList<AvtaleValg> Valg => Rader<AvtaleValg>("valg");
    public string? Valgt
    {
        get => S("valgt");
        internal set { if (value == null) SettNull("valgt"); else Sett("valgt", value); }
    }
    public string? ForslagDato => S("forslag_dato");
    public string? ForslagTekst => S("forslag_tekst");
    /// <summary>Datoen Tor godtok.</summary>
    public string? Godtatt
    {
        get => S("godtatt");
        internal set { if (value == null) SettNull("godtatt"); else Sett("godtatt", value); }
    }
}

public sealed class AvtaleValg : Rad
{
    public string Id => S("id") ?? "";
    public string Tittel => S("tittel") ?? "";
    public string? Tid => S("tid");
}

/// <summary>En hendelse i ukevisningen, fra Tors egne kalendere.</summary>
public sealed class UkeHendelse : Rad
{
    public string? Tittel => S("tittel");
    public string Start => S("start_tekst") ?? "";
    public string? Slutt => S("slutt_tekst");
    public string? Kalender => S("kalender");
    public string Dag => Tid.For10(Start);
    /// <summary>«HH:mm», eller null for en heldagshendelse.</summary>
    public string? Klokke => Start.Length >= 16 ? Start.Substring(11, 5) : null;
}

// ---- Andre tabeller ----

/// <summary>Noe du venter på fra andre (tabellen waiting).</summary>
public sealed class Ventende : Rad
{
    public static Ventende? Les(JsonNode? n) => LesObjekt<Ventende>(n) is Ventende v && v.S("id") is { Length: > 0 } ? v : null;
    internal Ventende Med(Action<Ventende> endre) => Kopi(this, endre);
    internal Ventende MedFelter(JsonObject felter) => Kopi(this, n => { foreach (var (k, v) in felter) n.Sett(k, v); });

    public string Id => S("id") ?? "";
    public IReadOnlyList<string> Logg => Strenger("log");
    public string? Hvem => S("who");
    public string? Hva => S("what");
    public string? Purr => S("purr");
    public bool Svart { get => B("answered") == true; internal set => Sett("answered", value); }
    public string? SvartDag { get => S("answered_at"); internal set => Sett("answered_at", value); }
    public bool Stroket { get => B("dropped") == true; internal set => Sett("dropped", value); }
    public string? PurrSenere { get => S("snooze"); internal set => Sett("snooze", value); }

    /// <summary>Feltene appen kan endre.</summary>
    internal JsonObject Felter() => Json.Objekt(("answered", Svart), ("answered_at", SvartDag), ("dropped", Stroket),
        ("snooze", PurrSenere), ("purred", S("purred")), ("log", Json.Liste(Logg)));
}

/// <summary>Poeng som ikke kommer fra en oppgave (tabellen wins).</summary>
public sealed class Poengrad : Rad
{
    public static Poengrad? Les(JsonNode? n) =>
        LesObjekt<Poengrad>(n) is Poengrad p && p.S("id") is { Length: > 0 } && p.S("d") != null ? p : null;

    internal static Poengrad Ny(string id, string dag, int poeng, string? tekst, string? kilde, string? tid)
    {
        var p = Lag<Poengrad>(Json.Objekt(("id", id), ("d", dag), ("pts", poeng)));
        p.Sett("t", tekst);
        p.Sett("src", kilde);
        p.Sett("at", tid);
        return p;
    }

    public string Id => S("id") ?? "";
    public string Dag => S("d") ?? "";
    /// <summary>15 når raden ikke sier noe annet.</summary>
    public int Poeng => I("pts") ?? 15;
    public string? Tittel => S("t");
    public string? Kilde => S("src");
    public string? Naar => S("at");
}

public sealed class Mote : Rad
{
    public static Mote? Les(JsonNode? n) => LesObjekt<Mote>(n) is Mote m && m.S("id") is { Length: > 0 } && m.S("d") != null ? m : null;

    public string Id => S("id") ?? "";
    public string Dag => S("d") ?? "";
    public string? Start => S("time");
    public string? Slutt => S("end");
    public bool Orientering => B("brief") == true;
}

/// <summary>Ett trykk på en husarbeidsknapp (tabellen chore_log).</summary>
public sealed class Husarbeid : Rad
{
    public static Husarbeid? Les(JsonNode? n) =>
        LesObjekt<Husarbeid>(n) is Husarbeid h && h.S("id") is { Length: > 0 } && h.S("chore") != null && h.S("at") != null ? h : null;

    internal static Husarbeid Ny(string id, string steg, string tid, string? oppgave, string dag, string? runde, string slag, int poeng, string? navn)
    {
        var h = Lag<Husarbeid>(Json.Objekt(("id", id), ("chore", steg), ("at", tid), ("log_day", dag), ("kind", slag), ("pts", poeng)));
        h.Sett("task_id", oppgave);
        h.Sett("run", runde);
        h.Sett("label", navn);
        return h;
    }

    public string Id => S("id") ?? "";
    public string Steg => S("chore") ?? "";
    public string Naar => S("at") ?? "";
    public string? OppgaveId => S("task_id");
    public string LoggDag => S("log_day") ?? "";
    /// <summary>Runden i en kjede.</summary>
    public string? Runde => S("run");
    /// <summary>done, clean (var alt ren), elisabeth, na (ikke aktuelt) eller bonus.</summary>
    public string? Slag => S("kind");
    public int? Poeng => I("pts");
    public string? Navn => S("label");
    internal bool Feires => (I("feires") ?? 0) > 0;
    internal int FeiresPoeng => I("feires") ?? 0;
}

/// <summary>En innboks som teller ned (visningen tellere_vis).</summary>
public sealed class Teller : Rad
{
    public static Teller? Les(JsonNode? n) => LesObjekt<Teller>(n) is Teller t && t.S("id") is { Length: > 0 } ? t : null;

    public string Id => S("id") ?? "";
    public string Navn => S("navn") ?? "";
    public string Enhet => S("enhet") ?? "";
    public string Enheter => S("enheter") ?? "";
    public string KildeNavn => S("kilde") ?? "";
    public string? Knapp => S("knapp");
    public string? Apne => S("apne");
    public int PoengPer => I("poeng_per") ?? 0;
    public int PoengTom => I("poeng_tom") ?? 0;
    public int Igjen => I("igjen") ?? 0;
    public int Tatt => I("tatt") ?? 0;
    public int Maal => I("mal") ?? 0;
    public int IgjenIDag => I("igjen_i_dag") ?? 0;
    public bool Hele => B("hele") == true;
    public int PoengIDag => I("poeng_i_dag") ?? 0;
    public bool TomIDag => B("tom_i_dag") == true;

    /// <summary>Tallet i ringen: hele innboksen når den er liten, ellers det som er igjen av dagens porsjon.</summary>
    public int Tall => Hele ? Igjen : IgjenIDag;
    public bool Ferdig => Igjen == 0 || IgjenIDag == 0;
    public string Linje
    {
        get
        {
            if (Igjen == 0) return "Tom innboks" + (Tatt > 0 ? $" · {Tatt} tatt i dag" : "");
            if (Hele) return $"{Igjen} igjen" + (Tatt > 0 ? $" · {Tatt} tatt i dag" : "");
            if (IgjenIDag > 0) return $"{IgjenIDag} igjen i dag" + (Tatt > 0 ? $" · {Tatt} tatt" : "");
            return $"Dagens porsjon er tatt · {Tatt} tatt";
        }
    }
    public string PoengTekst => PoengPer > 0 ? $"+{PoengPer} per {Enhet}" : $"Poeng for hver {Enhet} i Brev";
    public string TomTekst => PoengTom > 0
        ? $"Tom innboks +{PoengTom}" + (TomIDag ? " ✓" : "")
        : "Tom innboks gir bonus i Brev";
    /// <summary>Appen knappen åpner. Regnskap finnes ikke for Windows, så Fiken åpnes på nettet.</summary>
    public string AppNavn => KildeNavn == "brev" ? "Brev" : "Fiken";
}

// ---- «Si noe om denne» ----

/// <summary>Én runde «Si noe om denne» (tabellen gjoreliste_si).</summary>
public sealed class SiRunde : Rad
{
    public static SiRunde? Les(JsonNode? n) =>
        LesObjekt<SiRunde>(n) is SiRunde r && r.S("id") is { Length: > 0 } && r.S("task_id") != null ? r : null;

    internal static SiRunde Lokal(string id, string oppgave, string tekst, string tid) =>
        Lag<SiRunde>(Json.Objekt(("id", id), ("task_id", oppgave), ("tekst", tekst), ("status", "jobber"), ("laget", tid)));

    internal SiRunde Med(Action<SiRunde> endre) => Kopi(this, endre);

    public string Id { get => S("id") ?? ""; internal set => Sett("id", value); }
    public string OppgaveId => S("task_id") ?? "";
    public string Skrevet => S("tekst") ?? "";
    /// <summary>jobber, klar eller feil.</summary>
    public string? Status { get => S("status"); internal set => Sett("status", value); }
    public IReadOnlyList<SiValg> Valg => Rader<SiValg>("valg");
    public string? Feil => S("feil");
    public IReadOnlyList<int> Valgte { get => Tallene("valgte"); internal set => SettTall("valgte", value); }
    public IReadOnlyList<int> Bortsveipet { get => Tallene("bortsveipet"); internal set => SettTall("bortsveipet", value); }
    public bool Lukket { get => B("lukket") == true; internal set => Sett("lukket", value); }
    public string? Laget => S("laget");

    private List<int> Tallene(string k) =>
        J[k] is JsonArray a ? a.Select(Json.Heltall).Where(t => t != null).Select(t => t!.Value).ToList() : new();

    private void SettTall(string k, IEnumerable<int> tall)
    {
        var a = new JsonArray();
        foreach (int t in tall) a.Add(t);
        Sett(k, a);
    }
}

/// <summary>
/// Ett valg Claude gir: omskriv, del_opp, forslag, legg_bort, stryk, gjort eller ny_oppgave.
/// </summary>
public sealed class SiValg : Rad
{
    public string Type => S("type") ?? "";
    public string Tittel => S("tittel") ?? "";
    public string? Beskrivelse => S("beskrivelse");
    public string? NyTittel => S("t");
    public string? NyttNotat => S("w");
    public IReadOnlyList<StegPlan> Steg => Rader<StegPlan>("steg");
    public IReadOnlyList<Forslag> Forslag => Rader<Forslag>("forslag");
    public string? Til => S("til");
    public string? Grunn => S("grunn");
}

/// <summary>Én linje i Historikk (tabellen gjoreliste_hendelser).</summary>
public sealed class Hendelse : Rad
{
    public static Hendelse? Les(JsonNode? n) =>
        LesObjekt<Hendelse>(n) is Hendelse h && h.S("id") is { Length: > 0 } && h.S("tid") != null ? h : null;

    internal static Hendelse Ny(string id, string tid, string? oppgave, string tekst, string symbol, Oppgave? forrige, string? nyId)
    {
        var h = Lag<Hendelse>(Json.Objekt(("id", id), ("tid", tid), ("tekst", tekst), ("symbol", symbol)));
        h.Sett("task_id", oppgave);
        if (forrige != null || nyId != null)
        {
            var a = new JsonObject();
            if (forrige != null) a["forrige"] = forrige.TilJson();
            if (nyId != null) a["ny_id"] = nyId;
            h.Sett("angre", a);
        }
        return h;
    }

    internal Hendelse Med(Action<Hendelse> endre) => Kopi(this, endre);

    public string Id => S("id") ?? "";
    public string Naar => S("tid") ?? "";
    public string? OppgaveId => S("task_id");
    public string Linje => S("tekst") ?? "";
    /// <summary>Navnet på symbolet i Apples skrift. Skjermen oversetter det til sitt eget.</summary>
    public string? Symbol => S("symbol");
    public bool Angret { get => B("angret") == true; internal set => Sett("angret", value); }
    internal Oppgave? Forrige => Oppgave.Les((J["angre"] as JsonObject)?["forrige"]);
    internal string? NyId => Json.Str((J["angre"] as JsonObject)?["ny_id"]);
    public bool KanAngres => !Angret && (Forrige != null || NyId != null);
}

/// <summary>Et svar eller en måling i spillene (tabellen spill_logg).</summary>
public sealed class SpillHendelse : Rad
{
    public static SpillHendelse? Les(JsonNode? n) =>
        LesObjekt<SpillHendelse>(n) is SpillHendelse h && h.S("id") is { Length: > 0 } ? h : null;

    internal static SpillHendelse Ny(JsonObject felter) => Lag<SpillHendelse>((JsonObject)felter.DeepClone());

    public string Id => S("id") ?? "";
    public string? Naar => S("at");
    public string Dag => S("dag") ?? "";
    public string Eksperiment => S("eksperiment") ?? "";
    /// <summary>utlost, spurt, svar, ignorert eller runde.</summary>
    public string Slag => S("hendelse") ?? "";
    public int? Verdi => I("verdi");
    public string? OppgaveId => S("task_id");
}

/// <summary>En regel i «Det Claude har lært».</summary>
public sealed class Laert : Rad
{
    public string Id => S("id") ?? "";
    public string Regel => S("tekst") ?? "";
    public string? Dato => S("dato");
}

/// <summary>Dagens plan for dagsmålet, regnet ut på serveren.</summary>
public sealed class DagsmalPlan : Rad
{
    public string? Dag => S("dag");
    public int? Ned => I("ned");
    public int? Min => I("min");
    public int? Maks => I("maks");
    public string? Ajour => S("ajour");
    public double? AjourFart => D("ajour_fart");
    public int? Lose => I("lose");
    public int? PoengPerOppgave => Json.Tall(J["poeng_per_oppgave"]) is double d ? Tid.Rund(d) : null;
}

/// <summary>Mål for husarbeid per dag.</summary>
public sealed class HjemmeMal : Rad
{
    internal int? Standard => I("standard");
    internal int? ForDag(string dag) => Json.Heltall((J["dager"] as JsonObject)?[dag]);
}
