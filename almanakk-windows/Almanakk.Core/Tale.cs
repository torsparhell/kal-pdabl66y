using System.Text.RegularExpressions;
using Felles.Core;

namespace Almanakk.Core;

/// <summary>Det stemmestyringen trenger fra skjermen.</summary>
public interface ITaleskjerm
{
    /// <summary>Hendelsen i panelet, eller null.</summary>
    Hendelse? Valgt { get; }
    void Rediger(Hendelse h);
    void Dupliser(Hendelse h);
    /// <summary>Åpner hendelsen. Ingenting endres.</summary>
    void VisHendelse(Hendelse h);
    /// <summary>Åpner valgene for sletting. Uten valg (<see cref="SlettValg.TrengerValg"/>) slettes den med angreboble.</summary>
    void Slett(Hendelse h);
    /// <summary>Spør om deltakerne skal få beskjed.</summary>
    void SpoerOmFlytting(Kalenderlager.Flytting f);
    /// <summary>En ny hendelse. Legges inn med en gang bare når alt er sikkert, ellers fylles hurtigfeltet.</summary>
    /// <param name="spoer">Fyll alltid hurtigfeltet: det er usikkert om Tor mente en ny hendelse.</param>
    void NyHendelse(string tekst, bool spoer = false);
    void Sok(string tekst);
    void SkrivUt();
    void Innstillinger();
    void NyUndersokelse();
    void Aapne(string lenke);
    void Lagre();
    void Avbryt();
    /// <summary>Angrer det siste. Usant når det ikke er noe å angre.</summary>
    bool Angre();
    /// <summary>Kort beskjed ved mikrofonen, aldri en popup.</summary>
    void Si(string beskjed);
}

/// <summary>
/// Kommandoene Tor kan si. Alt annet er en ny hendelse. Det som begynner som en endring, et spørsmål eller en invitasjon, blir det
/// aldri: da åpnes hendelsen eller dagen det gjelder, og knappene gjør resten.
/// </summary>
public static class Tale
{
    public static Talekommandoer Lag(Motor m, ITaleskjerm skjerm)
    {
        var t = new Talekommandoer("hendelsen", "møtet", "avtalen");
        var nav = m.Navigasjon;

        Func<string, Task> Gjor(Action a) => _ => { a(); return Task.CompletedTask; };
        Func<string, Task> Med(Action<string> a) => r => { a(r); return Task.CompletedTask; };
        Func<string, Task> Paa(Action<Hendelse> a, bool endrer = false) => Gjor(() =>
        {
            if (skjerm.Valgt is not { } h) skjerm.Si("Velg en hendelse først.");
            else if (endrer && !m.Lager.KanEndres(h)) skjerm.Si("Denne kalenderen kan ikke endres herfra.");
            else a(h);
        });
        var finner = new Talefinner(m);
        void Ny(string tekst) => skjerm.NyHendelse(tekst.TrimEnd('.', ' '));
        const string Uendret = " Ingenting er endret.";

        async Task Endre(string r, string hvordan, bool klippTil)
        {
            string hva = klippTil ? Regex.Split(" " + r, @"\s+til\s+", RegexOptions.IgnoreCase)[0].Trim() : r;
            var svar = await finner.HendelseAsync(hva, skjerm.Valgt);
            if (svar.Funnet is { } h)
            {
                skjerm.VisHendelse(h);
                skjerm.Si((m.Lager.KanEndres(h) ? hvordan : "Denne kalenderen kan ikke endres herfra.") + Uendret);
            }
            else if (svar.Antall > 1)
            {
                if (svar.Dag is { } d) nav.GaaTil(d);
                skjerm.Si($"Fant {svar.Antall} hendelser som passer. Si navnet og dagen." + Uendret);
            }
            else skjerm.Si((Talefinner.Kjerne(hva).Length == 0 ? "Si hvilken hendelse det gjelder." : $"Fant ikke «{hva.TrimEnd('.', '?', '!', ' ')}».") + Uendret);
        }
        void VisDag(Talefinner.Dagtreff d)
        {
            nav.GaaTil(d.Dag!.Value);
            if (d.Visning is { } v) nav.Visning = v;
        }
        async Task VisAlt(string r)
        {
            var d = finner.Dag(Regex.Replace(r, @"^\s*(?:meg|oss)\s+", "", RegexOptions.IgnoreCase));
            string rest = Regex.Replace(" " + d.Resten + " ", @"\s(?:hva|har|skjer|skal|dagen|kalenderen|uka|måneden|alt)(?=\s)", "", RegexOptions.IgnoreCase);
            if (Talefinner.Kjerne(rest).Length == 0)
            {
                if (d.Dag != null) VisDag(d); else skjerm.Si($"Skjønte ikke hva «{r}» er." + Uendret);
                return;
            }
            var svar = await finner.HendelseAsync(r, null);
            if (svar.Funnet is { } h) skjerm.VisHendelse(h);
            else if (d.Dag != null) { VisDag(d); skjerm.Si($"Fant ikke én hendelse som passer med «{d.Resten}». Her er dagen."); }
            else skjerm.Sok(finner.Soketekst(rest));
        }
        Task Hva(string r)
        {
            var d = finner.Dag(r);
            string rest = Regex.Replace(" " + d.Resten + " ", @"\s(?:har|skjer|er|skal|står|gjør|gjøre|noe|ledig|opptatt|kalenderen|planen|planer|avtaler|møter|hendelser|slags|nå)(?=\s)", "", RegexOptions.IgnoreCase);
            if (d.Dag != null) VisDag(d);
            else if (Talefinner.Kjerne(rest).Length == 0) VisDag(new(m.Naa(), Visning.Dag, ""));
            else skjerm.Si("Skjønte ikke spørsmålet. Si for eksempel «hva har jeg i morgen»." + Uendret);
            return Task.CompletedTask;
        }
        async Task Finn(string r)
        {
            if (Regex.IsMatch(r, @"\b(ledig|ledige|tidspunkt)\b", RegexOptions.IgnoreCase)) { skjerm.NyUndersokelse(); return; }
            string rest = Regex.Replace(" " + r.TrimEnd('.', '?', '!', ' ') + " ", @"^\s*(?:er|var|har|skal|begynner|starter|slutter)(?=\s)", "", RegexOptions.IgnoreCase).Trim();
            var svar = await finner.HendelseAsync(rest, null);
            if (svar.Funnet is { } h) skjerm.VisHendelse(h);
            else if (finner.Soketekst(rest) is { Length: > 0 } s) skjerm.Sok(s);
            else skjerm.Si("Si hva du vil finne.");
        }
        async Task Inviter(string r)
        {
            // «Per til møtet i morgen»: hendelsen står etter «til» eller «på»
            string[] d = Regex.Split(" " + r, @"\s+(?:til|på)\s+", RegexOptions.IgnoreCase);
            var svar = await finner.HendelseAsync(d.Length > 1 ? string.Join(" ", d[1..]) : "", skjerm.Valgt);
            if (svar.Funnet is { } h)
            {
                skjerm.VisHendelse(h);
                skjerm.Si(m.Lager.KanEndres(h) ? "Trykk Rediger for å legge til deltakere. Ingenting er sendt." : "Denne kalenderen kan ikke endres herfra. Ingenting er sendt.");
            }
            else skjerm.Si("Fant ikke hendelsen. Lag den først, og legg til deltakerne i skjemaet. Ingenting er lagt inn eller sendt.");
        }
        async Task LeggTil(string r)
        {
            foreach (Match x in Regex.Matches(r, @"\s+(?:på|til|i)\s+", RegexOptions.IgnoreCase))
            {
                string foer = r[..x.Index], etter = r[(x.Index + x.Length)..];
                bool motet = Regex.IsMatch(etter, @"^(?:møtet|hendelsen|avtalen|den|det|\p{L}+møtet)(?!\p{L})", RegexOptions.IgnoreCase);
                if (motet) { await Inviter(r); return; }
                if (!x.Value.Trim().Equals("på", StringComparison.OrdinalIgnoreCase)) continue;
                // «på lørdag» og «på halv tre» er tid. Ellers kan det være noe som skal inn i en hendelse som finnes
                if (Hurtigtolk.Tolk(r, m.Naa(), tale: true) is var hel && (hel.Sted != "" || hel.Tittel.Contains(" på ", StringComparison.OrdinalIgnoreCase)))
                {
                    var svar = await finner.HendelseAsync(etter, null);
                    if (svar.Funnet is { } h) { skjerm.VisHendelse(h); skjerm.Si($"Trykk Rediger for å legge til «{foer}»." + Uendret); }
                    else skjerm.NyHendelse(r.TrimEnd('.', ' '), spoer: true);
                    return;
                }
            }
            Ny(r);
        }
        void Vis(Visning v, params string[] ord) => t.Legg("vis " + v, Gjor(() => nav.Visning = v), ord);
        void Svar(Motesvar s, params string[] ord) => t.Legg("svar " + s, _ =>
        {
            if (skjerm.Valgt is { } h && m.Lager.KanSvare(h)) return m.Lager.SvarAsync(h, s);
            skjerm.Si("Velg en invitasjon først.");
            return Task.CompletedTask;
        }, ord);

        Vis(Visning.Dag, "vis dag", "dag", "dagsvisning");
        Vis(Visning.Uke, "vis uke", "vis uka", "uke", "ukesvisning");
        Vis(Visning.Maaned, "vis måned", "vis måneden", "måned", "månedsvisning");
        Vis(Visning.Liste, "vis liste", "vis lista", "liste");
        t.Legg("i dag", Gjor(nav.IDag), "i dag", "gå til i dag", "vis i dag");
        t.Legg("neste", Gjor(() => nav.Bla(1)), "neste", "fram", "neste uke", "neste måned", "neste dag");
        t.Legg("forrige", Gjor(() => nav.Bla(-1)), "forrige", "tilbake", "forrige uke", "forrige måned", "forrige dag");
        t.Legg("gå til", Med(r =>
        {
            var d = finner.Dag(r);
            if (d.Dag is { } dag) nav.GaaTil(dag); else skjerm.Si("Skjønte ikke hvilken dag «" + r + "» er.");
        }), "gå til *");
        t.Legg("vis", VisAlt, "vis *", "vise *", "åpne *", "vis", "åpne");
        t.Legg("hva", Hva, "hva *", "har jeg *", "har vi *", "er jeg *", "er det *", "hva");
        t.Legg("når", Finn, "når *", "når", "finn *", "finne *", "finn");
        t.Legg("spørsmål", Gjor(() => skjerm.Si("Skjønte ikke spørsmålet. Si for eksempel «hva har jeg i morgen»." + Uendret)), "hvor *", "hvem *", "hvilken *", "hvilke *", "hvilket *", "hvordan *", "hvorfor *");
        t.Legg("flytt", r => Endre(r, "Trykk Rediger for å flytte den.", true), "flytt *", "flytte *", "utsett *", "utsette *", "flytt", "utsett");
        t.Legg("endre", r => Endre(r, "Trykk Rediger for å endre den.", true), "endre *", "rediger *", "redigere *");
        t.Legg("avlys", r => Endre(r, "Trykk Slett for å velge hva som skal skje.", false), "slett *", "slette *", "avlys *", "avlyse *", "fjern *", "fjerne *", "kanseller *", "kansellere *", "avlys", "fjern", "kanseller");
        t.Legg("inviter", Inviter, "inviter *", "invitere *", "innkall *", "innkalle *", "send invitasjon *", "send innkalling *", "inviter", "send invitasjon", "send innkalling");
        t.Legg("sett", Med(r =>
        {
            if (m.Innstillinger.Verdi.Sett.FirstOrDefault(s => Norsk.Foldet(s.Navn) == Norsk.Foldet(r)) is { } s) m.Innstillinger.VelgSett(s.Id);
            else if (Norsk.Foldet(r).StartsWith("alle")) m.Innstillinger.VelgSett(null);
            else skjerm.Si("Fant ikke kalendersettet «" + r + "».");
        }), "bytt til *", "kalendersett *", "vis kalendersettet *");
        t.Legg("alle kalendere", Gjor(() => m.Innstillinger.VelgSett(null)), "vis alle kalendere", "alle kalendere");

        t.Legg("rediger", Paa(skjerm.Rediger, true), "rediger", "endre");
        t.Legg("dupliser", Paa(skjerm.Dupliser), "dupliser", "kopier");
        t.Legg("slett", Paa(skjerm.Slett, true), "slett");
        t.Legg("flytt til dagen etter", Paa(h => { if (m.Lager.FlyttTilDagenEtter(h) is { } f) skjerm.SpoerOmFlytting(f); }, true), "flytt til dagen etter", "utsett en dag", "flytt en dag fram");
        t.Legg("bli med", Paa(h => { if (h.BliMed is { } l) skjerm.Aapne(l); else skjerm.Si("Hendelsen har ingen møtelenke."); }), "bli med", "bli med i møtet", "åpne møtet");
        t.Legg("vis veien", Paa(h => { if (Reisetid.Kartlenke(h) is { } l) skjerm.Aapne(l); else skjerm.Si("Hendelsen har ikke noe sted."); }), "vis veien", "åpne kart");
        Svar(Motesvar.Ja, "svar ja", "godta invitasjonen", "jeg kommer");
        Svar(Motesvar.Kanskje, "svar kanskje");
        Svar(Motesvar.Nei, "svar nei", "avslå invitasjonen", "jeg kommer ikke");

        t.Legg("ny hendelse", Med(Ny), "ny hendelse *", "nytt møte *", "ny avtale *", "ny *", "sett opp *");
        t.Legg("legg til noe", LeggTil, "legg til *");
        t.Legg("ny tom", Gjor(() => skjerm.NyHendelse("")), "ny hendelse", "nytt møte", "legg til", "ny");
        t.Legg("finn et tidspunkt", Gjor(skjerm.NyUndersokelse), "finn et tidspunkt", "ny spørreundersøkelse");
        t.Legg("søk", Med(skjerm.Sok), "søk etter *", "søk *");
        t.Legg("skriv ut", Gjor(skjerm.SkrivUt), "skriv ut");
        t.Legg("oppdater", _ => m.OppdaterAsync(), "oppdater");
        t.Legg("innstillinger", Gjor(skjerm.Innstillinger), "innstillinger", "åpne innstillinger", "vis innstillinger");
        t.Legg("angre", Gjor(() => { if (!skjerm.Angre()) skjerm.Si("Det er ikke noe å angre."); }), "angre");
        t.Legg("lagre", Gjor(skjerm.Lagre), "lagre");
        t.Legg("avbryt", Gjor(skjerm.Avbryt), Talekommandoer.Avbrytord);
        return t.Fritekst(tekst =>
        {
            // «Kan du flytte møtet» er en kommando
            var hoflig = Regex.Match(tekst, @"^\s*(?:kan|kunne|vil)\s+(?:du|vi)\s+(?:please\s+)?|^\s*vær\s+så\s+snill\s+(?:og|å)\s+", RegexOptions.IgnoreCase);
            if (!hoflig.Success) { Ny(tekst); return Task.CompletedTask; }
            string resten = tekst[hoflig.Length..];
            if (t.Tolk(resten) != null) return t.UtforAsync(resten);
            skjerm.Si("Skjønte ikke hva «" + tekst.TrimEnd('.', '?', '!', ' ') + "» betyr." + Uendret);
            return Task.CompletedTask;
        });
    }
}
