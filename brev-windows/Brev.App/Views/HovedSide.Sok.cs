using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// Hovedsiden: søket (som iPhone/Mac). Treff fra det som er hentet og fra det lokale lageret (de 1000 nyeste per
    /// konto, også ord som bare står i teksten) vises med en gang; serveren fyller på etterpå. En person du velger
    /// fra forslagene, står som navneboble foran teksten (fra:/til:), og «emne:» leter bare i emnet.
    /// </summary>
    public sealed partial class HovedSide
    {
        /// <summary>Hvor mange treff som vises (de nyeste).</summary>
        private const int MaksSokTreff = 300;

        /// <summary>Ett forslag under søkefeltet. Velges det, blir det en boble foran teksten.</summary>
        private sealed class SokForslag
        {
            public SokForslag(string tittel, string ord, string visning, string ikon)
            {
                Tittel = tittel;
                Ord = ord;
                Visning = visning;
                Ikon = ikon;
            }

            public string Tittel { get; }
            /// <summary>Søkeordet boblen står for, f.eks. fra:ola@eksempel.no</summary>
            public string Ord { get; }
            public string Visning { get; }
            public string Ikon { get; }
            public override string ToString() => Tittel;
        }

        private readonly List<SokForslag> _sokBobler = new List<SokForslag>();
        private List<MessageSummary> _sokTreff = new List<MessageSummary>();
        private int _sokVersjon;
        private bool _sokSoker;
        private bool _sokKoblet;
        private CancellationTokenSource? _sokAvbryt;

        /// <summary>Står det noe i søkefeltet (tekst eller bobler)? Da viser lista treffene, ikke postkassen.</summary>
        private bool SokAktivt => _sokBobler.Count > 0 || Sok.Text.Trim().Length > 0;

        /// <summary>Hele søket som tekst: boblene først, så det som er skrevet.</summary>
        private string SokTekst() =>
            string.Join(" ", _sokBobler.Select(b => b.Ord).Append(Sok.Text.Trim())).Trim();

        private void KobleSok()
        {
            if (_sokKoblet)
            {
                return;
            }
            _sokKoblet = true;
            // Backspace i tomt felt tar bort den siste boblen
            Sok.AddHandler(PreviewKeyDownEvent, new KeyEventHandler((_, e) =>
            {
                if (e.Key == VirtualKey.Back && Sok.Text.Length == 0 && _sokBobler.Count > 0)
                {
                    _sokBobler.RemoveAt(_sokBobler.Count - 1);
                    TegnSokBobler();
                    StartSok();
                    e.Handled = true;
                }
            }), true);
            // Lageret har fått mer i seg mens søket står der: ta med de nye treffene
            Soklager.Endret += (_, _) => DispatcherQueue.TryEnqueue(() =>
            {
                if (SokAktivt && !_sokSoker)
                {
                    _ = FriskOppLokaleTreffAsync(_sokVersjon);
                }
            });
        }

        private void Sok_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            KobleSok();
            if (args.Reason == AutoSuggestionBoxTextChangeReason.SuggestionChosen)
            {
                return; // piltastene i forslagene endrer ikke søket
            }
            // Forslagene følger alltid teksten som står i feltet (aldri forslag for det som sto der før)
            sender.ItemsSource = LagSokForslag(sender.Text.Trim());
            StartSok();
        }

        /// <summary>Enter søker på serveren med en gang; et valgt forslag blir en boble.</summary>
        private void Sok_QuerySubmitted(AutoSuggestBox sender, AutoSuggestBoxQuerySubmittedEventArgs args)
        {
            KobleSok();
            if (args.ChosenSuggestion is SokForslag forslag)
            {
                if (!_sokBobler.Any(b => string.Equals(b.Ord, forslag.Ord, StringComparison.OrdinalIgnoreCase)))
                {
                    _sokBobler.Add(forslag);
                }
                TegnSokBobler();
                sender.ItemsSource = null;
                if (sender.Text.Length > 0)
                {
                    sender.Text = ""; // gir Sok_TextChanged, som starter søket
                }
                else
                {
                    StartSok();
                }
                return;
            }
            sender.ItemsSource = null;
            StartSok(straks: true);
        }

        private void SokAlleMapper_Click(object sender, RoutedEventArgs e) => StartSok(straks: true);

        /// <summary>Forslagene under feltet: personer (fra/til) og «i emnet». Skrives fra:/til:/emne: selv, kommer ingen.</summary>
        private static List<SokForslag>? LagSokForslag(string tekst)
        {
            if (tekst.Length < 2 || tekst.Contains(':') || tekst.Contains('"'))
            {
                return null;
            }
            var ut = new List<SokForslag>();
            IReadOnlyList<EmailAddress> personer = Adressebok.Foresla(tekst, 4);
            foreach (EmailAddress p in personer)
            {
                ut.Add(new SokForslag("Fra " + p.Display + (p.Name.Length > 0 ? "  ·  " + p.Address : ""), "fra:" + Sitat(p.Address), p.Display, "\uE77B"));
            }
            foreach (EmailAddress p in personer.Take(2))
            {
                ut.Add(new SokForslag("Til " + p.Display, "til:" + Sitat(p.Address), p.Display, "\uE724"));
            }
            ut.Add(new SokForslag("«" + tekst + "» i emnet", "emne:" + Sitat(tekst), tekst, "\uE8D2"));
            ut.Add(new SokForslag("Fra «" + tekst + "»", "fra:" + Sitat(tekst), tekst, "\uE77B"));
            return ut;
        }

        private static string Sitat(string verdi) =>
            verdi.Any(char.IsWhiteSpace) ? "\"" + verdi.Replace("\"", "") + "\"" : verdi.Replace("\"", "");

        /// <summary>Boblene foran søketeksten. Et trykk på en boble tar den bort.</summary>
        private void TegnSokBobler()
        {
            SokBobler.Children.Clear();
            foreach (SokForslag boble in _sokBobler)
            {
                var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
                innhold.Children.Add(new FontIcon { Glyph = boble.Ikon, FontSize = 12 });
                string forstavelse = boble.Ord.StartsWith("til:", StringComparison.OrdinalIgnoreCase) ? "Til "
                    : boble.Ord.StartsWith("emne:", StringComparison.OrdinalIgnoreCase) ? "Emne " : "";
                innhold.Children.Add(new TextBlock { Text = forstavelse + boble.Visning, VerticalAlignment = VerticalAlignment.Center });
                innhold.Children.Add(new FontIcon { Glyph = "\uE711", FontSize = 10 });
                var knapp = new Button
                {
                    Content = innhold,
                    Padding = new Thickness(10, 3, 8, 4),
                    CornerRadius = new CornerRadius(14),
                    Background = new SolidColorBrush(Farger.Blaa),
                    Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                    BorderThickness = new Thickness(0),
                    VerticalAlignment = VerticalAlignment.Center,
                };
                ToolTipService.SetToolTip(knapp, "Ta " + boble.Visning + " ut av søket");
                Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(knapp, "Søker " + forstavelse.ToLowerInvariant() + boble.Visning + ". Trykk for å ta bort");
                SokForslag denne = boble;
                knapp.Click += (_, _) =>
                {
                    _sokBobler.Remove(denne);
                    TegnSokBobler();
                    StartSok();
                    Sok.Focus(FocusState.Programmatic);
                };
                SokBobler.Children.Add(knapp);
            }
        }

        /// <summary>
        /// Tømmer søket (ny postkasse, Esc). Lista viser postkassen igjen, på samme sted som før søket.
        /// <paramref name="stille"/>: den som kaller, viser lista selv (ny postkasse).
        /// </summary>
        private void TomSok(bool stille = false)
        {
            bool varAktivt = SokLinje.Visibility == Visibility.Visible;
            _sokVersjon++;
            _sokAvbryt?.Cancel();
            _sokAvbryt = null;
            _sokBobler.Clear();
            TegnSokBobler();
            Sok.ItemsSource = null;
            _sokTreff = new List<MessageSummary>();
            _sokSoker = false;
            SokLinje.Visibility = Visibility.Collapsed;
            SokRing.IsActive = false;
            if (Sok.Text.Length > 0)
            {
                Sok.Text = "";
            }
            if (!stille)
            {
                if (varAktivt)
                {
                    _maaRulle = true; // tilbake til plassen postkassen hadde før søket
                }
                VisListe();
            }
        }

        /// <summary>Søket er endret: lokale treff med en gang, serveren etter en liten pause (eller straks ved Enter).</summary>
        private void StartSok(bool straks = false)
        {
            int versjon = ++_sokVersjon;
            _sokAvbryt?.Cancel();
            _sokAvbryt = null;

            if (!SokAktivt)
            {
                bool varAktivt = SokLinje.Visibility == Visibility.Visible;
                _sokTreff = new List<MessageSummary>();
                _sokSoker = false;
                SokLinje.Visibility = Visibility.Collapsed;
                SokRing.IsActive = false;
                if (varAktivt)
                {
                    _maaRulle = true; // tilbake til plassen postkassen hadde før søket
                }
                VisListe();
                return;
            }

            var sporsmal = new Sokesporsmal(SokTekst());
            if (sporsmal.ErTomt)
            {
                return; // f.eks. bare «fra:» så langt
            }
            if (SokLinje.Visibility != Visibility.Visible)
            {
                HuskTopp(); // plassen i postkassen huskes før treffene tar over lista
                SokLinje.Visibility = Visibility.Visible;
                _rulleflate?.ChangeView(null, 0, null, true);
            }
            var avbryt = new CancellationTokenSource();
            _sokAvbryt = avbryt;
            _ = SokAsync(sporsmal, versjon, straks, avbryt.Token);
        }

        private static string SokNokkel(MessageSummary m) => m.AccountId.ToString("N") + "|" + EpostLager.Nokkel(m);

        /// <summary>Det som alt er hentet i Brev og treffer søket (ferskere enn lageret).</summary>
        private List<MessageSummary> SokIHentet(Sokesporsmal sporsmal) =>
            _innboks.Concat(_eposter).Concat(_sendt).Concat(_festetArkiv)
                .Where(m => !m.IsDraft && !KladdLager.ErLokal(m) && sporsmal.Passer(m))
                .ToList();

        /// <summary>Hvilke kontoer søket gjelder: kontoen postkassen hører til, ellers alle.</summary>
        private List<Account> SokKontoer() =>
            _postkasse.KontoId is Guid id && Epost.Finn(id) is Account en
                ? new List<Account> { en }
                : Epost.Alle.ToList();

        private async Task SokAsync(Sokesporsmal sporsmal, int versjon, bool straks, CancellationToken avbryt)
        {
            _sokSoker = true;
            OppdaterSokLinje();
            var treff = new Dictionary<string, MessageSummary>(StringComparer.Ordinal);
            var fraServer = new HashSet<string>(StringComparer.Ordinal);
            List<Account> kontoer = SokKontoer();
            var kontoIder = new HashSet<Guid>(kontoer.Select(k => k.Id));

            void Vis()
            {
                _sokTreff = treff.Values.OrderByDescending(m => m.Date).Take(MaksSokTreff).ToList();
                VisListe();
                OppdaterSokLinje();
            }

            try
            {
                // 1. Med en gang: det lokale lageret, og det som alt er hentet
                foreach (MessageSummary m in await Soklager.SokAsync(sporsmal, MaksSokTreff))
                {
                    if (kontoIder.Contains(m.AccountId))
                    {
                        treff[SokNokkel(m)] = m;
                    }
                }
                if (versjon != _sokVersjon)
                {
                    return;
                }
                foreach (MessageSummary m in SokIHentet(sporsmal))
                {
                    if (kontoIder.Contains(m.AccountId))
                    {
                        treff[SokNokkel(m)] = m;
                    }
                }
                Vis();

                // 2. Serveren, når du har sluttet å skrive litt
                if (!straks)
                {
                    await Task.Delay(450, avbryt);
                }
                if (versjon != _sokVersjon)
                {
                    return;
                }

                bool alle = SokAlleMapper.IsChecked == true;
                var jobber = new List<Func<DateTimeOffset?, Task<IReadOnlyList<MessageSummary>>>>();
                foreach (Account konto in kontoer)
                {
                    if (!alle && _postkasse.Type == PostkasseType.Mappe && _postkasse.MappeSti is string sti)
                    {
                        jobber.Add(siden => Epost.Tjeneste.SearchAsync(konto, sti, sporsmal, siden, 60, avbryt));
                        continue;
                    }
                    var mapper = new List<MailFolderKind>();
                    if (alle)
                    {
                        mapper.AddRange(new[] { MailFolderKind.Inbox, MailFolderKind.Archive, MailFolderKind.Spam, MailFolderKind.Trash });
                        if (konto.Kind != AccountKind.Gmail)
                        {
                            mapper.Add(MailFolderKind.Sent); // Gmails arkiv («All Mail») har alt som er sendt
                        }
                    }
                    else if (_postkasse.Type == PostkasseType.Sendt)
                    {
                        mapper.Add(MailFolderKind.Sent);
                    }
                    else if (_postkasse.Type == PostkasseType.Arkiv)
                    {
                        mapper.Add(MailFolderKind.Archive);
                    }
                    else
                    {
                        // Innboksen søker også i arkivet, som på iPhone og Mac
                        mapper.Add(MailFolderKind.Inbox);
                        mapper.Add(MailFolderKind.Archive);
                    }
                    foreach (MailFolderKind mappe in mapper)
                    {
                        jobber.Add(siden => Epost.Tjeneste.SearchAsync(konto, mappe, sporsmal, siden, 60, avbryt));
                    }
                }

                // Først de siste 35 dagene, så resten – da kommer ferske treff før de eldgamle
                foreach (DateTimeOffset? siden in new DateTimeOffset?[] { DateTimeOffset.Now.AddDays(-35), null })
                {
                    List<Task<IReadOnlyList<MessageSummary>>> kjorer = jobber.Select(j => Trygt(j(siden))).ToList();
                    while (kjorer.Count > 0)
                    {
                        Task<IReadOnlyList<MessageSummary>> ferdig = await Task.WhenAny(kjorer);
                        kjorer.Remove(ferdig);
                        IReadOnlyList<MessageSummary> funnet = await ferdig;
                        if (versjon != _sokVersjon)
                        {
                            return;
                        }
                        if (funnet.Count == 0)
                        {
                            continue;
                        }
                        foreach (MessageSummary m in funnet)
                        {
                            if (m.IsDraft)
                            {
                                continue;
                            }
                            string nokkel = SokNokkel(m);
                            // Samme e-post i innboksen og i arkivet (Gmail): plassen i innboksen gjelder
                            bool erInnboks = string.Equals(m.Folder, "INBOX", StringComparison.OrdinalIgnoreCase);
                            if (!fraServer.Contains(nokkel) || erInnboks)
                            {
                                treff[nokkel] = m;
                            }
                            fraServer.Add(nokkel);
                        }
                        Soklager.Legg(funnet);
                        Vis();
                    }
                }
            }
            catch (OperationCanceledException)
            {
                // Du skrev videre
            }
            catch (Exception feil)
            {
                Logg.Feil("Søk", feil);
            }
            finally
            {
                if (versjon == _sokVersjon)
                {
                    _sokSoker = false;
                    OppdaterSokLinje();
                    OppdaterTomTilstand();
                }
            }
        }

        /// <summary>En konto som ikke svarer, stopper ikke søket i de andre.</summary>
        private static async Task<IReadOnlyList<MessageSummary>> Trygt(Task<IReadOnlyList<MessageSummary>> sok)
        {
            try
            {
                return await sok;
            }
            catch (OperationCanceledException)
            {
                return Array.Empty<MessageSummary>();
            }
            catch (Exception feil)
            {
                Logg.Feil("Søk på serveren", feil);
                return Array.Empty<MessageSummary>();
            }
        }

        /// <summary>Lageret har fått mer i seg: legg til det som treffer, uten å røre det som står der.</summary>
        private async Task FriskOppLokaleTreffAsync(int versjon)
        {
            var sporsmal = new Sokesporsmal(SokTekst());
            if (sporsmal.ErTomt)
            {
                return;
            }
            List<MessageSummary> lokale = await Soklager.SokAsync(sporsmal, MaksSokTreff);
            if (versjon != _sokVersjon || _sokSoker)
            {
                return;
            }
            var kontoIder = new HashSet<Guid>(SokKontoer().Select(k => k.Id));
            var har = new HashSet<string>(_sokTreff.Select(SokNokkel), StringComparer.Ordinal);
            List<MessageSummary> nye = lokale.Where(m => kontoIder.Contains(m.AccountId) && !har.Contains(SokNokkel(m))).ToList();
            if (nye.Count == 0)
            {
                return;
            }
            _sokTreff = _sokTreff.Concat(nye).OrderByDescending(m => m.Date).Take(MaksSokTreff).ToList();
            VisListe();
            OppdaterSokLinje();
        }

        /// <summary>Linja under søkefeltet: hvor det letes, og hvor mange treff.</summary>
        private void OppdaterSokLinje()
        {
            if (!SokAktivt)
            {
                return;
            }
            SokRing.IsActive = _sokSoker;
            SokRing.Visibility = _sokSoker ? Visibility.Visible : Visibility.Collapsed;
            int n = _sokTreff.Count(m => !_skjult.ContainsKey(m.Id));
            string sted = SokAlleMapper.IsChecked == true ? "alle mapper"
                : _postkasse.Type == PostkasseType.Mappe ? "«" + (_postkasse.Tittel.Split(" – ")[0]) + "»"
                : _postkasse.Type == PostkasseType.Sendt ? "sendt"
                : _postkasse.Type == PostkasseType.Arkiv ? "arkivet"
                : "innboks og arkiv";
            SokStatus.Text = _sokSoker ? "Søker i " + sted + ": " + n + " treff så langt"
                : n >= MaksSokTreff ? "Over " + n + " treff i " + sted + " – de nyeste vises"
                : n == 1 ? "1 treff i " + sted
                : n + " treff i " + sted;
        }
    }
}
