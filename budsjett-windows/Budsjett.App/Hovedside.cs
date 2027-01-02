using System.ComponentModel;
using Budsjett.Win.Sider;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Input;
using Windows.System;
using Windows.UI.Core;

namespace Budsjett.Win
{
    /// <summary>
    /// Alt under tittellinja: siden som vises, sidene bak den, bobla nederst, innloggingen, hurtigtastene og stemmen.
    /// Ingen venstremeny: tittelen er menyen til alle sidene og kontoene.
    /// </summary>
    internal sealed partial class Hovedside : Grid
    {
        private readonly Grid _plass = new Grid();
        private readonly StackPanel _bunn;
        private readonly Border _valgpanel;
        private readonly Dictionary<string, Skjerm> _hovedsider = new Dictionary<string, Skjerm>();
        private readonly List<Skjerm> _stabel = new List<Skjerm>();
        private readonly Sidemeny _meny;
        private Innloggingsskjerm? _innlogging;

        public Hovedside(Lager lager, Budsjett.Core.Pc.PcKlient? pc = null)
        {
            Lager = lager;
            Pc = pc;
            _meny = new Sidemeny(lager);
            Children.Add(_plass);

            Boble = new AngreBoble { HorizontalAlignment = HorizontalAlignment.Center };
            _valgpanel = new Border { Visibility = Visibility.Collapsed, HorizontalAlignment = HorizontalAlignment.Center };
            _bunn = Ui.Stabel(8, _valgpanel, Boble);
            _bunn.VerticalAlignment = VerticalAlignment.Bottom;
            _bunn.Margin = new Thickness(16, 0, 16, 18);
            Children.Add(_bunn);

            Stemme = new Stemmeknapp { Boble = Boble, Kommandoer = new Talekommandoer().Fritekst(TaleAsync), AapneInnstillinger = () => AapneInnstillinger("stemme") };
            lager.AngreHoldes = () => Stemme.Arbeider;

            lager.PropertyChanged += Lager_Endret;
            lager.FeilOppstod += Lager_Feil;
            _meny.PropertyChanged += (_, _) => _stabel.LastOrDefault()?.Oppfrisk();
            LagTaster();
            KeyDown += Tast_Ned;
            PointerPressed += (_, e) =>
            {
                if (e.GetCurrentPoint(this).Properties.IsXButton1Pressed && _stabel.Count > 1)
                {
                    e.Handled = true;
                    Lager.Kjor(TilbakeAsync);
                }
            };

            string side = lager.Innstillinger.Side ?? "budsjett";
            VisHovedside(side.StartsWith("konto:", StringComparison.Ordinal) && lager.Kontoer.All(k => "konto:" + k.Id != side) ? "budsjett" : side);
            VisInnlogging();
            StartPc();
        }

        public Lager Lager { get; }
        public AngreBoble Boble { get; }
        public Stemmeknapp Stemme { get; }
        public Skjerm Oeverst => _stabel[^1];

        /// <summary>Nye skjemaer Tor har gått fra uten å lagre eller avbryte. De ligger klare neste gang.</summary>
        public Dictionary<string, object> Kladder { get; } = new Dictionary<string, object>();

        public bool HarKladd => Kladder.Count > 0 || _stabel.Any(s => s.HarKladd);

        public async Task StartAsync()
        {
            if (Lager.Innlogget)
            {
                await SporPcAsync();
                await _meny.LastAsync();
            }
        }

        // ---- Sidene ----

        private Skjerm LagHovedside(string rot) => rot switch
        {
            "gjennomgang" => new GjennomgangSkjerm(this),
            "alle" => new TransaksjonerSkjerm(this, null),
            "plan" => new PlanSkjerm(this),
            _ when rot.StartsWith("konto:", StringComparison.Ordinal) => new TransaksjonerSkjerm(this, rot[6..]),
            _ => new BudsjettSkjerm(this),
        };

        private static string Kjent(string rot) =>
            rot is "gjennomgang" or "alle" or "plan" || rot.StartsWith("konto:", StringComparison.Ordinal) ? rot : "budsjett";

        /// <summary>Går til en hovedside. Det som er åpent over, lagres og lukkes først.</summary>
        public async Task GaaTilAsync(string rot)
        {
            while (_stabel.Count > 1)
            {
                if (!await TilbakeInternAsync())
                {
                    return;
                }
            }
            VisHovedside(rot);
        }

        public void GaaTil(string rot) => Lager.Kjor(() => GaaTilAsync(rot));

        private void VisHovedside(string rot)
        {
            rot = Kjent(rot);
            if (!_hovedsider.TryGetValue(rot, out Skjerm? s))
            {
                _hovedsider[rot] = s = LagHovedside(rot);
                _plass.Children.Add(s);
            }
            // En konto han har gått fra, trenger ikke hentes på nytt hver gang noe endres
            foreach (string gammel in _hovedsider.Keys.Where(k => k != rot && k.StartsWith("konto:", StringComparison.Ordinal)).ToList())
            {
                Fjern(_hovedsider[gammel]);
                _hovedsider.Remove(gammel);
            }
            _stabel.Clear();
            _stabel.Add(s);
            if (Lager.Innstillinger.Side != rot)
            {
                Lager.Innstillinger.Side = rot;
                Lager.LagreInnstillinger();
            }
            VisOeverst(framover: true);
        }

        /// <summary>Åpner en side over den som vises. Den fyller vinduet, med «← navnet» øverst til venstre.</summary>
        public T Aapne<T>(T s) where T : Skjerm
        {
            s.Tilbake = _innlogging == null ? Oeverst.Navn : _stabel[0].Navn;
            _plass.Children.Add(s);
            _stabel.Add(s);
            VisOeverst(framover: true);
            return s;
        }

        private void VisOeverst(bool framover)
        {
            Skjerm s = Oeverst;
            foreach (UIElement e in _plass.Children)
            {
                e.Visibility = ReferenceEquals(e, _innlogging) || ReferenceEquals(e, _laas) || (ReferenceEquals(e, s) && _laas == null)
                    ? Visibility.Visible : Visibility.Collapsed;
            }
            foreach (Skjerm annen in _hovedsider.Values.Concat(_stabel))
            {
                if (ReferenceEquals(annen.Stemmeplass.Child, Stemme))
                {
                    annen.Stemmeplass.Child = null;
                }
            }
            s.Stemmeplass.Child = Stemme;
            s.TegnNaa();
            s.Vist();
            if (framover)
            {
                Animasjon.TonInn(s, 6, 160);
            }
            DispatcherQueue.TryEnqueue(() => Appvert.Vern("Fokus", () => FokuserSiden(s)));
        }

        /// <summary>Uten fokus i siden virker ikke Esc og de andre tastene.</summary>
        private void FokuserSiden(Skjerm s)
        {
            if (XamlRoot == null || !ReferenceEquals(Oeverst, s) || _innlogging != null || _laas != null)
            {
                return;
            }
            if (FocusManager.GetFocusedElement(XamlRoot) is DependencyObject naa && Ui.ErInni(naa, s))
            {
                return;
            }
            if (Ui.Finn<Button>(s, b => b.IsEnabled && b.IsTabStop) is Button b)
            {
                b.Focus(FocusState.Programmatic);
            }
        }

        /// <summary>Tilbake til siden under, på samme sted i lista. Skjemaer lagres; kan de ikke lagres, blir de stående.</summary>
        public async Task TilbakeAsync() => await TilbakeInternAsync();

        private async Task<bool> TilbakeInternAsync()
        {
            if (_stabel.Count < 2)
            {
                return true;
            }
            Skjerm s = Oeverst;
            if (!await s.LukkAsync())
            {
                return false;
            }
            Lukk(s);
            return true;
        }

        /// <summary>Lukker siden uten å spørre den (den er lagret, slettet eller avbrutt).</summary>
        public void Lukk(Skjerm s)
        {
            int nr = _stabel.IndexOf(s);
            if (nr < 1)
            {
                return;
            }
            bool overst = nr == _stabel.Count - 1;
            _stabel.RemoveAt(nr);
            Fjern(s);
            if (overst)
            {
                VisOeverst(framover: false);
            }
        }

        private void Fjern(Skjerm s)
        {
            if (ReferenceEquals(s.Stemmeplass.Child, Stemme))
            {
                s.Stemmeplass.Child = null;
            }
            s.Rydd();
            _plass.Children.Remove(s);
        }

        // ---- Snarveier til sidene ----

        public void AapneKategori(string id)
        {
            if (Oeverst is KategoriSkjerm k && k.KategoriId == id)
            {
                return;
            }
            Aapne(new KategoriSkjerm(this, id));
        }

        public void AapneTransaksjon(TransaksjonsSkjema skjema) => Aapne(new TransaksjonSkjerm(this, skjema));

        public void NyTransaksjon()
        {
            if (_stabel.Any(s => s is TransaksjonSkjerm { ErNy: true }))
            {
                return;
            }
            string? konto = (_stabel[0] as TransaksjonerSkjerm)?.KontoId;
            bool kladd = Kladder.Remove("transaksjon", out object? k);
            AapneTransaksjon(kladd ? (TransaksjonsSkjema)k! : new TransaksjonsSkjema(Lager, null, konto));
        }

        public void AapneInnstillinger(string fane = "banker")
        {
            if (_stabel.OfType<InnstillingerSkjerm>().FirstOrDefault() is InnstillingerSkjerm finnes)
            {
                if (ReferenceEquals(finnes, Oeverst))
                {
                    finnes.Velg(fane);
                    return;
                }
            }
            Aapne(new InnstillingerSkjerm(this, fane));
        }

        public void AapneFramover() => Aapne(new FramoverSkjerm(this));

        public void AapneInntekter() => Aapne(new InntekterSkjerm(this, Lager.Maned));

        // ---- Tittelen og menyen ----

        /// <summary>Dagen i små bokstaver, og sidenavnet i serif som meny.</summary>
        public UIElement Tittel(Skjerm s)
        {
            DateTime naa = Dato.Norsk(Lager.Naa);
            var norsk = System.Globalization.CultureInfo.GetCultureInfo("nb-NO");
            TextBlock dag = Ui.Tekst(naa.ToString("dddd · MMMM", norsk) + " · " + s.Navn.ToLower(norsk), 12, Ui.Topptekst);
            dag.CharacterSpacing = 60;
            TextBlock navn = Ui.Overskrift(s.Navn, 32, Ui.Topptekst);
            var knapp = new Button
            {
                Content = Ui.Rad(10, navn, new FontIcon { Glyph = "\uE70D", FontSize = 14, Foreground = Ui.Topptekst, Margin = new Thickness(0, 8, 0, 0) }),
                Background = Ui.Gjennomsiktig,
                BorderThickness = new Thickness(0),
                Padding = new Thickness(2, 0, 8, 2),
                Margin = new Thickness(-2, 0, 0, 0),
            };
            Ui.Navn(knapp, s.Navn + ", meny", "Alle sidene og kontoene");
            knapp.Click += (_, _) => Sidevalg(s).ShowAt(knapp);
            return Ui.Stabel(0, dag, knapp);
        }

        private MenuFlyout Sidevalg(Skjerm s)
        {
            MenuFlyout m = Ui.Meny();
            void Side(string rot, string navn, string glyf, string? tall)
            {
                MenuFlyoutItem p = Ui.Punkt(navn, () => GaaTil(rot), glyf, tall);
                if (s.Rot == rot)
                {
                    p.FontWeight = Microsoft.UI.Text.FontWeights.SemiBold;
                    p.Foreground = Ui.Lenke;
                }
                m.Items.Add(p);
            }
            void Tittel(string tekst, string? tall)
            {
                m.Items.Add(new MenuFlyoutSeparator());
                m.Items.Add(new MenuFlyoutItem { Text = tekst, IsEnabled = false, KeyboardAcceleratorTextOverride = tall ?? "" });
            }
            Side("budsjett", "Budsjett", "\uE80A", null);
            Side("gjennomgang", "Til gjennomgang", "\uE8F1", _meny.TilGjennomgang > 0 ? _meny.TilGjennomgang.ToString() : null);
            Side("alle", "Alle transaksjoner", "\uE8FD", null);
            Side("plan", "Plan", "\uE9D2", null);
            m.Items.Add(new MenuFlyoutSeparator());
            m.Items.Add(Ui.Punkt("Framover", AapneFramover, "\uE787"));
            m.Items.Add(Ui.Punkt("Inntekter", AapneInntekter, "\uE8C7"));
            foreach (Kontoseksjon del in _meny.Seksjoner)
            {
                Tittel(del.Tittel, del.Sum);
                foreach (Konto k in del.Kontoer)
                {
                    Side("konto:" + k.Id, k.Navn, Kontoikon(k.Type), Fmt.Kolonne(k.Saldo));
                }
            }
            if (_meny.Nettoformue is string netto)
            {
                m.Items.Add(new MenuFlyoutSeparator());
                m.Items.Add(Ui.Punkt("Nettoformue", () => Lager.Kjor(async () =>
                {
                    await GaaTilAsync("plan");
                    (Oeverst as PlanSkjerm)?.VisNettoformue();
                }), "\uE825", netto));
                if (_meny.SkjulteTekst is string skjulte)
                {
                    m.Items.Add(Ui.Punkt(skjulte, () => AapneInnstillinger("skjulte"), "\uED1A"));
                }
            }
            m.Items.Add(new MenuFlyoutSeparator());
            m.Items.Add(Ui.Punkt("Koble til bank", () => Aapne(new KobleBankSkjerm(this, null)), "\uE71B"));
            m.Items.Add(Ui.Punkt("Legg til konto for hånd", () => Aapne(new NyKontoSkjerm(this)), "\uE710"));
            m.Items.Add(Ui.Punkt("Innstillinger", () => AapneInnstillinger(), "\uE713", "Ctrl+,"));
            m.Items.Add(Ui.Punkt(OmMetoden.Tittel, () => Aapne(new OmSkjerm(this)), "\uE897"));
            return m;
        }

        public static string Kontoikon(string type) => type switch
        {
            "sparekonto" => "\uE8C7",
            "kredittkort" => "\uE8C7",
            "kontanter" => "\uE825",
            "lan" => "\uE80F",
            _ => "\uE8C7",
        };

        /// <summary>De faste knappene i toppen på hovedsidene, i rekkefølgen fra skissen.</summary>
        public IEnumerable<UIElement?> Toppknapper(bool gjennomgang)
        {
            yield return Ui.Ikonknapp("\uE713", "Innstillinger", () => AapneInnstillinger(), Ui.Topptekst).Med(b => ToolTipService.SetToolTip(b, "Innstillinger (Ctrl+komma)"));
            yield return Ui.Toppknapp(Lager.Synker ? "Henter" : "Hent", () => Lager.Kjor(Lager.SynkAsync), "\uE72C", hjelp: "Hent fra banken nå (Ctrl+Shift+R)", paa: !Lager.Synker);
            // Skjuler seg selv når appen ikke er installert (Tor 30.12.2026: sammen med de andre knappene)
            yield return new OppdateringsKnapp { VerticalAlignment = VerticalAlignment.Center };
            if (gjennomgang)
            {
                int n = _meny.TilGjennomgang;
                yield return Ui.Toppknapp("Til gjennomgang" + (n > 0 ? " " + n : ""), () => GaaTil("gjennomgang"), "\uE8F1", hjelp: "Kjøp som venter på kategori eller godkjenning (Ctrl+2)");
            }
            yield return Ui.Hovedknapp("Ny transaksjon", NyTransaksjon, "\uE710", hjelp: "Før et kjøp eller en inntekt for hånd (Ctrl+N)");
        }

        public string Toppstempel => $"{Lager.Synker}|{_meny.TilGjennomgang}|{Dato.Dag(Lager.Naa)}";

        // ---- Linjene i toppen: innlogging, uten nett og banktilgang ----

        public string Linjestempel(bool rot) => $"{Lager.Innlogget}|{(rot && Pc?.IBruk == true ? HentetLinje().Tekst : "")}|{Lager.FrakobletTekst}|{(rot ? string.Join(",", _meny.Bankvarsler.Select(b => b.Tekst)) : "")}";

        public UIElement? Linjer(bool rot, UIElement? foran)
        {
            Flytpanel p = Ui.Flyt(foran);
            p.Mellomrom = 14;
            if (!Lager.Innlogget)
            {
                p.Children.Add(Ui.Rad(10, Ui.Hovedknapp("Logg inn", () => VisInnlogging(tvungen: true), "\uE8D7"),
                    Ui.Tekst("Du er ikke logget inn. Tallene er fra sist, og det du endrer, venter på PC-en til du logger inn igjen.", 13, Ui.Farge(Fargetone.Oransje))));
            }
            if (Lager.FrakobletTekst is string uten)
            {
                p.Children.Add(Ui.Rad(8, new FontIcon { Glyph = "\uEB55", FontSize = 14, Foreground = Ui.Farge(Fargetone.Oransje) }, Ui.Tekst(uten, 13, Ui.Farge(Fargetone.Oransje))));
            }
            if (rot && Pc?.IBruk == true)
            {
                (string hentet, bool gammel) = HentetLinje();
                _hentetSist = hentet;
                p.Children.Add(Ui.Tekst(hentet, 13, gammel ? Ui.Farge(Fargetone.Oransje) : Ui.Topptekst));
            }
            if (rot)
            {
                foreach (Bankvarsel b in _meny.Bankvarsler)
                {
                    p.Children.Add(Ui.Rad(10, Ui.Tekst(b.Tekst, 13, Ui.Farge(Fargetone.Oransje)),
                        Ui.Toppknapp("Forny", () => Aapne(new KobleBankSkjerm(this, b.Kobling.Bank)), hjelp: "Forny " + b.Kobling.Bank + " med BankID")));
                }
            }
            return p.Children.Count == 0 ? null : p;
        }

        // ---- Innlogging ----

        /// <summary>Midt i vinduet når det ikke finnes noen tall å vise. Ellers en fast linje i toppen.</summary>
        private void VisInnlogging(bool tvungen = false)
        {
            bool vis = !Lager.Innlogget && (tvungen || Lager.Oversikt == null);
            if (vis && _innlogging == null)
            {
                _innlogging = new Innloggingsskjerm(Lager, Lager.Oversikt == null ? null : LukkInnlogging);
                Microsoft.UI.Xaml.Controls.Canvas.SetZIndex(_innlogging, 20);
                _plass.Children.Add(_innlogging);
            }
            else if (!vis && !tvungen)
            {
                LukkInnlogging();
            }
        }

        private void LukkInnlogging()
        {
            if (_innlogging is Innloggingsskjerm s)
            {
                _innlogging = null;
                _plass.Children.Remove(s);
                FokuserSiden(Oeverst);
            }
        }

        // ---- Det motoren sier fra om ----

        private const string Feilsted = "Budsjett";
        private bool _viserTilbud;

        private void Lager_Feil(Feilmelding f)
        {
            // Låst er ikke en feil når låsen alt står over vinduet
            if (Pc != null && f.Kode == "Budsjett på PC-en · låst")
            {
                VisLaas();
                if (_laas != null)
                {
                    Lager.LukkFeil();
                    return;
                }
            }
            Feilbanner.Skjul(Feilsted);
            Feilbanner.Vis(Feilsted, f.Kode, f.Melding, Lager.KanProveIgjen ? Lager.ProvIgjenAsync : null,
                f.Detaljer == null ? null : new InvalidOperationException(f.Detaljer), loggtekst: f.Loggtekst);
        }

        private void Lager_Endret(object? sender, PropertyChangedEventArgs e)
        {
            switch (e.PropertyName)
            {
                case nameof(Lager.Feil) when Lager.Feil == null:
                    Feilbanner.Skjul(Feilsted);
                    break;
                case nameof(Lager.AngreTilbud):
                    VisTilbud();
                    break;
                case nameof(Lager.Innlogget):
                    VisInnlogging();
                    VisLaas();
                    if (!Lager.Innlogget && Lager.Oversikt == null)
                    {
                        Kladder.Clear();
                    }
                    if (Lager.Innlogget)
                    {
                        Lager.Kjor(StartAsync);
                    }
                    Oeverst.Oppfrisk();
                    break;
                case nameof(Lager.Oversikt):
                    if (Lager.Oversikt == null)
                    {
                        Kladder.Clear(); // en annen konto, eller logget ut
                    }
                    if (!Lager.Innlogget)
                    {
                        VisInnlogging();
                    }
                    break;
                case nameof(Lager.FrakobletTekst):
                case nameof(Lager.Synker):
                    Oeverst.Oppfrisk();
                    break;
            }
        }

        /// <summary>Angretilbudet fra motoren i bobla. Kom det av en talt kommando, står det hva som ble hørt.</summary>
        private void VisTilbud()
        {
            if (Lager.AngreTilbud is not AngreTilbud t)
            {
                if (_viserTilbud)
                {
                    _viserTilbud = false;
                    Boble.Skjul();
                }
                return;
            }
            string tekst = t.Tekst;
            if (_hort is string sagt)
            {
                tekst = "Hørte «" + sagt + "» · " + Liten(tekst);
                _taleSvarte = true;
            }
            _viserTilbud = true;
            Boble.Vis(tekst, () =>
            {
                _viserTilbud = false;
                Lager.Angre();
            }, 8, utenAngre: () =>
            {
                // Ble bobla borte fordi Tor begynte å snakke, skal «angre» fortsatt virke
                if (_viserTilbud && !Stemme.Arbeider && ReferenceEquals(Lager.AngreTilbud, t))
                {
                    _viserTilbud = false;
                    Lager.FullforVentende();
                }
            });
        }

        private static string Liten(string s) => s.Length > 1 && char.IsUpper(s[0]) && char.IsLower(s[1]) && !s.Contains(':') ? char.ToLowerInvariant(s[0]) + s[1..] : s;

        /// <summary>En kort beskjed i bobla. Tar ikke bort et angretilbud som står der.</summary>
        public void Si(string tekst, int sekunder = 4)
        {
            if (Lager.AngreTilbud == null)
            {
                Boble.Vis(tekst, null, sekunder);
            }
        }

        // ---- Hurtigtaster ----

        private void LagTaster()
        {
            void Tast(VirtualKey t, VirtualKeyModifiers m, Action gjor)
            {
                var a = new KeyboardAccelerator { Key = t, Modifiers = m };
                a.Invoked += (_, e) =>
                {
                    e.Handled = true;
                    if (_innlogging == null && _laas == null)
                    {
                        Appvert.Vern("Hurtigtast", gjor);
                    }
                };
                KeyboardAccelerators.Add(a);
            }
            KeyboardAcceleratorPlacementMode = KeyboardAcceleratorPlacementMode.Hidden;
            const VirtualKeyModifiers ctrl = VirtualKeyModifiers.Control;
            const VirtualKeyModifiers ctrlShift = VirtualKeyModifiers.Control | VirtualKeyModifiers.Shift;
            Tast(VirtualKey.N, ctrl, NyTransaksjon);
            Tast(VirtualKey.N, ctrlShift, () =>
            {
                if (Oeverst is not PlanlagtSkjerm)
                {
                    Aapne(new PlanlagtSkjerm(this, null));
                }
            });
            Tast(VirtualKey.Left, VirtualKeyModifiers.Menu, () => Lager.Kjor(() => Lager.ByttManed(-1)));
            Tast(VirtualKey.Right, VirtualKeyModifiers.Menu, () => Lager.Kjor(() => Lager.ByttManed(1)));
            Tast(VirtualKey.T, ctrl, () => Lager.Kjor(Lager.GaTilDenneManed));
            Tast(VirtualKey.R, ctrlShift, () => Lager.Kjor(Lager.SynkAsync));
            Tast(VirtualKey.R, ctrl, () => Lager.Kjor(Lager.LastAsync));
            Tast(VirtualKey.F5, VirtualKeyModifiers.None, () => Lager.Kjor(Lager.LastAsync));
            Tast(VirtualKey.Number1, ctrl, () => GaaTil("budsjett"));
            Tast(VirtualKey.Number2, ctrl, () => GaaTil("gjennomgang"));
            Tast(VirtualKey.Number3, ctrl, () => GaaTil("alle"));
            Tast(VirtualKey.Number4, ctrl, () => GaaTil("plan"));
            Tast((VirtualKey)188, ctrl, () => AapneInnstillinger());
            Tast(VirtualKey.M, ctrl, () => Lager.Kjor(Stemme.TrykkAsync));
        }

        private void Tast_Ned(object sender, KeyRoutedEventArgs e)
        {
            if (e.Handled || _innlogging != null || _laas != null)
            {
                return;
            }
            bool Nede(VirtualKey k) => Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(k).HasFlag(CoreVirtualKeyStates.Down);
            bool ctrl = Nede(VirtualKey.Control), shift = Nede(VirtualKey.Shift);
            if (Oeverst.Tast(e.Key, ctrl, shift))
            {
                e.Handled = true;
            }
            else if (e.Key == VirtualKey.Escape)
            {
                e.Handled = true;
                if (_valgpanel.Visibility == Visibility.Visible)
                {
                    LukkValg();
                }
                else
                {
                    Lager.Kjor(TilbakeAsync);
                }
            }
            else if (e.Key == VirtualKey.Z && ctrl && Boble.KanAngre)
            {
                e.Handled = true;
                Boble.Angre();
            }
        }
    }
}
