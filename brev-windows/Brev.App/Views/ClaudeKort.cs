using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;

namespace Brev.Win.Views
{
    /// <summary>
    /// «✦ Hva gjør vi med denne?» (Tor 18.12.2026, skisse godkjent): rett under e-posten i leseren. Ett klikk sender
    /// e-posten til Claude (Opus). Svaret kommer på samme sted: hva det gjelder, hva det bygger på, valg å klikke
    /// seg gjennom (et valg kan åpne et nytt nivå), og retninger til i morgen som krysses av og lagres. Alt med mus –
    /// mikrofonen («Si noe om denne») er eneste måte å si noe selv. Utkast åpner i skrivevinduet; ingenting sendes herfra.
    /// Den store knappen spør Opus; de to små delene helt til høyre («Sonnet», «Haiku») spør en billigere modell.
    /// HovedSide gjør selve kallene og handlingene (se HovedSide.Claude.cs).
    /// </summary>
    public sealed class ClaudeKort : UserControl
    {
        private readonly StackPanel _innhold = new StackPanel { Spacing = 10 };
        private ClaudeSvar? _svar;
        private readonly Stack<(string Tittel, ClaudeNiva Niva)> _nivaer = new Stack<(string, ClaudeNiva)>();
        private readonly HashSet<string> _hint = new HashSet<string>();
        /// <summary>Svar Tor har foldet sammen (Tor 18.12.2026). Huskes per svar, altså per e-post mens Brev er åpent.</summary>
        private readonly HashSet<ClaudeSvar> _foldet = new HashSet<ClaudeSvar>(ReferenceEqualityComparer.Instance);

        /// <summary>Tor vil ha valg fra Opus (tale = det han sa med mikrofonen, null = bare klikk).</summary>
        public event EventHandler<string?>? Bestilt;
        /// <summary>Den lille delen til høyre i knappen: samme spørsmål til «sonnet» eller «haiku» (Tor 18.12.2026).</summary>
        public event EventHandler<string>? BestiltModell;
        /// <summary>Mikrofonen: HovedSide lytter og sender det han sa som <see cref="Bestilt"/>.</summary>
        public event EventHandler? Snakk;
        /// <summary>«Andre valg»: nye valg uten dem han har sett.</summary>
        public event EventHandler<IReadOnlyList<string>>? AndreValg;
        /// <summary>Et valg som gjør noe (ikke Neste). Stien er titlene han klikket seg gjennom.</summary>
        public event EventHandler<(ClaudeValg Valg, IReadOnlyList<string> Sti)>? Valgt;
        /// <summary>Hintene han krysset av og lagret til i morgen.</summary>
        public event EventHandler<IReadOnlyList<string>>? HintLagret;
        /// <summary>Avbryt mens Claude jobber.</summary>
        public event EventHandler? Avbrutt;

        public ClaudeKort()
        {
            Content = new Border
            {
                Margin = new Thickness(16, 6, 16, 8),
                Child = _innhold,
            };
            VisStart();
        }

        private static Brush Blaa => (Brush)Application.Current.Resources["BrevBlaa"];

        private static Brush BlaaSvak => new SolidColorBrush(Windows.UI.Color.FromArgb(0x22, 0x21, 0x72, 0xF2));

        private static Brush Grense => new SolidColorBrush(Windows.UI.Color.FromArgb(0x55, 0x21, 0x72, 0xF2));

        private static Brush Gra => new SolidColorBrush(Windows.UI.Color.FromArgb(0x99, 0xFF, 0xFF, 0xFF));

        // ---- Tilstandene ----

        /// <summary>Hvile: den store blå knappen og mikrofonen.</summary>
        public void VisStart()
        {
            _svar = null;
            _nivaer.Clear();
            _hint.Clear();
            _innhold.Children.Clear();
            var rad = new Grid { ColumnSpacing = 8 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var stor = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left,
                Padding = new Thickness(14, 10, 14, 10),
                Background = Blaa,
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                CornerRadius = new CornerRadius(10),
                Content = Linje("\uE945", "Hva gjør vi med denne?", 15, FontWeights.SemiBold),
            };
            ToolTipService.SetToolTip(stor, "Claude leser e-posten, samtalen, Regnskap, gjørelista og kalenderen og gir deg valg");
            stor.Click += (_, _) => Bestilt?.Invoke(this, null);

            // Den store knappen med en liten del helt til høyre: send til Sonnet eller Haiku i stedet (Tor 18.12.2026:
            // «for enkelte mail hadde det holdt med Haiku eller Sonnet»). Samme blå, smal skillestrek imellom.
            var hel = new Grid();
            hel.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            hel.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            stor.CornerRadius = new CornerRadius(10, 0, 0, 10);
            hel.Children.Add(stor);
            var modeller = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 1, Margin = new Thickness(1, 0, 0, 0) };
            foreach ((string kode, string navn, string hjelp, bool siste) in new[]
            {
                ("sonnet", "Sonnet", "Send til Sonnet: raskere og billigere enn Opus, litt mindre grundig", false),
                ("haiku", "Haiku", "Send til Haiku: raskest og nesten gratis, best på enkle e-poster", true),
            })
            {
                var m = new Button
                {
                    VerticalAlignment = VerticalAlignment.Stretch,
                    Padding = new Thickness(11, 6, 11, 6),
                    Background = Blaa,
                    Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                    CornerRadius = siste ? new CornerRadius(0, 10, 10, 0) : new CornerRadius(0),
                    Content = new TextBlock { Text = navn, FontSize = 13, Opacity = 0.9, VerticalAlignment = VerticalAlignment.Center },
                };
                ToolTipService.SetToolTip(m, hjelp);
                m.Click += (_, _) => BestiltModell?.Invoke(this, kode);
                modeller.Children.Add(m);
            }
            Grid.SetColumn(modeller, 1);
            hel.Children.Add(modeller);
            rad.Children.Add(hel);

            var mik = new Button { Padding = new Thickness(12, 10, 12, 10), CornerRadius = new CornerRadius(10), Content = Linje("\uE720", "Si noe", 14, FontWeights.Normal) };
            ToolTipService.SetToolTip(mik, "Si hva du tenker om e-posten, så gir Claude valg ut fra det");
            mik.Click += (_, _) => Snakk?.Invoke(this, EventArgs.Empty);
            Grid.SetColumn(mik, 1);
            rad.Children.Add(mik);
            _innhold.Children.Add(rad);
        }

        /// <summary>Venter: Claude leser (10–40 sekunder).</summary>
        public void VisVenter(string? tale)
        {
            _innhold.Children.Clear();
            var kort = Kort();
            var sp = new StackPanel { Spacing = 8 };
            sp.Children.Add(Overskrift("Claude ser på det"));
            if (!string.IsNullOrWhiteSpace(tale))
            {
                sp.Children.Add(new TextBlock { Text = "«" + tale + "»", TextWrapping = TextWrapping.Wrap, Opacity = 0.75, FontSize = 13 });
            }
            // Venting som er gøy (gjennomgang 21.12.2026): snurrende ring i Brevs blå, ikke en grå strek
            sp.Children.Add(Animasjon.Venter("Leser e-posten, samtalen, Regnskap, gjørelista og kalenderen", Blaa));
            var avbryt = new Button { Content = "Avbryt", HorizontalAlignment = HorizontalAlignment.Left };
            avbryt.Click += (_, _) => Avbrutt?.Invoke(this, EventArgs.Empty);
            sp.Children.Add(avbryt);
            kort.Child = sp;
            _innhold.Children.Add(kort);
        }

        /// <summary>Svaret: les, grunnlag, valg, retninger til i morgen og bunnlinja.</summary>
        public void VisSvar(ClaudeSvar svar)
        {
            _svar = svar;
            _nivaer.Clear();
            _hint.Clear();
            Tegn();
            // Valgene er klare: liten sprett i stedet for et kort som bare byttes ut
            if (_innhold.Children.Count > 0 && _innhold.Children[0] is FrameworkElement forste)
            {
                Animasjon.Sprett(forste);
            }
        }

        /// <summary>Etter et valg: én linje om hva som skjedde, og vei tilbake til valgene.</summary>
        public void VisFerdig(string hva)
        {
            _innhold.Children.Clear();
            var kort = Kort();
            var sp = new StackPanel { Spacing = 8 };
            var ferdig = Linje("\uE73E", hva, 14, FontWeights.SemiBold);
            sp.Children.Add(ferdig);
            if (_svar != null)
            {
                var tilbake = new HyperlinkButton { Content = "Tilbake til valgene", Padding = new Thickness(0) };
                tilbake.Click += (_, _) => { _nivaer.Clear(); Tegn(); };
                sp.Children.Add(tilbake);
            }
            kort.Child = sp;
            _innhold.Children.Add(kort);
            Animasjon.Sprett(kort);
        }

        private void Tegn()
        {
            if (_svar == null)
            {
                VisStart();
                return;
            }
            ClaudeSvar svar = _svar;
            _innhold.Children.Clear();
            var kort = Kort();
            var sp = new StackPanel { Spacing = 8 };
            if (_foldet.Contains(svar))
            {
                TegnFoldet(svar);
                return;
            }
            ClaudeNiva niva = _nivaer.Count > 0 ? _nivaer.Peek().Niva : new ClaudeNiva(svar.Les, svar.Valg);

            // Toppen: overskrift (eller stien tilbake) og «Skjul» til høyre, som folder kortet til én linje (Tor 18.12.2026)
            var topp = new Grid();
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            topp.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            if (_nivaer.Count > 0)
            {
                var sti = string.Join(" / ", _nivaer.Reverse().Select(n => n.Tittel));
                var tilbake = new HyperlinkButton { Padding = new Thickness(0), Content = Linje("\uE76B", "Claude / " + sti, 12, FontWeights.Normal) };
                tilbake.Click += (_, _) => { _nivaer.Pop(); Tegn(); };
                topp.Children.Add(tilbake);
            }
            else
            {
                topp.Children.Add(Overskrift("Claude"));
            }
            var skjul = new Button
            {
                Padding = new Thickness(8, 3, 8, 4),
                Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
                BorderThickness = new Thickness(0),
                VerticalAlignment = VerticalAlignment.Top,
                Content = Linje("\uE70E", "Skjul", 12, FontWeights.Normal),
            };
            ToolTipService.SetToolTip(skjul, "Fold svaret sammen til én linje. Trykk på linja for å se det igjen.");
            skjul.Click += (_, _) => { _foldet.Add(svar); Tegn(); };
            Grid.SetColumn(skjul, 1);
            topp.Children.Add(skjul);
            sp.Children.Add(topp);

            if (!string.IsNullOrWhiteSpace(niva.Les))
            {
                sp.Children.Add(new TextBlock { Text = niva.Les, TextWrapping = TextWrapping.Wrap, FontSize = 14, LineHeight = 21 });
            }

            if (_nivaer.Count == 0 && svar.Grunnlag.Count > 0)
            {
                var merker = new Flytpanel { Mellomrom = 6, Linjeavstand = 6 };
                foreach (string g in svar.Grunnlag)
                {
                    merker.Children.Add(new Border
                    {
                        CornerRadius = new CornerRadius(6),
                        Padding = new Thickness(7, 2, 7, 3),
                        BorderThickness = new Thickness(1),
                        BorderBrush = new SolidColorBrush(Windows.UI.Color.FromArgb(0x33, 0xFF, 0xFF, 0xFF)),
                        Child = new TextBlock { Text = g, FontSize = 12, Foreground = Gra, TextWrapping = TextWrapping.Wrap },
                    });
                }
                sp.Children.Add(merker);
            }

            if (_nivaer.Count == 0)
            {
                sp.Children.Add(Smaa("Gjør nå"));
            }
            sp.Children.Add(Valgrutenett(niva.Valg));

            if (_nivaer.Count == 0 && svar.Hint.Count > 0)
            {
                sp.Children.Add(Smaa("Gi meg retning til i morgen (velg så mange du vil)"));
                var hint = new Flytpanel { Mellomrom = 6, Linjeavstand = 6 };
                foreach (string h in svar.Hint)
                {
                    var b = new ToggleButton
                    {
                        Content = new TextBlock { Text = h, TextWrapping = TextWrapping.Wrap, FontSize = 13 },
                        IsChecked = _hint.Contains(h),
                        CornerRadius = new CornerRadius(14),
                        Padding = new Thickness(12, 5, 12, 6),
                    };
                    b.Click += (_, _) =>
                    {
                        if (b.IsChecked == true) _hint.Add(h); else _hint.Remove(h);
                        Tegn();
                    };
                    hint.Children.Add(b);
                }
                sp.Children.Add(hint);
                if (_hint.Count > 0)
                {
                    var lagre = new Button
                    {
                        Background = Blaa,
                        Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                        Content = Linje("\uE74E", "Lagre til i morgen (" + _hint.Count + ")", 14, FontWeights.SemiBold),
                    };
                    lagre.Click += (_, _) =>
                    {
                        var valgte = svar.Hint.Where(_hint.Contains).ToList();
                        _hint.Clear();
                        HintLagret?.Invoke(this, valgte);
                    };
                    sp.Children.Add(lagre);
                }
            }

            // Bunnlinja: mikrofonen og nye valg
            var bunn = new Grid { ColumnSpacing = 8, Margin = new Thickness(0, 4, 0, 0) };
            bunn.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            bunn.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            bunn.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var mik = new Button { CornerRadius = new CornerRadius(15), Content = Linje("\uE720", "Si noe om denne", 13, FontWeights.Normal) };
            mik.Click += (_, _) => Snakk?.Invoke(this, EventArgs.Empty);
            bunn.Children.Add(mik);
            var andre = new Button { Content = Linje("\uE72C", "Andre valg", 13, FontWeights.Normal) };
            andre.Click += (_, _) => AndreValg?.Invoke(this, AlleTitler(svar.Valg).ToList());
            Grid.SetColumn(andre, 1);
            bunn.Children.Add(andre);
            var info = new TextBlock
            {
                Text = svar.ModellNavn + " · " + Math.Round(svar.Sekunder) + " s",
                FontSize = 12, Opacity = 0.5, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Right,
            };
            Grid.SetColumn(info, 2);
            bunn.Children.Add(info);
            sp.Children.Add(bunn);

            kort.Child = sp;
            _innhold.Children.Add(kort);
            Animasjon.TonInn(kort, 6, 180); // utvid/bytt nivå glir inn i stedet for å hoppe (gjennomgang 21.12.2026)
        }

        /// <summary>Foldet sammen: én smal linje som viser svaret igjen når han trykker på den. Valgene og avkryssingene står som før.</summary>
        private void TegnFoldet(ClaudeSvar svar)
        {
            var rad = new Grid { ColumnSpacing = 10 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(Overskrift("Claude"));
            int antall = svar.Valg.Count;
            var info = new TextBlock
            {
                Text = antall + " valg · " + svar.ModellNavn,
                FontSize = 12, Opacity = 0.55, VerticalAlignment = VerticalAlignment.Center,
            };
            Grid.SetColumn(info, 1);
            rad.Children.Add(info);
            var vis = Linje("\uE70D", "Vis", 12, FontWeights.Normal);
            Grid.SetColumn((FrameworkElement)vis, 2);
            rad.Children.Add(vis);
            var knapp = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(14, 8, 14, 8),
                CornerRadius = new CornerRadius(12),
                Background = BlaaSvak,
                BorderBrush = Grense,
                BorderThickness = new Thickness(1),
                Content = rad,
            };
            ToolTipService.SetToolTip(knapp, "Vis svaret fra Claude");
            knapp.Click += (_, _) => { _foldet.Remove(svar); Tegn(); };
            _innhold.Children.Add(knapp);
            Animasjon.TonInn(knapp, -6, 160);
        }

        private static IEnumerable<string> AlleTitler(IEnumerable<ClaudeValg> valg) =>
            valg.SelectMany(v => new[] { v.Tittel }.Concat(v.Neste == null ? Enumerable.Empty<string>() : AlleTitler(v.Neste.Valg)));

        /// <summary>Valgene i to kolonner (én når leseren er smal).</summary>
        private UIElement Valgrutenett(IReadOnlyList<ClaudeValg> valg)
        {
            var g = new Grid { ColumnSpacing = 6, RowSpacing = 6 };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            for (int i = 0; i < (valg.Count + 1) / 2; i++)
            {
                g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            }
            for (int i = 0; i < valg.Count; i++)
            {
                ClaudeValg v = valg[i];
                var knapp = Valgknapp(v);
                Grid.SetRow(knapp, i / 2);
                Grid.SetColumn(knapp, i % 2);
                if (i == valg.Count - 1 && valg.Count % 2 == 1)
                {
                    Grid.SetColumnSpan(knapp, 2);
                }
                g.Children.Add(knapp);
            }
            return g;
        }

        private Button Valgknapp(ClaudeValg v)
        {
            string ikon = v.Type switch
            {
                ClaudeValgType.Utkast => "\uE70F",
                ClaudeValgType.Arkiver => "\uE7B8",
                ClaudeValgType.IMorgen => "\uE708",
                ClaudeValgType.Gjoremal => "\uE73A",
                ClaudeValgType.Neste => "\uE8AB",
                _ => "\uE946",
            };
            var tekst = new StackPanel { Spacing = 2 };
            tekst.Children.Add(new TextBlock { Text = v.Tittel, FontWeight = FontWeights.SemiBold, FontSize = 14, TextWrapping = TextWrapping.Wrap });
            if (!string.IsNullOrWhiteSpace(v.Beskrivelse))
            {
                tekst.Children.Add(new TextBlock { Text = v.Beskrivelse, FontSize = 12, Opacity = 0.7, TextWrapping = TextWrapping.Wrap });
            }
            // Utkast skal ikke se ut som Send (Tor 18.12.2026): si tydelig at det bare åpner et utkast
            if (v.Type == ClaudeValgType.Utkast)
            {
                tekst.Children.Add(new TextBlock { Text = "Åpner utkast i skrivevinduet. Du sender selv.", FontSize = 11, Foreground = Blaa, TextWrapping = TextWrapping.Wrap });
            }
            var rad = new Grid { ColumnSpacing = 10 };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            rad.Children.Add(new FontIcon { Glyph = ikon, FontSize = 16, Foreground = Blaa, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 2, 0, 0) });
            Grid.SetColumn(tekst, 1);
            rad.Children.Add(tekst);
            if (v.Type == ClaudeValgType.Neste)
            {
                var pil = new FontIcon { Glyph = "\uE76C", FontSize = 12, Opacity = 0.6, VerticalAlignment = VerticalAlignment.Center };
                Grid.SetColumn(pil, 2);
                rad.Children.Add(pil);
            }
            var knapp = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                VerticalContentAlignment = VerticalAlignment.Top,
                Padding = new Thickness(12, 9, 12, 10),
                CornerRadius = new CornerRadius(8),
                Content = rad,
            };
            knapp.Click += (_, _) =>
            {
                if (v.Type == ClaudeValgType.Neste && v.Neste != null)
                {
                    _nivaer.Push((v.Tittel, v.Neste));
                    Tegn();
                    return;
                }
                var sti = _nivaer.Reverse().Select(n => n.Tittel).Append(v.Tittel).ToList();
                Valgt?.Invoke(this, (v, sti));
            };
            return knapp;
        }

        // ---- Byggeklosser ----

        private static Border Kort() => new Border
        {
            Background = BlaaSvak,
            BorderBrush = Grense,
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12),
            Padding = new Thickness(14, 12, 14, 12),
        };

        private static UIElement Overskrift(string tekst)
        {
            var sp = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            sp.Children.Add(new FontIcon { Glyph = "\uE945", FontSize = 14, Foreground = Blaa });
            sp.Children.Add(new TextBlock { Text = tekst, FontSize = 13, FontWeight = FontWeights.SemiBold, Foreground = Blaa });
            return sp;
        }

        private static TextBlock Smaa(string tekst) => new TextBlock { Text = tekst, FontSize = 12, Opacity = 0.6, Margin = new Thickness(0, 4, 0, 0) };

        private static UIElement Linje(string glyf, string tekst, double storrelse, Windows.UI.Text.FontWeight vekt)
        {
            var sp = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            sp.Children.Add(new FontIcon { Glyph = glyf, FontSize = storrelse });
            sp.Children.Add(new TextBlock { Text = tekst, FontSize = storrelse, FontWeight = vekt, TextWrapping = TextWrapping.Wrap });
            return sp;
        }
    }
}
