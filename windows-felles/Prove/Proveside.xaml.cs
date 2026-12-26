using System;
using System.Threading.Tasks;
using Felles.App;
using Felles.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;

namespace Prove
{
    public sealed partial class Proveside : UserControl
    {
        private readonly Stemmeknapp _stemme = new Stemmeknapp();

        public Proveside()
        {
            InitializeComponent();

            var meny = new MenuFlyout();
            foreach (string navn in new[] { "I dag", "Kommende", "Innboks", "Fullført" })
            {
                var punkt = new MenuFlyoutItem { Text = navn };
                punkt.Click += (_, _) => Topp.Tittel = navn;
                meny.Items.Add(punkt);
            }
            Topp.Meny = meny;

            _stemme.Boble = Boble;
            _stemme.AapneInnstillinger = () => Rull.ChangeView(null, 0, null);
            _stemme.Kommandoer = new Talekommandoer()
                .Legg("innboks", _ => Si("Åpnet innboks", () => Topp.Tittel = "Innboks"), "innboks", "åpne innboks")
                .Legg("søk", ord => Si("Søkte etter: " + ord), "søk etter *", "finn *")
                .Fritekst(tekst => Si("Nytt gjøremål: " + tekst));

            var knapper = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            knapper.Children.Add(Toppknapp.Ikon("\uE713", "Innstillinger", () => Svar.Text = "Innstillinger"));
            knapper.Children.Add(_stemme);
            knapper.Children.Add(Toppknapp.Vanlig("\uE72C", "Hent", "Hent på nytt (F5)", () => Svar.Text = "Hentet"));
            knapper.Children.Add(Toppknapp.Hoved("\uE710", "Nytt gjøremål", "Nytt gjøremål (Ctrl+N)", () => Svar.Text = "Nytt gjøremål"));
            Topp.Knapper = knapper;
            Topp.Sok = new AutoSuggestBox { PlaceholderText = "Søk i gjøremål", QueryIcon = new SymbolIcon(Symbol.Find) };

            string[] merker = { "Hjemme", "Ringe", "Handle inn", "Hagen", "Et merke med et ganske langt navn", "Post", "Bilen" };
            for (int i = 0; i < merker.Length; i++)
            {
                Merker.Children.Add(new Border
                {
                    Background = new SolidColorBrush(Farger.Kategori(i)),
                    CornerRadius = new CornerRadius(12),
                    Padding = new Thickness(12, 4, 12, 5),
                    Child = new TextBlock { Text = merker[i], Foreground = new SolidColorBrush(Microsoft.UI.Colors.White) },
                });
            }

            Topp.VisLoggInn = !Appvert.Supabase.ErInnlogget;
            Appvert.Supabase.InnloggingEndret += (_, _) => DispatcherQueue.TryEnqueue(() => Topp.VisLoggInn = !Appvert.Supabase.ErInnlogget);
            Loaded += (_, _) =>
            {
                UpdateService.Felles.VisIProve(OppdateringsTilstand.KlarTilOmstart);
                Feil_Click(this, new RoutedEventArgs());
                Fullfor_Click(this, new RoutedEventArgs());
            };
        }

        private Task Si(string tekst, Action? gjor = null)
        {
            gjor?.Invoke();
            Svar.Text = tekst;
            return Task.CompletedTask;
        }

        private void Feil_Click(object sender, RoutedEventArgs e) => Feilbanner.Vis("Hente gjøremålene",
            new SupabaseFeil("Fikk ikke kontakt med serveren. Sjekk nettet og prøv igjen.", 503, true),
            async () => { await Task.Delay(800); Svar.Text = "Hentet på nytt"; });

        private void Fullfor_Click(object sender, RoutedEventArgs e) => Boble.Vis("«Vanne plantene» er fullført",
            () => Svar.Text = "Angret", 20, utenAngre: () => Svar.Text = "Fullført for godt");

        private async void Uventet_Click(object sender, RoutedEventArgs e)
        {
            await Task.Delay(50);
            throw new InvalidOperationException("Oppdiktet feil fra prøven");
        }

        private async void Bilde_Click(object sender, RoutedEventArgs e)
        {
            Skjermfangst.Bilde? bilde = await Skjermfangst.TaAsync(Appvert.Vindu!);
            Svar.Text = bilde == null ? "Fikk ikke tatt bilde" : "Bildet er " + bilde.Bredde + " × " + bilde.Hoyde + " punkter";
        }

        private void LoggInn_Click(object sender, RoutedEventArgs e) => Skjema.StartBringIntoView();

        private async void Snakk_Invoked(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
        {
            args.Handled = true;
            await _stemme.TrykkAsync();
        }

        private void Angre_Invoked(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
        {
            if (Boble.KanAngre)
            {
                args.Handled = Boble.Angre();
            }
        }
    }
}
