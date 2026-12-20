using System;
using System.Collections.Generic;
using System.Linq;
using Brev.Core;
using Brev.Win.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using VirtualKey = Windows.System.VirtualKey;

namespace Brev.Win.Views
{
    /// <summary>
    /// Til, Kopi og Blindkopi i skrivevinduet: adressene som navnebobler (× eller Backspace fjerner), og et felt
    /// der du skriver. Forslagene kommer fra e-posten som er hentet og kontoene dine; Enter eller Tab tar det
    /// første forslaget, komma eller semikolon gjør det du har skrevet om til en boble.
    /// </summary>
    public sealed class Adressefelt : UserControl
    {
        private readonly Flytpanel _panel;
        private readonly AutoSuggestBox _felt;
        private readonly List<EmailAddress> _adresser = new List<EmailAddress>();
        private IReadOnlyList<EmailAddress> _forslag = Array.Empty<EmailAddress>();

        public Adressefelt()
        {
            _felt = new AutoSuggestBox
            {
                MinWidth = 220,
                UpdateTextOnSelect = false,
                BorderThickness = new Thickness(0),
                Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
            };
            _felt.Resources["TextControlBackground"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.Resources["TextControlBackgroundPointerOver"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.Resources["TextControlBackgroundFocused"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.Resources["TextControlBorderBrush"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.Resources["TextControlBorderBrushPointerOver"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.Resources["TextControlBorderBrushFocused"] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            _felt.TextChanged += Felt_TextChanged;
            _felt.QuerySubmitted += Felt_QuerySubmitted;
            _felt.PreviewKeyDown += Felt_PreviewKeyDown;
            _felt.LostFocus += (_, _) => GjorOmTekst();

            _panel = new Flytpanel { Mellomrom = 4, Linjeavstand = 4 };
            _panel.Children.Add(_felt);
            Content = _panel;
        }

        /// <summary>Adressene er endret (lagt til eller fjernet).</summary>
        public event EventHandler? Endret;

        /// <summary>Navnet på feltet for skjermleseren («Til», «Kopi» …).</summary>
        public string Navn
        {
            set => Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(_felt, value);
        }

        public IReadOnlyList<EmailAddress> Adresser => _adresser;

        /// <summary>Teksten som er skrevet, men ikke gjort om til en boble ennå.</summary>
        public string UferdigTekst => _felt.Text.Trim();

        public void Sett(IEnumerable<EmailAddress> adresser)
        {
            _adresser.Clear();
            foreach (EmailAddress a in adresser)
            {
                if (!string.IsNullOrWhiteSpace(a.Address) && !_adresser.Any(x => Lik(x, a)))
                {
                    _adresser.Add(a);
                }
            }
            ByggBobler();
        }

        /// <summary>Setter markøren i feltet.</summary>
        public void Fokus() => _felt.Focus(FocusState.Programmatic);

        /// <summary>
        /// Gjør teksten som står igjen om til en boble (før sending og lagring).
        /// Gir teksten tilbake når den ikke er en gyldig adresse, ellers null.
        /// </summary>
        public string? GjorOmTekst()
        {
            string tekst = _felt.Text.Trim();
            if (tekst.Length == 0)
            {
                return null;
            }
            var ugyldige = new List<string>();
            bool lagtTil = false;
            foreach (string del in tekst.Split(new[] { ',', ';', '\n', '\r' }, StringSplitOptions.RemoveEmptyEntries))
            {
                EmailAddress? a = Adressebok.Tolk(del);
                if (a != null)
                {
                    lagtTil |= LeggTil(a, varsle: false);
                }
                else if (del.Trim().Length > 0)
                {
                    ugyldige.Add(del.Trim());
                }
            }
            _felt.Text = string.Join(", ", ugyldige);
            if (lagtTil)
            {
                ByggBobler();
                Endret?.Invoke(this, EventArgs.Empty);
            }
            return ugyldige.Count == 0 ? null : string.Join(", ", ugyldige);
        }

        private bool LeggTil(EmailAddress adresse, bool varsle = true)
        {
            if (_adresser.Any(x => Lik(x, adresse)))
            {
                return false;
            }
            string navn = string.IsNullOrWhiteSpace(adresse.Name) ? Adressebok.NavnFor(adresse.Address) : adresse.Name;
            _adresser.Add(new EmailAddress(navn, adresse.Address.Trim()));
            if (varsle)
            {
                ByggBobler();
                Endret?.Invoke(this, EventArgs.Empty);
            }
            return true;
        }

        private void Fjern(EmailAddress adresse)
        {
            if (_adresser.Remove(adresse))
            {
                ByggBobler();
                Endret?.Invoke(this, EventArgs.Empty);
                _felt.Focus(FocusState.Programmatic);
            }
        }

        private static bool Lik(EmailAddress a, EmailAddress b) =>
            string.Equals(a.Address.Trim(), b.Address.Trim(), StringComparison.OrdinalIgnoreCase);

        private void ByggBobler()
        {
            _panel.Children.Clear();
            foreach (EmailAddress a in _adresser)
            {
                _panel.Children.Add(Boble(a));
            }
            _panel.Children.Add(_felt);
        }

        private UIElement Boble(EmailAddress adresse)
        {
            var innhold = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4 };
            innhold.Children.Add(new TextBlock
            {
                Text = adresse.Display,
                FontSize = 13,
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap,
            });
            var fjern = new Button
            {
                Width = 20,
                Height = 20,
                Padding = new Thickness(0),
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent),
                BorderThickness = new Thickness(0),
                IsTabStop = false,
                Content = new FontIcon { Glyph = "", FontSize = 9 },
            };
            ToolTipService.SetToolTip(fjern, "Fjern " + adresse.Address);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(fjern, "Fjern " + adresse.Display);
            fjern.Click += (_, _) => Fjern(adresse);
            innhold.Children.Add(fjern);

            var boble = new Border
            {
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(10, 2, 3, 2),
                Background = new SolidColorBrush(Microsoft.UI.ColorHelper.FromArgb(255, 0x1E, 0x3A, 0x6B)),
                Child = innhold,
                VerticalAlignment = VerticalAlignment.Center,
            };
            ToolTipService.SetToolTip(boble, adresse.Address);
            return boble;
        }

        // ---- Skriving i feltet ----

        private void Felt_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
        {
            if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput)
            {
                return;
            }
            string tekst = sender.Text;
            if (tekst.IndexOfAny(new[] { ',', ';' }) >= 0)
            {
                // Komma eller semikolon: det som står foran, blir en boble (det første forslaget når det ikke er en adresse)
                string foran = tekst.Trim().TrimEnd(',', ';').Trim();
                bool enDel = foran.IndexOfAny(new[] { ',', ';' }) < 0;
                sender.Text = foran;
                if (!(enDel && VelgForste()))
                {
                    GjorOmTekst();
                }
                sender.ItemsSource = null;
                return;
            }
            _forslag = Adressebok.Foresla(tekst, 8, _adresser.Select(a => a.Address));
            sender.ItemsSource = _forslag.Select((a, i) => LagForslag(a, forst: i == 0)).ToList();
        }

        private void Felt_QuerySubmitted(AutoSuggestBox sender, AutoSuggestBoxQuerySubmittedEventArgs args)
        {
            if (args.ChosenSuggestion is FrameworkElement { Tag: Forslag valgt })
            {
                Velg(valgt.Adresse);
            }
            else if (!VelgForste())
            {
                GjorOmTekst();
            }
        }

        private void Felt_PreviewKeyDown(object sender, KeyRoutedEventArgs e)
        {
            if (e.Key == VirtualKey.Tab && _felt.Text.Trim().Length > 0)
            {
                if (VelgForste() || GjorOmTekst() == null)
                {
                    e.Handled = true;
                }
            }
            else if (e.Key == VirtualKey.Back && _felt.Text.Length == 0 && _adresser.Count > 0)
            {
                Fjern(_adresser[_adresser.Count - 1]);
                e.Handled = true;
            }
        }

        /// <summary>Tar det første forslaget (Enter og Tab). False når det ikke er noen forslag.</summary>
        private bool VelgForste()
        {
            if (_felt.Text.Trim().Length == 0 || _forslag.Count == 0)
            {
                return false;
            }
            // Har du skrevet en hel adresse som ikke står blant forslagene, er det den du mener
            EmailAddress? skrevet = Adressebok.Tolk(_felt.Text);
            if (skrevet != null && !_forslag.Any(f => Lik(f, skrevet)))
            {
                return false;
            }
            Velg(_forslag[0]);
            return true;
        }

        private void Velg(EmailAddress adresse)
        {
            LeggTil(adresse);
            _felt.Text = "";
            _felt.ItemsSource = null;
            _forslag = Array.Empty<EmailAddress>();
            _felt.Focus(FocusState.Programmatic);
        }

        /// <summary>
        /// Raden for et forslag. Det øverste er markert med Brevs blå, hvit tekst og «Tab ⇥», for det er det Tab og
        /// Enter tar (som Brev Mac, 16.12.2026). Hele navnet og adressen brytes over linjer, aldri ellipse.
        /// </summary>
        private static FrameworkElement LagForslag(EmailAddress adresse, bool forst)
        {
            var forslag = new Forslag(adresse);
            var rad = new Grid
            {
                Tag = forslag,
                Padding = new Thickness(8, 5, 8, 5),
                CornerRadius = new CornerRadius(4),
                ColumnSpacing = 10,
            };
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            rad.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var tekst = new TextBlock { Text = forslag.ToString(), TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
            rad.Children.Add(tekst);
            if (forst)
            {
                rad.Background = new SolidColorBrush(Windows.UI.Color.FromArgb(0xFF, 0x21, 0x72, 0xF2));
                tekst.Foreground = new SolidColorBrush(Microsoft.UI.Colors.White);
                var tab = new TextBlock
                {
                    Text = "Tab ⇥",
                    FontSize = 12,
                    Opacity = 0.85,
                    Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
                    VerticalAlignment = VerticalAlignment.Center,
                };
                Grid.SetColumn(tab, 1);
                rad.Children.Add(tab);
            }
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(rad, forslag.ToString());
            return rad;
        }

        /// <summary>Et forslag i lista under feltet: «Navn &lt;adresse&gt;».</summary>
        private sealed class Forslag
        {
            public Forslag(EmailAddress adresse)
            {
                Adresse = adresse;
            }

            public EmailAddress Adresse { get; }

            public override string ToString() =>
                string.IsNullOrWhiteSpace(Adresse.Name) ? Adresse.Address : Adresse.Name + " <" + Adresse.Address + ">";
        }
    }
}
