using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using Microsoft.UI.Input;
using Windows.ApplicationModel.DataTransfer;

namespace Gjoremal;

/// <summary>
/// Hele vinduet under tittellinja: lista med toppen, det som er åpnet over den, og boblen nederst. Tar imot taster, tale og
/// lenker, og tegner på nytt når motoren melder fra.
/// </summary>
internal sealed partial class Skall : UserControl, ITaleskjerm
{
    /// <summary>Det eneste skallet i appen. Null før vinduet er laget.</summary>
    public static Skall? Felles { get; private set; }

    private readonly Grid _rot = new() { Background = Ui.Flate };
    private readonly Grid _aapnet = new() { Visibility = Visibility.Collapsed, Background = Ui.Flate };
    private readonly Border _knapperad = new() { Background = Ui.Topp, Padding = new Thickness(Ui.Marg, 6, Ui.Marg, 11) };
    private readonly Border _flate = new();
    private readonly Boble _boble = new() { HorizontalAlignment = HorizontalAlignment.Center };
    private readonly AngreBoble _taleboble = new() { HorizontalAlignment = HorizontalAlignment.Center };
    private readonly Grid _feiring = new() { IsHitTestVisible = false };
    private readonly Stack<Side> _sider = new();
    private readonly Listeside _liste;
    private readonly Sanntid? _sanntid;
    private readonly HashSet<string> _haker = new();
    private bool _tegnes, _listaErGammel;
    private DateTime _hentet = DateTime.UtcNow;
    private (string Tekst, DateTime Til, (string, string?, Action)[] Knapper)? _beskjed;
    private (string Tale, DateTime Naar)? _hort;
    private object? _hortFor;
    private string? _lenkeVenter;
    private Gjoreliste.Core.Feilbanner? _feil;
    private HandleFeil? _handleFeil;

    public Skall(Motor motor)
    {
        Felles = this;
        Motor = motor;
        IsTabStop = true;
        UseSystemFocusVisuals = false;
        Kommandoer = Tale.Lag(motor, this);
        Mikrofon = LagMikrofon();
        _liste = new Listeside(this);

        _aapnet.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        _aapnet.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        Grid.SetRow(_flate, 1);
        Ui.Fyll(_aapnet, _knapperad, _flate);
        StackPanel bobler = Ui.Kolonne(8, _taleboble, _boble);
        bobler.Margin = new Thickness(16, 0, 16, 18);
        bobler.VerticalAlignment = VerticalAlignment.Bottom;
        Ui.Fyll(_rot, _liste, _aapnet, bobler, _feiring);
        Content = _rot;

        PreviewKeyDown += Tastet;
        AllowDrop = true;
        DragOver += (_, e) =>
        {
            if (!e.DataView.Contains(StandardDataFormats.Text) && !e.DataView.Contains(StandardDataFormats.WebLink)) return;
            e.AcceptedOperation = DataPackageOperation.Copy;
            e.DragUIOverride.Caption = "Lag en oppgave";
        };
        Drop += async (_, e) => await Slipp(e.DataView);

        motor.AngreHoldes = () => MikrofonIBruk;
        motor.Endret += Bestill;
        motor.Handle.Endret += Bestill;
        motor.Feiring += f => VisFeiring(f.Tekst, f.Poeng);
        motor.SiKlar += id => _nettoppKlar.Add(id);
        if (!Program.Prove && Appvert.Supabase is SupabaseKlient k)
        {
            _sanntid = new Sanntid(k.TilgangEllerNullAsync, "gjoremal-windows", Motor.LiveTabeller.Select(t => new SanntidTabell(t)), Logg.Info);
            _sanntid.Endret += t => Appvert.PaaVinduet("Sanntid", () => motor.MeldEndring(t));
            _sanntid.Start();
        }
        _varsler = Program.Prove ? null : new Varsler(motor, id => AapneOppgave(id));

        DispatcherQueueTimer tikk = DispatcherQueue.CreateTimer();
        tikk.Interval = TimeSpan.FromSeconds(30);
        tikk.Tick += (_, _) => Kjor("Gjøremål", () => motor.TikkAsync(_sanntid?.Tilkoblet == true));
        tikk.Start();
        Appvert.VinduetVises += (_, _) => Framme();
        Loaded += ForstVist;
        Bestill();
    }

    private readonly Varsler? _varsler;
    private readonly HashSet<string> _nettoppKlar = new();

    public Motor Motor { get; }
    public Talekommandoer Kommandoer { get; }
    public Stemmeknapp Mikrofon { get; }
    public Listeside Liste => _liste;
    public Side? Oppe => _sider.Count > 0 ? _sider.Peek() : null;
    /// <summary>«Claude er ferdig med oppgaven» akkurat nå: valgene kommer inn ett og ett. Svarer sant én gang.</summary>
    public bool NettoppKlar(string id) => _nettoppKlar.Remove(id);
    /// <summary>Oppgaver som er huket av, men som står litt før de lukkes.</summary>
    public bool ErHaket(string id) => _haker.Contains(id);
    public bool ErOpptatt => _haker.Count > 0 || Motor.HarVentende || Motor.Sender || MikrofonIBruk || Oppe is OppgaveSide or NySide or ClaudeSide;

    private bool MikrofonIBruk => Mikrofon.Arbeider || _mikrofonOppe?.Arbeider == true;

    /// <summary>Gjør noe som tar tid. Feil havner i banneret.</summary>
    public static async void Kjor(string sted, Func<Task> gjor)
    {
        try { await gjor(); }
        catch (OperationCanceledException) { }
        catch (Exception feil) { Feilbanner.Vis(sted, feil); }
    }

    private void ForstVist(object sender, RoutedEventArgs e)
    {
        Loaded -= ForstVist;
        if (Appvert.Vindu is Window v)
            v.Activated += (_, a) => { if (a.WindowActivationState == WindowActivationState.Deactivated) Motor.MerkSidenSistSett(); };
        Focus(FocusState.Programmatic);
        Kjor("Henting av oppgavene", async () =>
        {
            await Motor.HentFramAsync();
            await Motor.Handle.LastAsync(alt: true);
            if (_lenkeVenter is string id) AapneOppgave(id, sistForsok: true);
        });
    }

    private void Framme()
    {
        // Windows glemmer tallet når vinduet har vært skjult
        Merke.Glem();
        Bestill();
        if (DateTime.UtcNow - _hentet < TimeSpan.FromSeconds(20)) return;
        _hentet = DateTime.UtcNow;
        _sanntid?.Vekk();
        Kjor("Henting av oppgavene", async () => { await Motor.HentFramAsync(); await Motor.Handle.LastAsync(); });
    }

    public void Hent()
    {
        _hentet = DateTime.UtcNow;
        Kjor("Henting av oppgavene", async () => { await Motor.LastAsync(); await Motor.Handle.LastAsync(alt: true); });
    }

    public void LagreNaa()
    {
        foreach (Side s in _sider) s.Lagre();
        // Det som er huket av, men fortsatt står og viser haken
        foreach (string id in _haker.ToList()) HakFerdig(id);
        Motor.SkrivNaa();
    }

    public async Task AvsluttAsync()
    {
        LagreNaa();
        await Task.WhenAll(ClaudeSide.Lagring, Motor.GjorFerdigAsync());
        Motor.SkrivNaa();
    }

    // ---- Tegning ----

    /// <summary>Tegner én gang når det som skjer nå, er ferdig.</summary>
    public void Bestill()
    {
        if (_tegnes) return;
        _tegnes = true;
        DispatcherQueue.TryEnqueue(() =>
        {
            _tegnes = false;
            Appvert.Vern("Gjøremål", Tegn);
        });
    }

    private void Tegn()
    {
        if (Oppe is Side s)
        {
            _listaErGammel = true;
            s.Oppdater();
        }
        else
        {
            _listaErGammel = false;
            _liste.Oppdater();
        }
        VisBoble();
        VisFeil();
        Merke.Sett(Motor.Innlogget ? Motor.Merketall : 0);
    }

    private void VisFeil()
    {
        if (!ReferenceEquals(_feil, Motor.Feil))
        {
            _feil = Motor.Feil;
            if (_feil == null) Feilbanner.Skjul("Gjøremål");
            else Feilbanner.Vis("Gjøremål", _feil.Kode, _feil.Tekst, _feil.KanProves ? Motor.ProvIgjenAsync : null);
        }
        if (!ReferenceEquals(_handleFeil, Motor.Handle.Feil))
        {
            if (_handleFeil != null) Feilbanner.Skjul(_handleFeil.Tjeneste);
            _handleFeil = Motor.Handle.Feil;
            if (_handleFeil != null) Feilbanner.Vis(_handleFeil.Tjeneste, _handleFeil.Kode, _handleFeil.Melding, Motor.Handle.ProvIgjenAsync);
        }
    }

    private void VisBoble()
    {
        if (_svarFor is var (motorAngre, handleAngre) && BeskjedStaar && ReferenceEquals(motorAngre, Motor.Angre) && ReferenceEquals(handleAngre, Motor.Handle.Angre))
            _boble.Vis("b", _beskjed!.Value.Tekst, _beskjed.Value.Knapper);
        else if (Motor.Angre is { } a)
        {
            // Kom endringen av noe som ble sagt, står det som ble hørt
            if (_hort is var (tale, naar) && DateTime.UtcNow - naar < TimeSpan.FromSeconds(3) && _hortFor == null) _hortFor = a;
            bool sagt = ReferenceEquals(_hortFor, a);
            string tekst = sagt && !a.Tydelig ? "Hørte «" + _hort!.Value.Tale + "»" : a.Tekst.TrimEnd('.');
            _boble.Vis("a" + a.GetHashCode(), tekst, ("Angre", null, () => Motor.AngreSiste()));
        }
        else if (Motor.Handle.Angre is { } h)
            _boble.Vis("h" + h.Vare.Id + h.Slettet, "«" + h.Vare.Navn + "» er " + (h.Slettet ? "slettet" : "handlet"), ("Angre", null, () => Motor.Handle.AngreSiste()));
        else if (BeskjedStaar && _beskjed is var (t, _, knapper)) _boble.Vis("b", t, knapper);
        else if (Motor.Sporsmal is { } q)
            _boble.Vis("q", q.Tekst, ("Ja", "ja", () => Motor.Svar(true)), ("Nei", "nei", () => Motor.Svar(false)), ("Lukk", "lukk", Motor.LukkSporsmal));
        else _boble.Vis(null, "");
    }

    /// <summary>En kort beskjed nederst, som går bort av seg selv.</summary>
    public void Melding(string tekst, double sekunder = 4, params (string, string?, Action)[] knapper)
    {
        _beskjed = (tekst, DateTime.UtcNow.AddSeconds(sekunder), knapper);
        _svarFor = null;
        VisBoble();
        void Skjul()
        {
            VisBoble();
            if (BeskjedHoldes) Bevegelse.Om(1, Skjul);
        }
        Bevegelse.Om(sekunder + 0.05, Skjul);
    }

    /// <summary>Svaret på noe som ble sagt, står foran en eldre angre-boble, men aldri foran en ny.</summary>
    private (object? Motor, object? Handle)? _svarFor;

    private Action? BeskjedAngre => _beskjed?.Knapper.FirstOrDefault(k => k.Item1 == "Angre").Item3;
    /// <summary>Kan beskjeden angres, står den så lenge mikrofonen er i bruk.</summary>
    private bool BeskjedHoldes => BeskjedAngre != null && MikrofonIBruk;
    private bool BeskjedStaar => _beskjed is var (_, til, _) && (til > DateTime.UtcNow || BeskjedHoldes);

    /// <summary>Angrer det boblen viser. Falsk når det ikke er noe å angre.</summary>
    private bool Angre()
    {
        if (Motor.AngreSiste()) return true;
        if (!BeskjedStaar || BeskjedAngre is not Action a) return false;
        _beskjed = null;
        a();
        VisBoble();
        return true;
    }

    /// <summary>Stor grønn feiring midt i vinduet: noen trykket på en knapp hjemme.</summary>
    private void VisFeiring(string tekst, int poeng)
    {
        StackPanel p = Ui.Kolonne(4, Ui.T("+" + poeng, 64, Ui.Hvit, fet: true).Plass(HorizontalAlignment.Center), Ui.T(tekst, 18, Ui.Hvit).Plass(HorizontalAlignment.Center));
        var kort = new Border { Background = Ui.Aksent, CornerRadius = new CornerRadius(20), Padding = new Thickness(44, 24, 44, 30), Child = p }.Plass(HorizontalAlignment.Center);
        _feiring.Children.Add(kort);
        Bevegelse.Sprett(kort);
        Konfetti.Slipp(_feiring);
        Bevegelse.Om(_feiring.Children.OfType<Border>().Count() > 1 ? 0.45 : 1.2, () => _feiring.Children.Remove(kort));
    }

    public void SlippKonfetti() => Konfetti.Slipp(_feiring);

    // ---- Sidene ----

    private Stemmeknapp LagMikrofon()
    {
        var m = new Stemmeknapp { Boble = _taleboble, Kommandoer = Kommandoer, AapneInnstillinger = () => Aapne(new InnstillingerSide(this, "stemme")), VerticalAlignment = VerticalAlignment.Center };
        m.Hort += Hort;
        return m;
    }

    private Stemmeknapp? _mikrofonOppe;
    private Stemmeknapp MikrofonOppe => _mikrofonOppe ??= LagMikrofon();

    public void Aapne(Side side)
    {
        foreach (Side s in _sider) s.Lagre();
        _sider.Push(side);
        VisOppe(inn: true);
    }

    /// <summary>Lukker det som er åpnet, og viser det som lå under, der det var.</summary>
    public void Tilbake()
    {
        if (_sider.Count == 0) return;
        Side s = _sider.Pop();
        s.Lagre();
        s.Lukket();
        VisOppe(inn: false);
    }

    public void TilLista()
    {
        while (_sider.Count > 0) Tilbake();
    }

    private void VisOppe(bool inn)
    {
        if (Oppe is not Side s)
        {
            _flate.Child = null;
            _knapperad.Child = null;
            _aapnet.Visibility = Visibility.Collapsed;
            _liste.Visibility = Visibility.Visible;
            if (_listaErGammel) Bestill();
            _liste.FokusTilbake();
            return;
        }
        string under = _sider.Count > 1 ? _sider.ElementAt(1).Navn : _liste.Navn;
        Button tilbake = Ui.Knapp(under, Tilbake, "tilbake", Stil.Topp, "Tilbake (Esc)");
        tilbake.Navn("Tilbake til " + under);
        Flytpanel knapper = Ui.Flyt(new UIElement[] { tilbake }.Concat(s.Knapper).ToArray());
        if (Program.Prove) knapper.Children.Add(Provemerke().Med(0, 4));
        _knapperad.Child = Ui.Kolonner("*a", 10, knapper, Ui.Laan(MikrofonOppe));
        _flate.Child = s.Innhold;
        _aapnet.Visibility = Visibility.Visible;
        _liste.Visibility = Visibility.Collapsed;
        s.Oppdater();
        if (inn) Bevegelse.Inn(_flate, 6);
        Focus(FocusState.Programmatic);
        s.Vist();
    }

    public static Border Provemerke() => new()
    {
        Background = Ui.Oransje, CornerRadius = new CornerRadius(4), Padding = new Thickness(7, 2, 7, 3), VerticalAlignment = VerticalAlignment.Center,
        Child = Ui.T("Prøvedata", 11, Ui.P(0x2A1C05), fet: true),
    };

    public void AapneOppgave(string id, bool sistForsok = false)
    {
        if (Motor.Finn(id) == null)
        {
            _lenkeVenter = sistForsok ? null : id;
            if (sistForsok) Melding("Fant ikke oppgaven. Den kan være slettet.");
            else if (Motor.Innlogget && !Motor.Laster && Motor.Oppgaver.Count > 0) Kjor("Henting av oppgavene", async () => { await Motor.LastAsync(); AapneOppgave(id, true); });
            return;
        }
        _lenkeVenter = null;
        if (Oppe?.OppgaveId == id) return;
        Aapne(new OppgaveSide(this, id));
    }

    [GeneratedRegex(@"(?<![\w-])gjoreliste://task/([A-Za-z0-9_.~%-]{1,200})/?(?=[\s""]|$)", RegexOptions.CultureInvariant)]
    private static partial Regex Lenkemonster();

    /// <summary>
    /// gjoreliste://task/ID fra Brev eller kommandolinja. Alt annet overses. En lenke kan bare åpne en oppgave, aldri endre noe.
    /// </summary>
    public void AapneLenke(string linje)
    {
        if (Lenkemonster().Match(linje) is not { Success: true } m || !Uri.TryCreate("gjoreliste://task/" + m.Groups[1].Value, UriKind.Absolute, out Uri? u)) return;
        if (Lenker.OppgaveFra(u) is string id) AapneOppgave(id);
    }

    /// <summary>Åpner en nettside, en e-post eller en annen app. Bare lenker motoren har laget eller godkjent.</summary>
    public void AapneUt(Uri? u)
    {
        if (u == null) return;
        if (Program.Prove)
        {
            Melding("Prøvemodus åpner ikke " + u.Scheme + "-lenker.");
            return;
        }
        Kjor("Åpne " + (u.Scheme is "http" or "https" ? u.Host : u.Scheme), async () =>
        {
            if (!await Windows.System.Launcher.LaunchUriAsync(u)) throw new NorskFeil("Windows fant ingen app som kan åpne " + u.Scheme + "-lenken.");
        });
    }

    // ---- Det Tor gjør med en oppgave ----

    /// <summary>Huker av: raden står litt med haken på, så lukkes oppgaven.</summary>
    public void Kryss(string id)
    {
        if (Motor.Finn(id) is not { Apen: true } || !_haker.Add(id)) return;
        Bestill();
        Bevegelse.Om(Bevegelse.Paa ? 0.9 : 0.2, () => HakFerdig(id));
    }

    private void HakFerdig(string id)
    {
        if (!_haker.Remove(id)) return;
        Motor.Fullfor(id);
        Bestill();
    }

    /// <summary>«Gjort» i den åpnede oppgaven: tilbake til lista, der tallet går opp.</summary>
    public void KryssOgTilbake(string id)
    {
        if (Oppe?.OppgaveId == id) Tilbake();
        Kryss(id);
    }

    /// <summary>Gjør noe som tar oppgaven ut av lista, og går tilbake hvis den er åpen.</summary>
    public void Bort(string id, Action gjor)
    {
        bool varOppe = Oppe?.OppgaveId == id;
        if (varOppe) Oppe!.Lagre();
        _haker.Remove(id);
        gjor();
        if (varOppe) Tilbake();
    }

    private async Task Slipp(DataPackageView v)
    {
        try
        {
            string? lenke = v.Contains(StandardDataFormats.WebLink) ? (await v.GetWebLinkAsync()).ToString() : null;
            string tekst = v.Contains(StandardDataFormats.Text) ? (await v.GetTextAsync()).Trim() : "";
            string[] linjer = tekst.Split('\n', 2);
            string tittel = linjer[0].Trim().Length > 0 && linjer[0].Trim() != lenke ? linjer[0].Trim() : lenke ?? "";
            if (tittel.Length > 0) Motor.NyDelt(tittel, lenke, linjer.Length > 1 ? linjer[1].Trim() : null);
        }
        catch (Exception feil) { Feilbanner.Vis("Slipp på vinduet", feil); }
    }

    // ---- Tale ----

    private void Hort(string tale)
    {
        _hort = (tale.Trim().TrimEnd('.', '!', '?'), DateTime.UtcNow);
        _hortFor = null;
        // Kommandoer uten noe å angre viser bare hva som ble hørt
        Bevegelse.Om(0.4, () => { if (_hort is var (t, naar) && _hortFor == null && DateTime.UtcNow - naar < TimeSpan.FromSeconds(3) && !BeskjedStaar) Melding("Hørte «" + t + "»", 2.5); });
    }

    /// <summary>Som om det ble sagt. Brukes i prøvemodus, så tale kan prøves uten mikrofon.</summary>
    public async Task SiAsync(string tale)
    {
        Hort(tale);
        await Kommandoer.UtforAsync(tale);
    }

    string? ITaleskjerm.Valgt => Oppe != null ? Oppe.OppgaveId : _liste.Valgt;
    void ITaleskjerm.VelgNeste() { TilLista(); _liste.Velg(1); }
    void ITaleskjerm.VelgForrige() { TilLista(); _liste.Velg(-1); }
    void ITaleskjerm.VisListe(string liste) => VisListe(liste);
    void ITaleskjerm.Sok(string tekst)
    {
        string? varOppe = Oppe?.OppgaveId;
        TilLista();
        _liste.Sok(tekst);
        // «Finn …» mens en oppgave er åpen: si hva som skjedde, og gi veien tilbake
        if (varOppe != null) Melding("Søker etter «" + tekst + "»", 6, ("Angre", null, () => { _liste.Sok(""); AapneOppgave(varOppe); }));
    }
    bool ITaleskjerm.Angre() => Oppe is SorteringSide s && s.AngreSist() || Angre();
    void ITaleskjerm.Innstillinger() => AapneInnstillinger();
    void ITaleskjerm.Avbryt() { if (Oppe != null) Tilbake(); else _liste.FjernValg(); }
    void ITaleskjerm.Si(string beskjed)
    {
        Melding(_hort is var (t, naar) && DateTime.UtcNow - naar < TimeSpan.FromSeconds(30) ? "Hørte «" + t + "». " + beskjed : beskjed, 5);
        _svarFor = (Motor.Angre, Motor.Handle.Angre);
        VisBoble();
    }

    public void VisListe(string liste)
    {
        TilLista();
        _liste.Vis(liste);
    }

    public void AapneInnstillinger() { if (Oppe is not InnstillingerSide) Aapne(new InnstillingerSide(this)); }
    public void AapneNy() { if (Oppe is not NySide) Aapne(new NySide(this)); }
    public void AapneSortering() { if (Oppe is not SorteringSide && Motor.SorteringsListe().Count > 0) Aapne(new SorteringSide(this)); }

    // ---- Taster ----

    private static bool Nede(VirtualKey k) => (InputKeyboardSource.GetKeyStateForCurrentThread(k) & Windows.UI.Core.CoreVirtualKeyStates.Down) != 0;

    private void Tastet(object sender, KeyRoutedEventArgs e)
    {
        bool ctrl = Nede(VirtualKey.Control), skift = Nede(VirtualKey.Shift), alt = Nede(VirtualKey.Menu);
        object? fokus = FocusManager.GetFocusedElement(XamlRoot);
        bool iFelt = fokus is TextBox or PasswordBox;
        // AltGr er Ctrl+Alt på norske tastaturer. I et felt er det et tegn, aldri en hurtigtast
        if (iFelt && ctrl && alt) return;
        e.Handled = Oppe?.Tast(e.Key, ctrl, skift, alt, iFelt) == true || Hurtigtast(e.Key, ctrl, skift, alt, iFelt, fokus);
    }

    private bool Hurtigtast(VirtualKey k, bool ctrl, bool skift, bool alt, bool iFelt, object? fokus)
    {
        string? id = Oppe != null ? Oppe.OppgaveId : _liste.Valgt;
        Oppgave? t = Motor.Finn(id);
        if (ctrl && !alt)
        {
            switch (k)
            {
                case VirtualKey.N when !skift: AapneNy(); return true;
                case VirtualKey.S when skift: AapneSortering(); return true;
                case VirtualKey.M: Kjor("Stemme", (Oppe == null ? Mikrofon : MikrofonOppe).TrykkAsync); return true;
                case VirtualKey.Z when !iFelt:
                    return Angre();
                case VirtualKey.Enter when t is { Apen: true }: KryssOgTilbake(t.Id); return true;
                case VirtualKey.T when t is { Apen: true }: Bort(t.Id, () => Motor.IkkeNaa(t.Id)); return true;
                case VirtualKey.R: Hent(); return true;
                case VirtualKey.F: TilLista(); _liste.FokusSok(); return true;
                case (VirtualKey)188: AapneInnstillinger(); return true;
                case >= VirtualKey.Number1 and <= VirtualKey.Number7 when !skift: VisListe(Listeside.Lister[k - VirtualKey.Number1]); return true;
            }
            return false;
        }
        if (ctrl && alt)
        {
            if (t == null || k is not (VirtualKey.Up or VirtualKey.Down)) return false;
            if (k == VirtualKey.Up) Motor.Hev(t.Id); else Motor.Demp(t.Id);
            return true;
        }
        if (alt) return false;
        switch (k)
        {
            case VirtualKey.F5: Hent(); return true;
            case VirtualKey.Escape:
                if (Oppe != null) Tilbake(); else _liste.FjernValg();
                return true;
            case VirtualKey.Delete when !iFelt && t is { Apen: true }: Bort(t.Id, () => Motor.Stryk(t.Id)); return true;
            case VirtualKey.Down or VirtualKey.Up when Oppe == null && (!iFelt || k == VirtualKey.Down) && fokus is not (ComboBox or MenuFlyoutItem):
                return _liste.Velg(k == VirtualKey.Down ? 1 : -1);
            case VirtualKey.Enter when Oppe == null && t != null && fokus is Oppgaverad: AapneOppgave(t.Id); return true;
        }
        return false;
    }
}

/// <summary>Grønn konfetti over vinduet i et par sekunder. Ingenting når animasjoner er av.</summary>
internal static class Konfetti
{
    public static void Slipp(Panel over)
    {
        if (!Bevegelse.Paa || over.ActualWidth < 10) return;
        double b = over.ActualWidth, h = over.ActualHeight;
        var lerret = new Canvas { IsHitTestVisible = false };
        SolidColorBrush[] farger = { Ui.Lys, Ui.Topptekst, Ui.Hvit, Ui.Aksent, Ui.P(0xF5D76E) };
        var r = Random.Shared;
        var biter = Enumerable.Range(0, 70).Select(i =>
        {
            var flytt = new CompositeTransform();
            var e = new Border { Width = 6 + r.Next(5), Height = 9 + r.Next(6), CornerRadius = new CornerRadius(2), Background = farger[i % farger.Length], RenderTransform = flytt };
            lerret.Children.Add(e);
            return (E: e, F: flytt, X: r.NextDouble() * b, Fart: 0.6 + r.NextDouble() * 0.7, Sving: 20 + r.NextDouble() * 50, Fase: r.NextDouble() * 6);
        }).ToList();
        over.Children.Add(lerret);
        var klokke = System.Diagnostics.Stopwatch.StartNew();
        void Steg(object? s, object e)
        {
            double t = klokke.ElapsedMilliseconds / 2600.0;
            if (t >= 1)
            {
                CompositionTarget.Rendering -= Steg;
                over.Children.Remove(lerret);
                return;
            }
            foreach (var p in biter)
            {
                (p.F.TranslateX, p.F.TranslateY, p.F.Rotation) = (p.X + Math.Sin(t * 9 + p.Fase) * p.Sving, -30 + t * t * p.Fart * h * 1.4 + t * 60, t * 720 * p.Fart);
                p.E.Opacity = Math.Min(1, (1 - t) * 3);
            }
        }
        CompositionTarget.Rendering += Steg;
    }
}
