using System.ComponentModel;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Input;

namespace Budsjett.Win
{
    /// <summary>
    /// Én side i vinduet: den blå toppen, det som står fast under den, og lista som rulles. Sidene tegnes på nytt når motoren
    /// sier fra, og beholder rulleplassen og fokus. Sidene Tor har gått fra, blir liggende, så han kommer tilbake til samme sted.
    /// </summary>
    internal abstract class Skjerm : Grid
    {
        private readonly List<Action> _kople = new List<Action>();
        private readonly Border _topp;
        private readonly ContentControl _fast;
        private readonly DispatcherQueueTimer _vent;
        private string _toppstempel = "\0";
        private bool _bestilt;
        private bool _ferdig;

        protected Skjerm(Hovedside h)
        {
            H = h;
            RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            Background = Ui.Bakgrunn;
            _topp = new Border { Background = Ui.Toppfarge, Padding = new Thickness(Ui.Kant, 6, Ui.Kant, 14) };
            _fast = new ContentControl
            {
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                IsTabStop = false,
            };
            Innhold = new StackPanel { Padding = new Thickness(0, 0, 0, 84) };
            Rull = new ScrollViewer
            {
                Content = Innhold,
                HorizontalScrollMode = ScrollMode.Disabled,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            };
            SetRow(_fast, 1);
            SetRow(Rull, 2);
            Children.Add(_topp);
            Children.Add(_fast);
            Children.Add(Rull);
            _vent = DispatcherQueue.GetForCurrentThread().CreateTimer();
            _vent.IsRepeating = false;
            _vent.Interval = TimeSpan.FromMilliseconds(250);
            _vent.Tick += (_, _) => Appvert.Vern(Navn, TegnNaa);
        }

        protected Hovedside H { get; }
        protected Lager L => H.Lager;
        protected StackPanel Innhold { get; }
        public ScrollViewer Rull { get; }

        /// <summary>Mikrofonen flyttes hit når siden vises.</summary>
        public Border Stemmeplass { get; } = new Border { VerticalAlignment = VerticalAlignment.Center };

        /// <summary>Navnet på siden: i tittelen, og på tilbakeknappen til siden over.</summary>
        public abstract string Navn { get; }

        /// <summary>Nøkkelen siden huskes med mellom oppstartene. Null for sider som åpnes fra en annen.</summary>
        public virtual string? Rot => null;

        /// <summary>«← Budsjett». Settes når siden åpnes.</summary>
        public string Tilbake { get; set; } = "Tilbake";

        /// <summary>Kategorien som er åpen: «flytt 200 fra kafé» med stemmen gjelder da den.</summary>
        public virtual BudsjettKategori? Aapen => null;

        // ---- Det siden selv lager ----

        /// <summary>Tegner lista. <see cref="Innhold"/> er tømt.</summary>
        protected abstract void Tegn();

        /// <summary>Knappene ved siden av tilbakeknappen, eller i toppen på en hovedside.</summary>
        protected virtual IEnumerable<UIElement?> Knapper() => Array.Empty<UIElement?>();

        /// <summary>Linjer under tittelen i den blå toppen.</summary>
        protected virtual IEnumerable<UIElement?> Underlinjer() => Array.Empty<UIElement?>();

        /// <summary>Alt som avgjør hvordan toppen ser ut. Er det likt, tegnes den ikke på nytt.</summary>
        protected virtual string Toppstempel() => "";

        /// <summary>Hurtigtaster som bare gjelder her. Gir true når siden tok den.</summary>
        public virtual bool Tast(Windows.System.VirtualKey tast, bool ctrl, bool shift) => false;

        /// <summary>Lagrer og sier om siden kan lukkes.</summary>
        public virtual Task<bool> LukkAsync() => Task.FromResult(true);

        /// <summary>Et skjema med noe i som ikke er lagret.</summary>
        public virtual bool HarKladd => false;

        /// <summary>Siden vises (også når Tor kommer tilbake til den).</summary>
        public virtual void Vist() { }

        public virtual void Rydd()
        {
            _ferdig = true;
            _vent.Stop();
            foreach (Action a in _kople)
            {
                a();
            }
            _kople.Clear();
        }

        // ---- Tegning ----

        /// <summary>Tegn på nytt når <paramref name="kilde"/> endres. Tar slutt når siden lukkes.</summary>
        protected void Folg(INotifyPropertyChanged kilde, params string[] unntatt)
        {
            void Endret(object? s, PropertyChangedEventArgs e)
            {
                if (!unntatt.Contains(e.PropertyName))
                {
                    Oppfrisk();
                }
            }
            kilde.PropertyChanged += Endret;
            _kople.Add(() => kilde.PropertyChanged -= Endret);
        }

        /// <summary>Følger siden i motoren, henter den, og kaster den når skjermen lukkes.</summary>
        protected T Koble<T>(T side, bool hent = true) where T : Side
        {
            Folg(side);
            _kople.Add(side.Dispose);
            if (hent)
            {
                L.Kjor(side.LastAsync);
            }
            return side;
        }

        protected void VedSlutt(Action a) => _kople.Add(a);

        /// <summary>Bestiller en ny tegning. Flere endringer rett etter hverandre gir én.</summary>
        public void Oppfrisk()
        {
            if (_bestilt || _ferdig)
            {
                return;
            }
            _bestilt = true;
            if (!DispatcherQueue.TryEnqueue(() => Appvert.Vern(Navn, TegnNaa)))
            {
                _bestilt = false;
            }
        }

        public void TegnNaa()
        {
            if (_ferdig)
            {
                return;
            }
            // En åpen meny ville blitt borte under fingrene på ham. Vent til den er lukket
            if (XamlRoot != null && VisualTreeHelper.GetOpenPopupsForXamlRoot(XamlRoot).Any(p => p.Child is not ToolTip && p.IsOpen && p.Child is FrameworkElement { ActualHeight: > 0 }))
            {
                _bestilt = true;
                _vent.Start();
                return;
            }
            _bestilt = false;
            (string? id, int merke) = Fokus();
            TegnTopp();
            TegnInnhold();
            if (id != null)
            {
                UpdateLayout();
                if (!(FocusManager.GetFocusedElement(XamlRoot) is DependencyObject naa && Ui.ErInni(naa, this) && naa is FrameworkElement f && AutomationProperties.GetAutomationId(f) == id)
                    && Ui.Finn<Control>(this, k => AutomationProperties.GetAutomationId(k) == id && k.IsEnabled) is Control k)
                {
                    k.Focus(FocusState.Programmatic);
                    if (k is TextBox t)
                    {
                        t.SelectionStart = Math.Min(merke, t.Text.Length);
                    }
                }
            }
        }

        protected virtual void TegnInnhold()
        {
            _fast.Content = null;
            Innhold.Children.Clear();
            _fast.Content = Fast();
            Tegn();
        }

        protected void SettFast(UIElement? e) => _fast.Content = e;

        /// <summary>Det som står fast under toppen når lista rulles (kolonnetitler).</summary>
        protected virtual UIElement? Fast() => null;

        private (string? Id, int Merke) Fokus()
        {
            if (XamlRoot == null || FocusManager.GetFocusedElement(XamlRoot) is not FrameworkElement e || !Ui.ErInni(e, this))
            {
                return (null, 0);
            }
            string id = AutomationProperties.GetAutomationId(e);
            return (id.Length == 0 ? null : id, e is TextBox t ? t.SelectionStart : 0);
        }

        public void TegnTopp()
        {
            string stempel = Navn + "|" + Tilbake + "|" + H.Linjestempel(Rot != null) + "|" + Toppstempel();
            if (stempel == _toppstempel)
            {
                return;
            }
            _toppstempel = stempel;
            StackPanel stemme = Ui.Gjenbruk(Stemmeplass);
            var s = new StackPanel { Spacing = 10 };
            UIElement? merke = Vert.Prove ? Ui.Merke("Prøvedata – ingenting sendes", Fargetone.Lilla) : null;
            if (Rot != null)
            {
                Flytpanel hoyre = Ui.Flyt(Knapper().Append(stemme).ToArray());
                s.Children.Add(new Todelt(H.Tittel(this), hoyre));
            }
            else
            {
                Button tilbake = Ui.Toppknapp(Tilbake, () => H.Lager.Kjor(H.TilbakeAsync), "\uE72B", hjelp: "Tilbake til " + Tilbake + " (Esc)", navn: "Tilbake til " + Tilbake);
                Grid g = Ui.Kolonner(16, new double[] { -1, 0 }, Ui.Flyt(new UIElement?[] { tilbake }.Concat(Knapper()).ToArray()), stemme);
                stemme.VerticalAlignment = VerticalAlignment.Top;
                g.Margin = new Thickness(0, 4, 0, 0);
                s.Children.Add(g);
            }
            foreach (UIElement? u in Underlinjer())
            {
                if (u != null)
                {
                    s.Children.Add(u);
                }
            }
            if (H.Linjer(Rot != null, merke) is UIElement linjer)
            {
                s.Children.Add(linjer);
            }
            _topp.Child = s;
        }

        /// <summary>Tittelen øverst på en side som er åpnet.</summary>
        protected static FrameworkElement Sidetittel(string tekst, string? under = null) =>
            Ui.Stabel(4, Ui.Overskrift(tekst), under == null ? null : Ui.Tekst(under, 13, Ui.Graa)).Marg(Ui.Kant, 22, Ui.Kant, 14);

        /// <summary>Kopierer til utklippstavla og sier fra i bobla.</summary>
        protected void Kopier(string tekst)
        {
            var pakke = new Windows.ApplicationModel.DataTransfer.DataPackage();
            pakke.SetText(tekst);
            Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(pakke);
            H.Si("Kopiert: " + tekst);
        }
    }
}
