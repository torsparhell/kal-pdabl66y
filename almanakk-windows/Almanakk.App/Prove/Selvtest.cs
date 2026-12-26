using System.Net;
using System.Net.Http;
using System.Text;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;

namespace Almanakk.Skjerm.Prove;

/// <summary>
/// «--prove --i-kurven --selvtest fil»: prøver det testene for motoren ikke når, i de ekte skjermene. Svarene skrives til fila, og
/// appen avslutter med 1 når noe er feil. Vinduet er utenfor skjermen og kan ikke bli det aktive.
/// </summary>
internal static class Selvtest
{
    private static readonly List<string> Svar = [];
    private static void Sjekk(string hva, bool ok) => Svar.Add((ok ? "OK    " : "FEIL  ") + hva);

    // ---- Hjelp ----

    private static IEnumerable<DependencyObject> Alle(DependencyObject o)
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(o); i++)
        {
            var b = VisualTreeHelper.GetChild(o, i);
            if (b is UIElement { Visibility: Visibility.Collapsed }) continue;
            yield return b;
            foreach (var u in Alle(b)) yield return u;
        }
    }
    private static string Tekst(TextBlock t) => t.Text is { Length: > 0 } s ? s : string.Concat(t.Inlines.OfType<Microsoft.UI.Xaml.Documents.Run>().Select(r => r.Text));
    private static bool Ser(DependencyObject rot, string tekst) => Alle(rot).OfType<TextBlock>().Any(t => Tekst(t).Contains(tekst, StringComparison.OrdinalIgnoreCase));
    private static async Task<bool> Etter(Func<bool> sant, int ms = 3000)
    {
        for (int i = 0; i < ms / 50; i++) { if (sant()) return true; await Task.Delay(50); }
        return sant();
    }

    internal static bool Trykk(DependencyObject rot, string tekst)
    {
        var knapp = Alle(rot).OfType<Button>().LastOrDefault(b => AutomationProperties.GetName(b) == tekst || Alle(b).OfType<TextBlock>().Any(t => Tekst(t) == tekst));
        if (knapp is not { IsEnabled: true }) return false;
        ((IInvokeProvider)new ButtonAutomationPeer(knapp).GetPattern(PatternInterface.Invoke)).Invoke();
        return true;
    }

    /// <summary>Google svarer med feil på alt som skrives.</summary>
    internal static void StansGoogle(int kode = 503) =>
        FalskNett.Fang = m => Task.FromResult(m.Method == HttpMethod.Get || !m.RequestUri!.AbsolutePath.Contains("/calendars/") ? null : new HttpResponseMessage((HttpStatusCode)kode) { Content = new StringContent("{}", Encoding.UTF8, "application/json") });

    internal static async Task SkrivIPanelet(DependencyObject rot, string tekst)
    {
        var p = Alle(rot).OfType<HurtigPanel>().Last();
        Alle(p).OfType<TextBox>().First().Text = tekst;
        await Task.Delay(200);
        await p.LagreAsync();
        await Task.Delay(200);
    }

    // ---- Testen ----

    public static async Task KjorAsync(Skall s, string fil)
    {
        try
        {
            await Bilder.GjorKlarAsync(1100, 800);
            await s.Motor.OppdaterAsync();
            await Task.Delay(1000);
            foreach (var (navn, del) in new (string, Func<Skall, Task>)[]
            {
                ("2", Tid2), ("3", Kommandoer), ("4", UtenAaSende), ("9", AngreNy), ("11", Opptatt), ("12", CtrlS), ("14", VedleggUnderOpplasting), ("17", Banneret), ("1", Utlogging),
            })
            {
                FalskNett.Fang = null;
                try { await del(s); } catch (Exception e) { Sjekk($"{navn}: {e.GetType().Name}: {e.Message}", false); }
                Sjekk(navn + ": ingen uventede feil", !Ser((DependencyObject)Appvert.Vindu!.Content, "Exception"));
                s.LukkValg(); s.LukkHurtig(); s.TilKalenderen();
                await Task.Delay(200);
            }
        }
        catch (Exception e) { Sjekk(e.ToString(), false); }
        bool gikk = Svar.All(l => l.StartsWith("OK"));
        await File.WriteAllLinesAsync(fil, [.. Svar, gikk ? $"Alt i orden ({Svar.Count})" : $"{Svar.Count(l => !l.StartsWith("OK"))} av {Svar.Count} feilet"]);
        Environment.ExitCode = gikk ? 0 : 1;
        Appvert.Avslutt();
    }

    private static List<Hendelse> Finn(Skall s, string tittel) => s.Motor.Lager.AlleHendelser.Where(h => h.Tittel == tittel).ToList();

    private static async Task Tid2(Skall s)
    {
        await s.LatSomSagt("Prøvemiddag klokka åtte i kveld");
        await Task.Delay(300);
        Sjekk("2: «klokka åtte i kveld» legges inn kl. 20", Finn(s, "Prøvemiddag") is [{ } h] && h.Start == Provedata.D(14, 20));
        Sjekk("2: bobla sier hva som ble hørt, med Angre", Ser(s, "Hørte «Prøvemiddag klokka åtte i kveld»") && Ser(s, "Lagt inn") && Ser(s, "Angre"));
        await s.LatSomSagt("Festmiddag på lørdag klokka sju");
        await Task.Delay(300);
        Sjekk("2: «klokka sju» uten tidsord legges ikke inn", Finn(s, "Festmiddag").Count == 0);
        Sjekk("2: hurtigfeltet er fylt ut, og sier hva som er usikkert", Alle(s).OfType<HurtigPanel>().Any(p => p.HarTekst) && Ser(s, "morgenen eller om kvelden"));
    }

    private static async Task Kommandoer(Skall s)
    {
        int foer = s.Motor.Lager.AlleHendelser.Count();
        await s.LatSomSagt("Flytt regnskapsmøtet til fredag");
        await Task.Delay(300);
        var mikrofon = s.Aktiv.Mikrofon;
        s.Motor.Lager.Skjul(Bilder.Finn(s, "prove"), false);
        s.Motor.Lager.Meldinger.Boble?.Angre();
        await Task.Delay(300);
        Sjekk("Mikrofonknappen er den samme når siden tegnes på nytt", mikrofon != null && ReferenceEquals(mikrofon, s.Aktiv.Mikrofon) && Alle(s.Aktiv.Flate).Contains(mikrofon));
        await s.LatSomSagt("Flytt regnskapsmøtet til fredag");
        await Task.Delay(300);
        Sjekk("3: «flytt» åpner hendelsen og endrer ingenting", s.Aktiv is HendelseSide { Valgt.Tittel: "Regnskapsmøte" } && Ser(s, "Ingenting er endret"));
        s.TilKalenderen();
        await s.LatSomSagt("Slett frisøren i morgen");
        await Task.Delay(200);
        Sjekk("3: ukjent hendelse gir et tydelig svar", Ser(s, "ingenting er endret") && s.Aktiv == s.Hoved);
        await s.LatSomSagt("Hva har jeg i morgen");
        await Task.Delay(300);
        Sjekk("3: «hva har jeg i morgen» viser dagen", s.Motor.Navigasjon.Visning == Visning.Dag && Tid.SammeDag(s.Motor.Navigasjon.Dato, Provedata.D(15)));
        await s.LatSomSagt("Inviter Kari til lunsj i morgen klokka tolv");
        await Task.Delay(200);
        Sjekk("3: ingen nye hendelser av kommandoene", s.Motor.Lager.AlleHendelser.Count() == foer);
        s.Motor.Navigasjon.Visning = Visning.Maaned;
        s.Motor.Navigasjon.IDag();
    }

    private static async Task UtenAaSende(Skall s)
    {
        // Den første endringen med e-post blir liggende i køen, og så flyttes møtet på nytt uten å sende
        StansGoogle();
        var h = Bilder.Finn(s, "styremote");
        s.Flytt(h, Provedata.D(15, 10));
        Sjekk("4: spør før noe flyttes", Ser(s, "Ingenting er endret ennå") && Trykk(s, "Flytt og send oppdatering til deltakerne"));
        await Etter(() => !s.Motor.Lager.Arbeider);
        s.Flytt(Bilder.Finn(s, "styremote"), Provedata.D(18, 10));
        Trykk(s, "Flytt uten å sende");
        await Etter(() => !s.Motor.Lager.Arbeider);
        FalskNett.Fang = null;
        FalskNett.Skrevet.Clear();
        await s.Motor.Lager.ProvIgjenAsync();
        await Etter(() => s.Motor.Lager.VenterPaaSending == 0);
        var kall = FalskNett.Skrevet.Where(k => k.Contains("/styremote")).ToList();
        bool Dag(string k, int d) => k.Contains("2027-01-" + d);
        Sjekk("4: to egne kall i rekkefølge", kall.Count == 2 && Dag(kall[0], 15) && Dag(kall[1], 18));
        Sjekk("4: bare den første sendes til deltakerne", kall.Count == 2 && kall[0].Contains("sendUpdates=all") && kall[1].Contains("sendUpdates=none"));
        Sjekk("4: møtet står der det sist ble flyttet", Bilder.Finn(s, "styremote").Start == Provedata.D(18, 10));
    }

    private static async Task AngreNy(Skall s)
    {
        // To like hendelser: Angre tar den som nettopp ble laget, også når Google alt har gitt den en annen id
        await s.LatSomSagt("Tvilling i morgen klokka fjorten");
        await Etter(() => s.Motor.Lager.VenterPaaSending == 0);
        string foerste = Finn(s, "Tvilling").Single().Id;
        await s.LatSomSagt("Tvilling i morgen klokka fjorten");
        await Etter(() => s.Motor.Lager.VenterPaaSending == 0);
        Sjekk("9: to like hendelser er lagt inn", Finn(s, "Tvilling").Count == 2);
        Sjekk("9: Angre finnes", Trykk(s, "Angre"));
        await Etter(() => Finn(s, "Tvilling").Count == 1);
        Sjekk("9: den nye er borte, den gamle står", Finn(s, "Tvilling") is [{ } igjen] && igjen.Id == foerste);
        await s.LatSomSagt("Tredje i morgen klokka fjorten");
        await s.LatSomSagt("angre");
        await Task.Delay(300);
        Sjekk("9: «angre» sagt med stemmen", Finn(s, "Tredje").Count == 0);
    }

    private static async Task Opptatt(Skall s)
    {
        bool rolig = await Etter(() => !s.ErOpptatt, 12000);
        Sjekk("11: ikke opptatt når ingenting skjer", rolig);
        s._later = true; Sjekk("11: opptatt mens mikrofonen er i bruk", s.ErOpptatt); s._later = false;
        s.AapneHurtig("Noe"); Sjekk("11: opptatt med hurtigfeltet oppe", s.ErOpptatt); s.LukkHurtig();
        s.Slett(Bilder.Finn(s, "regnskap")); Sjekk("11: opptatt mens et valg venter", s.ErOpptatt); s.LukkValg();
        var kurv = new KurvVindu(s);
        s.VisOver(kurv.Bygg());
        await Task.Delay(300);
        Sjekk("11: panelet i kurven er ledig når feltet er tomt", !kurv.ErOpptatt);
        var felt = Alle(s).OfType<HurtigPanel>().Last();
        Alle(felt).OfType<TextBox>().First().Text = "Halvferdig";
        await Task.Delay(100);
        Sjekk("11: panelet i kurven er opptatt når det står noe i feltet", kurv.ErOpptatt);
        s.Motor.Navigasjon.GaaTil(Provedata.D(25));
        await SkrivIPanelet(s, "Kurvtest kl 21");
        Sjekk("Kurven: uten dag blir det i dag, ikke dagen kalenderen viser", Finn(s, "Kurvtest") is [{ } h] && h.Start == Provedata.D(14, 21));
        Sjekk("Kurven: sier hva som er lagt inn, med Angre", Ser(felt, "«Kurvtest» er lagt inn") && Trykk(felt, "Angre"));
        await Etter(() => Finn(s, "Kurvtest").Count == 0);
        Sjekk("Kurven: Angre tar den bort", Finn(s, "Kurvtest").Count == 0 && Ser(felt, "er tatt bort"));
        ((Grid)s.Content).Children.RemoveAt(((Grid)s.Content).Children.Count - 1);
        s.Motor.Navigasjon.IDag();
    }

    private static async Task CtrlS(Skall s)
    {
        s.NyttSkjema(new() { Tittel = "Ctrl-test", Start = Provedata.D(15, 12), Slutt = Provedata.D(15, 13) });
        await Task.Delay(700);
        var felt = Alle(s.Aktiv.Flate).OfType<Datofelt>().Select(d => Datofelt.Skrivefelt(d.Klokke)!).ToList();
        felt[0].Text = "25:99";
        s.Lagre();
        await Task.Delay(200);
        Sjekk("12: ugyldig klokkeslett stopper lagringen", s.Aktiv is SkjemaSide && Finn(s, "Ctrl-test").Count == 0 && Ser(s, "er ikke et klokkeslett"));
        felt[0].Text = "14"; felt[1].Text = "12";
        s.Lagre();
        await Task.Delay(200);
        Sjekk("12: slutt før start stopper lagringen", s.Aktiv is SkjemaSide && Finn(s, "Ctrl-test").Count == 0);
        felt[0].Text = "930"; felt[1].Text = "11.15";
        s.Lagre();
        await Task.Delay(300);
        Sjekk("12: det som nettopp ble skrevet, er med", Finn(s, "Ctrl-test") is [{ } h] && h.Start == Provedata.D(15, 9, 30) && h.Slutt == Provedata.D(15, 11, 15));
    }

    private static async Task VedleggUnderOpplasting(Skall s)
    {
        var klar = new TaskCompletionSource();
        FalskNett.Fang = async m =>
        {
            if (!m.RequestUri!.AbsolutePath.Contains("/drive/")) return null;
            if (m.Method == HttpMethod.Get) return new(HttpStatusCode.OK) { Content = new StringContent("""{"files":[{"id":"mappe","name":"Mappe"}],"id":"mappe"}""", Encoding.UTF8, "application/json") };
            await klar.Task;
            var svar = new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"id":"doc1","name":"Møtenotater","mimeType":"application/vnd.google-apps.document","webViewLink":"https://docs.google.com/document/d/doc1/edit"}""", Encoding.UTF8, "application/json") };
            svar.Headers.Location = new("https://www.googleapis.com/upload/drive/v3/files?upload=1");
            return svar;
        };
        s.NyttSkjema(new() { Tittel = "Vedleggstest", Start = Provedata.D(15, 12), Slutt = Provedata.D(15, 13) });
        await Task.Delay(700);
        Sjekk("14: møtenotater kan lages", Trykk(s.Aktiv.Flate, "Møtenotater"));
        await Task.Delay(300);
        Sjekk("14: opptatt under opplasting", s.ErOpptatt && s.Motor.Vedlegg.Jobber);
        s.Lagre();
        await Task.Delay(200);
        Sjekk("14: lagring venter på vedlegget og sier fra", s.Aktiv is SkjemaSide && Finn(s, "Vedleggstest").Count == 0 && Ser(s, "Vent til vedlegget"));
        klar.SetResult();
        await Etter(() => !s.Motor.Vedlegg.Jobber);
        await Task.Delay(300);
        s.Lagre();
        await Task.Delay(300);
        Sjekk("14: vedlegget er med når den lagres", Finn(s, "Vedleggstest") is [{ } h] && h.Vedlegg?.Any(v => v.Tittel.Contains("otater") || v.Url.Contains("doc1")) == true);
    }

    private static async Task Banneret(Skall s)
    {
        var rot = (DependencyObject)Appvert.Vindu!.Content;
        s.Motor.Lager.MeldFeil("Prøvefeil i banneret.");
        await Task.Delay(300);
        Sjekk("17: feilen vises", Ser(rot, "Prøvefeil i banneret"));
        var kryss = Alle(rot).OfType<Button>().FirstOrDefault(b => AutomationProperties.GetName(b) is { } n && (n.StartsWith("Skjul") || n.StartsWith("Lukk")) && Alle(rot).OfType<Feilbanner>().Any(f => Alle(f).Contains(b)));
        Sjekk("17: krysset finnes", kryss != null);
        if (kryss != null) ((IInvokeProvider)new ButtonAutomationPeer(kryss).GetPattern(PatternInterface.Invoke)).Invoke();
        await Task.Delay(200);
        Sjekk("17: krysset lukker", !Ser(rot, "Prøvefeil i banneret"));
        s.Motor.Lager.Skjul(Bilder.Finn(s, "prove"), false);
        await Task.Delay(300);
        Sjekk("17: en boble henter ikke fram den lukkede feilen", !Ser(rot, "Prøvefeil i banneret"));
        s.Motor.Lager.Meldinger.Boble?.Angre();
        s.Motor.Lager.MeldFeil("Prøvefeil i banneret.");
        await Task.Delay(300);
        Sjekk("17: samme feil på nytt vises igjen", Ser(rot, "Prøvefeil i banneret"));
        s.Motor.Lager.Meldinger.Lukk();

        // Avvist endring: banneret kan lukkes, men linja i kalenderen blir stående
        StansGoogle(400);
        s.Motor.Lager.FlyttTilDagenEtter(Bilder.Finn(s, "prove"));
        await Etter(() => s.Motor.Lager.Avviste.Count > 0, 12000);
        s.Motor.Lager.Meldinger.Lukk();
        await Task.Delay(400);
        Sjekk("10: avvist endring står i kalenderen med Prøv igjen og Forkast", Ser(s, "Google avviste 1 endring") && Ser(s, "Forkast"));
        FalskNett.Fang = null;
        Sjekk("10: Prøv igjen", Trykk(s, "Prøv igjen"));
        await Etter(() => s.Motor.Lager.Avviste.Count == 0 && s.Motor.Lager.VenterPaaSending == 0);
        await Task.Delay(300);
        Sjekk("10: sendt, og linja er borte", s.Motor.Lager.Avviste.Count == 0 && !Ser(s, "Google avviste"));
    }

    private static async Task Utlogging(Skall s)
    {
        StansGoogle();
        await s.LatSomSagt("Usendt i morgen klokka femten");
        await Etter(() => !s.Motor.Lager.Arbeider);
        int antall = s.Motor.Lager.AlleHendelser.Count();
        await Appvert.Supabase.LoggUtAsync();   // serveren nektet å fornye innloggingen
        await Task.Delay(500);
        Sjekk("1: ufrivillig utlogging beholder kalenderen og køen", s.Motor.Lager.AlleHendelser.Count() == antall && s.Motor.Lager.VenterPaaSending == 1);
        Sjekk("1: kalenderen sier at du ikke er logget inn", Ser(s, "Du er ikke logget inn"));
        FalskNett.Fang = null;
        await Appvert.Supabase.LoggInnAsync("tor@eksempel.no", "prove");
        await Etter(() => s.Motor.Lager.VenterPaaSending == 0, 6000);
        Sjekk("1: sendt etter ny innlogging med samme konto", s.Motor.Lager.VenterPaaSending == 0 && Finn(s, "Usendt").Count == 1);
        StansGoogle();
        await s.LatSomSagt("Tapt i morgen klokka seksten");
        await Etter(() => !s.Motor.Lager.Arbeider);
        s.VisInnstillinger("Synk");
        await Task.Delay(500);
        Trykk(s, "Logg ut");
        await Task.Delay(300);
        Sjekk("1: «Logg ut» viser hva som ikke er sendt", Ser(s, "1 endring er ikke sendt") && Ser(s, "Ny: «Tapt»") && s.Motor.ErInnlogget);
        Trykk(s, "Logg ut og kast endringene");
        await Etter(() => !s.Motor.ErInnlogget);
        await Task.Delay(500);
        Sjekk("1: da er PC-en tømt", !s.Motor.Lager.AlleHendelser.Any() && s.Motor.Lager.VenterPaaSending == 0);
    }
}
