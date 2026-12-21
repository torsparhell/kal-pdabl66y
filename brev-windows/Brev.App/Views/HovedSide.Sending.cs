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
        /// <summary>«Send og arkiver» på vei ut: kladdens id → samtalen (ThreadKey) og e-posten det ble svart på.</summary>
        private readonly Dictionary<Guid, (string Traad, string OriginalId)> _sendOgArkiver = new Dictionary<Guid, (string Traad, string OriginalId)>();

        private bool SkjultAvSendOgArkiver(MessageSummary epost) =>
            _sendOgArkiver.Values.Any(v => v.OriginalId == epost.Id || (v.Traad.Length > 0 && v.Traad == epost.ThreadKey));

        private void SendOgArkiverStartet(Kladd kladd)
        {
            if (!kladd.ArkiverEtterSending || kladd.Original is not MessageSummary original)
            {
                return;
            }
            _sendOgArkiver[kladd.Id] = (original.ThreadKey ?? "", original.Id);
            VisListe();
        }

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
            List<MessageSummary> samtale = _innboks
                .Where(m => !_skjult.ContainsKey(m.Id) && (m.Id == original.Id || (traad.Length > 0 && m.ThreadKey == traad)))
                .ToList();
            int arkivert = 0;
            foreach (MessageSummary m in samtale)
            {
                if (Epost.Finn(m.AccountId) is not Account konto)
                {
                    continue;
                }
                _skjult[m.Id] = null;
                try
                {
                    await Epost.Tjeneste.ArchiveAsync(konto, m);
                    _skjult[m.Id] = DateTime.UtcNow;
                    FjernFraKilde(m.Id, true);
                    arkivert++;
                }
                catch (Exception feil)
                {
                    _skjult.Remove(m.Id);
                    Feilbanner.Vis("Send og arkiver", feil);
                }
            }
            VisListe();
            if (arkivert > 0)
            {
                VisBoble("Sendt, og samtalen er arkivert", angre: false);
            }
        }

        /// <summary>Øverst i Utboks: hvor mange som venter på nett, og «Send alle nå» (som iPhone/Mac). Planlagt e-post venter til sin tid.</summary>
        private void VisUtbokslinje()
        {
            if (_postkasse.Type != PostkasseType.Utboks)
            {
                return;
            }
            int venter = KladdLager.Utboks.Count(k => k.Status == KladdStatus.Utboks);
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
    }
}
