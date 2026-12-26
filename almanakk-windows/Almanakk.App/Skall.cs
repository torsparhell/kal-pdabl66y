using System.Reflection;
using Microsoft.UI.Input;

namespace Almanakk.Skjerm;

/// <summary>Alt i vinduet: sidene, angrebobla, valglinja, hurtigfeltet, hurtigtastene og stemmen.</summary>
internal sealed partial class Skall : UserControl, ITaleskjerm
{
    public static Skall? Naa { get; private set; }

    public Motor Motor { get; }
    public HovedSide Hoved { get; }
    private readonly List<Side> _sider = [];
    private readonly Grid _innhold = new();
    private readonly AngreBoble _boble = new() { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new(20, 0, 20, 22) };
    private readonly Border _valg = new() { VerticalAlignment = VerticalAlignment.Bottom, Visibility = Visibility.Collapsed };
    private readonly Grid _hurtig = new() { Visibility = Visibility.Collapsed };
    private readonly Talekommandoer _kommandoer;
    private readonly CancellationTokenSource _stopp = new();
    private Varsling? _varsling;
    private Angreboble? _motorboble;
    private Bannerfeil? _vistFeil;
    private bool _iFront = true, _tegnes;
    private string? _hort;
    private Action? _avbrytValg;

    public static UIElement Lag()
    {
        string mappe = AppOppsett.Felles.Mapper.Data;
        Motor motor;
        if (Program.Prove)
        {
            if (Program.UtenVindu && Directory.Exists(mappe)) Directory.Delete(mappe, true);
            Directory.CreateDirectory(mappe);
            Prove.Provedata.Forbered(mappe);
            motor = new(Appvert.Supabase, mappe, handler: new Prove.FalskNett(), klokke: Prove.Provedata.Naa, nokler: new Prove.FalskeNokler());
        }
        else motor = new(Appvert.Supabase, mappe, new Posisjon(), (sted, melding, d) => Feillogg.Send(sted, melding, d));
        return new Skall(motor);
    }

    private Skall(Motor motor)
    {
        Naa = this;
        Motor = motor;
        IsTabStop = true;
        UseSystemFocusVisuals = false;
        _kommandoer = Tale.Lag(motor, this);
        Hoved = new(this);
        _sider.Add(Hoved);
        _innhold.Children.Add(Hoved.Flate);

        var rot = new Grid { Background = Ui.P(Ui.Bunn), AllowDrop = true };
        foreach (var e in new UIElement[] { _innhold, _hurtig, _valg, _boble }) rot.Children.Add(e);
        Content = rot;
        rot.DragOver += (_, e) =>
        {
            if (!e.DataView.Contains(Windows.ApplicationModel.DataTransfer.StandardDataFormats.StorageItems)) return;
            e.AcceptedOperation = Windows.ApplicationModel.DataTransfer.DataPackageOperation.Copy;
            e.DragUIOverride.Caption = "Åpne kalenderfila";
        };
        rot.Drop += async (_, e) =>
        {
            if (!e.DataView.Contains(Windows.ApplicationModel.DataTransfer.StandardDataFormats.StorageItems)) return;
            await Ui.Kjor("Kalenderfil", async () => { foreach (var f in (await e.DataView.GetStorageItemsAsync()).Take(1)) AapneFil(f.Path); });
        };

        PreviewKeyDown += (_, e) => e.Handled = Hurtigtast(e.Key);
        KeyDown += (_, e) => { if (!e.Handled) e.Handled = Tast(e.Key); };

        // Motoren sier fra, og siden som vises tegnes på nytt én gang selv om mye endres
        motor.Lager.Endret += Tegn; motor.Navigasjon.Endret += Tegn; motor.Innstillinger.Endret += _ => Tegn(); motor.Forslag.Endret += Tegn; motor.Endringer.Endret += Tegn;
        motor.Epost.Endret += Tegn; motor.Vedlegg.Endret += Tegn; motor.Vaer.Endret += Tegn; motor.Oppsett.Endret += Tegn; motor.Sok.Endret += Tegn; motor.Tilgang.Endret += Tegn;
        motor.Lager.Meldinger.Endret += Meldinger;
        // «Angre» sagt med stemmen skal rekke fram før bobla er borte
        motor.Lager.HoldBoble = () => MikrofonIBruk;
        motor.Navigasjon.Endret += NyMaaned;
        Appvert.Supabase.InnloggingEndret += (_, _) => Appvert.PaaVinduet("Innlogging", () => { Tegn(); _ = InnloggingEndret(); });
        Appvert.VinduetVises += (_, _) => { if (!Program.UtenVindu) _ = Ui.Kjor("Oppdater", Motor.ForgrunnAsync); };
        Loaded += (_, _) => Start();
    }

    private bool _startet;
    private void Start()
    {
        if (_startet) return;
        _startet = true;
        if (Appvert.Vindu is { } v) v.Activated += (_, e) => _iFront = e.WindowActivationState != WindowActivationState.Deactivated;
        Focus(FocusState.Programmatic);
        // Uten innlogging sier motoren aldri fra, og da ville innloggingen ikke kommet fram
        Tegn();
        if (Program.UtenVindu) return;
        Appvert.StartetIgjen += l => Kommandolinje(Lenker.Del(l));
        _ = Ui.Kjor("Oppdater", Motor.OppdaterAsync);
        _ = Ui.Kjor("Oppdater", () => Motor.LoepAsync(() => _iFront, _stopp.Token));
        if (Program.Prove) return;
        // Lenker og varsler peker til den installerte appen, så de registreres ikke fra en byggemappe
        if (UpdateService.Felles.ErInstallert) Installert(); else UpdateService.Felles.PropertyChanged += (_, e) => { if (e.PropertyName == nameof(UpdateService.ErInstallert)) DispatcherQueue.TryEnqueue(() => Appvert.Vern("Varsler", Installert)); };
        Kommandolinje(Environment.GetCommandLineArgs().Skip(1).ToArray());
    }

    private void Installert()
    {
        if (_varsling != null || !UpdateService.Felles.ErInstallert) return;
        Lenker.Registrer();
        _varsling = new(this);
    }

    // ---- Tegning ----

    public void Tegn()
    {
        if (_tegnes) return;
        _tegnes = true;
        DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () => { _tegnes = false; Appvert.Vern("Vis kalenderen", () => { Aktiv.Oppdater(); _hurtigpanel?.Oppdater(); _kurv?.Oppdater(); }); });
    }

    private string _vistMaaned = "";
    private void NyMaaned()
    {
        string m = Tid.MaanedNokkel(Motor.VistMaaned);
        if (m == _vistMaaned) return;
        _vistMaaned = m;
        _ = Ui.Kjor("Hent måneden", Motor.VisAsync);
    }

    /// <summary>
    /// Innloggingen kan forsvinne uten at Tor logget ut (passordet er byttet et annet sted). Da blir alt stående. Kalenderen og køen
    /// tømmes bare av «Logg ut» i innstillingene.
    /// </summary>
    private async Task InnloggingEndret()
    {
        await Ui.Kjor("Innlogging", Motor.InnloggingEndretAsync);
        Tegn();
    }

    // ---- Sidene ----

    public Side Aktiv => _sider[^1];
    public string NavnBak(Side s) => _sider.IndexOf(s) is > 0 and var i ? _sider[i - 1].Navn : Aktiv.Navn;

    public void Aapne(Side s)
    {
        LukkHurtig();
        LukkValg();
        // Tilbakeknappen tar navnet fra siden under, så den må stå i rekka når flaten bygges
        _sider.Add(s);
        Vis();
        Animasjon.TonInn(s.Flate, 6, 160);
    }

    /// <summary>Går tilbake. Siden kan si nei ved å ta seg av det selv.</summary>
    public void Tilbake(bool tving = false)
    {
        if (_sider.Count == 1) return;
        if (!tving && Aktiv.Tilbake()) return;
        Fjern(Aktiv);
    }

    /// <summary>Tar bort en side, også når den ligger under en annen.</summary>
    public void Fjern(Side s)
    {
        if (s == Hoved || !_sider.Remove(s)) return;
        LukkValg();
        s.Lukket();
        Vis();
    }

    public void TilKalenderen() { while (_sider.Count > 1) { var s = Aktiv; _sider.RemoveAt(_sider.Count - 1); s.Lukket(); } LukkValg(); Vis(); }

    private void Vis()
    {
        _innhold.Children.Clear();
        _innhold.Children.Add(Aktiv.Flate);
        Aktiv.Oppdater();
        Aktiv.Vist();
        if (Aktiv is not SkjemaSide) Focus(FocusState.Programmatic);
    }

    public void VisHendelse(Hendelse h, DateTimeOffset? dag = null)
    {
        if (h.ErForslag) { if (Motor.Lager.Forslag is { } f) Ui.Aapne(f.Lenke); return; }
        Motor.Navigasjon.Velg(h, dag);
        if (Aktiv is HendelseSide s) { s.Bytt(h); return; }
        Aapne(new HendelseSide(this, h));
    }

    public void NyttSkjema(Utkast u, string? kalender = null)
    {
        if (Aktiv is SkjemaSide) { Si("Skjemaet er alt åpent. Lagre eller avbryt det først."); return; }
        Aapne(new SkjemaSide(this, u, kalender));
    }
    public void NyPaa(DateTimeOffset start) => NyttSkjema(new() { Start = start, Slutt = start.AddHours(1), Varsel = null });
    public void TomtSkjema() => NyttSkjema(Utkast.Paa(Motor.Navigasjon.Dato));

    public void AapneUndersokelse(Moteforslag f) { if (Aktiv is UndersokelseSide u) Fjern(u); Aapne(new UndersokelseSide(this, f.Id)); }

    // ---- Hendelsesmenyen, den samme overalt ----

    public MenuFlyout Meny(Hendelse h)
    {
        var m = new MenuFlyout();
        foreach (var v in Hendelsesmeny.Valg(h, Motor.Lager))
        {
            var p = new MenuFlyoutItem { Text = v.Tekst };
            p.Click += (_, _) => Appvert.Vern(v.Tekst, () => Gjor(v.Verdi, h));
            m.Items.Add(p);
        }
        return m;
    }

    private void Gjor(Menyvalg v, Hendelse h)
    {
        switch (v)
        {
            case Menyvalg.Aapne: VisHendelse(h); break;
            case Menyvalg.Rediger: Rediger(h); break;
            case Menyvalg.Dupliser: Dupliser(h); break;
            case Menyvalg.DagenEtter: if (Motor.Lager.FlyttTilDagenEtter(h) is { } f) SpoerOmFlytting(f); break;
            case Menyvalg.Kopier: Ui.Kopier(Hendelsesmeny.Kopitekst(h), "Hendelsen er kopiert"); break;
            case Menyvalg.Del: _ = Ui.Kjor("Del", () => DelAsync(h)); break;
            case Menyvalg.Slett: Slett(h); break;
        }
    }

    public void Flytt(Hendelse h, DateTimeOffset til) { if (Motor.Lager.Flytt(h, til) is { } f) SpoerOmFlytting(f); }

    public async Task DelAsync(Hendelse h)
    {
        if (Program.Prove) { Si("Prøvemodus lagrer ingen fil: " + Kalenderfil.Filnavn(h)); return; }
        var v = new Windows.Storage.Pickers.FileSavePicker { SuggestedFileName = Path.GetFileNameWithoutExtension(Kalenderfil.Filnavn(h)), SuggestedStartLocation = Windows.Storage.Pickers.PickerLocationId.Downloads };
        v.FileTypeChoices.Add("Kalenderfil", [".ics"]);
        WinRT.Interop.InitializeWithWindow.Initialize(v, Appvert.Vindushandtak);
        if (await v.PickSaveFileAsync() is not { } fil) return;
        await File.WriteAllTextAsync(fil.Path, Kalenderfil.Lag(h, Motor.Naa()));
        Si("Lagret som " + fil.Name + ". Deltakerne er ikke med i fila.");
    }

    public void AapneFil(string sti)
    {
        if (!sti.EndsWith(".ics", StringComparison.OrdinalIgnoreCase)) { Si("Almanakk åpner bare kalenderfiler (.ics)."); return; }
        var (u, feil, merknad) = Kalenderfil.Les(sti);
        if (u == null) { Feilbanner.Vis("Kalenderfil", "", feil ?? Kalenderfil.Fantikke); return; }
        NyttSkjema(u);
        if (merknad != null) VisBoble(merknad, null, 12);
    }

    // ---- Valglinja: valg som må tas før noe skjer ----

    /// <summary>Viser valgene nederst i vinduet. Ingenting skjer før en knapp trykkes, og Esc eller «Avbryt» lar alt stå.</summary>
    public void Velg(string tekst, IEnumerable<(string Tekst, Action Gjor)> valg, Action? avbryt = null)
    {
        LukkValg();
        _avbrytValg = avbryt;
        var knapper = valg.Select((v, i) => (UIElement?)Ui.Knapp(null, v.Tekst, () => { _avbrytValg = null; LukkValg(); v.Gjor(); }, i == 0 ? Knappestil.Blaa : Knappestil.Vanlig)).ToList();
        var nei = Ui.Knapp(null, "Avbryt", LukkValg);
        knapper.Add(nei);
        _valg.Background = Ui.P(Ui.Boble);
        _valg.BorderBrush = Ui.P(Ui.Kant);
        _valg.BorderThickness = new(0, 1, 0, 0);
        _valg.Padding = new(28, 14, 28, 16);
        _valg.Child = Ui.Stabel(10, Ui.T(tekst, 14), Ui.Flyt([.. knapper]));
        _valg.Visibility = Visibility.Visible;
        AutomationProperties.SetLiveSetting(_valg, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Assertive);
        Animasjon.TonInn(_valg, 12, 160);
        nei.Loaded += (_, _) => nei.Focus(FocusState.Programmatic);
    }

    public void LukkValg()
    {
        if (_valg.Visibility == Visibility.Collapsed) return;
        _valg.Visibility = Visibility.Collapsed;
        _valg.Child = null;
        var a = _avbrytValg;
        _avbrytValg = null;
        a?.Invoke();
    }

    public void SpoerOmFlytting(Kalenderlager.Flytting f)
    {
        string naar = f.Hendelse.HeleDagen ? Norsk.Dato(f.Start, "EEEE d. MMMM") : Norsk.Dato(f.Start, "EEEE d. MMMM 'kl.' HH:mm");
        Velg($"«{f.Hendelse.Tittel}» flyttes til {naar}. Ingenting er endret ennå.", Kalenderlager.Flytting.Valg.Select(v => (v.Tekst, (Action)(() => Motor.Lager.Flytt(f, v.Verdi)))));
    }

    public void Slett(Hendelse h)
    {
        void Ferdig(Slettehandling s)
        {
            Motor.Lager.Utfoer(h, s);
            foreach (var side in _sider.OfType<HendelseSide>().Where(x => x.Gjelder(h)).ToList()) Fjern(side);
        }
        if (!SlettValg.TrengerValg(h)) { Ferdig(new Slettehandling.Slett(Omfang.DenneBare)); return; }
        Velg($"Hva skal skje med «{h.Tittel}»?", SlettValg.Valg(h).Select(v => (v.Tekst, (Action)(() => Ferdig(v.Verdi)))));
    }

    // ---- Beskjeder ----

    private void Meldinger()
    {
        var m = Motor.Lager.Meldinger;
        // Bare en ny feil vises. Er banneret lukket, skal ikke den samme komme fram igjen fordi bobla endres
        if (!ReferenceEquals(m.Feil, _vistFeil))
        {
            if (m.Feil is { } f) Feilbanner.Vis(f.Tjeneste, f.Kode ?? "", f.Tekst, Motor.Lager.ProvIgjenAsync); else if (_vistFeil is { } gammel) Feilbanner.Skjul(gammel.Tjeneste);
            _vistFeil = m.Feil;
        }
        if (ReferenceEquals(m.Boble, _motorboble)) return;
        bool hadde = _motorboble != null;
        _motorboble = m.Boble;
        if (_motorboble != null) _sisteAngre = null;
        if (_motorboble is { } b) VisBoble(b.Tekst, b.Angre);
        else if (hadde) _boble.Skjul();
    }

    private void VisBoble(string tekst, Action? angre, int? sekunder = null)
    {
        if (_hort is { } h) { tekst = $"Hørte «{h}» · {char.ToLowerInvariant(tekst[0])}{tekst[1..]}"; _hort = null; }
        _boble.Vis(tekst, angre, sekunder);
    }

    public void Si(string beskjed) => VisBoble(beskjed, null, 5);

    private (Action Gjor, DateTime Til)? _sisteAngre;
    public void SiMedAngre(string beskjed, Action angre)
    {
        void En() { if (_sisteAngre == null) return; _sisteAngre = null; angre(); }
        _sisteAngre = (En, DateTime.UtcNow.AddSeconds(30));
        VisBoble(beskjed, En, 8);
    }

    /// <summary>«Angre» sagt med stemmen. Bobla er da byttet ut med «Lytter», så den siste angringen huskes i et halvt minutt.</summary>
    bool ITaleskjerm.Angre()
    {
        if (_sisteAngre is { } a && a.Til > DateTime.UtcNow) { a.Gjor(); Si("Angret"); return true; }
        if (Motor.Lager.Meldinger.Boble is not { } b) return false;
        b.Angre();
        if (Motor.Lager.Meldinger.Boble == null) Si("Angret");
        return true;
    }

    /// <summary>Hendelsen slik den er nå. En ny hendelse får en annen id når Google har lagret den.</summary>
    public Hendelse? Finn(Hendelse h) => Motor.Lager.Hendelse(Motor.Lager.Oversett(h.Id));

    // ---- Hurtigfeltet ----

    private HurtigPanel? _hurtigpanel;
    /// <param name="tale">Teksten er sagt: panelet viser hva som er usikkert.</param>
    public void AapneHurtig(string tekst = "", bool tale = false)
    {
        if (Aktiv is SkjemaSide) { Si("Skjemaet er alt åpent. Lagre eller avbryt det først."); return; }
        LukkValg();
        _hurtigpanel = new(this, tekst, LukkHurtig, tale: tale);
        _hurtig.Children.Clear();
        var bak = new Border { Background = Ui.P(Ui.C(0, 110)) };
        bak.Tapped += (_, _) => LukkHurtig();
        _hurtig.Children.Add(bak);
        _hurtig.Children.Add(new Border
        {
            Child = _hurtigpanel, Background = Ui.P(Ui.Flate), BorderBrush = Ui.P(Ui.Kant), BorderThickness = new(1), CornerRadius = new(8), Padding = new(18), MaxWidth = 600,
            Margin = new(20, 60, 20, 20), VerticalAlignment = VerticalAlignment.Top,
        });
        _hurtig.Visibility = Visibility.Visible;
        Animasjon.TonInn(_hurtig, -8, 140);
    }

    public void LukkHurtig()
    {
        if (_hurtigpanel == null) return;
        _hurtigpanel = null;
        _hurtig.Visibility = Visibility.Collapsed;
        _hurtig.Children.Clear();
        Focus(FocusState.Programmatic);
    }

    /// <summary>Legger noe over siden på bildene i prøvemodus: menyer og panelet i kurven er egne vinduer og blir ellers ikke med.</summary>
    internal void VisOver(FrameworkElement e) { e.Margin = e.Margin == default ? new(28, 100, 0, 0) : e.Margin; ((Grid)Content).Children.Add(e); }

    // ---- Tastene ----

    private static bool Nede(VirtualKey k) => InputKeyboardSource.GetKeyStateForCurrentThread(k).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down);
    private bool ITekst => FocusManager.GetFocusedElement(XamlRoot) is TextBox or PasswordBox or RichEditBox or ComboBox or AutoSuggestBox;

    private bool Hurtigtast(VirtualKey k)
    {
        bool ctrl = Nede(VirtualKey.Control), skift = Nede(VirtualKey.Shift), alt = Nede(VirtualKey.Menu);
        if (k == VirtualKey.F5) { _ = Ui.Kjor("Oppdater", Motor.OppdaterAsync); return true; }
        if (!ctrl) return false;
        // AltGr er Ctrl+Alt på norsk tastatur, så den gjelder aldri når det skrives
        if (alt) { if (k == VirtualKey.N && !ITekst && !Aktiv.ErSkjema) { NyUndersokelse(); return true; } return false; }
        if (Aktiv.Tast(k, true, skift)) return true;
        switch (k)
        {
            case VirtualKey.M: _ = Aktiv.Mikrofon?.TrykkAsync(); return true;
            case VirtualKey.S: Aktiv.Lagre(); return true;
            case VirtualKey.Z when !ITekst: if (!_boble.Angre()) Si("Det er ikke noe å angre."); return true;
        }
        if (Aktiv.ErSkjema) return false;
        switch (k)
        {
            case VirtualKey.N when skift: TomtSkjema(); return true;
            case VirtualKey.N: AapneHurtig(); return true;
            case VirtualKey.P: SkrivUt(); return true;
            case VirtualKey.F: Sok(""); return true;
            case VirtualKey.R: _ = Ui.Kjor("Oppdater", Motor.OppdaterAsync); return true;
            case VirtualKey.T: TilKalenderen(); Motor.Navigasjon.IDag(); return true;
            case VirtualKey.Number1 or VirtualKey.Number2 or VirtualKey.Number3 or VirtualKey.Number4:
                TilKalenderen(); Motor.Navigasjon.Visning = (Visning)(k - VirtualKey.Number1); return true;
            case VirtualKey.Left or VirtualKey.Right when !ITekst && Aktiv == Hoved: Motor.Navigasjon.Bla(k == VirtualKey.Left ? -1 : 1); return true;
            case VirtualKey.E when Aktiv.Valgt is { } h: if (Motor.Lager.KanEndres(h)) Rediger(h); else Si("Denne kalenderen kan ikke endres herfra."); return true;
            case VirtualKey.D when Aktiv.Valgt is { } h: Dupliser(h); return true;
        }
        return false;
    }

    private bool Tast(VirtualKey k)
    {
        if (k == VirtualKey.Escape)
        {
            if (_hurtigpanel != null) LukkHurtig();
            else if (_valg.Visibility == Visibility.Visible) LukkValg();
            else if (_sider.Count > 1) Tilbake();
            else return Hoved.Tilbake();
            return true;
        }
        if (k == VirtualKey.Delete && !ITekst && !Aktiv.ErSkjema && Aktiv.Valgt is { } h)
        {
            if (Motor.Lager.KanEndres(h)) Slett(h); else Si("Denne kalenderen kan ikke endres herfra.");
            return true;
        }
        return !ITekst && Aktiv.Tast(k, false, Nede(VirtualKey.Shift));
    }

    // ---- Stemmen ----

    private readonly List<WeakReference<Stemmeknapp>> _mikrofoner = [];
    /// <summary>Tor snakker, eller talen gjøres om til tekst.</summary>
    public bool MikrofonIBruk => _later || _mikrofoner.Any(r => r.TryGetTarget(out var s) && s.Arbeider);
    internal bool _later;

    public Stemmeknapp NyMikrofon()
    {
        var s = new Stemmeknapp { Boble = _boble, Kommandoer = _kommandoer, AapneInnstillinger = () => VisInnstillinger("Stemme"), VerticalAlignment = VerticalAlignment.Center };
        s.Hort += Hort;
        _mikrofoner.RemoveAll(r => !r.TryGetTarget(out _));
        _mikrofoner.Add(new(s));
        return s;
    }

    private void Hort(string tale)
    {
        _hort = tale.Trim().TrimEnd('.');
        // Kommandoen kjøres rett etterpå. Sier ikke den noe selv, vises det som ble hørt
        string denne = _hort;
        var t = DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromMilliseconds(700);
        t.IsRepeating = false;
        t.Tick += (_, _) => { if (_hort != denne) return; _hort = null; _boble.Vis($"Hørte «{denne}»", null, 3); };
        t.Start();
    }

    /// <summary>Tolker tekst som om den ble sagt. Brukes i prøvemodus, der det aldri tas opp lyd.</summary>
    internal async Task LatSomSagt(string tekst) { Hort(tekst); await _kommandoer.UtforAsync(tekst); }

    Hendelse? ITaleskjerm.Valgt => Aktiv.Valgt;
    public void Rediger(Hendelse h) => NyttSkjema(Utkast.Rediger(h), h.KalenderNokkel);
    public void Dupliser(Hendelse h) => Aapne(new DupliserSide(this, h));

    [System.Text.RegularExpressions.GeneratedRegex(@"\b(inviter|invitere|innkall|innkalle|send invitasjon|send innkalling)\b|@", System.Text.RegularExpressions.RegexOptions.IgnoreCase)]
    private static partial System.Text.RegularExpressions.Regex Invitasjon();

    /// <summary>
    /// Sagt med stemmen. Er tiden sikker, legges hendelsen inn med en gang, med «Angre». Skal noen inviteres, åpnes skjemaet: stemmen
    /// sender aldri noe. Er tiden usikker eller borte, fylles hurtigfeltet med grunnen, og ingenting er lagt inn.
    /// </summary>
    public void NyHendelse(string tekst, bool spoer = false)
    {
        if (Aktiv.ErSkjema) { Si("Skjemaet er åpent. Si «lagre» eller «avbryt»."); return; }
        if (tekst == "") { AapneHurtig(); return; }
        var r = Hurtigtolk.Tolk(tekst, Motor.Naa(), Motor.Navigasjon.Dato, tale: true);
        if (Invitasjon().IsMatch(tekst))
        {
            NyttSkjema(r.TilUtkast(), Hurtigtolk.FinnKalender(r.Kalenderhint, Motor.Lager.Skrivbare)?.Id);
            Si("Fyll inn hvem som skal inviteres. Ingenting er sendt.");
            return;
        }
        var kal = Hurtigtolk.FinnKalender(r.Kalenderhint, Motor.Lager.Skrivbare) ?? Motor.Lager.Standard;
        if (spoer || !r.FantTid || r.Tittel == "" || kal == null || r.Usikker != null)
        {
            AapneHurtig(tekst, tale: true);
            Si((kal == null ? "Fant ingen kalender å legge den i." : r.Usikker ?? (!r.FantTid ? "Fant ingen dag eller tid." : r.Tittel == "" ? "Fant ikke hva det gjelder." : "Er dette en ny hendelse?")) + " Ingenting er lagt inn.");
            return;
        }
        string id = Motor.Lager.LagreIBakgrunnen(r.TilUtkast(), kal, Omfang.DenneBare, send: false);
        Motor.Navigasjon.GaaTil(r.Start);
        string naar = r.HeleDagen ? Norsk.Dato(r.Start, "EEEE d. MMMM") : (Tid.SammeDag(r.Start, Motor.Naa()) ? "" : Norsk.Dato(r.Start, "EEE d. MMM") + " ") + $"{Norsk.Klokke(r.Start)}–{Norsk.Klokke(r.Slutt)}";
        SiMedAngre("Lagt inn " + naar, () => Motor.Lager.AngreNy(id));
    }

    public void Sok(string tekst) { TilKalenderen(); Hoved.Sok(tekst); }
    public void SkrivUt() { if (Aktiv is not UtskriftSide) Aapne(new UtskriftSide(this)); }
    public void Innstillinger() => VisInnstillinger("Kontoer");
    public void VisInnstillinger(string del) { if (Aktiv is InnstillingerSide i) i.Bytt(del); else Aapne(new InnstillingerSide(this, del)); }
    public void NyUndersokelse() { if (Aktiv is not NyUndersokelseSide) Aapne(new NyUndersokelseSide(this)); }
    void ITaleskjerm.VisHendelse(Hendelse h) => VisHendelse(h);
    void ITaleskjerm.Aapne(string lenke) => Ui.Aapne(lenke);
    public void Lagre() { if (_hurtigpanel is { } h) _ = h.LagreAsync(); else Aktiv.Lagre(); }
    public void Avbryt()
    {
        if (_hurtigpanel != null) LukkHurtig();
        else if (_valg.Visibility == Visibility.Visible) LukkValg();
        else if (Aktiv is SkjemaSide s) s.Avbryt();
        else if (_sider.Count > 1) Tilbake();
        else Si("Det er ikke noe å avbryte.");
    }

    // ---- Lenker, filer og kurven ----

    /// <summary>Lenker og kalenderfiler fra Windows. En lenke kan bare vise noe, aldri endre.</summary>
    public void Kommandolinje(string[] deler)
    {
        foreach (string d in deler)
        {
            if (d.EndsWith(".ics", StringComparison.OrdinalIgnoreCase) && File.Exists(d)) { AapneFil(d); return; }
            if (!d.StartsWith("almanakk:", StringComparison.OrdinalIgnoreCase)) continue;
            _ = Ui.Kjor("Lenke", () => FoelgAsync(Kalenderlenke.Les(d)));
            return;
        }
    }

    internal async Task FoelgAsync(Kalenderlenke? l)
    {
        switch (l)
        {
            case Kalenderlenke.Ny: if (Aktiv is not SkjemaSide) TomtSkjema(); break;
            case Kalenderlenke.IDag: TilKalenderen(); Motor.Navigasjon.IDag(); break;
            case Kalenderlenke.Forslag f: TilKalenderen(); Motor.Lager.VisForslag(f.Verdi); Motor.Navigasjon.GaaTil(f.Verdi.Start); break;
            case Kalenderlenke.TilHendelse t:
                if (Aktiv is SkjemaSide) { Si("Lagre eller avbryt skjemaet først."); break; }
                if (await Motor.GaaTilAsync(t) && Motor.Lager.Hendelse(t.Id) is { } h) VisHendelse(h); else Si("Fant ikke hendelsen. Den kan være slettet eller flyttet.");
                break;
            default: Si("Lenken er ikke gyldig."); break;
        }
    }

    private KurvVindu? _kurv;
    public void Kurvpanel() => (_kurv ??= new(this)).VisEllerSkjul();

    public UIElement? Provemerke() => !Program.Prove ? null : new Border
    {
        BorderBrush = Ui.P(Ui.Oransje), BorderThickness = new(1), CornerRadius = new(4), Padding = new(8, 3, 8, 4), VerticalAlignment = VerticalAlignment.Center, Child = Ui.T("Prøvedata", 12, Ui.Oransje, bryt: false),
    };

    // ---- Avslutning ----

    /// <summary>Appen skal ikke startes på nytt av seg selv nå. Køen ligger på disken og sendes etterpå, så den holder ikke igjen.</summary>
    public bool ErOpptatt => Motor.Lager.Arbeider || Motor.Vedlegg.Jobber || MikrofonIBruk || _boble.KanAngre || _valg.Visibility == Visibility.Visible
        || _sider.Any(s => s.ErSkjema) || _hurtigpanel != null || _kurv?.ErOpptatt == true;

    public void LagreNaa() { foreach (var s in _sider.OfType<SkjemaSide>()) s.LagreKladd(); Motor.Lager.LagreNaa(); }

    /// <summary>
    /// Windows logger av. WinUI kan stoppe hardt når vinduet lukkes mens et tekstfelt har fokus, så feltene tas bort når alt er
    /// lagret. Sier en annen app nei til avloggingen, settes de tilbake.
    /// </summary>
    public void VedAvlogging()
    {
        LagreNaa();
        var hurtig = _hurtig.Children.ToList();
        FjernFelt();
        var t = DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromSeconds(8);
        t.IsRepeating = false;
        t.Tick += (_, _) => { if (_stopp.IsCancellationRequested) return; Vis(); if (_hurtigpanel != null) foreach (var e in hurtig) _hurtig.Children.Add(e); _kurv?.Tilbake(); };
        t.Start();
    }

    private void FjernFelt()
    {
        Focus(FocusState.Programmatic);
        _innhold.Children.Clear();
        _hurtig.Children.Clear();
        _kurv?.FjernFelt();
    }
    public async Task AvsluttAsync()
    {
        _stopp.Cancel();
        LagreNaa();
        await Motor.Lager.BakgrunnFerdigAsync();
        FjernFelt();
        await Task.Delay(100);
        Motor.Dispose();
    }
}
