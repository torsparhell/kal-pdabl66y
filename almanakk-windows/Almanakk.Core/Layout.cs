namespace Almanakk.Core;

/// <summary>Et bånd over dagene. X0 og X1 er i dagkolonner, Linje er raden det ligger på.</summary>
/// <param name="Fra">Første dagkolonne båndet hører til (dagen som velges ved klikk).</param>
/// <param name="Slutten">Resten av en vakt fra uka før, som tegnes etter <see cref="VaktsluttStil"/>.</param>
public sealed record Baand(Hendelse Hendelse, int Fra, int Til, double X0, double X1, bool Slutten = false, int Linje = 0)
{
    public static bool ErVanlig(Hendelse h) => h.ErBaand;
    /// <summary>Øverst i dag og uke: heldags og minst 20 timer. Nattevakter står i rutenettet der.</summary>
    public static bool ErOeverst(Hendelse h) => h.HeleDagen || (h.Slutt - h.Start).TotalHours >= 20;

    /// <summary>Hvordan nattevakter tegnes i måneden. Null i dag- og ukevisningen.</summary>
    public sealed record Maanedsregler(DateTimeOffset FoersteDag, IReadOnlyList<Hendelse> NesteMandag, Vaktslutt Vaktslutt, bool KortDobbelttur, Func<Hendelse, string?> Kalendernavn);

    /// <summary>Fordeler båndene på linjer så de ikke overlapper, de som begynner først og er lengst øverst.</summary>
    public static List<Baand> Legg(IReadOnlyList<IReadOnlyList<Hendelse>> dager, Func<Hendelse, bool> erBaand, Maanedsregler? regler = null)
    {
        var ut = new List<Baand>();
        var sett = new HashSet<string>();
        for (int i = 0; i <= dager.Count; i++)
            foreach (var h in i < dager.Count ? dager[i] : regler?.NesteMandag ?? [])
            {
                if (sett.Contains(h.Id)) continue;
                string? navn = regler?.Kalendernavn(h);
                bool vakt = regler != null && Nattbaand.Gjelder(h, navn);
                if (!vakt && !erBaand(h)) continue;
                sett.Add(h.Id);
                double Hele(double x) => regler!.Vaktslutt == Vaktslutt.HeleTeksten ? Math.Max(x, Nattbaand.BreddeForTekst(JobbNotat.KortTittel(h.Tittel, navn), 100)) : x;
                if (vakt)
                {
                    bool slutten = Nattbaand.ErSlutten(h, regler!.FoersteDag);
                    if (slutten && regler.Vaktslutt == Vaktslutt.Skjult) continue;
                    var (fra, til) = Nattbaand.Plass(h, regler.FoersteDag, dager.Count);
                    if (slutten) til = Hele(til);
                    if (til <= fra) continue;
                    int a = Math.Max(0, (int)Math.Floor(fra));
                    ut.Add(new(h, a, Math.Max(a, Math.Min(dager.Count - 1, (int)Math.Ceiling(til) - 1)), fra, til, slutten));
                    continue;
                }
                int siste = i;
                while (siste < dager.Count - 1 && dager[siste + 1].Any(x => x.Id == h.Id)) siste++;
                var b = new Baand(h, i, siste, i, siste + 1);
                if (regler is { KortDobbelttur: true } && Nattbaand.ErDobbelttur(h, navn) && Nattbaand.SluttKolonne(h, regler.FoersteDag) == siste)
                {
                    bool slutten = siste == 0 && h.Start < regler.FoersteDag;
                    if (slutten && regler.Vaktslutt == Vaktslutt.Skjult) continue;
                    double x1 = siste + Nattbaand.DobbeltturSlutt;
                    b = b with { X1 = slutten ? Hele(x1) : x1, Slutten = slutten };
                }
                ut.Add(b);
            }
        ut = [.. ut.OrderBy(b => b.X0).ThenByDescending(b => b.X1 - b.X0).ThenBy(b => b.Hendelse.Tittel, StringComparer.Ordinal)];
        var slutter = new List<double>();
        for (int k = 0; k < ut.Count; k++)
        {
            int l = slutter.FindIndex(s => s <= ut[k].X0 + 0.0001);
            if (l < 0) { l = slutter.Count; slutter.Add(0); }
            slutter[l] = ut[k].X1;
            ut[k] = ut[k] with { Linje = l };
        }
        return ut;
    }
}

/// <summary>En dag i måneden.</summary>
/// <param name="Reservert">Linjer båndene tar øverst i ruta.</param>
/// <param name="Skjulte">Tallet i «3 til», også bånd det ikke var plass til.</param>
public sealed record Dagrute(DateTimeOffset Dag, IReadOnlyList<Hendelse> Viste, int Reservert, int Skjulte)
{
    public string? TilTekst => Skjulte > 0 ? Skjulte + " til" : null;
    /// <summary>«12», eller «1. jan.» den 1. i en annen måned enn den som vises.</summary>
    public string Tekst(DateTimeOffset maaned) => Tid.Dagtall(Dag) == 1 && !Tid.SammeMaaned(Dag, maaned) ? Norsk.Dato(Dag, "d. MMM") : Tid.Dagtall(Dag).ToString();
}

/// <summary>En uke i månedsvisningen.</summary>
public sealed record Ukerad(DateTimeOffset Mandag, IReadOnlyList<Baand> Baand, IReadOnlyList<Dagrute> Dager)
{
    public const int SynligeUker = 6;
    /// <summary>Høyden på dagtallet og på én linje, i piksler, når skjermen ikke sier noe annet.</summary>
    public const double Topp = 24, Linjehoeyde = 17;
    public int Ukenummer => Tid.Ukenummer(Mandag);

    public static int Linjer(double hoeyde, double topp = Topp, double linje = Linjehoeyde) => Math.Max(1, (int)((hoeyde - topp - 4) / linje));

    /// <summary>Mandagen øverst når måneden skal vises.</summary>
    public static DateTimeOffset ToppFor(DateTimeOffset dato) => Tid.Mandag(Tid.MaanedStart(dato));
    /// <summary>Måneden i tittelen når denne uka er øverst.</summary>
    public static DateTimeOffset SynligMaaned(DateTimeOffset toppMandag) => Tid.MaanedStart(Tid.LeggTilDager(toppMandag, 10));

    /// <param name="linjer">Hvor mange linjer det er plass til under dagtallet.</param>
    public static Ukerad Lag(DateTimeOffset mandag, int linjer, Func<DateTimeOffset, IReadOnlyList<Hendelse>> hendelser, Func<Hendelse, string?> kalendernavn, Innstillinger inn)
    {
        mandag = Tid.Mandag(mandag);
        var dager = Enumerable.Range(0, 7).Select(n => Tid.LeggTilDager(mandag, n)).ToList();
        var per = dager.Select(hendelser).ToList();
        // En vakt som begynner like etter midnatt på mandag, hører til søndag i denne uka
        var neste = hendelser(Tid.LeggTilDager(mandag, 7)).Where(h => Nattbaand.StarterOmNatta(h) && Nattbaand.Gjelder(h, kalendernavn(h))).ToList();
        var baand = Almanakk.Core.Baand.Legg(per, Almanakk.Core.Baand.ErVanlig, new(mandag, neste, inn.Vaktslutt, inn.KortDobbelttur, kalendernavn));
        var ruter = dager.Select((dag, i) =>
        {
            var dekker = baand.Where(b => b.X0 < i + 1 && b.X1 > i).ToList();
            int brukt = Math.Min(dekker.Count == 0 ? 0 : dekker.Max(b => b.Linje) + 1, linjer);
            var tidsatte = per[i].Where(h => !h.ErBaand && !Nattbaand.Gjelder(h, kalendernavn(h))).ToList();
            int plass = Math.Max(0, linjer - brukt);
            var viste = tidsatte.Count > plass ? tidsatte.Take(Math.Max(0, plass - 1)).ToList() : tidsatte;
            return new Dagrute(dag, viste, brukt, tidsatte.Count - viste.Count + dekker.Count(b => b.Linje >= linjer));
        }).ToList();
        return new(mandag, baand.Where(b => b.Linje < linjer).ToList(), ruter);
    }
}

/// <summary>En hendelse i timerutenettet. Kolonne og Kolonner deler bredden når noe overlapper; timene følger klokka på veggen.</summary>
/// <param name="Fortsetter">Begynte dagen før.</param>
public sealed record Timeblokk(Hendelse Hendelse, int Kolonne, int Kolonner, double FraTime, double TilTime, bool Fortsetter)
{
    /// <summary>Piksler per time, venstremarg og den laveste høyden på en blokk.</summary>
    public const double Timehoeyde = 52, Marg = 52, MinHoeyde = 18, Baandlinje = 20;
    /// <summary>Timen rutenettet åpner på.</summary>
    public const int Foerstetime = 7;

    public static List<Timeblokk> Legg(IEnumerable<Hendelse> hendelser, DateTimeOffset dag)
    {
        DateTimeOffset start = Tid.DagStart(dag), slutt = Tid.LeggTilDager(start, 1);
        var ut = new List<Timeblokk>();
        var gruppe = new List<(Hendelse H, int K)>();
        var gruppeslutt = DateTimeOffset.MinValue;
        void Avslutt()
        {
            int n = gruppe.Count == 0 ? 0 : gruppe.Max(g => g.K) + 1;
            ut.AddRange(gruppe.Select(g => new Timeblokk(g.H, g.K, n, Tid.Klokketimer(g.H.Start, start), Math.Max(Tid.Klokketimer(g.H.Slutt, start), Tid.Klokketimer(g.H.Start, start)), g.H.Start < start)));
            gruppe.Clear();
        }
        foreach (var h in hendelser.Where(h => !Baand.ErOeverst(h) && h.Start < slutt && h.Slutt > start || h.Start == h.Slutt && !h.HeleDagen && h.Start >= start && h.Start < slutt)
                     .OrderBy(h => h.Start).ThenByDescending(h => h.Slutt))
        {
            if (h.Start >= gruppeslutt) Avslutt();
            int k = 0;
            while (gruppe.Any(g => g.K == k && g.H.Slutt > h.Start)) k++;
            gruppe.Add((h, k));
            gruppeslutt = Tid.Maks(gruppeslutt, h.Slutt);
        }
        Avslutt();
        return ut;
    }

    /// <summary>Halvtimen det ble klikket på, for en ny hendelse på én time.</summary>
    public static DateTimeOffset KlikketTid(double timer, DateTimeOffset dag) => Tid.Klokkeslett(Math.Clamp((int)(timer * 60) / 30 * 30, 0, 23 * 60 + 30), Tid.DagStart(dag));

    /// <summary>Nærmeste kvarter der en hendelse ble sluppet.</summary>
    public static DateTimeOffset SluppetTid(double timer, DateTimeOffset dag) =>
        Tid.Klokkeslett((int)Math.Round(timer * 60 / 15, MidpointRounding.AwayFromZero) * 15, Tid.DagStart(dag));
}

/// <summary>Dag- eller ukevisningen: båndene øverst og blokkene per dag.</summary>
public sealed record Timevisning(IReadOnlyList<DateTimeOffset> Dager, IReadOnlyList<Baand> Baand, IReadOnlyList<IReadOnlyList<Timeblokk>> Blokker)
{
    public int Baandlinjer => Baand.Count == 0 ? 0 : Baand.Max(b => b.Linje) + 1;

    public static Timevisning Lag(DateTimeOffset dato, bool uke, Func<DateTimeOffset, IReadOnlyList<Hendelse>> hendelser)
    {
        var dager = uke ? Enumerable.Range(0, 7).Select(n => Tid.LeggTilDager(Tid.Mandag(dato), n)).ToList() : [Tid.DagStart(dato)];
        var per = dager.Select(hendelser).ToList();
        return new(dager, Almanakk.Core.Baand.Legg(per, Almanakk.Core.Baand.ErOeverst), dager.Select((d, i) => (IReadOnlyList<Timeblokk>)Timeblokk.Legg(per[i], d)).ToList());
    }
}

/// <summary>Listevisningen: dagene nedover.</summary>
public static class Listelogikk
{
    /// <summary>Et år bakover og to år fram, og lenger når Tor har gått til en dag utenfor.</summary>
    public static List<DateTimeOffset> Dager(DateTimeOffset idag, DateTimeOffset? med = null)
    {
        int fra = -365, til = 730;
        if (med is { } m)
        {
            int n = Tid.DagerMellom(idag, m);
            if (n < fra) fra = n - 60;
            if (n > til) til = n + 60;
        }
        var start = Tid.DagStart(idag);
        return Enumerable.Range(fra, til - fra + 1).Select(n => Tid.LeggTilDager(start, n)).ToList();
    }

    /// <param name="TomMaaned">Hele måneden er tom, og raden står for den.</param>
    public sealed record Rad(DateTimeOffset Dag, bool TomMaaned = false)
    {
        public string TomTekst => TomMaaned ? "Ingen hendelser i " + Norsk.Dato(Dag, "MMMM") : "Ingen hendelser";
    }

    /// <summary>Dagene med hendelser og dem i <paramref name="alltid"/> (i dag, valgt dag, den øverst). En tom måned får én rad.</summary>
    public static List<Rad> Rader(IEnumerable<DateTimeOffset> dager, IReadOnlySet<DateTimeOffset> alltid, Func<DateTimeOffset, bool> har)
    {
        var ut = new List<Rad>();
        string maaned = "";
        DateTimeOffset? foerste = null;
        bool fant = false;
        void Avslutt() { if (foerste is { } f && !fant) ut.Add(new(f, true)); }
        foreach (var dag in dager)
        {
            string m = Tid.MaanedNokkel(dag);
            if (m != maaned) { Avslutt(); (maaned, foerste, fant) = (m, dag, false); }
            if (alltid.Contains(dag) || har(dag)) { ut.Add(new(dag)); fant = true; }
        }
        Avslutt();
        return ut;
    }

    /// <summary>Forslaget fra Gjøreliste tas bort når Tor har rullet mer enn en uke unna.</summary>
    public static bool ForbiForslaget(DateTimeOffset forslag, DateTimeOffset topp) => Math.Abs(Tid.DagerMellom(forslag, topp)) > 7;

    /// <summary>Klokkeslettet slik det gjelder denne dagen: «16:00–00:30» dagen vakta starter, «til 00:30» dagen etter.</summary>
    public static string Tidstekst(Hendelse h, DateTimeOffset dag)
    {
        DateTimeOffset start = Tid.DagStart(dag), slutt = Tid.LeggTilDager(start, 1);
        bool begynner = h.Start >= start, ferdig = h.Slutt <= slutt;
        if (h.HeleDagen || (!begynner && !ferdig)) return "hele dagen";
        if (!begynner) return "til " + Norsk.Klokke(h.Slutt);
        return ferdig || h.Slutt - h.Start < TimeSpan.FromDays(1) ? $"{Norsk.Klokke(h.Start)}–{Norsk.Klokke(h.Slutt)}" : "fra " + Norsk.Klokke(h.Start);
    }
}
