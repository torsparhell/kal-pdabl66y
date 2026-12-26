using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls.Primitives;
using Windows.System;

namespace Budsjett.Win
{
    /// <summary>
    /// Den ene lista for å velge kategori, overføring eller konto: søkefelt øverst, gruppene som overskrifter. Brukes overalt
    /// der noe skal ha en kategori, så det alltid ser likt ut.
    /// </summary>
    internal static class Kategorivelger
    {
        /// <summary>En knapp som viser det valgte og åpner lista.</summary>
        public static Button Knapp(string navn, Func<IReadOnlyList<Kategorivalg>> valg, string? valgt, Action<Kategorivalg> velg, string tom = "Velg kategori", bool paa = true, double minst = 200)
        {
            string tekst = valgt == null ? tom : valg().FirstOrDefault(v => v.Nokkel == valgt)?.Navn ?? tom;
            Button b = Ui.Knapp(tekst, null, pil: true, paa: paa);
            b.MinWidth = minst;
            b.HorizontalContentAlignment = HorizontalAlignment.Left;
            AutomationProperties.SetName(b, navn + ": " + tekst);
            AutomationProperties.SetAutomationId(b, navn);
            b.Click += (_, _) => Vis(b, valg(), valgt, velg);
            return b;
        }

        public static void Vis(FrameworkElement anker, IReadOnlyList<Kategorivalg> valg, string? valgt, Action<Kategorivalg> velg, UIElement? nederst = null)
        {
            var liste = new StackPanel { Spacing = 0 };
            var sok = new TextBox { PlaceholderText = "Søk", Margin = new Thickness(0, 0, 0, 8) };
            Ui.Navn(sok, "Søk i valgene");
            var rull = new ScrollViewer { Content = liste, MaxHeight = 380, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            StackPanel alt = Ui.Stabel(0, sok, rull, nederst);
            alt.Width = 300;
            var f = new Flyout { Content = alt, Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft };

            void Velg(Kategorivalg v)
            {
                f.Hide();
                velg(v);
            }

            List<Kategorivalg> Treff() => valg.Where(v => sok.Text.Trim().Length == 0 || v.Navn.Contains(sok.Text.Trim(), StringComparison.CurrentCultureIgnoreCase)).ToList();

            void Tegn()
            {
                liste.Children.Clear();
                string? gruppe = null;
                foreach (Kategorivalg v in Treff())
                {
                    if (v.Gruppe != gruppe && v.Gruppe != null)
                    {
                        liste.Children.Add(Ui.Overskrift(v.Gruppe, 14, Ui.Topptekst).Marg(8, 10, 8, 4));
                    }
                    gruppe = v.Gruppe;
                    var b = new Button
                    {
                        Content = Ui.Tekst(v.Navn, 14, v.Nokkel == valgt ? Ui.Lenke : null, v.Nokkel == valgt),
                        HorizontalAlignment = HorizontalAlignment.Stretch,
                        HorizontalContentAlignment = HorizontalAlignment.Left,
                        Background = Ui.Gjennomsiktig,
                        BorderThickness = new Thickness(0),
                        Padding = new Thickness(8, 6, 8, 6),
                    };
                    Ui.Navn(b, v.Navn + (v.Nokkel == valgt ? ", valgt" : ""));
                    b.Click += (_, _) => Velg(v);
                    liste.Children.Add(b);
                }
                if (liste.Children.Count == 0)
                {
                    liste.Children.Add(Ui.Tekst("Ingen treff", 13, Ui.Graa).Marg(8, 8, 8, 8));
                }
            }

            sok.TextChanged += (_, _) => Tegn();
            sok.KeyDown += (_, e) =>
            {
                if (e.Key == VirtualKey.Enter && Treff() is { Count: > 0 } t && sok.Text.Trim().Length > 0)
                {
                    e.Handled = true;
                    Velg(t[0]);
                }
            };
            Tegn();
            f.Opened += (_, _) => sok.Focus(FocusState.Programmatic);
            f.ShowAt(anker);
        }

        /// <summary>Ett tekstfelt i en liten boks ved knappen: nytt navn eller et beløp. Trykk utenfor lukker uten å lagre.</summary>
        public static void Skriv(FrameworkElement anker, string navn, string verdi, string knapp, Func<string, bool> gyldig, Action<string> lagre, string? hjelp = null)
        {
            var f = new Flyout { Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft };
            TextBox felt = Ui.Felt(navn, verdi, _ => { });
            Button ok = Ui.Hovedknapp(knapp);
            void Vurder() => ok.IsEnabled = gyldig(felt.Text);
            void Ferdig()
            {
                if (gyldig(felt.Text))
                {
                    f.Hide();
                    lagre(felt.Text);
                }
            }
            felt.TextChanged += (_, _) => Vurder();
            Ui.VedEnter(felt, Ferdig);
            ok.Click += (_, _) => Ferdig();
            Vurder();
            StackPanel s = Ui.Stabel(10, felt, hjelp == null ? null : Ui.Liten(hjelp), Ui.Rad(8, ok, Ui.Knapp("Avbryt", () => f.Hide())));
            s.Width = 300;
            f.Content = s;
            f.Opened += (_, _) =>
            {
                felt.Focus(FocusState.Programmatic);
                felt.SelectAll();
            };
            f.ShowAt(anker);
        }
    }
}
