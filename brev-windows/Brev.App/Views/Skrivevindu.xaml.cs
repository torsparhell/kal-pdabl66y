using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Text;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics.Imaging;
using Windows.Storage;
using Windows.Storage.Pickers;
using Windows.Storage.Streams;
using CoreVirtualKeyStates = Windows.UI.Core.CoreVirtualKeyStates;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// Skrivevinduet (se Skrivevindu.xaml): ett vindu per kladd. Lagrer av seg selv 1,5 sekunder etter at du sluttet å
    /// skrive, og når vinduet lukkes. Send lukker vinduet med en gang – selve sendingen (med «Angre» i bobla i
    /// hovedvinduet) gjør <see cref="Utsending"/>.
    /// </summary>
    public sealed partial class Skrivevindu : Window
    {
        private static readonly Dictionary<Guid, Skrivevindu> Apne = new Dictionary<Guid, Skrivevindu>();

        /// <summary>Sann når et skrivevindu står åpent (da oppgraderer ikke Brev av seg selv).</summary>
        public static bool NoeApent => Apne.Count > 0;

        private static readonly string[] VedleggsOrd =
        {
            "vedlagt", "vedlegg", "vedlegger", "legger ved", "lagt ved", "ligger ved", "følger ved",
            "se ved", "attached", "attachment", "attaching", "enclosed", "bifogad", "bilaga",
        };

        private readonly Kladd _kladd;
        private readonly DispatcherQueueTimer _lagreKlokke;
        private readonly DispatcherQueueTimer _serverKlokke;
        private DateTime _sistServer = DateTime.MinValue;
        private bool _lukket;
        private bool _laster = true;
        private bool _ferdig;
        private bool _appenAvslutter;
        private bool _sitatVises;

        private Skrivevindu(Kladd kladd)
        {
            _kladd = kladd;
            InitializeComponent();
            ExtendsContentIntoTitleBar = true;
            SetTitleBar(Tittellinje);
            SettOppVinduet();

            // Claude-knappen herfra også: Ctrl+Shift+M tar bilde av skrivevinduet, lytter og lar deg peke (16.12.2026)
            var claudeTast = new KeyboardAccelerator { Key = VirtualKey.M, Modifiers = Windows.System.VirtualKeyModifiers.Control | Windows.System.VirtualKeyModifiers.Shift };
            claudeTast.Invoked += (avsender, e) =>
            {
                e.Handled = true;
                _ = Claudeknapp.StartAsync(this, "Skrivevinduet", VisStemme);
            };
            Rot.KeyboardAccelerators.Add(claudeTast);

            _lagreKlokke = DispatcherQueue.CreateTimer();
            _lagreKlokke.Interval = TimeSpan.FromMilliseconds(1500);
            _lagreKlokke.IsRepeating = false;
            _lagreKlokke.Tick += (_, _) =>
            {
                _lagreKlokke.Stop();
                Lagre();
                PlanleggServerkladd();
            };
            _serverKlokke = DispatcherQueue.CreateTimer();
            _serverKlokke.IsRepeating = false;
            _serverKlokke.Tick += (_, _) =>
            {
                _serverKlokke.Stop();
                SynkServerkladd();
            };

            TilFelt.Navn = "Til";
            KopiFelt.Navn = "Kopi";
            BlindkopiFelt.Navn = "Blindkopi";
            TilFelt.Endret += (_, _) => Endret();
            KopiFelt.Endret += (_, _) => Endret();
            BlindkopiFelt.Endret += (_, _) => Endret();
            // Bobler kan flyttes mellom feltene fra menyen på boblen (som iPhone/Mac 15.12.2026)
            TilFelt.Andre.Add(("Kopi", KopiFelt));
            TilFelt.Andre.Add(("Blindkopi", BlindkopiFelt));
            KopiFelt.Andre.Add(("Til", TilFelt));
            KopiFelt.Andre.Add(("Blindkopi", BlindkopiFelt));
            BlindkopiFelt.Andre.Add(("Til", TilFelt));
            BlindkopiFelt.Andre.Add(("Kopi", KopiFelt));
            KopiFelt.FlyttetHit += (_, _) => VisKopiFelter();
            BlindkopiFelt.FlyttetHit += (_, _) => VisKopiFelter();
            // Dra en boble (Tor 21.12.2026): Kopi og Blindkopi vises med en gang, så det finnes noe å slippe på
            TilFelt.DraStartet += (_, _) => VisKopiFelter();
            KopiFelt.DraStartet += (_, _) => VisKopiFelter();
            BlindkopiFelt.DraStartet += (_, _) => VisKopiFelter();

            Rot.PreviewKeyDown += Rot_PreviewKeyDown;
            // Filer sluppet i selve teksten skal legges ved, ikke settes inn som filsti (som Brev Mac, 16.12.2026).
            // Tekstfeltet tar dra-og-slipp selv, så vi lytter også når det har sagt at det er håndtert.
            Tekstfelt.AddHandler(UIElement.DragOverEvent, new DragEventHandler(Rot_DragOver), true);
            Tekstfelt.AddHandler(UIElement.DropEvent, new DragEventHandler(Rot_Drop), true);
            Activated += Vindu_Activated;
            Closed += Vindu_Closed;
            try
            {
                // Lukket med X: lagres mens innholdet i vinduet ennå finnes
                AppWindow.Closing += (_, args) =>
                {
                    if (!_ferdig)
                    {
                        Lagre(apen: false);
                        // Send venter på en fil: vinduet skjules, så e-posten sendes når den er på plass (25.12.2026)
                        if (_sendEtterInnlesing != null && _innlesinger > 0)
                        {
                            args.Cancel = true;
                            _skjultTilSendt = true;
                            AppWindow.Hide();
                        }
                    }
                };
            }
            catch (Exception feil)
            {
                Logg.Feil("Koble til lukking av skrivevinduet", feil);
            }

            EmneFelt.Resources["TextControlBorderBrush"] = Tema.Pensel("TemaSkille");
            EmneFelt.Resources["TextControlBorderBrushPointerOver"] = Tema.Pensel("TemaSkille");
            Tema.Endret += FargTeksten;
            Closed += (_, _) => Tema.Endret -= FargTeksten;

            FyllUt();
            _laster = false;
            SettGrunnlag();
        }

        /// <summary>Lys eller mørk modus er byttet mens vinduet står åpent: skriften i teksten følger med.</summary>
        private void FargTeksten(object? sender, EventArgs e)
        {
            try
            {
                Tekstfelt.Document.GetRange(0, TextConstants.MaxUnitCount).CharacterFormat.ForegroundColor = Tema.Pensel("TemaTekst").Color;
            }
            catch (Exception feil)
            {
                Logg.Feil("Bytte skriftfarge i skrivevinduet", feil);
            }
        }

        // =====================================================================
        // Åpne og lukke
        // =====================================================================

        /// <summary>Åpner kladden i et skrivevindu (eller henter fram vinduet den alt står i).</summary>
        public static void Aapne(Kladd kladd)
        {
            try
            {
                if (Apne.TryGetValue(kladd.Id, out Skrivevindu? finnes))
                {
                    finnes._skjultTilSendt = false;
                    finnes.AppWindow.Show();
                    Vindusplass.HentFram(finnes);
                    return;
                }
                kladd.Status = KladdStatus.Skriver;
                kladd.Apen = true;
                var vindu = new Skrivevindu(kladd);
                Apne[kladd.Id] = vindu;
                KladdLager.Lagre(kladd);
                Vindusplass.HentFram(vindu);
            }
            catch (Exception feil)
            {
                Logg.Feil("Åpne skrivevinduet", feil);
            }
        }

        /// <summary>Lukker vinduet uten å lagre (Forkast). True når kladden sto i et åpent vindu.</summary>
        public static bool LukkUtenLagring(Guid id)
        {
            if (!Apne.TryGetValue(id, out Skrivevindu? vindu))
            {
                return false;
            }
            vindu._ferdig = true;
            vindu._lagreKlokke.Stop();
            vindu.Close();
            return true;
        }

        /// <summary>Lagrer og lukker vinduet (før kladden sendes fra et annet sted).</summary>
        public static void LukkOgLagre(Guid id)
        {
            if (Apne.TryGetValue(id, out Skrivevindu? vindu))
            {
                vindu.Lagre(apen: false);
                vindu._ferdig = true;
                vindu.Close();
            }
        }

        /// <summary>Brev avslutter: alt lagres. Kladdene ligger i Kladd og åpnes ikke av seg selv neste gang (Tor 22.12.2026).</summary>
        public static void LukkAlle()
        {
            foreach (Skrivevindu vindu in Apne.Values.ToList())
            {
                try
                {
                    vindu._appenAvslutter = true;
                    if (vindu._sendEtterInnlesing != null)
                    {
                        vindu._kladd.SendFeil = "Brev ble avsluttet før vedlegget var hentet. E-posten er ikke sendt.";
                    }
                    vindu.Lagre(apen: false);
                    vindu.Close();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lukke skrivevindu", feil);
                }
            }
        }

        /// <summary>Lagrer alle åpne kladder med en gang.</summary>
        public static void LagreAlle()
        {
            foreach (Skrivevindu vindu in Apne.Values.ToList())
            {
                vindu.Lagre();
            }
        }

        /// <summary>
        /// Kladden synkes til Kladd på serveren mens du skriver (som iPhone/Mac 21.12.2026): første gang med en gang,
        /// så ca. 3 sekunder etter siste tastetrykk, og minst hvert 30. sekund. Med store vedlegg bare hvert
        /// 30. sekund, så de ikke lastes opp for hver setning.
        /// </summary>
        private void PlanleggServerkladd()
        {
            if (_ferdig || _lukket || _kladd.ErTom || !MaaTilServeren)
            {
                return;
            }
            TimeSpan siden = DateTime.UtcNow - _sistServer;
            if (siden >= TimeSpan.FromSeconds(30))
            {
                SynkServerkladd();
                return;
            }
            bool tunge = _kladd.Vedlegg.Sum(v => v.Storrelse) > 1_000_000;
            _serverKlokke.Stop();
            // Autolagringen har alt ventet 1,5 sekunder etter siste tastetrykk
            _serverKlokke.Interval = tunge ? TimeSpan.FromSeconds(30) - siden : TimeSpan.FromMilliseconds(1500);
            _serverKlokke.Start();
        }

        private void SynkServerkladd()
        {
            if (_ferdig || _lukket || _kladd.ErTom || !MaaTilServeren)
            {
                return;
            }
            _sistServer = DateTime.UtcNow;
            _ = Serverkladd.LagreAsync(_kladd);
        }

        private void Vindu_Closed(object sender, WindowEventArgs args)
        {
            _lukket = true;
            _serverKlokke.Stop();
            _lagreKlokke.Stop();
            Apne.Remove(_kladd.Id);
            if (_ferdig)
            {
                return;
            }
            // Kladden ligger i Kladd, og åpnes bare når Tor åpner den selv
            Lagre(apen: false);
            if (_kladd.Urort && _kladd.ServerKladd != null && _innlesinger == 0)
            {
                // Bare åpnet og lukket: kladden på serveren er den ekte, og den røres ikke (25.12.2026)
                KladdLager.Slett(_kladd);
                return;
            }
            if (_kladd.ErTom && _kladd.ServerKladd == null && _innlesinger == 0)
            {
                KladdLager.Slett(_kladd);
            }
            else if (!_kladd.ErTom)
            {
                // Også i Kladd på serveren, så kladden finnes på iPhone og Mac (som der)
                if (MaaTilServeren)
                {
                    _ = Serverkladd.LagreAsync(_kladd);
                }
                // «Kladd lagret · Forkast» i bobla, som på iPhone og Mac (Tor 20.12.2026)
                if (!_appenAvslutter && HovedSide.Aktiv is HovedSide side)
                {
                    Kladd kladd = _kladd;
                    side.VisKladdLagret(kladd);
                }
            }
        }

        private void Vindu_Activated(object sender, WindowActivatedEventArgs args)
        {
            // Vinduet mister fokus også mens det lukkes – da er kladden alt lagret
            if (args.WindowActivationState == WindowActivationState.Deactivated && !_lukket)
            {
                Lagre(); // Det du har skrevet, er trygt også om PC-en går i dvale nå
            }
        }

        private void SettOppVinduet()
        {
            try
            {
                AppWindow vindu = AppWindow;
                string ikon = Path.Combine(AppContext.BaseDirectory, "Assets", "Brev.ico");
                if (File.Exists(ikon))
                {
                    vindu.SetIcon(ikon);
                }
                Tema.Folg(this, Rot);
                Vindusplass.Bruk(this, "skrivevindu", 820, 760);
            }
            catch (Exception feil)
            {
                Logg.Feil("Oppsett av skrivevinduet", feil);
            }
        }

        // =====================================================================
        // Fylle ut fra kladden
        // =====================================================================

        private void FyllUt()
        {
            // Fra: bare når det er mer enn én konto
            IReadOnlyList<Account> kontoer = Epost.Alle;
            FraBoks.Items.Clear();
            foreach (Account konto in kontoer)
            {
                FraBoks.Items.Add(new ComboBoxItem
                {
                    Content = Epost.Navn(konto) + (string.Equals(Epost.Navn(konto), konto.Email, StringComparison.OrdinalIgnoreCase) ? "" : " – " + konto.Email),
                    Tag = konto.Id,
                });
            }
            Account? valgt = Epost.Finn(_kladd.KontoId) ?? kontoer.FirstOrDefault();
            if (valgt != null)
            {
                _kladd.KontoId = valgt.Id;
                for (int i = 0; i < FraBoks.Items.Count; i++)
                {
                    if (FraBoks.Items[i] is ComboBoxItem punkt && punkt.Tag is Guid id && id == valgt.Id)
                    {
                        FraBoks.SelectedIndex = i;
                    }
                }
            }
            FraRad.Visibility = kontoer.Count > 1 ? Visibility.Visible : Visibility.Collapsed;

            TilFelt.Sett(_kladd.Til);
            KopiFelt.Sett(_kladd.Kopi);
            BlindkopiFelt.Sett(_kladd.Blindkopi);
            if (_kladd.Kopi.Count + _kladd.Blindkopi.Count > 0)
            {
                VisKopiFelter();
            }
            EmneFelt.Text = _kladd.Emne ?? "";

            // Teksten: lagret med formatering, ellers ren tekst
            try
            {
                if (!string.IsNullOrEmpty(_kladd.Rtf))
                {
                    Tekstfelt.Document.SetText(TextSetOptions.FormatRtf, Tema.Rtf(_kladd.Rtf));
                }
                else
                {
                    Tekstfelt.Document.SetText(TextSetOptions.None, TilDokument(_kladd.Tekst ?? ""));
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese teksten i kladden", feil);
                Tekstfelt.Document.SetText(TextSetOptions.None, TilDokument(_kladd.Tekst ?? ""));
            }
            if (_kladd.Signatur == null)
            {
                SettInnSignatur(valgt);
            }

            // Vedlegg, sitat og feil fra forrige forsøk
            ByggVedlegg();
            ByggSitat();
            OppdaterSendingLinje();
            if (!string.IsNullOrWhiteSpace(_kladd.SendFeil))
            {
                VisFeil(_kladd.SendFeil!);
            }
            OppdaterTittel();

            // Markøren der du skal begynne: Til når den er tom, ellers i teksten
            DispatcherQueue.TryEnqueue(() =>
            {
                if (_lukket || _ferdig)
                {
                    return;
                }
                SettGrunnlag(); // én gang til nå som teksten er tegnet
                if (_kladd.Til.Count == 0)
                {
                    TilFelt.Fokus();
                }
                else
                {
                    Tekstfelt.Focus(FocusState.Programmatic);
                    Tekstfelt.Document.Selection.SetRange(0, 0);
                }
            });
        }

        private static string TilDokument(string tekst) => tekst.Replace("\r\n", "\r").Replace('\n', '\r');

        private static string RenSignatur(string? tekst) =>
            (tekst ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Trim();

        /// <summary>Signaturen til kontoen under teksten («-- » og signaturen), over sitatet. Markøren øverst.</summary>
        private void SettInnSignatur(Account? konto)
        {
            string signatur = RenSignatur(konto?.Signature);
            _kladd.Signatur = signatur;
            if (signatur.Length == 0)
            {
                return;
            }
            ITextRange slutt = Tekstfelt.Document.GetRange(0, 0);
            int lengde = slutt.StoryLength;
            slutt = Tekstfelt.Document.GetRange(Math.Max(0, lengde - 1), Math.Max(0, lengde - 1));
            slutt.SetText(TextSetOptions.None, TilDokument("\n\n-- \n" + signatur));
            Tekstfelt.Document.Selection.SetRange(0, 0);
        }

        /// <summary>Annen konto i Fra: signaturen byttes (står den ikke der lenger, legges den nye til nederst).</summary>
        private void ByttSignatur(Account konto)
        {
            string gammel = RenSignatur(_kladd.Signatur);
            string ny = RenSignatur(konto.Signature);
            if (gammel == ny)
            {
                return;
            }
            try
            {
                if (gammel.Length > 0)
                {
                    ITextRange omraade = Tekstfelt.Document.GetRange(0, 0);
                    int lengde = omraade.StoryLength;
                    omraade = Tekstfelt.Document.GetRange(0, lengde);
                    int funnet = omraade.FindText(TilDokument("-- \n" + gammel), lengde, FindOptions.None);
                    if (funnet > 0)
                    {
                        omraade.SetText(TextSetOptions.None, ny.Length == 0 ? "" : TilDokument("-- \n" + ny));
                        _kladd.Signatur = ny;
                        return;
                    }
                }
                SettInnSignatur(konto);
            }
            catch (Exception feil)
            {
                Logg.Feil("Bytte signatur", feil);
            }
        }

        private void FraBoks_SelectionChanged(object sender, SelectionChangedEventArgs e)
        {
            if (_laster || FraBoks.SelectedItem is not ComboBoxItem punkt || punkt.Tag is not Guid id)
            {
                return;
            }
            Account? konto = Epost.Finn(id);
            if (konto == null || konto.Id == _kladd.KontoId)
            {
                return;
            }
            _kladd.KontoId = konto.Id;
            ByttSignatur(konto);
            Endret();
        }

        private void KopiLenke_Click(object sender, RoutedEventArgs e)
        {
            VisKopiFelter();
            KopiFelt.Fokus();
        }

        private void VisKopiFelter()
        {
            KopiRad.Visibility = Visibility.Visible;
            BlindkopiRad.Visibility = Visibility.Visible;
            KopiLenke.Visibility = Visibility.Collapsed;
        }

        private void OppdaterTittel()
        {
            string type = _kladd.Type switch
            {
                KladdType.Svar or KladdType.SvarAlle => "Svar",
                KladdType.Videresend => "Videresend",
                _ => "Ny e-post",
            };
            string emne = EmneFelt.Text.Trim();
            string tittel = emne.Length > 0 ? emne : type;
            Tittel.Text = tittel;
            try
            {
                AppWindow.Title = tittel + " – Brev";
            }
            catch (Exception)
            {
                // Bare tittelen på oppgavelinja
            }
        }

        // =====================================================================
        // Lagring
        // =====================================================================

        /// <summary>Noe er endret: lagres 1,5 sekunder etter at du sluttet å skrive.</summary>
        private void Endret()
        {
            if (_laster || _ferdig)
            {
                return;
            }
            VedleggsAdvarsel.Visibility = Visibility.Collapsed;
            _serverKlokke.Stop();
            _lagreKlokke.Stop();
            _lagreKlokke.Start();
        }

        private void EmneFelt_TextChanged(object sender, TextChangedEventArgs e)
        {
            OppdaterTittel();
            Endret();
        }

        private void Tekstfelt_TextChanged(object sender, RoutedEventArgs e) => Endret();

        /// <summary>Det som sto i vinduet sist det ble lagret (eller da det ble åpnet).</summary>
        private string _avtrykk = "";

        /// <summary>Kladden finnes ikke på serveren, eller er endret siden den ble lagret der.</summary>
        private bool MaaTilServeren => _kladd.ServerKladd == null || _kladd.EndretSidenServer;

        /// <summary>Alt i vinduet som én tekst, så Brev ser om noe er endret.</summary>
        private string Avtrykk(string html)
        {
            static string Som(IEnumerable<EmailAddress> l) => string.Join(",", l.Select(a => a.Name + "<" + a.Address + ">"));
            return string.Join("\n\u0001", _kladd.KontoId, Som(TilFelt.Adresser), Som(KopiFelt.Adresser), Som(BlindkopiFelt.Adresser),
                EmneFelt.Text ?? "", html, string.Join(",", _kladd.Vedlegg.Select(v => v.Fil)),
                _kladd.Viktig, _kladd.Lesekvittering, _kladd.PaaminnDager, _kladd.SitatFjernet);
        }

        /// <summary>Husker hvordan kladden ser ut før du har rørt den.</summary>
        private void SettGrunnlag()
        {
            try
            {
                Tekstfelt.Document.GetText(TextGetOptions.FormatRtf, out string rtf);
                (string html, _) = RikTekst.Lag(Tekstfelt.Document, BilderITeksten(), rtf ?? "");
                if (_kladd.Urort)
                {
                    _kladd.ServerVisning = html;
                }
                _avtrykk = Avtrykk(html);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese kladden før den endres", feil);
            }
        }

        /// <summary>Skriver alt i vinduet til kladden og lagrer den på disk.</summary>
        private void Lagre(bool apen = true)
        {
            if (_laster || _ferdig)
            {
                return;
            }
            _lagreKlokke.Stop();
            try
            {
                _kladd.Til = TilFelt.Adresser.ToList();
                _kladd.Kopi = KopiFelt.Adresser.ToList();
                _kladd.Blindkopi = BlindkopiFelt.Adresser.ToList();
                _kladd.Emne = EmneFelt.Text ?? "";
                Tekstfelt.Document.GetText(TextGetOptions.FormatRtf, out string rtf);
                _kladd.Rtf = rtf ?? "";
                (string html, string tekst) = RikTekst.Lag(Tekstfelt.Document, BilderITeksten(), _kladd.Rtf);
                _kladd.Tekst = tekst;
                // Er teksten i en kladd fra serveren ikke endret, beholdes HTML-en nøyaktig som den var
                _kladd.HelHtml = _kladd.ServerHtml != null && string.Equals(html, _kladd.ServerVisning, StringComparison.Ordinal);
                _kladd.Html = _kladd.HelHtml ? _kladd.ServerHtml! : html;
                string avtrykk = Avtrykk(html);
                if (!string.Equals(avtrykk, _avtrykk, StringComparison.Ordinal))
                {
                    _avtrykk = avtrykk;
                    _kladd.EndretSidenServer = true;
                    _kladd.Urort = false;
                }
                _kladd.Apen = apen;
                KladdLager.Lagre(_kladd);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lagre kladden fra skrivevinduet", feil);
            }
        }

        // =====================================================================
        // Sende og forkaste
        // =====================================================================

        private void Send_Click(object sender, RoutedEventArgs e)
        {
            _senere = null;
            _kladd.ArkiverEtterSending = false; // «Send og arkiver» som er angret, skal ikke henge igjen
            Send(sjekket: false);
        }

        private void SendLikevel_Click(object sender, RoutedEventArgs e) => Send(sjekket: true);

        /// <summary>
        /// Send: sjekker mottakerne (og «vedlagt» uten vedlegg), lagrer, lukker vinduet og gir kladden til
        /// <see cref="Utsending"/>, som viser «Sender · Angre» i hovedvinduet.
        /// </summary>
        private void Send(bool sjekket)
        {
            // Ctrl+Enter holdt inne eller dobbeltklikk: vinduet er alt på vei til å lukkes, og e-posten er gitt videre
            if (_ferdig)
            {
                return;
            }
            // En fil hentes fortsatt (stor, eller fra skyen): e-posten sendes når den er på plass, aldri uten den
            if (_innlesinger > 0)
            {
                _sendEtterInnlesing = () => Send(sjekket);
                ByggVedlegg();
                return;
            }
            // Det som står skrevet i adressefeltene, blir med
            var ugyldige = new List<string>();
            foreach (Adressefelt felt in new[] { TilFelt, KopiFelt, BlindkopiFelt })
            {
                string? rest = felt.GjorOmTekst();
                if (rest != null)
                {
                    ugyldige.Add(rest);
                }
            }
            if (ugyldige.Count > 0)
            {
                VisFeil("«" + string.Join(", ", ugyldige) + "» er ikke en gyldig e-postadresse. Rett den, eller fjern den, og trykk Send igjen.");
                return;
            }
            if (TilFelt.Adresser.Count + KopiFelt.Adresser.Count + BlindkopiFelt.Adresser.Count == 0)
            {
                VisFeil("Skriv inn minst én mottaker i Til.");
                TilFelt.Fokus();
                return;
            }
            if (Epost.Finn(_kladd.KontoId) == null)
            {
                VisFeil("Kontoen e-posten skal sendes fra, finnes ikke lenger. Velg en annen konto i Fra.");
                return;
            }

            Lagre();
            if (!sjekket && _kladd.Vedlegg.Count == 0 && NevnerVedlegg())
            {
                Animasjon.Synlig(VedleggsAdvarsel, true);
                return;
            }

            Lagre(apen: false);
            _ferdig = true;
            Apne.Remove(_kladd.Id);
            if (_senere is DateTimeOffset senere)
            {
                _ = Utsending.PlanleggAsync(_kladd, senere); // «Send senere» i arket Sending: serveren sender den
            }
            else
            {
                Utsending.Send(_kladd);
            }
            Close();
        }

        /// <summary>Står det «vedlagt» o.l. i emnet eller teksten du har skrevet (ikke i signaturen eller sitatet)?</summary>
        private bool NevnerVedlegg()
        {
            string tekst = (_kladd.Emne + " " + _kladd.EgenTekst).ToLowerInvariant();
            return VedleggsOrd.Any(o => tekst.Contains(o, StringComparison.Ordinal));
        }

        private void Forkast_Click(object sender, RoutedEventArgs e)
        {
            Lagre();
            HovedSide? hoved = HovedSide.Aktiv;
            if (hoved != null)
            {
                hoved.ForkastKladd(_kladd);
            }
            else
            {
                _ferdig = true;
                KladdLager.Slett(_kladd);
                Close();
            }
        }

        private void VisFeil(string tekst)
        {
            if (_lukket)
            {
                return; // vinduet er lukket mens noe ble hentet (feilen står i loggen)
            }
            FeilTekst.Text = tekst;
            Animasjon.Synlig(FeilLinje, true);
        }

        /// <summary>
        /// En feil (unntak) i skrivevinduet: norsk tekst og feilkode i linja her, og lagret i loggen og
        /// app_feil som feilbanneret gjør, så Claude finner den (gjennomgang 21.12.2026).
        /// </summary>
        private void VisFeil(string hva, Exception feil)
        {
            _innlesingFeilet = true; // venter Send på filene, skal den ikke gå uten den som feilet
            string kode = Views.Feilbanner.Kode(feil);
            string tekst = hva + ": " + Feiltekst.Norsk(feil);
            Logg.Banner("Skrivevindu", kode, tekst, feil);
            Feillogg.Send("Skrivevindu", tekst, new Dictionary<string, string> { ["kode"] = kode, ["feil"] = feil.ToString() });
            VisFeil(tekst + " (feilkode " + kode + ")");
        }

        private void SkjulFeil_Click(object sender, RoutedEventArgs e)
        {
            FeilLinje.Visibility = Visibility.Collapsed;
            _kladd.SendFeil = null;
            Endret();
        }

        // =====================================================================
        // Taster
        // =====================================================================

        private static bool Holdes(VirtualKey tast) =>
            (InputKeyboardSource.GetKeyStateForCurrentThread(tast) & CoreVirtualKeyStates.Down) == CoreVirtualKeyStates.Down;

        /// <summary>Ctrl+Enter sender, Ctrl+Shift+A legger ved – også mens du skriver i teksten. Shift+Tab i teksten går til Emne.</summary>
        private void Rot_PreviewKeyDown(object sender, KeyRoutedEventArgs e)
        {
            // Shift+Tab i teksten går tilbake til Emne, slik Tab går fra Emne til teksten (som Brev Mac, 16.12.2026)
            if (e.Key == VirtualKey.Tab && Holdes(VirtualKey.Shift) && !Holdes(VirtualKey.Control)
                && (ReferenceEquals(e.OriginalSource, Tekstfelt) || ReferenceEquals(FocusManager.GetFocusedElement(Tekstfelt.XamlRoot), Tekstfelt)))
            {
                e.Handled = true;
                EmneFelt.Focus(FocusState.Keyboard);
                EmneFelt.SelectionStart = EmneFelt.Text.Length;
                return;
            }
            if (!Holdes(VirtualKey.Control))
            {
                return;
            }
            if (e.Key == VirtualKey.Enter)
            {
                e.Handled = true;
                _senere = null;
                _kladd.ArkiverEtterSending = false;
                Send(sjekket: false);
            }
            else if (e.Key == VirtualKey.A && Holdes(VirtualKey.Shift))
            {
                e.Handled = true;
                _ = VelgVedleggAsync();
            }
            else if (e.Key == VirtualKey.S)
            {
                e.Handled = true;
                Lagre(); // Lagres av seg selv uansett, men Ctrl+S er en vane
            }
            else if (e.Key == VirtualKey.M)
            {
                e.Handled = true;
                _ = StemmeAsync();
            }
        }

        // =====================================================================
        // Formatering
        // =====================================================================

        private void Fet_Click(object sender, RoutedEventArgs e)
        {
            Tekstfelt.Document.Selection.CharacterFormat.Bold = FormatEffect.Toggle;
            TilbakeTilTeksten();
        }

        // Emoji-knappen: Windows har ingen API for emoji-velgeren i skrivebordsapper, så vi trykker Win+. for Tor
        private void Emoji_Click(object sender, RoutedEventArgs e)
        {
            Tekstfelt.Focus(FocusState.Programmatic);
            // Vent til fokuset har flyttet seg, ellers åpnes velgeren ved knappen
            DispatcherQueue.TryEnqueue(DispatcherQueuePriority.Low, () =>
            {
                try
                {
                    Emojivelger.Apne();
                }
                catch (Exception feil)
                {
                    Logg.Feil("Emoji-velgeren", feil);
                }
            });
        }

        private void Kursiv_Click(object sender, RoutedEventArgs e)
        {
            Tekstfelt.Document.Selection.CharacterFormat.Italic = FormatEffect.Toggle;
            TilbakeTilTeksten();
        }

        private void Punktliste_Click(object sender, RoutedEventArgs e) => VekslListe(MarkerType.Bullet);

        private void Nummerliste_Click(object sender, RoutedEventArgs e) => VekslListe(MarkerType.Arabic);

        private void VekslListe(MarkerType type)
        {
            ITextParagraphFormat format = Tekstfelt.Document.Selection.ParagraphFormat;
            if (format.ListType == type)
            {
                format.ListType = MarkerType.None;
            }
            else
            {
                format.ListType = type;
                if (type == MarkerType.Arabic)
                {
                    format.ListStyle = MarkerStyle.Period;
                    format.ListStart = 1;
                }
            }
            TilbakeTilTeksten();
        }

        private void LenkeFlyt_Opened(object sender, object e)
        {
            string valgt = Tekstfelt.Document.Selection.Text?.Trim() ?? "";
            LenkeAdresse.Text = valgt.StartsWith("http", StringComparison.OrdinalIgnoreCase) || valgt.StartsWith("www.", StringComparison.OrdinalIgnoreCase)
                ? valgt
                : "";
            LenkeAdresse.Focus(FocusState.Programmatic);
        }

        private void LenkeAdresse_KeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == VirtualKey.Enter)
            {
                e.Handled = true;
                LeggInnLenke();
            }
        }

        private void LeggInnLenke_Click(object sender, RoutedEventArgs e) => LeggInnLenke();

        /// <summary>Gjør det markerte om til en lenke (eller setter inn adressen som lenke når ingenting er markert).</summary>
        private void LeggInnLenke()
        {
            string adresse = LenkeAdresse.Text.Trim();
            LenkeFlyt.Hide();
            if (adresse.Length == 0)
            {
                return;
            }
            if (!adresse.Contains("://", StringComparison.Ordinal) && !adresse.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase))
            {
                adresse = adresse.Contains('@') && !adresse.Contains('/') ? "mailto:" + adresse : "https://" + adresse;
            }
            try
            {
                ITextSelection valg = Tekstfelt.Document.Selection;
                if (valg.Length == 0)
                {
                    valg.SetText(TextSetOptions.None, adresse);
                }
                valg.Link = "\"" + adresse + "\"";
                valg.Collapse(false);
            }
            catch (Exception feil)
            {
                Logg.Feil("Legge inn lenke", feil);
            }
            TilbakeTilTeksten();
        }

        private void TilbakeTilTeksten()
        {
            Tekstfelt.Focus(FocusState.Programmatic);
            Endret();
        }

        /// <summary>
        /// Lim inn: tekst limes inn uten fremmed formatering (skrift, farger). Bilder settes inn der markøren står
        /// (som iPhone/Mac); andre filer legges ved.
        /// </summary>
        private void Tekstfelt_Paste(object sender, TextControlPasteEventArgs e)
        {
            DataPackageView innhold;
            try
            {
                innhold = Clipboard.GetContent();
            }
            catch (Exception feil)
            {
                Logg.Feil("Lese utklippstavla", feil);
                return;
            }
            if (innhold.Contains(StandardDataFormats.StorageItems))
            {
                e.Handled = true;
                _ = LesInnAsync(() => LeggVedFraUtklippAsync(innhold));
            }
            else if (innhold.Contains(StandardDataFormats.Text))
            {
                e.Handled = true;
                _ = LimInnTekstAsync(innhold);
            }
            else if (innhold.Contains(StandardDataFormats.Bitmap))
            {
                e.Handled = true;
                _ = LesInnAsync(() => LimInnBildeAsync(innhold));
            }
        }

        private async Task LimInnTekstAsync(DataPackageView innhold)
        {
            try
            {
                string tekst = await innhold.GetTextAsync();
                ITextSelection valg = Tekstfelt.Document.Selection;
                valg.SetText(TextSetOptions.None, TilDokument(tekst ?? ""));
                valg.Collapse(false);
                Endret();
            }
            catch (Exception feil)
            {
                Logg.Feil("Lime inn tekst", feil);
            }
        }

        private async Task LeggVedFraUtklippAsync(DataPackageView innhold)
        {
            try
            {
                IReadOnlyList<IStorageItem> filer = await innhold.GetStorageItemsAsync();
                await SettInnEllerLeggVedAsync(filer);
            }
            catch (Exception feil)
            {
                Logg.Feil("Lime inn filer", feil);
                VisFeil("Filene kunne ikke legges ved", feil);
            }
        }

        /// <summary>Et kopiert bilde (skjermklipp o.l.) settes inn i teksten der markøren står.</summary>
        private async Task LimInnBildeAsync(DataPackageView innhold)
        {
            try
            {
                RandomAccessStreamReference referanse = await innhold.GetBitmapAsync();
                using IRandomAccessStreamWithContentType kilde = await referanse.OpenReadAsync();
                using var minne = new MemoryStream();
                using (Stream strom = kilde.AsStreamForRead())
                {
                    await strom.CopyToAsync(minne);
                }
                string navn = "Bilde " + DateTime.Now.ToString("dd.MM.yyyy HH.mm") + ".png";
                await SettInnBildeAsync(minne.ToArray(), navn);
                Endret();
            }
            catch (Exception feil)
            {
                Logg.Feil("Lime inn bilde", feil);
                VisFeil("Bildet kunne ikke settes inn", feil);
            }
        }

        // =====================================================================
        // Bilder inni teksten
        // =====================================================================

        /// <summary>Bredeste bilde i teksten (punkter). Større bilder vises så brede, men åpnes i full størrelse hos mottakeren.</summary>
        private const int MaksBildebredde = 560;

        /// <summary>Bilder med flere punkter enn dette på den lengste kanten krympes før de settes inn (Tor: bilder trenger ikke høy oppløsning).</summary>
        private const uint MaksBildekant = 1600;

        /// <summary>Filtypene skrivefeltet kan vise inni teksten. Andre bilder (HEIC, WebP, SVG) legges ved som filer.</summary>
        private static readonly string[] BildeTyper = { ".png", ".jpg", ".jpeg", ".gif", ".bmp" };

        private static bool ErBildefil(string navn) =>
            BildeTyper.Contains(Path.GetExtension(navn ?? "").ToLowerInvariant());

        /// <summary>Bildene som er satt inn i teksten i denne kladden (også dem som er tatt ut igjen – de sendes ikke).</summary>
        private List<RikTekst.Bilde> BilderITeksten() =>
            _kladd.Vedlegg.Where(v => v.InniTeksten != null)
                .Select(v => new RikTekst.Bilde(v.InniTeksten!, v.Bredde, v.Hoyde))
                .ToList();

        /// <summary>Vedleggene som står i vedleggslista (ikke bildene inni teksten).</summary>
        private List<KladdVedlegg> VanligeVedlegg() => _kladd.Vedlegg.Where(v => v.InniTeksten == null).ToList();

        /// <summary>
        /// Setter bildet inn i teksten der markøren står. Bildet gjøres om til PNG eller JPEG i passe størrelse,
        /// lagres i kladdens mappe og sendes sammen med teksten («cid:…»), ikke som eget vedlegg.
        /// Kan det ikke vises inni teksten, legges det ved som fil i stedet.
        /// </summary>
        private async Task SettInnBildeAsync(byte[] data, string navn)
        {
            byte[] ferdig;
            string type;
            uint bredde, hoyde;
            try
            {
                using var inn = new InMemoryRandomAccessStream();
                await inn.WriteAsync(System.Runtime.InteropServices.WindowsRuntime.WindowsRuntimeBufferExtensions.AsBuffer(data));
                inn.Seek(0);
                BitmapDecoder leser = await BitmapDecoder.CreateAsync(inn);
                bredde = leser.OrientedPixelWidth;
                hoyde = leser.OrientedPixelHeight;
                uint lengst = Math.Max(bredde, hoyde);
                bool erPng = leser.DecoderInformation.CodecId == BitmapDecoder.PngDecoderId;
                bool erJpeg = leser.DecoderInformation.CodecId == BitmapDecoder.JpegDecoderId;
                bool erGif = leser.DecoderInformation.CodecId == BitmapDecoder.GifDecoderId;
                if (lengst <= MaksBildekant && (erPng || erJpeg || erGif))
                {
                    ferdig = data; // passe stort og i et format alle e-postprogrammer viser: brukes som det er
                    type = erPng ? "image/png" : erJpeg ? "image/jpeg" : "image/gif";
                }
                else
                {
                    double skala = lengst > MaksBildekant ? (double)MaksBildekant / lengst : 1;
                    var form = new BitmapTransform
                    {
                        ScaledWidth = Math.Max(1, (uint)Math.Round(bredde * skala)),
                        ScaledHeight = Math.Max(1, (uint)Math.Round(hoyde * skala)),
                        InterpolationMode = BitmapInterpolationMode.Fant,
                    };
                    PixelDataProvider punkter = await leser.GetPixelDataAsync(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
                        form, ExifOrientationMode.RespectExifOrientation, ColorManagementMode.DoNotColorManage);
                    // Bilder og skjermklipp blir JPEG når de er krympet (små filer); ellers PNG (skarp tekst)
                    bool somJpeg = lengst > MaksBildekant;
                    using var ut = new InMemoryRandomAccessStream();
                    BitmapEncoder skriver = await BitmapEncoder.CreateAsync(somJpeg ? BitmapEncoder.JpegEncoderId : BitmapEncoder.PngEncoderId, ut);
                    skriver.SetPixelData(BitmapPixelFormat.Bgra8, somJpeg ? BitmapAlphaMode.Ignore : BitmapAlphaMode.Premultiplied,
                        form.ScaledWidth, form.ScaledHeight, 96, 96, punkter.DetachPixelData());
                    await skriver.FlushAsync();
                    ut.Seek(0);
                    using var minne = new MemoryStream();
                    using (Stream strom = ut.AsStreamForRead())
                    {
                        await strom.CopyToAsync(minne);
                    }
                    ferdig = minne.ToArray();
                    type = somJpeg ? "image/jpeg" : "image/png";
                    bredde = form.ScaledWidth;
                    hoyde = form.ScaledHeight;
                    navn = Path.ChangeExtension(navn, somJpeg ? ".jpg" : ".png");
                }
            }
            catch (Exception feil)
            {
                // Ikke et bilde Windows kan lese: legg det ved som vanlig fil, så ingenting går tapt
                Logg.Feil("Lese bildet som skulle inn i teksten", feil);
                _kladd.Vedlegg.Add(await KladdLager.LeggVedAsync(_kladd, navn, data));
                ByggVedlegg(foldUt: true);
                return;
            }

            int visBredde = (int)Math.Min(bredde, (uint)MaksBildebredde);
            int visHoyde = Math.Max(1, (int)Math.Round((double)hoyde * visBredde / Math.Max(1, bredde)));
            // Hvert bilde i kladden får sin egen størrelse (høyden justeres et punkt om gangen): slik kjennes det
            // igjen i teksten når e-posten lages
            while (visHoyde > 1 && _kladd.Vedlegg.Any(v => v.InniTeksten != null && v.Bredde == visBredde && v.Hoyde == visHoyde))
            {
                visHoyde--;
            }
            KladdVedlegg vedlegg = await KladdLager.LeggVedAsync(_kladd, navn, ferdig, type);
            vedlegg.InniTeksten = Guid.NewGuid().ToString("N") + "@brev";
            vedlegg.Bredde = visBredde;
            vedlegg.Hoyde = visHoyde;
            _kladd.Vedlegg.Add(vedlegg);

            using var bilde = new InMemoryRandomAccessStream();
            await bilde.WriteAsync(System.Runtime.InteropServices.WindowsRuntime.WindowsRuntimeBufferExtensions.AsBuffer(ferdig));
            bilde.Seek(0);
            ITextSelection valg = Tekstfelt.Document.Selection;
            // Beskrivelsen er Content-ID-en: slik kjennes bildet igjen når teksten gjøres om til HTML (RikTekst)
            int plass = Math.Min(valg.StartPosition, valg.EndPosition);
            valg.InsertImage(visBredde, visHoyde, 0, VerticalCharacterAlignment.Baseline, vedlegg.InniTeksten, bilde);
            // Markøren rett etter bildet, så det du skriver videre havner etter det (bildet er ett tegn i teksten)
            Tekstfelt.Document.Selection.SetRange(plass + 1, plass + 1);
            Tekstfelt.Focus(FocusState.Programmatic);
        }

        /// <summary>Bildefiler settes inn i teksten der markøren står; resten gis tilbake og legges ved som vanlig.</summary>
        private async Task<List<IStorageItem>> SettInnBildefilerAsync(IEnumerable<IStorageItem> elementer)
        {
            var resten = new List<IStorageItem>();
            foreach (IStorageItem element in elementer)
            {
                if (element is StorageFile fil && ErBildefil(fil.Name))
                {
                    try
                    {
                        byte[] data = await File.ReadAllBytesAsync(fil.Path);
                        await SettInnBildeAsync(data, fil.Name);
                        continue;
                    }
                    catch (Exception feil)
                    {
                        Logg.Feil("Sette bildefil inn i teksten", feil);
                    }
                }
                resten.Add(element);
            }
            return resten;
        }

        // =====================================================================
        // Vedlegg
        // =====================================================================

        private void LeggVed_Click(object sender, RoutedEventArgs e) => _ = VelgVedleggAsync();

        // ---- Stemmeknappen (16.12.2026): endre teksten ved å si det ----

        private System.Threading.CancellationTokenSource? _stemme;

        private void StemmeMeny_Opening(object sender, object e) => Stemmemeny.Fyll((MenuFlyout)sender);

        private void Stemme_Click(object sender, RoutedEventArgs e) => _ = StemmeAsync();

        private void VisStemme(string? tekst)
        {
            StemmeStatus.Text = tekst ?? "";
            // Snurrende ring i knappen mens Brev jobber (gjør om talen, Claude skriver) – ikke mens den lytter
            Stemmemeny.Arbeider(StemmeKnapp, tekst != null && (tekst.StartsWith("Gjør talen", StringComparison.Ordinal) || tekst.StartsWith("Skriver", StringComparison.Ordinal) || tekst.StartsWith("Tolker", StringComparison.Ordinal)));
            Animasjon.Synlig(StemmeStatus, !string.IsNullOrEmpty(tekst));
        }

        /// <summary>
        /// Lytter, og lar Claude endre teksten over signaturen etter det du sa («gjør det kortere»). Er teksten tom,
        /// skrives en ny e-post ut fra det du sa. Signaturen og sitatet røres ikke. Ctrl+Z i tekstfeltet angrer.
        /// </summary>
        private async Task StemmeAsync()
        {
            if (_stemme != null)
            {
                _stemme.Cancel();
                return;
            }
            using var avbryt = new System.Threading.CancellationTokenSource();
            _stemme = avbryt;
            try
            {
                if (!Stemme.ModellFinnes)
                {
                    VisStemme("Laster ned norsk tale (ca. 0,5 GB)");
                    await Stemme.LastNedModellAsync(p => DispatcherQueue.TryEnqueue(() => VisStemme("Laster ned norsk tale: " + p + " %")), avbryt.Token);
                }
                VisStemme("Lytter");
                byte[] lyd = await Stemme.TaOppAsync(avbryt.Token);
                if (lyd.Length == 0)
                {
                    Feillogg.Send("Stemme: hørte ingenting", "Ingen mikrofon ga lyd",
                        new System.Collections.Generic.Dictionary<string, string> { ["mikrofoner"] = Stemme.AlleMikrofoner, ["standard"] = Stemme.Standardmikrofon() });
                    VisStemme("Hørte ingenting fra noen av mikrofonene");
                    return;
                }
                VisStemme("Gjør talen om til tekst");
                string tale = await Stemme.GjenkjennAsync(lyd, avbryt.Token);
                if (string.IsNullOrWhiteSpace(tale))
                {
                    VisStemme("Fikk ikke tak i hva du sa");
                    return;
                }
                if (!Kontohenting.ErInnlogget)
                {
                    VisStemme("Logg inn først");
                    InnstillingerVindu.Vis(InnstillingerDel.Kontoer);
                    return;
                }

                Tekstfelt.Document.GetText(TextGetOptions.None, out string alt);
                alt = (alt ?? "").TrimEnd('\r');
                const string Skille = "\r-- \r";
                int sig = alt.IndexOf(Skille, StringComparison.Ordinal);
                string kropp = sig >= 0 ? alt[..sig] : alt;

                // Kort status: hele talen i topplinja skjøv alt annet bort (Tor 16.12.2026)
                VisStemme("Skriver");
                Account? konto = Epost.Finn(_kladd.KontoId);
                System.Text.Json.Nodes.JsonObject? original = _kladd.Original == null ? null : new System.Text.Json.Nodes.JsonObject
                {
                    ["fra"] = _kladd.Original.FromDisplay + " <" + _kladd.Original.FromAddress + ">",
                    ["emne"] = _kladd.Original.Subject,
                    ["tekst"] = _kladd.OriginalTekst ?? _kladd.Original.Preview,
                };
                string modus = string.IsNullOrWhiteSpace(kropp) ? "svar" : "endre";
                static string Som(IEnumerable<EmailAddress> l) => string.Join(", ", l.Select(a => string.IsNullOrWhiteSpace(a.Name) ? a.Address : a.Name + " <" + a.Address + ">"));
                // Teksten låses mens Claude skriver, så det Tor skriver i mellomtiden ikke blir overskrevet
                // (gjennomgang 21.12.2026: lengden fra før ventetiden ble brukt etterpå)
                Kontosynk.StemmeFelter svar;
                Tekstfelt.IsReadOnly = true;
                try
                {
                    svar = await Kontohenting.Synk.StemmeFelterAsync(modus, tale, original, kropp.Replace('\r', '\n'),
                        konto == null ? null : konto.DisplayName + " <" + konto.Email + ">",
                        Som(TilFelt.Adresser), Som(KopiFelt.Adresser), EmneFelt.Text, Adressebok.Viktigste(), avbryt.Token);
                }
                finally
                {
                    Tekstfelt.IsReadOnly = false;
                }

                // Mottakere: Tor sa navn eller adresser – Brev slår dem opp i adresseboka, gjetter aldri: navnesøket
                // brukes bare når det gir nøyaktig ett treff (gjennomgang 21.12.2026)
                var ukjente = new List<string>();
                List<EmailAddress> Finn(IReadOnlyList<string> navn)
                {
                    var funnet = new List<EmailAddress>();
                    foreach (string n in navn)
                    {
                        IReadOnlyList<EmailAddress> forslag = Adressebok.Foresla(n, 2);
                        EmailAddress? a = Adressebok.Tolk(n) ?? (forslag.Count == 1 ? forslag[0] : null);
                        if (a != null)
                        {
                            funnet.Add(a);
                        }
                        else
                        {
                            ukjente.Add(n);
                        }
                    }
                    return funnet;
                }
                // Fant Brev ingen av dem, står mottakerne som var der fra før (aldri et tømt Til-felt)
                List<EmailAddress> til = svar.Til == null ? new List<EmailAddress>() : Finn(svar.Til);
                if (til.Count > 0)
                {
                    TilFelt.Sett(til);
                }
                List<EmailAddress> kopi = svar.Kopi == null ? new List<EmailAddress>() : Finn(svar.Kopi);
                if (kopi.Count > 0)
                {
                    KopiFelt.Sett(kopi);
                    if (kopi.Count > 0)
                    {
                        KopiRad.Visibility = Visibility.Visible;
                    }
                }
                if (!string.IsNullOrWhiteSpace(svar.Emne))
                {
                    EmneFelt.Text = svar.Emne;
                }
                // Bytter bare teksten over signaturen – ett steg, så Ctrl+Z angrer hele endringen. Tom tekst = la stå.
                if (!string.IsNullOrWhiteSpace(svar.Tekst))
                {
                    Tekstfelt.Document.GetText(TextGetOptions.None, out string naa);
                    naa = (naa ?? "").TrimEnd('\r');
                    int naaSig = naa.IndexOf(Skille, StringComparison.Ordinal);
                    ITextRange omrade = Tekstfelt.Document.GetRange(0, naaSig >= 0 ? naaSig : naa.Length);
                    omrade.SetText(TextSetOptions.None, TilDokument(svar.Tekst.TrimEnd()));
                }
                Lagre();
                if (ukjente.Count > 0)
                {
                    VisStemme("Fant ikke adressen til " + string.Join(", ", ukjente));
                    return;
                }
                VisStemme(null);
                Stemmemeny.Ferdig(StemmeKnapp);
            }
            catch (OperationCanceledException)
            {
                VisStemme(null);
            }
            catch (KontosynkException feil)
            {
                VisStemme(null);
                Views.Feilbanner.Vis("Stemme: Claude", feil.Kode > 0 ? "HTTP " + feil.Kode : feil.Type.ToString(), Feiltekst.Norsk(feil), () => StemmeAsync(), feil);
            }
            catch (Exception feil)
            {
                VisStemme(null);
                Views.Feilbanner.Vis("Stemme", Views.Feilbanner.Kode(feil),
                    "Stemmeknappen feilet: " + Feiltekst.Norsk(feil) + " (mikrofon, nedlasting eller talegjenkjenning).", () => StemmeAsync(), feil);
            }
            finally
            {
                _stemme = null;
            }
        }

        private async Task VelgVedleggAsync()
        {
            try
            {
                var velger = new FileOpenPicker { SuggestedStartLocation = PickerLocationId.DocumentsLibrary };
                velger.FileTypeFilter.Add("*");
                WinRT.Interop.InitializeWithWindow.Initialize(velger, WinRT.Interop.WindowNative.GetWindowHandle(this));
                IReadOnlyList<StorageFile> filer = await velger.PickMultipleFilesAsync();
                if (filer != null && filer.Count > 0)
                {
                    await LesInnAsync(() => LeggVedAsync(filer));
                }
            }
            catch (Exception feil)
            {
                Logg.Feil("Velge vedlegg", feil);
                VisFeil("Filvelgeren kunne ikke åpnes", feil);
            }
        }

        /// <summary>Limt eller dratt inn i teksten: bilder inn der markøren står, andre filer legges ved.</summary>
        private async Task SettInnEllerLeggVedAsync(IEnumerable<IStorageItem> elementer)
        {
            List<IStorageItem> resten = await SettInnBildefilerAsync(elementer);
            if (resten.Count > 0)
            {
                await LeggVedAsync(resten);
            }
            else
            {
                Endret();
            }
        }

        // ---- Filer som er på vei inn (25.12.2026: Send ventet ikke på dem) ----

        private int _innlesinger;
        private bool _innlesingFeilet;

        /// <summary>Send er trykket mens en fil ble hentet: gjøres når filene er på plass.</summary>
        private Action? _sendEtterInnlesing;

        /// <summary>Vinduet er lukket med X mens Send ventet: det er bare skjult til e-posten er gitt videre.</summary>
        private bool _skjultTilSendt;

        /// <summary>Henter filer inn i kladden. Så lenge det pågår, venter Send, og en linje over vedleggene sier det.</summary>
        private async Task LesInnAsync(Func<Task> hent)
        {
            if (_innlesinger++ == 0)
            {
                _innlesingFeilet = false;
            }
            _ = VisInnlesingAsync();
            try
            {
                await hent();
            }
            catch (Exception feil)
            {
                VisFeil("Filene kunne ikke legges ved", feil);
            }
            finally
            {
                _innlesinger--;
            }
            if (_lukket)
            {
                // Vinduet er lukket imens: fila skal likevel ligge i kladden
                if (!_ferdig && KladdLager.Finn(_kladd.Id) != null)
                {
                    _kladd.EndretSidenServer = true;
                    _kladd.Urort = false; // ellers tas kladden og fila bort neste gang den åpnes og lukkes
                    KladdLager.Lagre(_kladd);
                    _ = Serverkladd.LagreAsync(_kladd);
                }
                return;
            }
            if (_innlesinger > 0)
            {
                return;
            }
            Action? send = _sendEtterInnlesing;
            _sendEtterInnlesing = null;
            if (_innlesingLinje)
            {
                ByggVedlegg();
            }
            if (send != null && !_innlesingFeilet)
            {
                send();
            }
            // Gikk det ikke å sende (filen feilet eller noe mangler), kommer vinduet fram igjen med feilen
            if (_skjultTilSendt)
            {
                _skjultTilSendt = false;
                if (!_ferdig && !_lukket)
                {
                    AppWindow.Show();
                    Vindusplass.HentFram(this);
                }
            }
        }

        /// <summary>Linja kommer først etter et halvt sekund, så den ikke blinker for små filer.</summary>
        private async Task VisInnlesingAsync()
        {
            await Task.Delay(500);
            if (_innlesinger > 0 && !_lukket && !_innlesingLinje)
            {
                ByggVedlegg();
            }
        }

        private bool _innlesingLinje;

        private async Task LeggVedAsync(IEnumerable<IStorageItem> elementer)
        {
            int mapper = 0;
            foreach (IStorageItem element in elementer)
            {
                if (element is not StorageFile fil)
                {
                    mapper++;
                    continue;
                }
                try
                {
                    _kladd.Vedlegg.Add(await KladdLager.LeggVedFilAsync(_kladd, fil.Path));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Legge ved fil", feil);
                    VisFeil("«" + fil.Name + "» kunne ikke legges ved", feil);
                }
            }
            if (_lukket)
            {
                return; // LesInnAsync lagrer kladden
            }
            if (mapper > 0)
            {
                _innlesingFeilet = true;
                VisFeil("Mapper kan ikke legges ved. Pakk mappa som en ZIP-fil (høyreklikk → Send til → Komprimert mappe) og legg ved den.");
            }
            VedleggsAdvarsel.Visibility = Visibility.Collapsed;
            ByggVedlegg(foldUt: true);
            Endret();
            VarsleOmStorrelse();
        }

        /// <summary>Lista over vedlegg er foldet ut (huskes mens vinduet er åpent).</summary>
        private bool _vedleggApent = true;

        /// <summary>
        /// Vedleggene som foldbar liste (som iPhone/Mac 15.12.2026, VedleggListe.swift): én linje «N vedlegg · størrelse»
        /// som foldes ut til én rad per fil med hele navnet. Åpnes av seg selv når noe legges ved.
        /// </summary>
        private void ByggVedlegg(bool foldUt = false)
        {
            VedleggPanel.Children.Clear();
            _innlesingLinje = _innlesinger > 0;
            if (_innlesingLinje)
            {
                var venter = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Padding = new Thickness(4, 4, 8, 4) };
                venter.Children.Add(new ProgressRing { IsActive = true, Width = 16, Height = 16 });
                venter.Children.Add(new TextBlock
                {
                    Text = _sendEtterInnlesing != null ? "Henter vedlegget. E-posten sendes når det er på plass." : "Henter vedlegget",
                    VerticalAlignment = VerticalAlignment.Center,
                });
                VedleggPanel.Children.Add(venter);
            }
            List<KladdVedlegg> vanlige = VanligeVedlegg();
            int antall = vanlige.Count;
            if (antall > 0)
            {
                if (foldUt)
                {
                    _vedleggApent = true;
                }
                var hode = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                hode.Children.Add(new FontIcon { Glyph = "\uE723", FontSize = 14 });
                hode.Children.Add(new TextBlock
                {
                    Text = (antall == 1 ? "1 vedlegg" : antall + " vedlegg") + " · " + Datotekst.Storrelse(vanlige.Sum(v => v.Storrelse)),
                });
                hode.Children.Add(new FontIcon { Glyph = _vedleggApent ? "\uE70E" : "\uE70D", FontSize = 10, VerticalAlignment = VerticalAlignment.Center });
                var knapp = new Button
                {
                    Content = hode,
                    Background = new SolidColorBrush(Colors.Transparent),
                    BorderThickness = new Thickness(0),
                    Padding = new Thickness(4, 4, 8, 4),
                };
                ToolTipService.SetToolTip(knapp, _vedleggApent ? "Skjul vedleggene" : "Vis vedleggene");
                Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(knapp, antall == 1 ? "1 vedlegg" : antall + " vedlegg");
                knapp.Click += (_, _) =>
                {
                    _vedleggApent = !_vedleggApent;
                    ByggVedlegg();
                };
                VedleggPanel.Children.Add(knapp);
                if (_vedleggApent)
                {
                    foreach (KladdVedlegg vedlegg in vanlige)
                    {
                        VedleggPanel.Children.Add(Vedleggskort(vedlegg));
                    }
                }
            }
            Animasjon.Synlig(VedleggPanel, antall > 0 || _innlesingLinje);
        }

        /// <summary>
        /// Forvarsel når vedleggene blir store (gjennomgang 21.12.2026): de fleste e-postservere tar bare imot rundt
        /// 25 MB, og ellers feiler sendingen først etter lang venting.
        /// </summary>
        private void VarsleOmStorrelse()
        {
            long sum = _kladd.Vedlegg.Sum(v => v.Storrelse);
            if (sum > 20L * 1024 * 1024)
            {
                VisFeil("Vedleggene er til sammen " + Datotekst.Storrelse(sum)
                    + ". Mange e-postservere tar bare imot 25 MB – del store filer som lenke i stedet.");
            }
        }

        /// <summary>«Tatt ut: navn · Angre» der vedlegget sto, til neste endring av vedleggene.</summary>
        private void VisAngreVedlegg(KladdVedlegg vedlegg, byte[] data)
        {
            var rad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, VerticalAlignment = VerticalAlignment.Center };
            rad.Children.Add(new TextBlock { Text = "Tatt ut: " + vedlegg.Navn, Opacity = 0.7, VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap, MaxWidth = 260 });
            var angre = new HyperlinkButton { Content = "Angre", Padding = new Thickness(4, 2, 4, 2) };
            angre.Click += async (_, _) =>
            {
                try
                {
                    _kladd.Vedlegg.Add(await KladdLager.LeggVedAsync(_kladd, vedlegg.Navn, data, vedlegg.Type));
                    ByggVedlegg();
                    Endret();
                }
                catch (Exception feil)
                {
                    VisFeil("Vedlegget kunne ikke legges ved igjen", feil);
                }
            };
            rad.Children.Add(angre);
            VedleggPanel.Children.Add(rad);
            VedleggPanel.Visibility = Visibility.Visible;
        }

        /// <summary>
        /// Raden for et vedlegg i lista: ikon, hele navnet (brytes over linjer, kuttes aldri), størrelse og × til høyre.
        /// Klikk på navnet åpner fila.
        /// </summary>
        private UIElement Vedleggskort(KladdVedlegg vedlegg)
        {
            var innhold = new Grid { ColumnSpacing = 10 };
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            innhold.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            innhold.Children.Add(new FontIcon { Glyph = Leser.Ikon(vedlegg.Type), FontSize = 16, VerticalAlignment = VerticalAlignment.Center });
            var navn = new TextBlock { Text = vedlegg.Navn, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(navn, 1);
            innhold.Children.Add(navn);
            var storrelse = new TextBlock { Text = Datotekst.Storrelse(vedlegg.Storrelse), FontSize = 12, Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(storrelse, 2);
            innhold.Children.Add(storrelse);
            var kort = new Button
            {
                Content = innhold,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Background = new SolidColorBrush(Colors.Transparent),
                BorderThickness = new Thickness(0),
                Padding = new Thickness(8, 5, 8, 5),
            };
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(kort, "Vedlegg " + vedlegg.Navn);
            ToolTipService.SetToolTip(kort, "Åpne " + vedlegg.Navn);
            kort.Click += (_, _) =>
            {
                try
                {
                    Vedleggsvern.AapneTrygt(KladdLager.VedleggsSti(_kladd, vedlegg));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Åpne vedlegg i kladden", feil);
                    VisFeil("Vedlegget kunne ikke åpnes", feil);
                }
            };

            var fjern = new Button
            {
                Width = 26,
                Height = 26,
                Padding = new Thickness(0),
                CornerRadius = new CornerRadius(13),
                VerticalAlignment = VerticalAlignment.Center,
                Content = new FontIcon { Glyph = "\uE711", FontSize = 10 },
            };
            ToolTipService.SetToolTip(fjern, "Ta ut " + vedlegg.Navn);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(fjern, "Ta ut " + vedlegg.Navn);
            fjern.Click += async (_, _) =>
            {
                // Angre (gjennomgang 21.12.2026): fila leses før den slettes, så den kan legges ved igjen –
                // også bilder limt inn fra utklippstavla, som ikke finnes andre steder
                byte[]? data = null;
                try
                {
                    data = await File.ReadAllBytesAsync(KladdLager.VedleggsSti(_kladd, vedlegg));
                }
                catch (Exception feil)
                {
                    Logg.Feil("Lese vedlegget før det tas ut", feil);
                }
                KladdLager.FjernVedlegg(_kladd, vedlegg);
                ByggVedlegg();
                Endret();
                if (data != null)
                {
                    VisAngreVedlegg(vedlegg, data);
                }
            };

            var rad = new Grid { ColumnSpacing = 4, MaxWidth = 640, HorizontalAlignment = HorizontalAlignment.Left };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(kort);
            Grid.SetColumn(fjern, 1);
            rad.Children.Add(fjern);
            return rad;
        }

        private void Rot_DragOver(object sender, DragEventArgs e)
        {
            if (e.DataView.Contains(StandardDataFormats.StorageItems))
            {
                e.AcceptedOperation = DataPackageOperation.Copy;
                e.DragUIOverride.Caption = "Legg ved";
                e.Handled = true;
            }
        }

        private async void Rot_Drop(object sender, DragEventArgs e)
        {
            if (!e.DataView.Contains(StandardDataFormats.StorageItems))
            {
                return;
            }
            e.Handled = true;
            DragOperationDeferral utsettelse = e.GetDeferral();
            try
            {
                await LesInnAsync(async () =>
                {
                    IReadOnlyList<IStorageItem> filer = await e.DataView.GetStorageItemsAsync();
                    // Sluppet i teksten: bilder inn der markøren står. Sluppet et annet sted i vinduet: alt legges ved.
                    if (ReferenceEquals(sender, Tekstfelt))
                    {
                        await SettInnEllerLeggVedAsync(filer);
                    }
                    else
                    {
                        await LeggVedAsync(filer);
                    }
                });
            }
            catch (Exception feil)
            {
                Logg.Feil("Dra filer inn", feil);
                VisFeil("Filene kunne ikke legges ved", feil);
            }
            finally
            {
                utsettelse.Complete();
            }
        }

        // =====================================================================
        // Sitatet
        // =====================================================================

        private void ByggSitat()
        {
            bool harSitat = _kladd.Original != null
                && !string.IsNullOrWhiteSpace(_kladd.OriginalTekst ?? _kladd.OriginalHtml);
            if (!harSitat)
            {
                SitatFlate.Visibility = Visibility.Collapsed;
                SitatFjernetLinje.Visibility = Visibility.Collapsed;
                return;
            }
            MessageSummary original = _kladd.Original!;
            SitatHode.Text = (_kladd.Type == KladdType.Videresend ? "Videresendt fra " : "") + original.FromDisplay
                + " · " + MessageComposer.LongDate(original.Date);
            string tekst = !string.IsNullOrWhiteSpace(_kladd.OriginalTekst)
                ? _kladd.OriginalTekst!
                : MessageComposer.HtmlToText(_kladd.OriginalHtml ?? "");
            SitatTekst.Text = tekst.Length > 20_000 ? tekst.Substring(0, 20_000) : tekst;
            VisSitatTekst.Text = _kladd.Type == KladdType.Videresend ? "Vis videresendt e-post" : "Vis sitert tekst";
            Animasjon.Synlig(SitatFlate, !_kladd.SitatFjernet);
            Animasjon.Synlig(SitatFjernetLinje, _kladd.SitatFjernet);
            _sitatVises = false;
            SitatInnhold.Visibility = Visibility.Collapsed;
            VisSitatIkon.Glyph = "";
        }

        private void VisSitat_Click(object sender, RoutedEventArgs e)
        {
            _sitatVises = !_sitatVises;
            Animasjon.Synlig(SitatInnhold, _sitatVises);
            VisSitatIkon.Glyph = _sitatVises ? "" : "";
            VisSitatTekst.Text = _sitatVises ? "Skjul sitert tekst"
                : _kladd.Type == KladdType.Videresend ? "Vis videresendt e-post" : "Vis sitert tekst";
        }

        private void FjernSitat_Click(object sender, RoutedEventArgs e)
        {
            _kladd.SitatFjernet = true;
            ByggSitat();
            Endret();
        }

        private void AngreFjernSitat_Click(object sender, RoutedEventArgs e)
        {
            _kladd.SitatFjernet = false;
            ByggSitat();
            Endret();
        }
    }
}
