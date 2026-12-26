using System;
using System.Globalization;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace Felles.App
{
    /// <summary>
    /// Toppen fra Magasin i Brev. Sett <see cref="Tittel"/>, og fyll <see cref="Meny"/>, <see cref="Knapper"/>,
    /// <see cref="Sok"/> og <see cref="Linjer"/> med det appen trenger. Oppgraderingsknappen står der alltid.
    /// </summary>
    public sealed partial class MagasinTopp : UserControl
    {
        private static readonly CultureInfo Norsk = CultureInfo.GetCultureInfo("nb-NO");

        public static readonly DependencyProperty TittelProperty = DependencyProperty.Register(nameof(Tittel), typeof(string),
            typeof(MagasinTopp), new PropertyMetadata("", (d, _) => ((MagasinTopp)d).VisTekst()));

        public static readonly DependencyProperty EtikettProperty = DependencyProperty.Register(nameof(Etikett), typeof(string),
            typeof(MagasinTopp), new PropertyMetadata(null, (d, _) => ((MagasinTopp)d).VisTekst()));

        public static readonly DependencyProperty VisLoggInnProperty = DependencyProperty.Register(nameof(VisLoggInn), typeof(bool),
            typeof(MagasinTopp), new PropertyMetadata(false, (d, e) =>
                ((MagasinTopp)d).LoggInnKnapp.Visibility = (bool)e.NewValue ? Visibility.Visible : Visibility.Collapsed));

        private readonly DispatcherQueueTimer _klokke;
        private Color _toppfarge;
        private Color _tekstfarge;

        public MagasinTopp()
        {
            InitializeComponent();
            Toppfarge = AppOppsett.Felles.Toppfarge;
            Tekstfarge = AppOppsett.Felles.Topptekst;
            Tittelknapp.IsHitTestVisible = false;
            Tittelknapp.IsTabStop = false;
            VisTekst();

            // Dagen skifter mens appen står åpen
            _klokke = DispatcherQueue.CreateTimer();
            _klokke.Interval = TimeSpan.FromMinutes(1);
            _klokke.Tick += (_, _) => VisTekst();
            Loaded += (_, _) => { VisTekst(); _klokke.Start(); };
            Unloaded += (_, _) => _klokke.Stop();
        }

        /// <summary>«Logg inn» i toppen ble trykket.</summary>
        public event RoutedEventHandler? LoggInn;

        /// <summary>Den store tittelen, for eksempel «I dag».</summary>
        public string Tittel
        {
            get => (string)GetValue(TittelProperty);
            set => SetValue(TittelProperty, value);
        }

        /// <summary>Det siste leddet i datolinja («søndag · desember · i dag»). Null = tittelen.</summary>
        public string? Etikett
        {
            get => (string?)GetValue(EtikettProperty);
            set => SetValue(EtikettProperty, value);
        }

        /// <summary>Viser «Logg inn» så lenge ingen er innlogget (aldri bare i Innstillinger).</summary>
        public bool VisLoggInn
        {
            get => (bool)GetValue(VisLoggInnProperty);
            set => SetValue(VisLoggInnProperty, value);
        }

        /// <summary>Menyen under tittelen. Uten den er tittelen bare tekst, uten pil. Fyll den gjerne i Opening.</summary>
        public MenuFlyout? Meny
        {
            get => Tittelknapp.Flyout as MenuFlyout;
            set
            {
                if (value != null)
                {
                    value.Placement = FlyoutPlacementMode.BottomEdgeAlignedLeft;
                }
                Tittelknapp.Flyout = value;
                Tittelknapp.IsHitTestVisible = Tittelknapp.IsTabStop = value != null;
                Pil.Visibility = value == null ? Visibility.Collapsed : Visibility.Visible;
            }
        }

        /// <summary>Knappene til høyre, vanligvis en vannrett StackPanel med Spacing 8 (se <see cref="Toppknapp"/>).</summary>
        public UIElement? Knapper
        {
            get => Knappeplass.Child;
            set => Knappeplass.Child = value;
        }

        /// <summary>Søkefeltet under tittelen, høyst 560 bredt.</summary>
        public UIElement? Sok
        {
            get => Sokeplass.Child;
            set
            {
                Sokeplass.Child = value;
                Sokeplass.Visibility = value == null ? Visibility.Collapsed : Visibility.Visible;
            }
        }

        /// <summary>Plassen nederst, mellom «Logg inn» og oppgraderingsknappen.</summary>
        public UIElement? Linjer
        {
            get => Linjeplass.Child;
            set
            {
                Linjeplass.Child = value;
                Linjeplass.Visibility = value == null ? Visibility.Collapsed : Visibility.Visible;
            }
        }

        /// <summary>Fargen på toppen. Standard er den i <see cref="AppOppsett"/>, som tittellinja også har.</summary>
        public Color Toppfarge
        {
            get => _toppfarge;
            set
            {
                _toppfarge = value;
                Flate.Background = new SolidColorBrush(value);
            }
        }

        public Color Tekstfarge
        {
            get => _tekstfarge;
            set
            {
                _tekstfarge = value;
                var pensel = new SolidColorBrush(value);
                Dato.Foreground = pensel;
                Tittelfelt.Foreground = pensel;
                Tittelknapp.Foreground = pensel;
                Pil.Foreground = pensel;
            }
        }

        private void VisTekst()
        {
            DateTime naa = DateTime.Now;
            Tittelfelt.Text = Tittel;
            string dato = naa.ToString("dddd", Norsk) + " · " + naa.ToString("MMMM", Norsk);
            string siste = (Etikett ?? Tittel).ToLower(Norsk);
            Dato.Text = siste.Length == 0 ? dato : dato + " · " + siste;
            AutomationProperties.SetName(Tittelknapp, Tittel);
        }

        private void LoggInn_Click(object sender, RoutedEventArgs e) => LoggInn?.Invoke(this, e);
    }

    /// <summary>Knappene i toppen, med samme utseende som i Brev.</summary>
    public static class Toppknapp
    {
        /// <summary>Bare et ikon, uten ramme («Innstillinger»).</summary>
        public static Button Ikon(string glyf, string hjelp, Action trykk)
        {
            Button knapp = Lag(new FontIcon { Glyph = glyf, FontSize = 16 }, hjelp, trykk);
            knapp.Width = 36;
            knapp.Height = 34;
            knapp.Padding = new Thickness(0);
            knapp.Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            knapp.BorderThickness = new Thickness(0);
            knapp.Foreground = new SolidColorBrush(AppOppsett.Felles.Topptekst);
            AutomationProperties.SetName(knapp, hjelp);
            return knapp;
        }

        /// <summary>Ikon og tekst («Hent»).</summary>
        public static Button Vanlig(string glyf, string tekst, string hjelp, Action trykk)
        {
            Button knapp = Lag(Innhold(glyf, tekst, halvfet: false), hjelp, trykk);
            knapp.Foreground = new SolidColorBrush(AppOppsett.Felles.Topptekst);
            AutomationProperties.SetName(knapp, tekst);
            return knapp;
        }

        /// <summary>Den ene viktigste knappen, i aksentfargen («Ny e-post»).</summary>
        public static Button Hoved(string glyf, string tekst, string hjelp, Action trykk)
        {
            Button knapp = Lag(Innhold(glyf, tekst, halvfet: true), hjelp, trykk);
            knapp.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            AutomationProperties.SetName(knapp, tekst);
            return knapp;
        }

        private static Button Lag(object innhold, string hjelp, Action trykk)
        {
            var knapp = new Button { Content = innhold };
            ToolTipService.SetToolTip(knapp, hjelp);
            knapp.Click += (_, _) => trykk();
            return knapp;
        }

        private static StackPanel Innhold(string glyf, string tekst, bool halvfet)
        {
            var rad = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            rad.Children.Add(new FontIcon { Glyph = glyf, FontSize = 14 });
            rad.Children.Add(new TextBlock
            {
                Text = tekst,
                FontWeight = halvfet ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
            });
            return rad;
        }
    }
}
