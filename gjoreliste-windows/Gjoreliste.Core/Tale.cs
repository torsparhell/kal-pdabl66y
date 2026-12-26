using Felles.Core;

namespace Gjoreliste.Core;

/// <summary>Det skjermen må gjøre når det blir sagt.</summary>
public interface ITaleskjerm
{
    /// <summary>Oppgaven som er åpen eller valgt, eller null.</summary>
    string? Valgt { get; }
    void VelgNeste();
    void VelgForrige();
    void VisListe(string liste);
    void Sok(string tekst);
    void Innstillinger();
    /// <summary>Lukker talefeltet eller det som er åpent.</summary>
    void Avbryt();
    /// <summary>Kort svar i talefeltet, for eksempel «Velg en oppgave først.»</summary>
    void Si(string beskjed);
    /// <summary>Angrer det siste, også i det som er åpent. Falsk når det ikke er noe å angre.</summary>
    bool Angre();
}

/// <summary>Talekommandoene i Gjøremål. Se PARITET.md punkt 13.</summary>
public static class Tale
{
    public static Talekommandoer Lag(Motor motor, ITaleskjerm skjerm)
    {
        var t = new Talekommandoer("oppgaven", "gjøremålet", "oppgave");

        Func<string, Task> Paa(Action<string> gjor) => _ =>
        {
            if (skjerm.Valgt is string id && motor.Finn(id) != null) gjor(id);
            else skjerm.Si("Velg en oppgave først.");
            return Task.CompletedTask;
        };
        Func<string, Task> PaaApen(Action<string> gjor) => Paa(id =>
        {
            if (motor.Finn(id)!.Apen) gjor(id);
            else skjerm.Si(motor.Finn(id)!.Stroket ? "Oppgaven er alt strøket." : "Oppgaven er alt gjort.");
        });
        Func<string, Task> Gjor(Action a) => _ => { a(); return Task.CompletedTask; };
        Func<string, Task> Med(Action<string> a) => r => { a(r); return Task.CompletedTask; };
        void Steg(string navn, string steg, params string[] uttrykk) => t.Legg(navn, Gjor(() => motor.LoggSteg(steg)), uttrykk);
        void Liste(string liste, params string[] uttrykk) => t.Legg("vis " + liste, Gjor(() => skjerm.VisListe(liste)), uttrykk);

        t.Legg("gjort", PaaApen(motor.Fullfor), "ferdig", "gjort", "kryss av", "huk av");
        t.Legg("ikke nå", PaaApen(motor.IkkeNaa), "ikke nå", "legg bort", "noen dager", "legg bort noen dager");
        t.Legg("en uke", PaaApen(id => { if (motor.Finn(id) is Oppgave o) motor.LeggBort(id, motor.IkkeNaaValgene(o).First(v => v.Nokkel == "uke")); }),
            "uke", "legg bort en uke", "ukes tid", "neste uke");
        t.Legg("noen uker", PaaApen(id => motor.LeggBortLenge(id, false)), "noen uker", "legg bort noen uker");
        t.Legg("på ubestemt tid", PaaApen(id => motor.LeggBortLenge(id, true)), "på ubestemt tid", "legg bort på ubestemt tid");
        t.Legg("hent tilbake", Paa(motor.HentTilbake), "hent tilbake");
        t.Legg("sett tilbake", Paa(motor.SettTilbake), "sett tilbake", "ikke gjort likevel");
        t.Legg("stryk", PaaApen(id => motor.Stryk(id)), "stryk");
        t.Legg("ikke viktig", PaaApen(id => motor.Stryk(id, "uviktig")), "ikke viktig");
        t.Legg("stemmer ikke", PaaApen(id => motor.Stryk(id, "feil")), "stemmer ikke", "det stemmer ikke");
        t.Legg("ikke flere", PaaApen(id => motor.Stryk(id, "ikke_flere")), "ikke lag flere sånne", "ikke flere sånne");
        t.Legg("hev", Paa(motor.Hev), "hev", "viktig", "hev prioriteten");
        t.Legg("demp", Paa(motor.Demp), "demp", "demp prioriteten");
        t.Legg("normal", Paa(id => motor.SettPrioritet(id, Prioritet.Normal)), "normal prioritet");
        t.Legg("ring meg", Paa(id => motor.SettRing(id, true)), "ring meg", "ring meg når jeg drar");
        t.Legg("gi til", r =>
        {
            if (skjerm.Valgt is not string id || motor.Finn(id) is not Oppgave o) skjerm.Si("Velg en oppgave først.");
            else if (motor.Personer.FirstOrDefault(p => string.Equals(p, r, StringComparison.CurrentCultureIgnoreCase)) is not string person) skjerm.Si("Fant ikke «" + r + "» blant dem du kan gi til.");
            else if (!motor.KanGisBort(o)) skjerm.Si("Oppgaven er alt gitt bort.");
            else motor.GiTil(id, person);
            return Task.CompletedTask;
        }, "gi til *", "gi den til *");

        t.Legg("neste", Gjor(skjerm.VelgNeste), "neste");
        t.Legg("forrige", Gjor(skjerm.VelgForrige), "forrige");
        t.Legg("ny oppgave", Med(r => NyEllerGjort(motor, UtenOrdet(r))), "ny *", "legg til *", "nytt gjøremål *");
        t.Legg("husk", Med(r => NyEllerGjort(motor, r.StartsWith("å ", StringComparison.OrdinalIgnoreCase) ? r[2..] : r)), "husk *", "minn meg på *");
        t.Legg("handle", Med(r => Handle(motor, skjerm, r)), "handle *", "legg til i handlelista *", "sett på handlelista *", "kjøp inn *");
        t.Legg("søk", Med(skjerm.Sok), "søk etter *", "søk *", "finn *");
        t.Legg("oppdater", _ => motor.LastAsync(), "oppdater");
        t.Legg("innstillinger", Gjor(skjerm.Innstillinger), "innstillinger", "åpne innstillinger", "vis innstillinger");

        Liste("idag", "vis i dag", "i dag");
        Liste("gjoremal", "vis gjøremål", "gjøremål");
        Liste("husarbeid", "vis husarbeid", "husarbeid");
        Liste("senere", "vis senere i dag", "senere i dag");
        Liste("lagtbort", "vis lagt bort", "lagt bort");
        Liste("gjort", "vis gjort");
        Liste("venter", "vis venter", "venter", "hva venter jeg på");

        Steg("oppvask inn", "oppvask-inn", "satt inn i oppvaskmaskinen", "jeg har satt inn i oppvaskmaskinen", "satt på oppvasken");
        Steg("oppvask ut", "oppvask-ut", "tømt oppvaskmaskinen", "jeg har tømt oppvaskmaskinen", "tatt ut av oppvaskmaskinen");
        Steg("benken", "oppvask-benk", "tørket av benken", "jeg har tørket av benken");
        Steg("vasken", "oppvask-vask", "vasket vasken", "rengjort vasken");
        Steg("vask på", "vask-pa", "satt på vask", "satt på klesvask", "jeg har satt på vask", "jeg har satt på klesvask");
        Steg("til tørk", "vask-tork", "hengt opp klesvasken", "hengt opp klærne", "hengt til tørk");
        Steg("brettet", "vask-brett", "brettet klærne", "jeg har brettet klærne");
        Steg("restavfall", "rest-ut", "tatt ut søpla", "jeg har tatt ut søpla", "gått ut med søpla");
        Steg("matavfall", "mat-ut", "tatt ut matavfallet", "tatt ut maten");
        Steg("papp", "papp-ut", "tatt ut pappen", "gått ut med pappen");
        Steg("bytt vann", "font-vann", "byttet vann i fontenen", "jeg har byttet vann i fontenen", "skiftet vann i fontenen");
        Steg("rengjør fontenen", "font-rens", "rengjort fontenen", "vasket fontenen");
        Steg("filter", "font-filter", "byttet filter i fontenen", "byttet filter");

        t.Legg("angre", Gjor(() => { if (!skjerm.Angre()) skjerm.Si("Det er ikke noe å angre."); }), "angre");
        t.Legg("avbryt", Gjor(skjerm.Avbryt), Talekommandoer.Avbrytord);
        return t.Fritekst(async tekst =>
        {
            if (skjerm.Valgt is string id && motor.Finn(id) is { Apen: true })
            {
                if (!await motor.SiSendAsync(id, tekst)) skjerm.Si(motor.SiFeil(id) ?? "Det gikk ikke. Prøv igjen.");
            }
            else NyEllerGjort(motor, tekst);
        });
    }

    /// <summary>«Ny oppgave kjøp batterier»: ordet «oppgave» hører til kommandoen, ikke til teksten.</summary>
    private static string UtenOrdet(string r)
    {
        foreach (string o in new[] { "oppgave ", "gjøremål " })
            if (r.StartsWith(o, StringComparison.OrdinalIgnoreCase) && r[o.Length..].Trim() is { Length: > 0 } resten) return resten;
        return r;
    }

    /// <summary>
    /// «Jeg har kjøpt tannbørste» er gjort med en gang. Boblen sier hva som ble laget, siden en annen oppgave kan stå åpen.
    /// </summary>
    private static void NyEllerGjort(Motor motor, string tekst)
    {
        string? gjort = Tekst.AlleredeGjort(tekst);
        string ny = gjort ?? Tekst.StorForst(tekst);
        Angreboble? foer = motor.Angre;
        if (gjort != null) motor.NyGjort(gjort);
        else motor.NyOppgave(ny);
        if (motor.Angre is not { } a || ReferenceEquals(a, foer)) return;
        (a.Tekst, a.Tydelig) = ((gjort != null ? "Gjort: «" : "Ny oppgave: «") + ny + "».", true);
    }

    /// <summary>«Handle melk, egg og kaffe» gir tre varer.</summary>
    private static void Handle(Motor motor, ITaleskjerm skjerm, string tekst)
    {
        List<string> varer = tekst.Replace(" og ", ",", StringComparison.OrdinalIgnoreCase).Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(Tekst.StorForst).ToList();
        if (!motor.HandleInn(varer)) skjerm.Si("Står på handlelista fra før.");
    }
}
