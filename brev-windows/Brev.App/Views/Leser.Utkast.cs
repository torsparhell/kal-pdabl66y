using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// Utkast som kort i samtalen (som Brev iPhone/Mac 21.12.2026): et svar du har begynt på, står som kortet
    /// «Du · Utkast» under e-posten, med liten nøytral «Send nå» til venstre og «Skriv videre». «Send nå» sender uten å
    /// åpne skrivevinduet, med «Sender · Angre» i bobla; mangler utkastet mottaker eller vedlegget det snakker om,
    /// åpnes skrivevinduet i stedet.
    /// </summary>
    public sealed partial class Leser
    {
        private static readonly string[] UtkastVedleggsord = { "vedlagt", "vedlegg", "legger ved", "lagt ved", "attached", "attachment" };

        private void KladderEndret(object? sender, EventArgs e) => DispatcherQueue.TryEnqueue(ByggUtkastkort);

        private void ByggUtkastkort()
        {
            Utkast.Children.Clear();
            if (_apen == null || _kladd != null || _serverKladd)
            {
                return;
            }
            var ider = new HashSet<string>(_samtale.Select(m => m.Id), StringComparer.Ordinal) { _apen.Id };
            var meldingsIder = new HashSet<string>(
                _samtale.Select(m => m.MessageId ?? "").Append(_apen.Epost.MessageId ?? "").Where(m => m.Length > 0), StringComparer.Ordinal);
            foreach (Kladd kladd in KladdLager.Alle
                .Where(k => k.Status == KladdStatus.Skriver && k.Original is MessageSummary o && !k.ErTom
                    && (ider.Contains(o.Id) || (!string.IsNullOrEmpty(o.MessageId) && meldingsIder.Contains(o.MessageId!))))
                .OrderBy(k => k.Endret))
            {
                Utkast.Children.Add(Utkastkort(kladd));
            }
        }

        private UIElement Utkastkort(Kladd kladd)
        {
            var flate = new Grid { ColumnSpacing = 10, RowSpacing = 6 };
            flate.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            flate.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            flate.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            flate.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var hode = new TextBlock { VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap };
            hode.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = "Du", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            hode.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = " · Utkast", Foreground = new SolidColorBrush(Farger.Fest) });
            Grid.SetColumnSpan(hode, 2);
            flate.Children.Add(hode);

            // Starten av det du har skrevet (forhåndsvisning – kan kuttes som i lista)
            string tekst = kladd.EgenTekst.Replace("\r", " ").Replace("\n", " ").Trim();
            var forhand = new TextBlock
            {
                Text = tekst.Length == 0 ? "(ingen tekst ennå)" : tekst,
                MaxLines = 2,
                TextWrapping = TextWrapping.Wrap,
                TextTrimming = TextTrimming.CharacterEllipsis, // kutt-ok: forhåndsvisning av utkastet, som i Mail
                VerticalAlignment = VerticalAlignment.Center,
            };
            Grid.SetRow(forhand, 1);
            Grid.SetColumn(forhand, 1);
            flate.Children.Add(forhand);

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, VerticalAlignment = VerticalAlignment.Center };
            var sendInnhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            sendInnhold.Children.Add(new FontIcon { Glyph = "\uE724", FontSize = 13 });
            sendInnhold.Children.Add(new TextBlock { Text = "Send nå" });
            var send = new Button { Content = sendInnhold };
            ToolTipService.SetToolTip(send, "Send utkastet nå – kan angres i bobla nederst");
            send.Click += (_, _) => SendUtkastNaa(kladd);
            knapper.Children.Add(send);

            var skrivInnhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            skrivInnhold.Children.Add(new FontIcon { Glyph = "\uE70F", FontSize = 13 });
            skrivInnhold.Children.Add(new TextBlock { Text = "Skriv videre" });
            var skriv = new Button { Content = skrivInnhold };
            ToolTipService.SetToolTip(skriv, "Åpne utkastet i skrivevinduet");
            skriv.Click += (_, _) => HovedSide.Aktiv?.FortsettKladd(kladd);
            knapper.Children.Add(skriv);
            Grid.SetRow(knapper, 1);
            flate.Children.Add(knapper);

            return new Border
            {
                Child = flate,
                Padding = new Thickness(12, 8, 12, 10),
                CornerRadius = new CornerRadius(8),
                Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x22, 0x22, 0x24)),
                BorderBrush = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(0x66, 0xFF, 0x95, 0x00)),
                BorderThickness = new Thickness(1),
            };
        }

        /// <summary>«Send nå» på kortet. Trenger utkastet et valg (mottaker, konto, «vedlagt» uten vedlegg), åpnes skrivevinduet.</summary>
        private void SendUtkastNaa(Kladd kladd)
        {
            if (KladdLager.Finn(kladd.Id) == null || Utsending.SendesNaa(kladd))
            {
                return;
            }
            // Står utkastet åpent i et skrivevindu, lagres det som står der først
            Skrivevindu.LukkOgLagre(kladd.Id);
            string egen = (kladd.Emne + " " + kladd.EgenTekst).ToLowerInvariant();
            bool trengerValg = kladd.Til.Count + kladd.Kopi.Count + kladd.Blindkopi.Count == 0
                || Epost.Finn(kladd.KontoId) == null
                || (kladd.Vedlegg.Count == 0 && UtkastVedleggsord.Any(o => egen.Contains(o, StringComparison.Ordinal)));
            if (trengerValg)
            {
                HovedSide.Aktiv?.FortsettKladd(kladd);
                return;
            }
            Utsending.Send(kladd);
        }
    }
}
