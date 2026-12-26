namespace Gjoremal;

/// <summary>Menyene som brukes flere steder: «Ikke nå», «Flere valg», «Gi til», høyreklikk, prioritet og husarbeid.</summary>
internal static class Menyer
{
    /// <summary>En meny som bygges når den åpnes, så den alltid stemmer.</summary>
    public static MenuFlyout Sen(Action<IList<MenuFlyoutItemBase>> bygg, FlyoutPlacementMode plass = FlyoutPlacementMode.BottomEdgeAlignedLeft)
    {
        MenuFlyout m = Ui.Meny(plass);
        // Et tomt oppsett åpnes ikke av WinUI, så det ligger alltid noe der
        m.Items.Add(new MenuFlyoutItem { Text = " " });
        m.Opening += (_, _) => { m.Items.Clear(); bygg(m.Items); };
        return m;
    }

    public static void IkkeNaa(this IList<MenuFlyoutItemBase> m, Skall s, Oppgave t, FrameworkElement ved)
    {
        Motor k = s.Motor;
        if (k.LagtBortTil(t) != null)
        {
            m.Punkt("Hent tilbake", () => k.HentTilbake(t.Id), "tilbake");
            m.Strek();
        }
        foreach (IkkeNaaValg v in k.IkkeNaaValgene(t))
        {
            m.Punkt(v.FraClaude ? "✦ " + v.Navn : v.Navn, () => s.Bort(t.Id, () => k.LeggBort(t.Id, v)));
            if (v.FraClaude) m.Strek();
        }
        m.Punkt("Noen uker", () => s.Bort(t.Id, () => k.LeggBortLenge(t.Id, false)));
        m.Punkt("På ubestemt tid", () => s.Bort(t.Id, () => k.LeggBortLenge(t.Id, true)));
        m.Strek();
        m.Punkt("Velg dato", () => VelgDato(s, t, ved), "kalender");
    }

    private static void VelgDato(Skall s, Oppgave t, FrameworkElement ved)
    {
        DateOnly iDag = s.Motor.Tid.Dag(s.Motor.IDag);
        var kalender = new CalendarView
        {
            MinDate = new DateTimeOffset(iDag.AddDays(1).ToDateTime(TimeOnly.MinValue)), MaxDate = new DateTimeOffset(iDag.AddYears(5).ToDateTime(TimeOnly.MinValue)),
            SelectionMode = CalendarViewSelectionMode.Single, FirstDayOfWeek = Windows.Globalization.DayOfWeek.Monday, Language = "nb-NO", IsTodayHighlighted = false,
        };
        kalender.Navn("Velg dagen oppgaven kommer tilbake");
        var f = new Flyout { Content = kalender, Placement = FlyoutPlacementMode.Bottom };
        kalender.SelectedDatesChanged += (_, e) =>
        {
            if (e.AddedDates.Count == 0) return;
            string dag = Tid.Skriv(DateOnly.FromDateTime(e.AddedDates[0].DateTime));
            f.Hide();
            s.Bort(t.Id, () => s.Motor.LeggBortTil(t.Id, dag));
        };
        f.ShowAt(ved.XamlRoot != null ? ved : s);
    }

    public static void Prioriteter(this IList<MenuFlyoutItemBase> m, Skall s, Oppgave t)
    {
        Prioritet p = s.Motor.PrioritetTil(t);
        if (p == Prioritet.Hevet) m.Punkt("Hevet – trykk for normal", () => s.Motor.SettPrioritet(t.Id, Prioritet.Normal), "hake");
        else m.Punkt("Hev", () => s.Motor.SettPrioritet(t.Id, Prioritet.Hevet), "pilopp", "Ctrl+Alt+Opp");
        if (p == Prioritet.Dempet) m.Punkt("Dempet – trykk for normal", () => s.Motor.SettPrioritet(t.Id, Prioritet.Normal), "hake");
        else m.Punkt("Demp", () => s.Motor.SettPrioritet(t.Id, Prioritet.Dempet), "pilned", "Ctrl+Alt+Ned");
    }

    public static void GiTil(this IList<MenuFlyoutItemBase> m, Skall s, Oppgave t)
    {
        foreach (string p in s.Motor.Personer) m.Punkt(p, () => s.Motor.GiTil(t.Id, p), "person");
        m.Strek();
        m.Tittel("Claude skriver et utkast. Du sender det selv.");
    }

    /// <summary>«Flere valg» (knappen med tre prikker).</summary>
    public static void Flere(this IList<MenuFlyoutItemBase> m, Skall s, Oppgave t)
    {
        Motor k = s.Motor;
        if (k.KanDelesOpp(t)) m.Punkt("Del opp i steg", () => s.Bort(t.Id, () => k.DelOpp(t.Id)), "deler");
        foreach (Forslag f in t.Forslag.Where(f => Lenker.Kontaktkort(f) != null)) m.Punkt("Lagre " + f.Navn + " i Kontakter", () => Kontakt(s, f), "kontakt");
        m.Punkt("Kopier teksten", () => Kopier(t), "kopier");
        Prosjekter(m, s, t);
        m.Strek();
        MenuFlyoutSubItem u = m.Under("Stryk fordi", "lukk");
        foreach (Strykvalg v in Strykvalg.Alle) u.Items.Punkt(v.Navn, () => s.Bort(t.Id, () => k.Stryk(t.Id, v)));
        m.Punkt("Stryk", () => s.Bort(t.Id, () => k.Stryk(t.Id)), "slett", "Delete");
    }

    private static void Prosjekter(IList<MenuFlyoutItemBase> m, Skall s, Oppgave t)
    {
        if (Motor.ErHusarbeid(t) || s.Motor.Prosjekter.Count == 0) return;
        MenuFlyoutSubItem u = m.Under("Flytt til prosjekt", "mappe");
        foreach (var (nokkel, navn) in s.Motor.Prosjekter.OrderBy(p => p.Value, StringComparer.CurrentCultureIgnoreCase))
            u.Items.Punkt(navn, () => s.Motor.SettProsjekt(t.Id, nokkel), (t.Prosjekt ?? "inn") == nokkel ? "hake" : null);
    }

    public static void Kopier(Oppgave t)
    {
        var p = new Windows.ApplicationModel.DataTransfer.DataPackage();
        p.SetText(string.IsNullOrWhiteSpace(t.Notat) ? t.Tittel : t.Tittel + "\r\n\r\n" + t.Notat);
        Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(p);
    }

    private static void Kontakt(Skall s, Forslag f)
    {
        if (Program.Prove || Lenker.Kontaktkort(f) is not string kort) return;
        Skall.Kjor("Lagre i Kontakter", async () =>
        {
            string fil = Path.Combine(Path.GetTempPath(), "gjoremal-kontakt.vcf");
            await File.WriteAllTextAsync(fil, kort);
            if (!await Windows.System.Launcher.LaunchFileAsync(await Windows.Storage.StorageFile.GetFileFromPathAsync(fil))) throw new NorskFeil("Windows fant ingen app for kontaktkort.");
        });
    }

    /// <summary>Høyreklikk på en rad.</summary>
    public static void Kontekst(this IList<MenuFlyoutItemBase> m, Skall s, Oppgave t, FrameworkElement ved)
    {
        if (!t.Apen)
        {
            m.Punkt("Åpne", () => s.AapneOppgave(t.Id), "ut");
            m.Punkt("Sett tilbake", () => s.Motor.SettTilbake(t.Id), "angre");
            m.Punkt("Kopier teksten", () => Kopier(t), "kopier");
            return;
        }
        m.Punkt("Gjort", () => s.Kryss(t.Id), "hake", "Ctrl+Enter");
        m.Punkt("Åpne", () => s.AapneOppgave(t.Id), "ut", "Enter");
        IkkeNaa(m.Under("Ikke nå", "maane").Items, s, t, ved);
        m.Strek();
        Prioriteter(m, s, t);
        m.Strek();
        if (s.Motor.KanGisBort(t)) GiTil(m.Under("Gi til", "person").Items, s, t);
        Flere(m, s, t);
    }

    /// <summary>Knappene for oppvask, klesvask, søppel og fontene. Hvert trykk teller.</summary>
    public static void Husarbeid(this IList<MenuFlyoutItemBase> m, Skall s, string gruppe)
    {
        bool forste = true;
        foreach (Kjedemeny kjede in s.Motor.KjedeMeny(gruppe))
        {
            if (!forste && kjede.Overskrift.Length > 0) m.Strek();
            forste = false;
            if (kjede.Overskrift.Length > 0) m.Tittel(kjede.Overskrift);
            foreach (Stegrad r in kjede.Steg) m.Punkt(r.Tekst, () => s.Motor.LoggSteg(r.Id), r.Slag == null ? Ui.Fra(r.Symbol) : r.Gjort ? "hake" : "lukk");
        }
        m.Strek();
        m.Punkt("Fjern et feiltrykk", () => s.Aapne(new InnstillingerSide(s, "historikk")), "angre");
    }
}
