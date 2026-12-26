using System.Runtime.InteropServices.WindowsRuntime;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;

namespace Gjoremal;

/// <summary>Én oppgave, i hele vinduet. Tittel og notat lagres av seg selv når feltet forlates eller siden lukkes.</summary>
internal sealed class OppgaveSide : Side
{
    private readonly string _id;
    private readonly StackPanel _flate = Ui.Kolonne(0);
    private readonly ScrollViewer _rull;
    private readonly Dictionary<string, (string Sig, UIElement E)> _kjent = new();
    private readonly SiFelt _si;
    private readonly Button _gjort, _ikke, _gi, _flere, _tilbake;
    private TextBox? _tittelfelt, _notatfelt;
    private string _grunnTittel = "", _grunnNotat = "";
    private bool _visSi, _visHjelp, _visKilder, _visPoeng, _visHele, _utkastHentet;
    private Utkast? _utkast;
    private Ukevisning? _uke;
    private string _ukeSig = "";

    public OppgaveSide(Skall s, string id) : base(s)
    {
        _id = id;
        _si = new SiFelt(s, id);
        _visSi = M.Valg.SiKladd(id).Length > 0;
        _rull = Rull(_flate, double.PositiveInfinity);
        _gjort = Ui.Knapp("Gjort", () => s.KryssOgTilbake(id), "hake", Stil.Hoved, "Gjort (Ctrl+Enter)");
        _ikke = Ui.Knapp("Ikke nå", null, null, Stil.Topp, pil: true);
        _ikke.Flyout = Menyer.Sen(m => { if (T is Oppgave t) m.IkkeNaa(s, t, _ikke!); });
        _gi = Ui.Knapp("Gi til", null, null, Stil.Topp, pil: true);
        _gi.Flyout = Menyer.Sen(m => { if (T is Oppgave t) m.GiTil(s, t); });
        _flere = Ui.Knapp("", null, "mer", Stil.Topp, "Flere valg");
        _flere.Flyout = Menyer.Sen(m => { if (T is Oppgave t) m.Flere(s, t); });
        _tilbake = Ui.Knapp("Sett tilbake", () => M.SettTilbake(id), "angre", Stil.Topp);
        if (T is Oppgave o && Motor.UtkastGjelder(o)) Skall.Kjor("Utkastet", async () => { _utkast = await M.HentUtkastAsync(id); _utkastHentet = true; Oppdater(); });
        else _utkastHentet = true;
    }

    private Oppgave? T => M.Finn(_id);
    public override string Navn => "Oppgaven";
    public override FrameworkElement Innhold => _rull;
    public override IReadOnlyList<UIElement> Knapper => new UIElement[] { _gjort, _ikke, _gi, _flere, _tilbake };
    public override string? OppgaveId => _id;

    public override bool Tast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt)
    {
        if (k == VirtualKey.Escape && (_tittelfelt != null || _notatfelt != null)) { Ferdigskrevet(); return true; }
        return false;
    }

    public override void Lagre() => LagreTekst(M.Angre == null);
    public override void Lukket() => (_tittelfelt, _notatfelt) = (null, null);

    // ---- Tittel og notat ----

    private void LagreTekst(bool angre)
    {
        if (T is not Oppgave t) return;
        // Bare det Tor selv har endret, lagres. En endring fra Claude eller en annen enhet skrives ikke over
        string a = _tittelfelt == null || _tittelfelt.Text == _grunnTittel || _tittelfelt.Text.Trim().Length == 0 ? t.Tittel : _tittelfelt.Text.Trim();
        string nytt = _notatfelt?.Text.Replace("\r\n", "\n").Replace('\r', '\n') ?? "";
        string b = _notatfelt == null || nytt == _grunnNotat ? t.Notat ?? "" : nytt.Trim();
        if (a.Trim() == t.Tittel.Trim() && b.Trim() == (t.Notat ?? "").Trim()) return;
        M.EndreTekst(_id, a, b, angre);
        (_grunnTittel, _grunnNotat) = (a, b);
    }

    private void Ferdigskrevet()
    {
        LagreTekst(true);
        (_tittelfelt, _notatfelt) = (null, null);
        S.Focus(FocusState.Programmatic);
        Oppdater();
    }

    private void Rediger(bool tittel)
    {
        if (T is not Oppgave t) return;
        if (tittel ? _tittelfelt != null : _notatfelt != null) return;
        if (_tittelfelt != null || _notatfelt != null) Ferdigskrevet();
        TextBox f = Ui.Skrivefelt(tittel ? "Oppgave" : "Notat", tittel ? t.Tittel : t.Notat ?? "", flere: true);
        if (tittel)
        {
            f.AcceptsReturn = false;
            (f.FontFamily, f.FontSize) = (Ui.Serif, 23);
            f.KeyDown += (_, e) => { if (e.Key == VirtualKey.Enter) { e.Handled = true; Ferdigskrevet(); } };
            (_tittelfelt, _grunnTittel) = (f, t.Tittel);
        }
        else
        {
            f.MinHeight = 90;
            (_notatfelt, _grunnNotat) = (f, (t.Notat ?? "").Replace("\r\n", "\n"));
        }
        // Byttes vindu, lagres det, men feltet står
        f.LostFocus += (_, _) =>
        {
            LagreTekst(true);
            if (FocusManager.GetFocusedElement(S.XamlRoot) is Control c && !ReferenceEquals(c, f) && (ReferenceEquals(_tittelfelt, f) || ReferenceEquals(_notatfelt, f)) && f.ContextFlyout?.IsOpen != true && f.SelectionFlyout?.IsOpen != true)
            {
                if (ReferenceEquals(_tittelfelt, f)) _tittelfelt = null; else _notatfelt = null;
                S.Bestill();
            }
        };
        Oppdater();
        f.Loaded += (_, _) => { f.Focus(FocusState.Programmatic); f.SelectionStart = f.Text.Length; };
    }

    // ---- Tegning ----

    public override void Oppdater()
    {
        if (T is not Oppgave t)
        {
            foreach (Button k in new[] { _gjort, _ikke, _gi, _flere, _tilbake }) k.Visibility = Visibility.Collapsed;
            _kjent.Clear();
            _flate.Children.Clear();
            _flate.Children.Add(Ui.Overskrift("Oppgaven finnes ikke lenger", 22));
            return;
        }
        static Visibility V(bool v) => v ? Visibility.Visible : Visibility.Collapsed;
        bool husarbeid = Motor.ErHusarbeid(t);
        Ui.Innhold(_gjort, "Gjort +" + M.Poeng(t), "hake");
        _gjort.Visibility = _ikke.Visibility = _flere.Visibility = V(t.Apen);
        _gi.Visibility = V(t.Apen && M.KanGisBort(t) && M.Personer.Count > 0);
        _tilbake.Visibility = V(!t.Apen && t.Gjentas == null);

        var b = new List<Bit>();
        void L(string nokkel, string sig, Func<UIElement> lag) => b.Add(new(nokkel, sig, lag));
        L("tittel", _tittelfelt == null ? t.Tittel : "felt", () => Tittel(t));
        L("kilde", string.Join("|", t.Kilder) + _visKilder + t.Frist + t.Gjort + t.Stroket + t.GittTil + M.LagtBortTekst(t), () => Kilder(t));
        L("notat", _notatfelt == null ? "n" + t.Notat : "felt", () => Notat(t));
        L("vedlegg", string.Join("|", t.Vedlegg) + string.Join("|", t.Lenker) + t.Apen, () => Vedleggene(t));

        SiBilde? sier = M.Si(_id);
        if (t.Apen && !husarbeid)
        {
            bool hjelp = t.Hjelp is { Status: "ny" or null, Steg.Count: > 0 };
            if (sier == null) L("hjelpknapper", _visSi + "" + _visHjelp + hjelp, () => Ui.Flyt(
                _visHjelp && hjelp ? null : Ui.Knapp("Hjelp meg med denne", () =>
                {
                    if (hjelp) { _visHjelp = true; Oppdater(); }
                    else Skall.Kjor("Hjelp meg med denne", async () => { _visSi = true; await M.SiSendAsync(_id, "Hjelp meg med denne"); Oppdater(); });
                }, "gnist", Stil.Hoved),
                _visSi ? null : Ui.Knapp("Si noe", () => { _visSi = true; Oppdater(); _si.Fokus(); }, null, Stil.Ramme, "Skriv eller si noe om oppgaven, og få forslag tilbake")).Med(0, 12));
            if (sier != null || _visSi || M.SiFeil(_id) != null)
            {
                _si.Oppdater();
                L("si", "", () => _si.Med(0, 12));
            }
        }
        if (t.Apen && t.Avtale != null && M.Valg.Ukevisning != "lista" && M.Uke(t) is { } u)
        {
            string sig = Ukevisning.Sig(u) + t.Avtale.Tekst;
            if (_uke == null || sig != _ukeSig) (_uke, _ukeSig) = (new Ukevisning(S, _id), sig);
            L("uke", sig, () => _uke.Med(0, 16));
        }
        IReadOnlyList<Forslag> forslag = t.Forslag.Where(f => (f.Status ?? "ny") == "ny" && f.Type != "del_opp" && f.Tittel.Length > 0).ToList();
        if (t.Apen && forslag.Count > 0) L("forslag", string.Join("|", forslag), () => Forslagene(t, forslag));
        if (Motor.UtkastGjelder(t) && (_utkast != null || !_utkastHentet)) L("utkast", _utkast?.Tekst + _visHele, () => Utkastet());
        if (t.Apen && t.Hjelp is { Steg.Count: > 0 } h && h.Status != "selv" && (_visHjelp || h.Status is "bestilt" or "klar")) L("hjelp", h.Tekst, () => Hjelpen(h));

        if (t.Apen)
        {
            Prioritet p = M.PrioritetTil(t);
            L("prio", p.ToString(), () => Innstilling("Prioritet", Ui.Velger(new[] { (Prioritet.Dempet, "Dempet"), (Prioritet.Normal, "Normal"), (Prioritet.Hevet, "Hevet") }, p, v => M.SettPrioritet(_id, v), "Prioritet"), forste: true));
            if (!husarbeid && M.Prosjekter.Count > 0)
            {
                string navn = M.Prosjekter.GetValueOrDefault(t.Prosjekt ?? "inn", "Innboks");
                L("prosjekt", navn, () => Innstilling("Prosjekt", Valgknapp("Prosjekt", navn, m =>
                {
                    foreach (var (k, n) in M.Prosjekter.OrderBy(x => x.Value, StringComparer.CurrentCultureIgnoreCase)) m.Punkt(n, () => M.SettProsjekt(_id, k), n == navn ? "hake" : null);
                })));
            }
            L("ring", t.Ring + "", () => Innstilling("Ring meg når jeg drar hjemmefra", Ui.Bryter(t.Ring, "Ring meg når jeg drar hjemmefra", v => M.SettRing(_id, v))));
            string gjenta = t.Gjentas is int d ? Gjentakelse.Navn(d) : "Aldri";
            L("gjentas", gjenta, () => Innstilling("Gjentas", Valgknapp("Gjentas", gjenta, m =>
            {
                m.Punkt("Aldri", () => M.SettGjentas(_id, null), t.Gjentas == null ? "hake" : null);
                foreach (var (dager, n) in Gjentakelse.Valg.Where(v => v.Dager > 0)) m.Punkt(n, () => M.SettGjentas(_id, dager), t.Gjentas == dager ? "hake" : null);
            })));
            L("kl", (t.Kl != null) + "", () => IkkeFor(t));
        }
        IReadOnlyList<Scoredel> deler = M.Scoredeler(t);
        L("poeng", M.Score(t) + string.Join("|", deler) + _visPoeng + t.Apen, () => Poengene(t, deler));
        for (int i = 0; i < t.Uker.Count; i++)
        {
            Ukeforslag uke = t.Uker[i];
            L("u" + i, uke.Tekst + M.IDag, () => Miniuke(uke));
        }
        Ui.Bytt(_flate, _kjent, b);
    }

    private UIElement Tittel(Oppgave t)
    {
        if (_tittelfelt != null) return _tittelfelt.Med(-6);
        TextBlock x = Ui.T(Tekst.UtenTody(t.Tittel).Tittel, 25);
        x.FontFamily = Ui.Serif;
        AutomationProperties.SetHeadingLevel(x, Microsoft.UI.Xaml.Automation.Peers.AutomationHeadingLevel.Level1);
        Grid g = Ui.Kolonner("*a", 6, x, Ui.Ikonknapp("blyant", "Endre tittelen", () => Rediger(true), Ui.Graa, 15));
        g.HorizontalAlignment = HorizontalAlignment.Left;
        x.Tapped += (_, _) => Rediger(true);
        return g;
    }

    private UIElement Kilder(Oppgave t)
    {
        Kilde? k = t.Kilder.Count > 0 ? t.Kilder[0] : null;
        // Datoen og sitatet står i kilden når linja åpnes
        string linje = Oppgaverad.Fra(t);
        if (t.Frist != null) linje += " · frist " + Tekst.DagOgMaaned(t.Frist);
        if (t.GittTil is { Length: > 0 } hvem) linje += " · gitt til " + hvem;
        if (M.LagtBortTekst(t) is string bort) linje += " · " + Tekst.LitenForst(bort);
        if (!t.Apen) linje = (t.Gjort ? "Gjort" : "Strøket") + " · " + linje;
        if (k == null) return Ui.T(linje, 13, Ui.Graa).Med(0, 6);
        var knapp = new Button { Content = Ui.Kolonner("*a", 6, Ui.T(linje, 13, Ui.Graa), Ui.Ikon(_visKilder ? "opp" : "ned", 9, Ui.Graa).Med(0, 2)), Padding = new Thickness(5, 2, 6, 3), Margin = new Thickness(-6, 2, 0, 0), MinHeight = 0, CornerRadius = new CornerRadius(5) };
        Ui.Farg(knapp, Stil.Ren);
        knapp.Navn(linje + (_visKilder ? ". Skjul kilden" : ". Vis hvor den kommer fra"));
        knapp.Click += (_, _) => { _visKilder = !_visKilder; Oppdater(); };
        StackPanel p = Ui.Kolonne(8, knapp);
        if (!_visKilder) return p;
        foreach (Kilde s in t.Kilder)
        {
            StackPanel i = Ui.Kolonne(5);
            string meta = string.Join(" · ", new[] { s.Naar, s.Hvem, s.Slag }.Where(x => !string.IsNullOrEmpty(x)));
            if (meta.Length > 0) i.Children.Add(Ui.T(meta, 12, Ui.Graa));
            if (s.Tittel != null) i.Children.Add(Ui.T(s.Tittel, 14, Ui.Tekst, fet: true));
            if (s.Sitat != null)
            {
                TextBlock q = Ui.T("«" + s.Sitat + "»", 14, velg: true);
                q.FontStyle = Windows.UI.Text.FontStyle.Italic;
                i.Children.Add(q);
            }
            Uri? brev = Lenker.BrevLenke(s), nett = Lenker.Nett(s.Url);
            if (brev != null || nett != null) i.Children.Add(Ui.Flyt(
                brev != null && (Almanakk.HarApp("brev") || nett == null || Program.Prove) ? Ui.Knapp("Åpne i Brev", () => S.AapneUt(brev), "epost") : null,
                nett != null ? Ui.Knapp(brev != null ? "Åpne i Gmail" : "Åpne " + Lenker.Kort(nett), () => S.AapneUt(Lenker.Trygg(nett)), "ut") : null));
            p.Children.Add(new Border { Background = Ui.Kort, CornerRadius = new CornerRadius(8), Padding = new Thickness(12, 9, 12, 10), Child = i });
        }
        return p;
    }

    private UIElement Notat(Oppgave t)
    {
        if (_notatfelt != null) return _notatfelt.Med(-6, 12, 0, 0);
        if (string.IsNullOrWhiteSpace(t.Notat))
            return t.Apen ? Ui.Knapp("Legg til notat", () => Rediger(false), "blyant", Stil.Ren).Plass(HorizontalAlignment.Left).Med(-10, 10) : Ui.Kolonne(0);
        StackPanel tekst = Oppgaverad.Notat(t.Notat!, 14);
        tekst.MaxWidth = 900;
        foreach (TextBlock x in tekst.Children.OfType<TextBlock>()) x.LineHeight = 21;
        tekst.Tapped += (_, _) => Rediger(false);
        StackPanel p = Ui.Kolonne(8, Ui.Kolonner("*a", 6, tekst, Ui.Ikonknapp("blyant", "Endre notatet", () => Rediger(false), Ui.Graa, 13).Plass(HorizontalAlignment.Right, VerticalAlignment.Top).Med(0, -5)).Plass(HorizontalAlignment.Left));
        IReadOnlyList<Uri> lenker = Lenker.Finn(t.Notat);
        if (lenker.Count > 0) p.Children.Add(Ui.Flyt(lenker.Select(u => (UIElement)Ui.Knapp(Lenker.Kort(u), () => S.AapneUt(Lenker.Trygg(u)), "lenke")).ToArray()));
        return p.Med(0, 13);
    }

    // ---- Vedlegg ----

    private UIElement Vedleggene(Oppgave t)
    {
        Flytpanel p = Ui.Flyt();
        foreach (Lenke l in t.Lenker)
            if (Lenker.Nett(l.Url) is Uri u) p.Children.Add(Ui.Knapp(l.Tittel ?? "Åpne", () => S.AapneUt(Lenker.Trygg(u)), "dokument"));
        foreach (Vedlegg v in t.Vedlegg)
            p.Children.Add(Ui.Rad(0, Ui.Knapp(v.Navn, () => AapneVedlegg(v), v.ErPdf ? "dokument" : "bilde"), Ui.Ikonknapp("lukk", "Fjern vedlegget «" + v.Navn + "»", () => M.FjernVedlegg(_id, v.Sti), str: 10)));
        if (t.Apen && !Motor.ErHusarbeid(t)) p.Children.Add(Ui.Knapp("Legg ved", LeggVed, "vedlegg", Stil.Ren).Med(p.Children.Count == 0 ? -10 : 0));
        return p.Med(0, 8);
    }

    private void LeggVed() => Skall.Kjor("Legg ved", async () =>
    {
        var velger = new Windows.Storage.Pickers.FileOpenPicker { SuggestedStartLocation = Windows.Storage.Pickers.PickerLocationId.PicturesLibrary };
        foreach (string e in new[] { ".jpg", ".jpeg", ".png", ".heic", ".webp", ".bmp", ".gif", ".pdf" }) velger.FileTypeFilter.Add(e);
        WinRT.Interop.InitializeWithWindow.Initialize(velger, Appvert.Vindushandtak);
        if (await velger.PickSingleFileAsync() is not { } fil) return;
        bool pdf = fil.FileType.Equals(".pdf", StringComparison.OrdinalIgnoreCase);
        byte[] innhold = pdf ? (await Windows.Storage.FileIO.ReadBufferAsync(fil)).ToArray() : await JpegAsync(fil);
        await M.LeggVedAsync(_id, innhold, fil.Name, pdf);
        Oppdater();
    });

    /// <summary>Bilder lagres som JPEG, høyst 1600 punkter på den lengste siden, som på iPhone.</summary>
    private static async Task<byte[]> JpegAsync(Windows.Storage.StorageFile fil)
    {
        using var inn = await fil.OpenReadAsync();
        BitmapDecoder d;
        try { d = await BitmapDecoder.CreateAsync(inn); }
        catch (Exception feil) { throw new NorskFeil("Windows kunne ikke lese bildet «" + fil.Name + "».", feil); }
        double k = Math.Min(1, 1600.0 / Math.Max(d.OrientedPixelWidth, d.OrientedPixelHeight));
        var skaler = new BitmapTransform { ScaledWidth = (uint)Math.Max(1, d.PixelWidth * k), ScaledHeight = (uint)Math.Max(1, d.PixelHeight * k), InterpolationMode = BitmapInterpolationMode.Fant };
        using SoftwareBitmap bilde = await d.GetSoftwareBitmapAsync(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Ignore, skaler, ExifOrientationMode.RespectExifOrientation, ColorManagementMode.ColorManageToSRgb);
        using var ut = new Windows.Storage.Streams.InMemoryRandomAccessStream();
        BitmapEncoder e = await BitmapEncoder.CreateAsync(BitmapEncoder.JpegEncoderId, ut, new BitmapPropertySet { ["ImageQuality"] = new BitmapTypedValue(0.8f, Windows.Foundation.PropertyType.Single) });
        e.SetSoftwareBitmap(bilde);
        await e.FlushAsync();
        ut.Seek(0);
        var svar = new byte[ut.Size];
        await ut.ReadAsync(svar.AsBuffer(), (uint)ut.Size, Windows.Storage.Streams.InputStreamOptions.None);
        return svar;
    }

    private static readonly string Vedleggsmappe = Path.Combine(Path.GetTempPath(), "Gjoremal");

    /// <summary>PDF-ene som ble åpnet forrige gang, slettes. En som fortsatt er åpen i en annen app, tas neste gang.</summary>
    public static void RyddVedlegg() => Task.Run(() =>
    {
        try
        {
            if (!Directory.Exists(Vedleggsmappe)) return;
            foreach (string fil in Directory.EnumerateFiles(Vedleggsmappe, "*.pdf"))
            {
                try { File.Delete(fil); }
                catch (Exception feil) when (feil is IOException or UnauthorizedAccessException) { }
            }
        }
        catch (Exception feil) { Logg.Feil("Rydde vedlegg", feil); }
    });

    private void AapneVedlegg(Vedlegg v) => Skall.Kjor("Vedlegget «" + v.Navn + "»", async () =>
    {
        byte[] innhold = await M.HentVedleggAsync(v);
        if (!v.ErPdf) { S.Aapne(new BildeSide(S, v.Navn, innhold)); return; }
        if (Program.Prove) { S.Melding("Prøvemodus åpner ikke filer."); return; }
        // Alltid .pdf til slutt, uansett hva vedlegget heter, så ingenting annet kan startes
        string mappe = Vedleggsmappe, navn = string.Concat(Path.GetFileNameWithoutExtension(v.Navn).Split(Path.GetInvalidFileNameChars()));
        Directory.CreateDirectory(mappe);
        string fil = Path.Combine(mappe, (navn.Length == 0 ? "vedlegg" : navn) + ".pdf");
        await File.WriteAllBytesAsync(fil, innhold);
        if (!await Windows.System.Launcher.LaunchFileAsync(await Windows.Storage.StorageFile.GetFileFromPathAsync(fil))) throw new NorskFeil("Windows fant ingen app som åpner PDF.");
    });

    // ---- Claude ----

    private UIElement Forslagene(Oppgave t, IReadOnlyList<Forslag> forslag)
    {
        StackPanel p = Ui.Kolonne(9, Ui.Rad(7, Ui.Ikon("gnist", 15, Ui.Lys), Ui.Overskrift("Klar til å trykke", 15)), Ui.Flyt(forslag.Select(f => (UIElement)Oppgaverad.Forslagsknapp(S, t, f)).ToArray()));
        foreach (string? h in forslag.Select(f => f.Hvorfor).Where(h => !string.IsNullOrWhiteSpace(h)).Distinct()) p.Children.Add(Ui.T(h!, 13, Ui.Topptekst));
        foreach (Forslag f in forslag.Where(f => f.Type == "epost" && !string.IsNullOrWhiteSpace(f.Utkast)))
        {
            TextBlock u = Ui.T(f.Utkast!, 13, velg: true);
            p.Children.Add(new Border { Background = Ui.P(0x0D211D), CornerRadius = new CornerRadius(8), Padding = new Thickness(12, 9, 12, 11), Child = u });
        }
        return new Border { Background = Ui.Uthevet, CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 11, 14, 13), Child = p }.Med(0, 16);
    }

    private UIElement Utkastet()
    {
        if (_utkast is not Utkast u) return Ui.Rad(8, Ui.Spinner(), Ui.T("Ser etter utkastet", 13, Ui.Graa)).Med(0, 16);
        StackPanel p = Ui.Kolonne(5, Ui.Rad(7, Ui.Ikon("epost", 14, Ui.Lys), Ui.Overskrift("Utkastet i Brev", 15)));
        if (!string.IsNullOrEmpty(u.Emne)) p.Children.Add(Ui.T(u.Emne, 15, Ui.Tekst, fet: true));
        foreach (var (navn, v) in new[] { ("Til", u.Til), ("Kopi", u.Kopi), ("Blindkopi", u.Blindkopi), ("Fra", u.Konto) })
        {
            if (string.IsNullOrEmpty(v)) continue;
            var l = new TextBlock { FontSize = 13, TextWrapping = TextWrapping.Wrap, Foreground = Ui.Tekst };
            l.Inlines.Add(Ui.Bit(navn + " ", Ui.Graa));
            l.Inlines.Add(Ui.Bit(v));
            p.Children.Add(l);
        }
        if (!string.IsNullOrEmpty(u.Innhold))
        {
            string[] linjer = u.Innhold.Replace("\r", "").Split('\n');
            bool kort = u.ErLangt && !_visHele;
            p.Children.Add(Ui.T(kort ? string.Join("\n", linjer.Take(9)).TrimEnd() : u.Innhold, 14, velg: true).Med(0, 6));
            if (u.ErLangt) p.Children.Add(Ui.Knapp(_visHele ? "Vis mindre" : "Vis hele", () => { _visHele = !_visHele; Oppdater(); }, _visHele ? "opp" : "ned", Stil.Lenke).Plass(HorizontalAlignment.Left).Med(-10));
        }
        p.Children.Add(Ui.T("Les, rett og send selv fra Brev.", 12, Ui.Graa));
        return new Border { Background = Ui.Uthevet, CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 11, 14, 13), Child = p }.Med(0, 16);
    }

    private UIElement Hjelpen(Hjelp h)
    {
        StackPanel p = Ui.Kolonne(10, Ui.Rad(7, Ui.Ikon("gnist", 15, Ui.Lys), Ui.Overskrift("Claude kan hjelpe", 15)));
        if (h.Status == "bestilt")
        {
            p.Children.Add(Ui.Kolonner("a*", 10, Ui.Spinner(20), Ui.T(h.GiTil is string hvem ? "Claude skriver e-posten til " + hvem + ". Utkastet legges i Brev." : "Bestilt. Claude lager det i løpet av timen, og e-postutkast dukker opp i Brev.")));
            if (h.GiTil == null) p.Children.Add(Ui.Flyt(Ui.Knapp("Endre valgene", () => M.HjelpEndre(_id), "blyant")));
        }
        else if (h.Status == "klar")
        {
            p.Children.Add(Ui.Kolonner("a*", 9, Ui.Ikon("hake", 14, Ui.Lys), Ui.T(h.ResultatTekst ?? "Utkastet ligger i Brev. Les, rett og send selv.", 14, Ui.Topptekst)));
            if (h.GiTil is string hvem) p.Children.Add(Ui.T("Når e-posten til " + hvem + " er sendt, krysses denne av og saken legges under Venter.", 13, Ui.Graa));
            if (Lenker.Nett(h.ResultatLenke) is Uri u) p.Children.Add(Ui.Flyt(Ui.Knapp("Åpne", () => S.AapneUt(Lenker.Trygg(u)), "ut", Stil.Hoved)));
        }
        else
        {
            int nr = 0;
            foreach (HjelpSteg s in h.Steg)
            {
                nr++;
                TextBlock tittel = Ui.T(nr + ". " + s.Tittel, 14, s.Paa || s.Fast ? Ui.Tekst : Ui.Graa, fet: true);
                p.Children.Add(s.Fast ? tittel : Ui.Kolonner("*a", 10, tittel, Ui.Bryter(s.Paa, s.Tittel, v => M.HjelpTrinn(_id, s.Id, v))));
                if (!s.Paa && !s.Fast) continue;
                if (!string.IsNullOrEmpty(s.Forklaring)) p.Children.Add(Ui.T(s.Forklaring, 13, Ui.Graa));
                foreach (HjelpValg v in s.Valg)
                {
                    var b = new Button { HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(12, 7, 12, 8), CornerRadius = new CornerRadius(8) };
                    Ui.Farg(b, v.Valgt ? Stil.Hoved : Stil.Topp);
                    Image? bilde = Lenker.Nett(v.Bilde) is Uri bu && !Program.Prove ? new Image { Source = new BitmapImage(Lenker.Trygg(bu)), Width = 64, Height = 44, Stretch = Stretch.UniformToFill } : null;
                    b.Content = Ui.Kolonner("a*a", 11, bilde, Ui.Kolonne(1, Ui.T(v.Tittel, 14, v.Valgt ? Ui.Hvit : Ui.Tekst), string.IsNullOrEmpty(v.Forklaring) ? null : Ui.T(v.Forklaring, 12, v.Valgt ? Ui.Hvit : Ui.Graa)), v.Valgt ? Ui.Ikon("hake", 14, Ui.Hvit) : null);
                    b.Navn(v.Tittel + (v.Valgt ? ", valgt" : ""));
                    b.Click += (_, _) => M.HjelpVelg(_id, s.Id, v.Id);
                    p.Children.Add(b);
                }
            }
            p.Children.Add(Ui.Flyt(Ui.Knapp(h.Knapp ?? "Lag utkastet", () => M.HjelpBestill(_id), "gnist", Stil.Hoved), Ui.Knapp("Jeg gjør det selv", () => { _visHjelp = false; M.HjelpSelv(_id); })).Med(0, 4));
        }
        return new Border { Background = Ui.Uthevet, CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 11, 14, 13), Child = p }.Med(0, 16);
    }

    // ---- Innstillingene for oppgaven ----

    private static UIElement Innstilling(string navn, UIElement hoyre, bool forste = false)
    {
        Border b = Ui.Linje(Ui.Kolonner("*a", 12, Ui.T(navn), hoyre), luft: 8);
        b.MinHeight = 44;
        if (forste) (b.BorderThickness, b.Margin) = (new Thickness(0, 1, 0, 1), new Thickness(0, 14, 0, 0));
        return b;
    }

    private static Button Valgknapp(string hva, string verdi, Action<IList<MenuFlyoutItemBase>> meny)
    {
        Button b = Ui.Knapp(verdi, null, null, Stil.Ren, pil: true);
        b.Margin = new Thickness(0, 0, -10, 0);
        if (b.Content is Grid g && g.Children[0] is TextBlock t) t.Foreground = Ui.Graa;
        b.Navn(hva + ": " + verdi);
        b.Flyout = Menyer.Sen(meny, FlyoutPlacementMode.BottomEdgeAlignedRight);
        return b;
    }

    private UIElement IkkeFor(Oppgave t)
    {
        StackPanel p = Ui.Rad(10);
        if (t.Kl != null)
        {
            var tid = new TimePicker { ClockIdentifier = "24HourClock", MinuteIncrement = 5, SelectedTime = TimeSpan.TryParse(t.Kl, out TimeSpan k) ? k : new TimeSpan(18, 0, 0), MinWidth = 0, Width = 160 }.Navn("Ikke før klokka");
            tid.SelectedTimeChanged += (_, e) => { if (e.NewTime is TimeSpan ny) M.SettKl(_id, ny.ToString(@"hh\:mm")); };
            p.Children.Add(tid);
        }
        p.Children.Add(Ui.Bryter(t.Kl != null, "Ikke før klokka", v => M.SettKl(_id, v ? "18:00" : null)));
        return Innstilling("Ikke før kl.", p);
    }

    private UIElement Poengene(Oppgave t, IReadOnlyList<Scoredel> deler)
    {
        Button vis = Ui.Knapp(M.Score(t) + " av 100", () => { _visPoeng = !_visPoeng; Oppdater(); }, null, Stil.Ren, pil: true);
        vis.Margin = new Thickness(0, 0, -10, 0);
        vis.Navn("Poeng: " + M.Score(t) + " av 100. " + (_visPoeng ? "Skjul" : "Vis") + " hva det består av");
        UIElement rad = Innstilling("Poeng", vis, forste: !t.Apen);
        if (!_visPoeng) return rad;
        StackPanel p = Ui.Kolonne(12);
        foreach (Scoredel d in deler)
        {
            string del = d.Nokkel;
            p.Children.Add(Ui.Kolonner("*aa", 12, Ui.Kolonne(1, Ui.T(d.Tittel, 13, fet: true), Ui.T(d.Detalj, 12, Ui.Graa)),
                d.KanJusteres && t.Apen ? Ui.Velger(new[] { (1.0, "Full"), (0.5, "Halv"), (0.0, "Av") }, d.Juster, v => M.SettJustering(_id, del, v), d.Tittel) : null,
                Ui.T(d.Poeng > 0 ? "+" + d.Poeng : d.Poeng.ToString(), 14, Ui.Lys, fet: true)));
        }
        return Ui.Kolonne(0, rad, new Border { Background = Ui.Uthevet, CornerRadius = new CornerRadius(10), Padding = new Thickness(14, 12, 14, 13), Child = p }.Med(0, 8));
    }

    private UIElement Miniuke(Ukeforslag uke)
    {
        StackPanel p = Ui.Kolonne(4, Ui.Overskrift(uke.Tittel ?? "Uka", 15));
        if (!string.IsNullOrEmpty(uke.Notat)) p.Children.Add(Ui.T(uke.Notat, 13, Ui.Graa));
        foreach (Ukedag d in uke.Dager)
        {
            Flytpanel ting = Ui.Flyt(d.Punkter.Select(x => (UIElement)Ui.Kapsel(x.Tittel, x.Slag == "forslag")).ToArray());
            if (d.Punkter.Count == 0) ting.Children.Add(Ui.T("–", 13, Ui.Graa));
            Grid g = Ui.Kolonner("a*", 10, Ui.T(M.Tid.Kort(d.Dag), 13, d.Dag == M.IDag || d.Merket ? Ui.Lys : Ui.Graa, fet: d.Merket), ting);
            ((FrameworkElement)g.Children[0]).Width = 78;
            p.Children.Add(new Border { Background = d.Merket ? Ui.Uthevet : Ui.Klar, CornerRadius = new CornerRadius(6), Padding = new Thickness(8, 4, 8, 4), Child = g });
        }
        return p.Med(0, 18);
    }
}

/// <summary>Et bildevedlegg i hele vinduet.</summary>
internal sealed class BildeSide : Side
{
    private readonly ScrollViewer _rull;
    public BildeSide(Skall s, string navn, byte[] innhold) : base(s)
    {
        Navn = navn;
        var kilde = new BitmapImage();
        kilde.SetSource(new MemoryStream(innhold).AsRandomAccessStream());
        _rull = Rull(new Viewbox { StretchDirection = StretchDirection.DownOnly, Child = new Image { Source = kilde }.Navn(navn) }, 1600);
        _rull.ZoomMode = ZoomMode.Enabled;
    }
    public override string Navn { get; }
    public override FrameworkElement Innhold => _rull;
}
