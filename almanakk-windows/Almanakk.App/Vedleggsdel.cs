namespace Almanakk.Skjerm;

/// <summary>Vedleggene, «Møtenotater» og «Legg ved». Den samme i hendelsen og i skjemaet.</summary>
internal static class Vedleggsdel
{
    private static string Glyf(Vedleggstype t) => t switch
    {
        Vedleggstype.Bilde => "\uEB9F", Vedleggstype.Video => "\uE714", Vedleggstype.Lyd => "\uE8D6", Vedleggstype.Pdf => "\uEA90", Vedleggstype.Regneark => "\uE9F9", _ => "\uE8A5",
    };

    /// <param name="utkast">Hendelsen møtenotatene skal gjelde.</param>
    /// <param name="endre">
    /// Endrer lista slik den er når endringen er klar, eller null når vedleggene bare kan leses. En opplasting tar tid, og Tor kan ha
    /// lagt til eller fjernet andre vedlegg imens.
    /// </param>
    /// <param name="laster">Får sant når en opplasting begynner og usant når den er ferdig.</param>
    public static UIElement Lag(Skall skall, IReadOnlyList<Vedlegg> alle, Func<Utkast> utkast, Guid konto, Action<Func<IReadOnlyList<Vedlegg>, IEnumerable<Vedlegg>>>? endre, Action<bool>? laster = null)
    {
        var h = skall.Motor.Vedlegg;
        var liste = Ui.Stabel(4);
        liste.VerticalAlignment = VerticalAlignment.Center;
        foreach (var v in alle)
        {
            var lenke = Ui.Knapp(Glyf(v.Type), v.Tittel, () => Ui.Aapne(v.Url), Knappestil.Lenke, "Åpne " + v.Tittel);
            var kopier = new MenuFlyoutItem { Text = "Kopier lenke" };
            kopier.Click += (_, _) => Ui.Kopier(v.Url, "Lenken er kopiert");
            var m = new MenuFlyout(); m.Items.Add(kopier);
            lenke.ContextFlyout = m;
            liste.Children.Add(Ui.Rad(6, lenke, Ui.Knapp("\uE8C8", "", () => Ui.Kopier(v.Url, "Lenken er kopiert"), Knappestil.Lenke, "Kopier lenken til " + v.Tittel),
                endre == null ? null : Ui.Knapp("\uE711", "", () => endre(l => l.Where(x => x != v)), Knappestil.Lenke, "Fjern fra hendelsen. Fila blir liggende i Disk", "Fjern " + v.Tittel)));
        }
        if (alle.Count == 0) liste.Children.Add(Ui.T("Ingen vedlegg", 13, Ui.Dempet));
        string? mangler = endre == null ? null : h.Mangler(konto);
        if (mangler != null) liste.Children.Add(Ui.T(mangler, 12, Ui.Oransje));
        if (h.Jobber) liste.Children.Add(Ui.Rad(8, new ProgressRing { Width = 16, Height = 16, MinWidth = 16, MinHeight = 16 }, Ui.T("Laster opp til Google Disk", 13, Ui.Dempet)));
        if (endre == null) return liste;

        void LeggTil(Vedlegg? v) { if (v != null) endre(l => l.Any(x => x.Url == v.Url) ? l : [.. l, v]); }
        async Task Last(Func<Task<Vedlegg?>> jobb)
        {
            if (h.Jobber) { skall.Si("Vent til den forrige fila er lastet opp."); return; }
            laster?.Invoke(true);
            Vedlegg? v = null;
            try { v = await jobb(); } finally { laster?.Invoke(false); }
            LeggTil(v);
        }
        void Notater()
        {
            var u = utkast();
            void Lag(bool del) => _ = Ui.Kjor("Møtenotater", () => Last(() => h.MotenotaterAsync(u, konto, del)));
            if (!u.Gjester.Any()) { Lag(false); return; }
            skall.Velg("Møtenotatene blir et dokument i Google Disk. Skal deltakerne få tilgang?", [("Lag møtenotater bare for meg", () => Lag(false)), ("Lag møtenotater og gi deltakerne tilgang", () => Lag(true))]);
        }
        async Task Fil()
        {
            if (Program.Prove) { skall.Si("Prøvemodus laster ikke opp filer."); return; }
            var p = new Windows.Storage.Pickers.FileOpenPicker();
            p.FileTypeFilter.Add("*");
            WinRT.Interop.InitializeWithWindow.Initialize(p, Appvert.Vindushandtak);
            if (await p.PickSingleFileAsync() is { } f) await Last(() => h.FilAsync(f.Path, konto));
        }

        var legg = Ui.Knapp(null, "Legg ved", () => { });
        var adresse = new TextBox { PlaceholderText = "Lenke fra Google Disk", Width = 320 }.Navn("Lenke fra Google Disk");
        var navn = new TextBox { PlaceholderText = "Navn (valgfritt)" }.Navn("Navn på vedlegget, valgfritt");
        var feil = Ui.T("", 12, Ui.Oransje);
        var flyt = new Flyout { Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.BottomEdgeAlignedRight };
        flyt.Content = Ui.Stabel(8, Ui.T("Lim inn lenken til dokumentet (Del og Kopier lenke i Disk)."), adresse, navn, feil, Ui.Flyt(
            Ui.Knapp(null, "Legg ved lenken", () =>
            {
                if (GoogleDisk.FraLenke(adresse.Text, navn.Text) is not { } v) { feil.Text = "Det er ikke en lenke fra Google Disk."; return; }
                flyt.Hide();
                LeggTil(v);
            }, Knappestil.Blaa),
            Ui.Knapp("\uE8E5", "Velg fil fra PC-en", async () => { flyt.Hide(); await Fil(); })));
        ((FrameworkElement)flyt.Content).MaxWidth = 340;
        legg.Flyout = flyt;
        return Ui.Delt(liste, Ui.Rad(8, Ui.Knapp(null, "Møtenotater", Notater, hjelp: "Lager et dokument for notater og legger det ved"), legg));
    }
}
