using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Innstillinger → Regler (Tor 16.12.2026, skisse godkjent): de samme reglene som på iPhone og Mac.
    /// Hver regel er en linje med bryter, navn og sammendrag; trykk, og den foldes ut på stedet.
    /// Endringer lagres av seg selv (litt etter at du sluttet å skrive). Slett gir Angre i bobla.
    /// Regelpakker (f.eks. «Gamle Gmail-filtre») står samlet som én linje, som på iPhone.
    /// </summary>
    public sealed class ReglerSide : UserControl
    {
        private static readonly SolidColorBrush RadBakgrunn = new SolidColorBrush(ColorHelper.FromArgb(255, 0x26, 0x26, 0x28));

        private readonly StackPanel _liste = new StackPanel { Spacing = 6 };
        private readonly TextBlock _status = new TextBlock { Opacity = 0.7, TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };
        private readonly HentKontoer _innlogging = new HentKontoer();
        private readonly Button _nyKnapp;
        private static readonly HashSet<string> _apne = new HashSet<string>();

        /// <summary>Regler laget fra en e-post (Lag regel): e-posten Claude kan spørres om.</summary>
        private static readonly Dictionary<string, MessageSummary> FraEpost = new Dictionary<string, MessageSummary>();

        /// <summary>
        /// «Lag regel» fra en e-post (som Brev Mac): ny regel «Fra inneholder &lt;avsender&gt;» → Arkiver, åpen for
        /// redigering, med «Spør Claude om et mønster» øverst. Den er AV til Tor slår den på, så ingenting skjer
        /// med e-posten før han har sett på den.
        /// </summary>
        public static void NyFraEpost(MessageSummary epost)
        {
            if (!Kontohenting.ErInnlogget)
            {
                return; // Innstillinger viser innloggingen
            }
            Regel ny = Regel.Ny(); // av til Tor slår den på
            ny.Navn = "Fra " + epost.FromDisplay;
            if (ny.Betingelser.FirstOrDefault() is RegelBetingelse b)
            {
                b.Felt = RegelFelt.Fra;
                b.Operator = RegelOperator.Inneholder;
                b.Verdi = epost.FromAddress;
            }
            FraEpost[ny.Id] = epost;
            _apne.Add(ny.Id);
            _ = Regelverk.LagreAsync(ny);
        }
        private string? _redigeres;
        /// <summary>Filtrene (som Brev Mac → Innstillinger → Filtre): egne postkasser i menyen.</summary>
        private readonly StackPanel _filtreDel = new StackPanel { Spacing = 6, Margin = new Thickness(0, 16, 0, 0) };
        private string? _filterRedigeres;

        /// <summary>Bobla nederst i Innstillinger (settes av vinduet).</summary>
        public AngreBoble? Boble { get; set; }

        public ReglerSide()
        {
            var rot = new StackPanel { Spacing = 12 };

            var topp = new Grid();
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            topp.Children.Add(new TextBlock { Text = "Regler", FontSize = 22, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            _nyKnapp = new Button
            {
                Style = (Style)Application.Current.Resources["AccentButtonStyle"],
                Content = Ikontekst("", "Ny regel"),
                VerticalAlignment = VerticalAlignment.Center,
            };
            _nyKnapp.Click += (_, _) => NyRegel();
            Grid.SetColumn(_nyKnapp, 1);
            topp.Children.Add(_nyKnapp);
            rot.Children.Add(topp);

            rot.Children.Add(_innlogging);
            rot.Children.Add(_status);
            rot.Children.Add(_liste);
            rot.Children.Add(_filtreDel);
            rot.Children.Add(new TextBlock
            {
                // Én kort linje, ikke en grå tekstvegg (Tor 21.12.2026)
                Text = "Samme regler som på iPhone og Mac. Den første som passer, gjelder.",
                Opacity = 0.7,
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
            });
            Content = rot;

            EventHandler endret = (_, _) => DispatcherQueue.TryEnqueue(() => { if (_redigeres == null && !VisesAlt()) Bygg(); });
            EventHandler innlogging = (_, _) => DispatcherQueue.TryEnqueue(() => { Bygg(); _ = Regelverk.HentAsync(); });
            EventHandler filtreEndret = (_, _) => DispatcherQueue.TryEnqueue(() => { if (_filterRedigeres == null) ByggFiltre(); });
            Loaded += (_, _) =>
            {
                Filterverk.Endret += filtreEndret;
                ByggFiltre();
                _ = Filterverk.HentAsync();
                Regelverk.Endret += endret;
                Kontohenting.Endret += innlogging;
                Bygg();
                _ = OppdaterAsync();
            };
            Unloaded += (_, _) =>
            {
                foreach (Regellagring l in _lagringer)
                {
                    l.LagreVentende(); // siden lukkes: det som er skrevet, lagres med en gang
                }
                Filterverk.Endret -= filtreEndret;
                Regelverk.Endret -= endret;
                Kontohenting.Endret -= innlogging;
            };
        }

        /// <summary>Henter lista på nytt (når siden vises).</summary>
        public async Task OppdaterAsync()
        {
            string? feil = await Regelverk.HentAsync();
            if (feil != null)
            {
                VisStatus(feil);
            }
        }

        private void VisStatus(string? tekst)
        {
            _status.Text = tekst ?? "";
            _status.Visibility = string.IsNullOrEmpty(tekst) ? Visibility.Collapsed : Visibility.Visible;
        }

        private void Bygg()
        {
            bool inne = Kontohenting.ErInnlogget;
            _innlogging.Visibility = inne ? Visibility.Collapsed : Visibility.Visible;
            _nyKnapp.Visibility = inne ? Visibility.Visible : Visibility.Collapsed;
            _liste.Children.Clear();
            _vist.Clear();
            _lagringer.RemoveAll(l => !l.Venter);
            if (!inne)
            {
                VisStatus("Reglene ligger på serveren sammen med kontoene. Logg inn for å se og endre dem.");
                return;
            }
            IReadOnlyList<Regel> regler = Regelverk.Regler;
            if (!Regelverk.Hentet)
            {
                VisStatus("Henter reglene.");
                return;
            }
            VisStatus(regler.Count == 0 ? "Ingen regler ennå. «Ny regel» lager den første." : null);

            var pakker = new Dictionary<string, StackPanel>();
            foreach (Regel regel in regler)
            {
                UIElement rad = Rad(regel);
                if (regel.Pakke is string pakke)
                {
                    if (!pakker.TryGetValue(pakke, out StackPanel? innhold))
                    {
                        innhold = new StackPanel { Spacing = 6, Margin = new Thickness(0, 6, 0, 0) };
                        pakker[pakke] = innhold;
                        int antall = regler.Count(r => r.Pakke == pakke);
                        int pa = regler.Count(r => r.Pakke == pakke && r.PaSlatt);
                        var utvid = new Expander
                        {
                            Header = Totekst(pakke, antall + " regler, " + pa + " på"),
                            Content = innhold,
                            HorizontalAlignment = HorizontalAlignment.Stretch,
                            HorizontalContentAlignment = HorizontalAlignment.Stretch,
                            IsExpanded = _apne.Contains("pakke:" + pakke),
                        };
                        utvid.Expanding += (_, _) => _apne.Add("pakke:" + pakke);
                        utvid.Collapsed += (_, _) => _apne.Remove("pakke:" + pakke);
                        _liste.Children.Add(utvid);
                    }
                    innhold.Children.Add(rad);
                }
                else
                {
                    _liste.Children.Add(rad);
                }
            }
        }

        // ---- Én regel ----

        /// <summary>Reglene som står på skjermen nå (de radene redigerer), og om de sto på da lista ble bygget.</summary>
        private readonly List<(Regel Regel, bool VarPa)> _vist = new List<(Regel, bool)>();

        /// <summary>
        /// Står lista fra serveren alt på skjermen? Etter din egen lagring gjør den det, og da skal den ikke bygges
        /// på nytt – ellers mister feltet du skriver i, markøren.
        /// </summary>
        private bool VisesAlt()
        {
            IReadOnlyList<Regel> naa = Regelverk.Regler;
            if (_vist.Count == 0 || naa.Count != _vist.Count)
            {
                return false;
            }
            for (int i = 0; i < naa.Count; i++)
            {
                (Regel vist, bool varPa) = _vist[i];
                if (!System.Text.Json.Nodes.JsonNode.DeepEquals(naa[i].Raw, vist.Raw) || (vist.Pakke != null && vist.PaSlatt != varPa))
                {
                    return false; // endret et annet sted, eller tallet «på» i regelpakken er et annet
                }
            }
            return true;
        }

        private UIElement Rad(Regel lagret)
        {
            Regel regel = Regelverk.Kopi(lagret);
            _vist.Add((regel, regel.PaSlatt));
            var navn = new TextBlock { Text = regel.Visningsnavn, TextWrapping = TextWrapping.Wrap };
            var sammendrag = new TextBlock { Text = regel.Sammendrag, Opacity = 0.7, FontSize = 12, TextWrapping = TextWrapping.Wrap };
            var bryter = new ToggleSwitch { IsOn = regel.PaSlatt, OnContent = "", OffContent = "", MinWidth = 0, VerticalAlignment = VerticalAlignment.Center };
            var tekster = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center, Opacity = regel.PaSlatt ? 1 : 0.6 };
            tekster.Children.Add(navn);
            tekster.Children.Add(sammendrag);

            var hode = new Grid { ColumnSpacing = 10 };
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            hode.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            hode.Children.Add(bryter);
            Grid.SetColumn(tekster, 1);
            hode.Children.Add(tekster);

            var avTekst = new TextBlock { Text = AvTekst, Opacity = 0.75, TextWrapping = TextWrapping.Wrap, Visibility = regel.PaSlatt ? Visibility.Collapsed : Visibility.Visible };
            var lagring = new Regellagring(this, regel, () =>
            {
                navn.Text = regel.Visningsnavn;
                sammendrag.Text = regel.Sammendrag;
                tekster.Opacity = regel.PaSlatt ? 1 : 0.6;
                avTekst.Visibility = regel.PaSlatt ? Visibility.Collapsed : Visibility.Visible;
            });
            _lagringer.Add(lagring);
            bryter.Toggled += (_, _) =>
            {
                if (bryter.IsOn == regel.PaSlatt)
                {
                    return;
                }
                regel.PaSlatt = bryter.IsOn;
                lagring.Lagre(true);
            };

            var utvid = new Expander
            {
                Header = hode,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Background = RadBakgrunn,
                IsExpanded = _apne.Contains(regel.Id),
            };
            utvid.Expanding += (_, _) =>
            {
                _apne.Add(regel.Id);
                if (utvid.Content == null)
                {
                    utvid.Content = Redigering(regel, lagring, avTekst);
                }
            };
            utvid.Collapsed += (_, _) => _apne.Remove(regel.Id);
            if (utvid.IsExpanded)
            {
                utvid.Content = Redigering(regel, lagring, avTekst);
            }
            return utvid;
        }

        private const string AvTekst = "Regelen er av til du slår den på med bryteren.";

        private readonly List<Regellagring> _lagringer = new List<Regellagring>();

        /// <summary>
        /// Lagrer regelen av seg selv: straks for brytere og valg, 1 sekund etter siste tastetrykk når regelen er av.
        /// Er regelen på, venter den til du går ut av feltet (eller 15 sekunder), for den virker med en gang den er
        /// lagret, og «fa» på vei til «faktura» skal ikke arkivere noe (25.12.2026).
        /// </summary>
        private sealed class Regellagring
        {
            private readonly ReglerSide _side;
            private readonly Regel _regel;
            private readonly Action _vis;
            private readonly DispatcherQueueTimer _klokke;

            public Regellagring(ReglerSide side, Regel regel, Action vis)
            {
                _side = side;
                _regel = regel;
                _vis = vis;
                _klokke = DispatcherQueue.GetForCurrentThread().CreateTimer();
                _klokke.IsRepeating = false;
                _klokke.Tick += (_, _) =>
                {
                    _klokke.Stop();
                    _ = LagreNaaAsync();
                };
            }

            public bool Venter => _klokke.IsRunning;

            public void Lagre(bool straks)
            {
                _vis();
                _side._redigeres = _regel.Id;
                _klokke.Stop();
                _klokke.Interval = straks ? TimeSpan.FromMilliseconds(50)
                    : _regel.PaSlatt ? TimeSpan.FromSeconds(15) : TimeSpan.FromSeconds(1);
                _klokke.Start();
            }

            /// <summary>Lagrer det som venter, med en gang.</summary>
            public void LagreVentende()
            {
                if (_klokke.IsRunning)
                {
                    _klokke.Stop();
                    _ = LagreNaaAsync();
                }
            }

            public void Stopp() => _klokke.Stop();

            private async System.Threading.Tasks.Task LagreNaaAsync()
            {
                await Regelverk.LagreAsync(_regel);
                // Har du skrevet mer imens, redigeres den fortsatt
                if (!_klokke.IsRunning && _side._redigeres == _regel.Id)
                {
                    _side._redigeres = null;
                }
            }
        }

        private UIElement Redigering(Regel regel, Regellagring lagring, TextBlock avTekst)
        {
            Action<bool> lagre = lagring.Lagre;
            var panel = new StackPanel { Spacing = 10, Padding = new Thickness(4, 4, 4, 8) };
            // Går du ut av et felt, lagres det du skrev med en gang (en regel som er på, venter ellers til du er ferdig)
            panel.LostFocus += (_, _) => lagring.LagreVentende();

            if (!FraEpost.ContainsKey(regel.Id))
            {
                panel.Children.Add(avTekst);
            }
            if (FraEpost.TryGetValue(regel.Id, out MessageSummary? epost))
            {
                panel.Children.Add(SporClaude(regel, epost));
            }

            var navn = new TextBox { Header = "Navn", Text = regel.Navn, PlaceholderText = "Valgfritt – ellers står sammendraget" };
            navn.TextChanged += (_, _) => { regel.Navn = navn.Text; lagre(false); };
            panel.Children.Add(navn);

            KontoOgBetingelser(panel, regel, lagre);

            panel.Children.Add(new TextBlock { Text = "Gjør dette", Opacity = 0.7 });
            var handlinger = new VariableSizedWrapGrid { Orientation = Orientation.Horizontal, ItemWidth = 170 };
            var bokser = new Dictionary<string, CheckBox>();
            var mappe = new TextBox { Header = "Mappe", Text = regel.Mappe, MaxWidth = 320, HorizontalAlignment = HorizontalAlignment.Left };
            var videresend = new TextBox { Header = "Videresend til", Text = regel.VideresendTil ?? "", MaxWidth = 320, HorizontalAlignment = HorizontalAlignment.Left, InputScope = null };
            void VisEkstra()
            {
                mappe.Visibility = regel.Handlinger.Contains(RegelHandling.Flytt) ? Visibility.Visible : Visibility.Collapsed;
                videresend.Visibility = regel.Handlinger.Contains(RegelHandling.Videresend) ? Visibility.Visible : Visibility.Collapsed;
            }
            foreach (string h in RegelHandling.Alle)
            {
                var boks = new CheckBox { Content = RegelHandling.Tittel(h), IsChecked = regel.Handlinger.Contains(h) };
                bokser[h] = boks;
                boks.Click += (_, _) =>
                {
                    regel.SettHandling(h, boks.IsChecked == true);
                    // Bare én av Arkiver, Slett og Flytt kan gjelde – de andre krysses av
                    foreach (KeyValuePair<string, CheckBox> p in bokser)
                    {
                        p.Value.IsChecked = regel.Handlinger.Contains(p.Key);
                    }
                    VisEkstra();
                    lagre(true);
                };
                handlinger.Children.Add(boks);
            }
            panel.Children.Add(handlinger);
            mappe.TextChanged += (_, _) => { regel.Mappe = mappe.Text.Trim(); lagre(false); };
            videresend.TextChanged += (_, _) => { regel.VideresendTil = videresend.Text.Trim(); lagre(false); };
            VisEkstra();
            panel.Children.Add(mappe);
            panel.Children.Add(videresend);

            var knapper = new Grid();
            knapper.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            knapper.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            knapper.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            // Skisse 3 A (Tor 21.12.2026): knappen sier antall og handling («Arkiver 42 e-poster nå»), grå ved 0,
            // og etterpå kommer angre-bobla – ingen bekreftelsesboks
            var kjor = new Button();
            ToolTipService.SetToolTip(kjor, "Kjør regelen på e-posten i innboksen nå");
            var resultat = new TextBlock { Opacity = 0.7, FontSize = 12, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(10, 0, 0, 0), TextWrapping = TextWrapping.Wrap };
            void OppdaterKjor()
            {
                int passer = HovedSide.TellRegel(regel);
                string ord = Regelverk.Handlingsord(regel);
                kjor.Content = Ikontekst("", ord + " " + passer + (passer == 1 ? " e-post nå" : " e-poster nå"));
                kjor.IsEnabled = passer > 0;
            }
            OppdaterKjor();
            kjor.PointerEntered += (_, _) => OppdaterKjor();
            panel.PointerEntered += (_, _) => OppdaterKjor();
            kjor.Click += async (_, _) =>
            {
                kjor.IsEnabled = false;
                resultat.Text = "Kjører.";
                (int antall, List<(Account Konto, MoveResult Flytt)> flyttet) = await HovedSide.KjorRegelAsync(regel);
                resultat.Text = "";
                string tekst = antall == 0 ? "Regelen gjorde ingenting" : antall == 1 ? "1 e-post behandlet" : antall + " e-poster behandlet";
                if (flyttet.Count > 0)
                {
                    Boble?.Vis(tekst, () => _ = HovedSide.AngreRegelAsync(flyttet), 10);
                }
                else
                {
                    Boble?.Vis(tekst, null, 6);
                }
                OppdaterKjor();
            };
            var slett = new Button { Content = Ikontekst("", "Slett") };
            slett.Click += async (_, _) =>
            {
                slett.IsEnabled = false;
                Regel kopi = Regelverk.Kopi(regel);
                lagring.Stopp(); // ellers lagres regelen igjen rett etter at den er slettet
                _redigeres = null;
                int plass = await Regelverk.SlettAsync(regel);
                if (plass >= 0)
                {
                    Boble?.Vis("Regel slettet", () => _ = Regelverk.GjenopprettAsync(kopi, plass), 8);
                }
                slett.IsEnabled = true;
            };
            knapper.Children.Add(kjor);
            Grid.SetColumn(resultat, 1);
            knapper.Children.Add(resultat);
            Grid.SetColumn(slett, 2);
            knapper.Children.Add(slett);
            panel.Children.Add(knapper);

            if (Regel.Tekst(regel.Raw, "note") is string notat && notat.Length > 0)
            {
                panel.Children.Add(new TextBlock { Text = "Hvorfor: " + notat, Opacity = 0.7, FontSize = 12, TextWrapping = TextWrapping.Wrap });
            }
            return panel;
        }

        /// <summary>Konto, «Må stemme» og betingelsene: likt for regler og filtre.</summary>
        private static void KontoOgBetingelser(StackPanel panel, Regel regel, Action<bool> lagre)
        {
            var linje = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
            var konto = new ComboBox { Header = "Konto", MinWidth = 180 };
            konto.Items.Add(new ComboBoxItem { Content = "Alle kontoer", Tag = null });
            foreach (Account k in Epost.Alle)
            {
                konto.Items.Add(new ComboBoxItem { Content = Epost.Navn(k), Tag = k.Id });
            }
            konto.SelectedIndex = Math.Max(0, konto.Items.Cast<ComboBoxItem>().ToList().FindIndex(i => i.Tag is Guid g && g == regel.KontoId));
            konto.SelectionChanged += (_, _) =>
            {
                regel.KontoId = (konto.SelectedItem as ComboBoxItem)?.Tag as Guid?;
                lagre(true);
            };
            var mast = new ComboBox { Header = "Må stemme", MinWidth = 140 };
            mast.Items.Add("Alle");
            mast.Items.Add("Minst én");
            mast.SelectedIndex = regel.AlleMaStemme ? 0 : 1;
            mast.SelectionChanged += (_, _) => { regel.AlleMaStemme = mast.SelectedIndex == 0; lagre(true); };
            linje.Children.Add(konto);
            linje.Children.Add(mast);
            panel.Children.Add(linje);

            panel.Children.Add(new TextBlock { Text = "Når", Opacity = 0.7 });
            var betingelser = new StackPanel { Spacing = 6 };
            void ByggBetingelser()
            {
                betingelser.Children.Clear();
                foreach (RegelBetingelse b in regel.Betingelser)
                {
                    betingelser.Children.Add(Betingelse(regel, b, lagre, ByggBetingelser));
                }
            }
            ByggBetingelser();
            panel.Children.Add(betingelser);
            var leggTil = new HyperlinkButton { Content = Ikontekst("", "Legg til betingelse"), Padding = new Thickness(0) };
            leggTil.Click += (_, _) => { regel.LeggTilBetingelse(); ByggBetingelser(); };
            panel.Children.Add(leggTil);
        }

        private static UIElement Betingelse(Regel regel, RegelBetingelse b, Action<bool> lagre, Action bygg)
        {
            var rad = new Grid { ColumnSpacing = 6 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var felt = new ComboBox { MinWidth = 130 };
            foreach (string f in RegelFelt.Alle)
            {
                felt.Items.Add(new ComboBoxItem { Content = RegelFelt.Tittel(f), Tag = f });
            }
            felt.SelectedIndex = Math.Max(0, Array.IndexOf(RegelFelt.Alle, b.Felt));
            felt.SelectionChanged += (_, _) => { if (felt.SelectedItem is ComboBoxItem i) { b.Felt = (string)i.Tag; lagre(true); } };

            var op = new ComboBox { MinWidth = 130 };
            foreach (string o in RegelOperator.Alle)
            {
                op.Items.Add(new ComboBoxItem { Content = RegelOperator.Tittel(o), Tag = o });
            }
            op.SelectedIndex = Math.Max(0, Array.IndexOf(RegelOperator.Alle, b.Operator));
            op.SelectionChanged += (_, _) => { if (op.SelectedItem is ComboBoxItem i) { b.Operator = (string)i.Tag; lagre(true); } };

            var verdi = new TextBox { Text = b.Verdi, PlaceholderText = "for eksempel nyhetsbrev@" };
            verdi.TextChanged += (_, _) => { b.Verdi = verdi.Text; lagre(false); };

            var fjern = new Button { Content = new FontIcon { Glyph = "", FontSize = 12 }, Padding = new Thickness(8, 6, 8, 6) };
            ToolTipService.SetToolTip(fjern, "Fjern betingelsen");
            fjern.Click += (_, _) => { regel.FjernBetingelse(b); lagre(true); bygg(); };

            rad.Children.Add(felt);
            Grid.SetColumn(op, 1);
            rad.Children.Add(op);
            Grid.SetColumn(verdi, 2);
            rad.Children.Add(verdi);
            Grid.SetColumn(fjern, 3);
            rad.Children.Add(fjern);
            return rad;
        }

        /// <summary>«Spør Claude om et mønster» (som Brev iPhone/Mac 13.12.2026): Claude får e-posten bare når Tor ber om det.</summary>
        private UIElement SporClaude(Regel regel, MessageSummary epost)
        {
            var panel = new StackPanel { Spacing = 6 };
            var knapp = new Button { Content = Ikontekst("\uE945", "Spør Claude om et mønster") };
            var status = new TextBlock { Opacity = 0.75, TextWrapping = TextWrapping.Wrap, Text = AvTekst };
            knapp.Click += async (_, _) =>
            {
                knapp.IsEnabled = false;
                status.Text = "Claude undersøker e-posten";
                try
                {
                    JsonObject forslag = await Kontohenting.Synk.RegelforslagAsync(await ForslagGrunnlagAsync(epost));
                    BrukForslag(regel, forslag);
                    FraEpost.Remove(regel.Id);
                    await Regelverk.LagreAsync(regel);
                    _redigeres = null;
                    Bygg();
                }
                catch (Exception feil)
                {
                    knapp.IsEnabled = true;
                    status.Text = AvTekst;
                    Feilbanner.Vis("Spør Claude om regel", feil);
                }
            };
            panel.Children.Add(knapp);
            panel.Children.Add(status);
            return panel;
        }

        /// <summary>Det Claude får: e-posten (tekst inntil 2500 tegn), mappene og reglene du har – som på iPhone.</summary>
        private static async Task<JsonObject> ForslagGrunnlagAsync(MessageSummary e)
        {
            Account? konto = Epost.Finn(e.AccountId);
            string tekst = "";
            if (konto != null)
            {
                try
                {
                    tekst = MessageComposer.QuoteText(await Epost.Tjeneste.FetchBodyAsync(konto, e));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Hente teksten til regelforslag", feil);
                }
            }
            var til = new JsonArray();
            foreach (EmailAddress a in e.To.Concat(e.Cc))
            {
                til.Add(a.Address);
            }
            var mapper = new JsonArray();
            if (konto != null && Mappebuffer.Finn(konto.Id) is IReadOnlyList<FolderInfo> liste)
            {
                foreach (FolderInfo f in liste.Where(f => f.Selectable))
                {
                    mapper.Add(f.FullName);
                }
            }
            var regler = new JsonArray();
            foreach (Regel r in Regelverk.Regler)
            {
                var bet = new JsonArray();
                foreach (RegelBetingelse b in r.Betingelser)
                {
                    bet.Add(new JsonObject { ["felt"] = b.Felt, ["op"] = b.Operator, ["verdi"] = b.Verdi });
                }
                var hand = new JsonArray();
                foreach (string h in r.Handlinger)
                {
                    hand.Add(h);
                }
                regler.Add(new JsonObject
                {
                    ["id"] = r.Id, ["navn"] = r.Navn, ["match"] = r.AlleMaStemme ? "all" : "any",
                    ["betingelser"] = bet, ["handlinger"] = hand, ["mappe"] = r.Mappe, ["eksempler"] = new JsonArray(),
                });
            }
            return new JsonObject
            {
                ["fra_navn"] = e.FromName,
                ["fra_adresse"] = e.FromAddress,
                ["til"] = til,
                ["emne"] = e.Subject,
                ["har_vedlegg"] = e.HasAttachments,
                ["tekst"] = tekst.Length > 2500 ? tekst[..2500] : tekst,
                ["lignende"] = new JsonArray(),
                ["mapper"] = mapper,
                ["regler"] = regler,
            };
        }

        /// <summary>Fyller regelen fra Claudes forslag (som MailRule.apply på iPhone). Konto og id beholdes.</summary>
        private static void BrukForslag(Regel regel, JsonObject f)
        {
            string? S(string n) => f[n] is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;
            if (S("navn") is string navn && navn.Length > 0) regel.Navn = navn;
            if (S("forklaring") is string forklaring) regel.Raw["note"] = forklaring;
            regel.AlleMaStemme = S("match") != "any";
            if (f["betingelser"] is JsonArray bet)
            {
                var nye = new JsonArray();
                foreach (JsonNode? n in bet)
                {
                    if (n is not JsonObject o) continue;
                    string felt = o["felt"]?.GetValue<string>() ?? "";
                    string op = o["op"]?.GetValue<string>() ?? "";
                    string verdi = o["verdi"]?.GetValue<string>() ?? "";
                    if (!RegelFelt.Alle.Contains(felt) || !RegelOperator.Alle.Contains(op) || verdi.Trim().Length == 0) continue;
                    RegelBetingelse b = RegelBetingelse.Ny();
                    b.Felt = felt;
                    b.Operator = op;
                    b.Verdi = verdi;
                    nye.Add(b.Raw);
                }
                if (nye.Count > 0) regel.Raw["conditions"] = nye;
            }
            if (f["handlinger"] is JsonArray hand)
            {
                var gyldige = hand.Select(n => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : null)
                    .Where(h => h != null && RegelHandling.Alle.Contains(h)).Select(h => h!).ToList();
                if (gyldige.Count > 0)
                {
                    var arr = new JsonArray();
                    foreach (string h in gyldige) arr.Add(h);
                    regel.Raw["actions"] = arr;
                    regel.Raw["action"] = gyldige.FirstOrDefault(RegelHandling.TarUt) ?? gyldige[0];
                }
            }
            if (S("mappe") is string mappe && mappe.Length > 0) regel.Mappe = mappe;
            if (f["har_vedlegg"] is JsonValue hv && hv.TryGetValue<bool>(out bool harVedlegg) && harVedlegg) regel.Raw["hasAttachment"] = true;
            else regel.Raw.Remove("hasAttachment");
        }

        // ---- Filtre ----

        private void ByggFiltre()
        {
            _filtreDel.Children.Clear();
            if (!Kontohenting.ErInnlogget)
            {
                return;
            }
            var topp = new Grid();
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            topp.Children.Add(new TextBlock { Text = "Filtre", FontSize = 22, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            var ny = new Button { Content = Ikontekst("\uE710", "Nytt filter"), VerticalAlignment = VerticalAlignment.Center };
            ny.Click += (_, _) =>
            {
                Regel filter = Filtre.Ny();
                _apne.Add(filter.Id);
                _ = Filterverk.LagreAsync(filter);
            };
            Grid.SetColumn(ny, 1);
            topp.Children.Add(ny);
            _filtreDel.Children.Add(topp);
            IReadOnlyList<Regel> filtre = Filterverk.Filtre;
            if (filtre.Count == 0)
            {
                _filtreDel.Children.Add(new TextBlock
                {
                    Text = "Ingen filtre ennå. For eksempel «Foreningen»: alt fra foreningens adresser. Filtrene står i menyen under postkassene.",
                    Opacity = 0.7,
                    TextWrapping = TextWrapping.Wrap,
                });
            }
            foreach (Regel f in filtre)
            {
                _filtreDel.Children.Add(FilterRad(f));
            }
        }

        private UIElement FilterRad(Regel lagret)
        {
            Regel filter = Regelverk.Kopi(lagret);
            string Tittel() => string.IsNullOrWhiteSpace(filter.Navn) ? "Uten navn" : filter.Navn;
            var navn = new TextBlock { Text = Tittel(), TextWrapping = TextWrapping.Wrap };

            DispatcherQueueTimer klokke = DispatcherQueue.GetForCurrentThread().CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(1);
            klokke.IsRepeating = false;
            klokke.Tick += async (_, _) =>
            {
                await Filterverk.LagreAsync(filter);
                if (_filterRedigeres == filter.Id)
                {
                    _filterRedigeres = null;
                }
            };
            void Lagre(bool straks)
            {
                navn.Text = Tittel();
                _filterRedigeres = filter.Id;
                klokke.Stop();
                klokke.Interval = straks ? TimeSpan.FromMilliseconds(50) : TimeSpan.FromSeconds(1);
                klokke.Start();
            }

            var panel = new StackPanel { Spacing = 10, Padding = new Thickness(4, 4, 4, 8) };
            var navnFelt = new TextBox { Header = "Navn", Text = filter.Navn, PlaceholderText = "For eksempel Foreningen" };
            navnFelt.TextChanged += (_, _) => { filter.Navn = navnFelt.Text; Lagre(false); };
            panel.Children.Add(navnFelt);

            KontoOgBetingelser(panel, filter, Lagre);

            var uleste = new CheckBox { Content = "Bare uleste", IsChecked = Filtre.BareUleste(filter) };
            uleste.Click += (_, _) => { filter.Raw["onlyUnread"] = uleste.IsChecked == true; Lagre(true); };
            var festede = new CheckBox { Content = "Bare festede", IsChecked = Filtre.BareFestede(filter) };
            festede.Click += (_, _) => { filter.Raw["onlyFlagged"] = festede.IsChecked == true; Lagre(true); };
            var bokser = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 16 };
            bokser.Children.Add(uleste);
            bokser.Children.Add(festede);
            panel.Children.Add(bokser);

            var slett = new Button { Content = Ikontekst("\uE74D", "Slett filteret") };
            slett.Click += async (_, _) =>
            {
                slett.IsEnabled = false;
                Regel kopi = Regelverk.Kopi(filter);
                _filterRedigeres = null;
                klokke.Stop();
                int plass = await Filterverk.SlettAsync(filter);
                if (plass >= 0)
                {
                    Boble?.Vis("Filter slettet", () => _ = Filterverk.GjenopprettAsync(kopi, plass), 8);
                }
                slett.IsEnabled = true;
            };
            panel.Children.Add(slett);

            var utvid = new Expander
            {
                Header = navn,
                Content = panel,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Background = RadBakgrunn,
                IsExpanded = _apne.Contains(filter.Id),
            };
            utvid.Expanding += (_, _) => _apne.Add(filter.Id);
            utvid.Collapsed += (_, _) => _apne.Remove(filter.Id);
            return utvid;
        }

        private void NyRegel()
        {
            Regel ny = Regel.Ny();
            _apne.Add(ny.Id);
            _ = Regelverk.LagreAsync(ny);
        }

        private static UIElement Ikontekst(string glyph, string tekst)
        {
            var p = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            p.Children.Add(new FontIcon { Glyph = glyph, FontSize = 14 });
            p.Children.Add(new TextBlock { Text = tekst });
            return p;
        }

        private static UIElement Totekst(string tittel, string under)
        {
            var p = new StackPanel { Spacing = 2 };
            p.Children.Add(new TextBlock { Text = tittel, TextWrapping = TextWrapping.Wrap });
            p.Children.Add(new TextBlock { Text = under, Opacity = 0.7, FontSize = 12, TextWrapping = TextWrapping.Wrap });
            return p;
        }
    }
}
