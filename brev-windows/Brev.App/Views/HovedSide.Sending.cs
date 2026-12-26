using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Brev.Core;
using Brev.Win.Services;
using Brev.Win.ViewModels;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Brev.Win.Views
{
    /// <summary>
    /// Det arket «Sending» i skrivevinduet trenger i hovedvinduet: «Send og arkiver» (samtalen ut av lista med en
    /// gang, arkivert når svaret er levert) og linja «Send alle nå» øverst i Utboks.
    /// </summary>
    public sealed partial class HovedSide
    {
        /// <summary>«Send og arkiver» på vei ut: kladdens id → samtalen (ThreadKey, for svar som kommer imens) og e-postene i den.</summary>
        private readonly Dictionary<Guid, (string Traad, HashSet<string> Ider)> _sendOgArkiver = new Dictionary<Guid, (string Traad, HashSet<string> Ider)>();

        private bool SkjultAvSendOgArkiver(MessageSummary epost) =>
            _sendOgArkiver.Values.Any(v => v.Ider.Contains(epost.Id) || (v.Traad.Length > 0 && v.Traad == epost.ThreadKey));

        private void SendOgArkiverStartet(Kladd kladd)
        {
            if (!kladd.ArkiverEtterSending || kladd.Original is not MessageSummary original)
            {
                return;
            }
            _sendOgArkiver[kladd.Id] = (original.ThreadKey ?? "", SamtaleIder(original));
            VisListe();
        }

        private HashSet<string> SamtaleIder(MessageSummary original) =>
            new HashSet<string>(Samtale(original).Select(m => m.Id), StringComparer.Ordinal) { original.Id };

        /// <summary>Angre eller feil: samtalen kommer tilbake i lista.</summary>
        private void SendOgArkiverAngret(Kladd kladd)
        {
            if (_sendOgArkiver.Remove(kladd.Id))
            {
                VisListe();
            }
        }

        /// <summary>Svaret er levert: hele samtalen i innboksen arkiveres (også svar som kom i angrefristen).</summary>
        private void SendOgArkiverLevert(Kladd kladd)
        {
            _sendOgArkiver.Remove(kladd.Id);
            if (kladd.ArkiverEtterSending && kladd.Original is MessageSummary original)
            {
                _ = ArkiverSamtaleAsync(original);
            }
        }

        private async Task ArkiverSamtaleAsync(MessageSummary original)
        {
            string traad = original.ThreadKey ?? "";
            HashSet<string> ider = SamtaleIder(original);
            List<MessageSummary> samtale = _innboks
                .Where(m => !_skjult.ContainsKey(m.Id) && (ider.Contains(m.Id) || (traad.Length > 0 && m.ThreadKey == traad)))
                .ToList();
            var arkivert = new List<(Account Konto, MessageSummary Epost, MoveResult Flytt)>();
            foreach (MessageSummary m in samtale)
            {
                if (Epost.Finn(m.AccountId) is not Account konto)
                {
                    continue;
                }
                _skjult[m.Id] = null;
                try
                {
                    MoveResult flytt = await Epost.Tjeneste.ArchiveAsync(konto, m);
                    _skjult[m.Id] = DateTime.UtcNow;
                    FjernFraKilde(m.Id, true);
                    arkivert.Add((konto, m, flytt));
                }
                catch (Exception feil)
                {
                    _skjult.Remove(m.Id);
                    Feilbanner.Vis("Send og arkiver", feil);
                }
            }
            VisListe();
            if (arkivert.Count > 0)
            {
                // Angre tar samtalen tilbake i innboksen (svaret er sendt og blir ikke angret)
                Boble.Vis("Sendt, og samtalen er arkivert", () => _ = AngreArkivertSamtaleAsync(arkivert), 8);
            }
        }

        private async Task AngreArkivertSamtaleAsync(List<(Account Konto, MessageSummary Epost, MoveResult Flytt)> arkivert)
        {
            foreach ((Account konto, MessageSummary epost, MoveResult flytt) in arkivert)
            {
                try
                {
                    uint? nyUid = await Epost.Tjeneste.UndoMoveAsync(konto, flytt);
                    _skjult.Remove(epost.Id);
                    if (nyUid is uint uid)
                    {
                        LeggTilKilde(epost with { Uid = uid, Folder = flytt.SourceFolder }, true);
                    }
                }
                catch (Exception feil)
                {
                    Feilbanner.Vis("Angre arkivering", feil);
                }
            }
            VisListe();
            await HentAsync();
        }

        /// <summary>Øverst i Utboks: hvor mange som venter på nett, og «Send alle nå» (som iPhone/Mac). Planlagt e-post venter til sin tid.</summary>
        private void VisUtbokslinje()
        {
            if (_postkasse.Type != PostkasseType.Utboks)
            {
                return;
            }
            int venter = KladdLager.Utboks.Count(k => k.Status == KladdStatus.Utboks && !Utsending.VenterPaaDeg(k));
            if (venter == 0)
            {
                return;
            }
            var rad = new Grid { ColumnSpacing = 10, Padding = new Thickness(16, 6, 12, 6) };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(new TextBlock
            {
                Text = venter == 1 ? "1 e-post venter på nett" : venter + " e-poster venter på nett",
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap,
            });
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            innhold.Children.Add(new FontIcon { Glyph = "\uE724", FontSize = 13 });
            innhold.Children.Add(new TextBlock { Text = "Send alle nå" });
            var knapp = new Button { Content = innhold };
            ToolTipService.SetToolTip(knapp, "Prøv å sende alt som venter, uten å vente på neste forsøk");
            knapp.Click += (_, _) => _ = Utsending.SendAltIUtboksNaaAsync();
            Grid.SetColumn(knapp, 1);
            rad.Children.Add(knapp);
            Feillinjer.Children.Add(rad);
        }

        // ---- «Ingen svar fra …»: påminnelsene fra «Påminn hvis ingen svarer» (brev_oppfolging, som iPhone/Mac) ----

        private sealed record Oppfolging(string Id, string MessageId, string Emne, string Til, DateTimeOffset Frist);

        private List<Oppfolging> _oppfolging = new List<Oppfolging>();
        private readonly HashSet<string> _oppfolgingFerdig = new HashSet<string>(StringComparer.Ordinal);
        private DateTime _oppfolgingHentet = DateTime.MinValue;
        private bool _henterOppfolging;

        /// <summary>
        /// Henter påminnelsene (høyst hvert 10. minutt). Har det kommet et svar i innboksen på e-posten, meldes
        /// påminnelsen ferdig av seg selv. De som har gått ut uten svar, står som linjer øverst i innboksen.
        /// </summary>
        private async Task HentOppfolgingAsync()
        {
            if (_henterOppfolging || !Kontohenting.ErInnlogget || DateTime.UtcNow - _oppfolgingHentet < TimeSpan.FromMinutes(10))
            {
                return;
            }
            _henterOppfolging = true;
            try
            {
                string svar = await Kontohenting.Synk.RpcAsync("brev_oppfolging_liste", new System.Text.Json.Nodes.JsonObject { ["p_token"] = null });
                _oppfolgingHentet = DateTime.UtcNow;
                var liste = new List<Oppfolging>();
                using (System.Text.Json.JsonDocument json = System.Text.Json.JsonDocument.Parse(svar))
                {
                    if (json.RootElement.ValueKind == System.Text.Json.JsonValueKind.Array)
                    {
                        foreach (System.Text.Json.JsonElement e in json.RootElement.EnumerateArray())
                        {
                            static string Tekst(System.Text.Json.JsonElement rad, string navn) =>
                                rad.TryGetProperty(navn, out System.Text.Json.JsonElement v) && v.ValueKind == System.Text.Json.JsonValueKind.String ? v.GetString() ?? "" : "";
                            string id = Tekst(e, "id");
                            if (id.Length == 0 || _oppfolgingFerdig.Contains(id)
                                || !DateTimeOffset.TryParse(Tekst(e, "frist"), System.Globalization.CultureInfo.InvariantCulture,
                                    System.Globalization.DateTimeStyles.AssumeUniversal, out DateTimeOffset frist))
                            {
                                continue;
                            }
                            liste.Add(new Oppfolging(id, Tekst(e, "message_id").Trim().Trim('<', '>'), Tekst(e, "emne"),
                                Tekst(e, "til").Length > 0 ? Tekst(e, "til") : Tekst(e, "til_adresse"), frist));
                        }
                    }
                }
                // Svar i innboksen som viser til e-posten: påminnelsen er ferdig
                foreach (Oppfolging o in liste.ToList())
                {
                    if (o.MessageId.Length > 0 && _innboks.Any(m => string.Equals((m.InReplyTo ?? "").Trim('<', '>'), o.MessageId, StringComparison.OrdinalIgnoreCase)
                        || m.References.Any(r => string.Equals(r.Trim('<', '>'), o.MessageId, StringComparison.OrdinalIgnoreCase))))
                    {
                        liste.Remove(o);
                        _ = OppfolgingFerdigAsync(o.Id);
                    }
                }
                _oppfolging = liste;
                VisFeillinjer();
            }
            catch (Exception feil)
            {
                Logg.Feil("Hente påminnelsene (ingen svar)", feil); // Stille: prøves igjen ved neste henting
            }
            finally
            {
                _henterOppfolging = false;
            }
        }

        private static async Task OppfolgingFerdigAsync(string id)
        {
            try
            {
                await Kontohenting.Synk.RpcAsync("brev_oppfolging_ferdig", new System.Text.Json.Nodes.JsonObject { ["p_token"] = null, ["p_id"] = id });
            }
            catch (Exception feil)
            {
                Feilbanner.Vis("Påminnelse ferdig", feil, () => OppfolgingFerdigAsync(id));
            }
        }

        /// <summary>Øverst i innboksen: «Ingen svar fra Kari på «Emne»» med «Ferdig» – høyst tre om gangen, de eldste først.</summary>
        private void VisOppfolgingslinjer()
        {
            if (_postkasse.Type != PostkasseType.Innboks)
            {
                return;
            }
            foreach (Oppfolging o in _oppfolging.Where(p => p.Frist <= DateTimeOffset.Now).OrderBy(p => p.Frist).Take(3))
            {
                var rad = new Grid { ColumnSpacing = 10, Padding = new Thickness(16, 6, 12, 6) };
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                rad.Children.Add(new FontIcon { Glyph = "\uEA8F", FontSize = 14, Foreground = new Microsoft.UI.Xaml.Media.SolidColorBrush(Farger.Fest), VerticalAlignment = VerticalAlignment.Center });
                var tekst = new TextBlock { TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
                tekst.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = "Ingen svar fra " });
                tekst.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = o.Til.Length > 0 ? o.Til : "mottakeren", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
                if (o.Emne.Trim().Length > 0)
                {
                    tekst.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = " på «" + o.Emne.Trim() + "»" });
                }
                Grid.SetColumn(tekst, 1);
                rad.Children.Add(tekst);
                var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                innhold.Children.Add(new FontIcon { Glyph = "\uE73E", FontSize = 13 });
                innhold.Children.Add(new TextBlock { Text = "Ferdig" });
                var knapp = new Button { Content = innhold };
                ToolTipService.SetToolTip(knapp, "Ta bort påminnelsen – kan angres i bobla");
                Oppfolging valgt = o;
                knapp.Click += (_, _) => OppfolgingFerdig(valgt);
                Grid.SetColumn(knapp, 2);
                rad.Children.Add(knapp);
                Feillinjer.Children.Add(rad);
            }
        }

        /// <summary>«Ferdig»: linja går bort med en gang, Angre i bobla. Serveren får beskjed når angrefristen (7 s) er ute.</summary>
        private void OppfolgingFerdig(Oppfolging o)
        {
            int plass = _oppfolging.IndexOf(o);
            if (plass < 0)
            {
                return;
            }
            _oppfolging.RemoveAt(plass);
            _oppfolgingFerdig.Add(o.Id);
            VisFeillinjer();
            bool angret = false;
            Microsoft.UI.Dispatching.DispatcherQueueTimer klokke = DispatcherQueue.CreateTimer();
            klokke.Interval = TimeSpan.FromSeconds(7);
            klokke.IsRepeating = false;
            klokke.Tick += (_, _) =>
            {
                klokke.Stop();
                if (!angret)
                {
                    _ = OppfolgingFerdigAsync(o.Id);
                }
            };
            klokke.Start();
            Boble.Vis("Påminnelsen er ferdig", () =>
            {
                angret = true;
                klokke.Stop();
                _oppfolgingFerdig.Remove(o.Id);
                _oppfolging.Insert(Math.Min(plass, _oppfolging.Count), o);
                VisFeillinjer();
            }, 6);
        }
    }
}
