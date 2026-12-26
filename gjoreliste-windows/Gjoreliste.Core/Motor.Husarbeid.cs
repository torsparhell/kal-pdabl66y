using System.Text.Json.Nodes;

namespace Gjoreliste.Core;

/// <summary>Et steg i menyen til en husarbeidsknapp.</summary>
/// <param name="Slag">done, clean, elisabeth, na, eller null når steget ikke er gjort i runden som vises.</param>
public sealed record Stegrad(string Id, string Tittel, string Symbol, int Poeng, string? Slag)
{
    public bool Gjort => Slag is "done" or "clean";
    public string Tekst => Slag == null ? Tittel + "  +" + Poeng : Tittel + " – " + (Gjort ? "gjort" : Slag == "elisabeth" ? "Elisabeth" : "ikke aktuelt");
}

/// <summary>En kjede i menyen. Overskrift er tom når den ikke trengs.</summary>
public sealed record Kjedemeny(string Id, string Overskrift, IReadOnlyList<Stegrad> Steg);

/// <summary>Et varsel om neste steg. Naar null = ta det bort.</summary>
public sealed record Varsel(string OppgaveId, string Tittel, string Tekst, DateTimeOffset? Naar);

// Knappene for oppvask, klesvask, søppel og fontene, med runder, bonus og påminnelser.
public sealed partial class Motor
{
    private static readonly TimeSpan Rundetid = TimeSpan.FromHours(18);

    /// <summary>Et Windows-varsel skal settes opp eller tas bort. Trykk på knappene i det går til VarselTrykk.</summary>
    public event Action<Varsel>? VarselEndret;

    private string? StegSlag(string steg, string? runde) =>
        runde == null ? null : _husarbeid.FirstOrDefault(h => h.Runde == runde && h.Steg == steg) is Husarbeid h ? h.Slag ?? "done" : null;

    private bool ErLukket(Kjede k, string runde) => k.Steg.All(s => StegSlag(s.Id, runde) != null);

    private bool Nylig(Husarbeid h, TimeSpan grense) => _tid.Les(h.Naar) is DateTimeOffset t && _tid.Naa - t < grense;

    /// <summary>Runder i gang fra siste 18 timer, eldste først.</summary>
    private List<string> ApneRunder(Kjede k) =>
        _husarbeid.Where(h => h.Runde != null && k.Steg.Any(s => s.Id == h.Steg) && Nylig(h, Rundetid)).Select(h => h.Runde!).Distinct().Reverse()
            .Where(r => !ErLukket(k, r)).ToList();

    /// <summary>Runden menyen viser: en åpen, eller en fullført fra siste halvtime.</summary>
    private string? VistRunde(Kjede k)
    {
        if (ApneRunder(k).FirstOrDefault() is string apen) return apen;
        Husarbeid? siste = _husarbeid.FirstOrDefault(h => h.Runde != null && k.Steg.Any(s => s.Id == h.Steg));
        return siste != null && Nylig(siste, TimeSpan.FromMinutes(30)) ? siste.Runde : null;
    }

    private Oppgave? TodyOppgave(Kjedesteg s) => s.Tody != null && Finn(s.Tody) is Oppgave t && (t.Gjentas != null || ErApenUansettTid(t)) ? t : null;

    /// <summary>Stegene i menyen for en gruppe. Et nytt trykk på et gjort steg starter en ny runde.</summary>
    public IReadOnlyList<Kjedemeny> KjedeMeny(string gruppe) => Kjeder.IGruppe(gruppe).Select(k =>
    {
        string? runde = VistRunde(k);
        return new Kjedemeny(k.Id, k.Steg.Length > 1 && k.Bonus > 0 ? "Alle " + k.Steg.Length + " gir +" + k.Bonus + " bonus" : "",
            k.Steg.Select(s => new Stegrad(s.Id, s.Tittel, s.Symbol, TodyOppgave(s) is Oppgave t ? Poeng(t) : s.Poeng, StegSlag(s.Id, runde))).ToList());
    }).ToList();

    /// <summary>Tallet på knappen.</summary>
    public int StegIDag(string gruppe)
    {
        HashSet<string> steg = Kjeder.IGruppe(gruppe).SelectMany(k => k.Steg).Select(s => s.Id).ToHashSet();
        return _husarbeid.Count(h => steg.Contains(h.Steg) && h.LoggDag == IDag && h.Slag is "done" or "clean");
    }

    /// <summary>En påbegynt kjede: knappen merkes som ikke ferdig.</summary>
    public bool HarApenRunde(string gruppe) => Kjeder.IGruppe(gruppe).Any(k => k.Steg.Length > 1 && ApneRunder(k).Count > 0);

    /// <summary>Ett steg er gjort. Slag: done, clean (var alt ren), elisabeth eller na. Hvert trykk teller.</summary>
    public void LoggSteg(string stegId, string slag = "done") => LoggSteg(stegId, slag, null);

    private void LoggSteg(string stegId, string slag, string? oppgave)
    {
        if (Kjeder.KjedeTil(stegId) is not Kjede k || Kjeder.Steg(stegId) is not Kjedesteg steg) return;
        if (slag is "done" or "clean") SisteHandling = _tid.Naa;
        // En påminnelse føres i runden den hører til, også når den er gammel. Ellers den eldste åpne runden som mangler steget
        string? runde = (oppgave == null ? null : EgenRunde(oppgave, stegId)) ?? ApneRunder(k).FirstOrDefault(r => StegSlag(stegId, r) == null);
        if (runde == null)
        {
            if (ApneRunder(k).Count == 0)
                FjernPaaminnelser(_oppgaver.Where(t => t.Apen && Kjeder.StegFraOppgave(t.Id) is string s && k.Steg.Any(x => x.Id == s)).Select(t => t.Id).ToList());
            runde = Uuid();
        }
        Oppgave? tody = slag == "done" ? TodyOppgave(steg) : null;
        int poeng = tody != null ? 0 : slag == "done" ? steg.Poeng : slag == "clean" ? Math.Max(1, steg.Poeng - 2) : 0;
        string id = LagreHusarbeid(stegId, runde, slag, poeng, steg.Oppgavetekst + (slag == "clean" ? " (var allerede ren)" : ""), tody?.Id);
        int fikk = poeng;
        if (tody != null)
        {
            fikk += Poeng(tody);
            Bruk(GjortNaa(tody), null);
        }
        string tekst = steg.Tittel + slag switch { "elisabeth" => ": Elisabeth tok den.", "na" => ": ikke aktuelt.", _ => " ✓ +" + fikk + " poeng" };
        if (ErLukket(k, runde))
        {
            FjernPaaminnelser(PaaminnelserI(runde));
            if (k.Bonus > 0 && k.Steg.All(s => StegSlag(s.Id, runde) is "done" or "clean"))
            {
                LagreHusarbeid(k.Id + "-bonus", runde, "bonus", k.Bonus, Kjedebonus + Kjeder.Grupper.First(g => g.Id == k.Gruppe).Navn.ToLowerInvariant(), null);
                tekst += " · Kjeden fullført! +" + k.Bonus + " bonus";
            }
            if (ApneRunder(k).FirstOrDefault() is string neste) LeggPaaminnelser(k, neste);
        }
        else if (ApneRunder(k).FirstOrDefault() == runde)
        {
            // Bare den eldste åpne runden har påminnelser, ellers kom samme steg opp én gang per trykk
            LeggPaaminnelser(k, runde);
        }
        if (oppgave != null && Finn(oppgave) != null) FjernPaaminnelser(new[] { oppgave });
        VisAngre(new Angreboble(tekst) { HusarbeidId = id });
        EtterEndring();
    }

    private string? EgenRunde(string oppgave, string steg)
    {
        string start = oppgave.Length > 14 ? oppgave.Substring(6, 8) : "";
        string? r = start.Length == 0 ? null : _husarbeid.FirstOrDefault(h => h.Runde?.StartsWith(start, StringComparison.Ordinal) == true)?.Runde;
        return r != null && StegSlag(steg, r) == null ? r : null;
    }

    private string LagreHusarbeid(string steg, string runde, string slag, int poeng, string navn, string? oppgave)
    {
        string id = Uuid(), naa = _tid.NaaIso();
        _husarbeid.Insert(0, Husarbeid.Ny(id, steg, naa, oppgave, IDag, runde, slag, poeng, navn));
        // Databasen lager poengraden. Her vises den med en gang
        if (oppgave == null && poeng > 0) _poeng.Add(Poengrad.Ny("chore-" + id, IDag, poeng, slag == "bonus" ? navn : null, null, naa));
        Ny();
        IKo(VentendeOp.SettInn("chore_log", id, Json.Objekt(("id", id), ("chore", steg), ("task_id", oppgave), ("log_day", IDag), ("run", runde),
            ("kind", slag), ("pts", poeng), ("label", navn))));
        return id;
    }

    /// <summary>Resten av kjeden som oppgaver, hver synlig etter ventetiden sin. Steg som er gjort, tas bort.</summary>
    private void LeggPaaminnelser(Kjede k, string runde)
    {
        FjernPaaminnelser(k.Steg.Where(s => StegSlag(s.Id, runde) != null).Select(s => Kjeder.OppgaveId(runde, s.Id)).Where(id => Finn(id) != null).ToList());
        DateTimeOffset naar = _tid.Naa;
        foreach (Kjedesteg s in k.Steg)
        {
            if (StegSlag(s.Id, runde) != null) continue;
            naar = naar.AddMinutes(Math.Max(1, s.Ventetid));
            string id = Kjeder.OppgaveId(runde, s.Id);
            if (Finn(id) != null) continue;
            string dag = _tid.Iso(naar);
            SettInnOppgave(id, Json.Objekt(("id", id), ("t", s.Oppgavetekst), ("w", "Del av kjeden. Gjør du hele kjeden, får du bonus."), ("p", "hjem"),
                ("c", "Hjemme"), ("m", 5), ("i", 1), ("d", dag), ("kl", _tid.Kl(naar)), ("origin", "kjede"), ("needs_triage", false)));
            if (Innstillinger.Plakat.Oppe(dag) != null) continue; // plakaten: ingen varsler
            SettVarsel(new Varsel(id, s.Oppgavetekst, "Neste steg i kjeden.", naar));
        }
    }

    private List<string> PaaminnelserI(string runde) =>
        _oppgaver.Where(t => t.Id.StartsWith("kjede-" + Kjeder.Runde8(runde) + "-", StringComparison.Ordinal)).Select(t => t.Id).ToList();

    private void FjernPaaminnelser(IReadOnlyCollection<string> ider)
    {
        if (ider.Count == 0) return;
        TaUt(t => ider.Contains(t.Id));
        foreach (string id in ider)
        {
            TaVarsel(id);
            IKo(VentendeOp.Slett("tasks", id));
        }
    }

    /// <summary>Fjerner et feiltrykk: raden, poengene, dagen i oppgavens logg, og bonusen når kjeden ikke lenger er hel.</summary>
    public void FjernHusarbeid(string id)
    {
        if (_husarbeid.FirstOrDefault(h => h.Id == id) is not Husarbeid h) return;
        SlettHusarbeid(id);
        if (h.Runde is string runde && h.Slag != "bonus")
        {
            foreach (Husarbeid b in _husarbeid.Where(b => b.Runde == runde && b.Slag == "bonus").ToList()) SlettHusarbeid(b.Id);
            if (Kjeder.KjedeTil(h.Steg) is Kjede k)
            {
                if (_husarbeid.All(x => x.Runde != runde)) FjernPaaminnelser(PaaminnelserI(runde));
                else if (Nylig(h, Rundetid) || ApneRunder(k).Contains(runde)) LeggPaaminnelser(k, runde);
            }
        }
        if (Finn(h.OppgaveId) is Oppgave t)
        {
            List<string> logg = t.Logg.ToList();
            int i = logg.LastIndexOf(h.LoggDag);
            if (i >= 0) logg.RemoveAt(i);
            Bruk(t.Med(n =>
            {
                n.Logg = logg;
                if (t.Gjentas is int e)
                {
                    string neste = logg.Count == 0 ? IDag : _tid.Legg(logg.Max(StringComparer.Ordinal)!, e);
                    n.Neste = neste;
                    n.BortTil = Etter(neste, IDag) ? neste : null;
                }
                else if (t.Gjort && _tid.LokalDag(t.GjortTid) == h.LoggDag)
                {
                    n.Gjort = false;
                    n.GjortTid = null;
                }
            }), null);
        }
        EtterEndring();
        Meld();
    }

    private void SlettHusarbeid(string id)
    {
        _husarbeid.RemoveAll(h => h.Id == id);
        _poeng.RemoveAll(p => p.Id == "chore-" + id);
        Ny();
        IKo(VentendeOp.Slett("chore_log", id));
    }

    // ---- Varsler ----

    /// <summary>Varslene som venter. Appen setter dem opp på nytt ved oppstart.</summary>
    public IReadOnlyList<Varsel> Varsler()
    {
        var ut = new List<Varsel>();
        if (_lokalt.Node("varsler") is JsonArray a)
            foreach (JsonNode? n in a)
                if (n is JsonObject o && Json.Str(o["id"]) is string id && _tid.Les(Json.Str(o["naar"])) is DateTimeOffset naar)
                    ut.Add(new Varsel(id, Json.Str(o["tittel"]) ?? "", Json.Str(o["tekst"]) ?? "", naar));
        return ut;
    }

    private void LagreVarsler(IEnumerable<Varsel> v)
    {
        var a = new JsonArray();
        foreach (Varsel x in v) a.Add(Json.Objekt(("id", x.OppgaveId), ("tittel", x.Tittel), ("tekst", x.Tekst), ("naar", Tid.IsoTid(x.Naar!.Value))));
        _lokalt.Sett("varsler", a.Count == 0 ? null : a);
    }

    private void SettVarsel(Varsel v)
    {
        LagreVarsler(Varsler().Where(x => x.OppgaveId != v.OppgaveId).Append(v));
        VarselEndret?.Invoke(v);
    }

    private void TaVarsel(string id)
    {
        IReadOnlyList<Varsel> alle = Varsler();
        if (alle.All(v => v.OppgaveId != id)) return;
        LagreVarsler(alle.Where(v => v.OppgaveId != id));
        VarselEndret?.Invoke(new Varsel(id, "", "", null));
    }

    /// <summary>Er steget gjort på telefonen, eller varselet passert med mer enn et døgn, tas det bort her også.</summary>
    private void RyddVarsler()
    {
        foreach (Varsel v in Varsler())
            if (Finn(v.OppgaveId) is not { Apen: true } || _tid.Naa - v.Naar > TimeSpan.FromDays(1)) TaVarsel(v.OppgaveId);
    }

    /// <summary>En knapp i varselet: «gjort» eller «ikkenaa».</summary>
    public void VarselTrykk(string oppgave, string knapp)
    {
        TaVarsel(oppgave);
        if (knapp == "gjort") Fullfor(oppgave);
        else if (knapp == "ikkenaa") IkkeNaa(oppgave);
    }
}
