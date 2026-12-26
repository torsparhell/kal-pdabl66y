using System.Text;
using Budsjett.Win.Sider;

namespace Budsjett.Win.Prove
{
    /// <summary>Prøver det som bare kan prøves med ekte kontroller: feltene, fokus, tale som tekst, angre og navigasjonen.</summary>
    internal static class Selvtest
    {
        public static async Task<string> KjorAsync(Hovedside h)
        {
            var ut = new StringBuilder();
            int feil = 0;
            void Sjekk(string hva, bool ok, object? fikk = null)
            {
                feil += ok ? 0 : 1;
                ut.AppendLine((ok ? "OK    " : "FEIL  ") + hva + (ok ? "" : " (fikk " + fikk + ")"));
            }
            long Fordelt(string id) => h.Lager.Oversikt!.Kategori(id)!.Fordelt;
            var b = (BudsjettSkjerm)h.Oeverst;
            TextBox Felt(string id) => b.Feltene.First(f => Microsoft.UI.Xaml.Automation.AutomationProperties.GetAutomationId(f) == "fordelt-" + id);

            Sjekk("Klar til fordeling er 4 200", h.Lager.Oversikt!.KlarTilFordeling == 420000, h.Lager.Oversikt.KlarTilFordeling);
            Sjekk("Fire til gjennomgang", h.Lager.Oversikt.TilGjennomgang == 4, h.Lager.Oversikt.TilGjennomgang);

            // Skriv i Fordelt og gå ut
            async Task Skriv(string id, string tekst)
            {
                TextBox f = Felt(id);
                f.Focus(FocusState.Programmatic);
                await Bilder.Vent(120);
                f.Text = tekst;
                await Bilder.Vent(120);
                Felt(id == "k-klar" ? "k-diverse" : "k-klar").Focus(FocusState.Programmatic);
                await Bilder.Vent(700);
            }
            await Skriv("k-strom", "+100");
            Sjekk("«+100» legger til", Fordelt("k-strom") == 150000, Fordelt("k-strom"));
            await Skriv("k-strom", "1400");
            Sjekk("Beløpet lagres", Fordelt("k-strom") == 140000, Fordelt("k-strom"));
            await Skriv("k-strom", "tull");
            Sjekk("Uleselig beløp endrer ingenting", Fordelt("k-strom") == 140000 && Felt("k-strom").Text.Contains('4'), Felt("k-strom").Text);
            Sjekk("Uleselig beløp gir melding", h.Lager.Feil != null, h.Lager.Feil);
            h.Lager.LukkFeil();

            ((FalskSupabase)Appvert.Supabase).UtenNett = true;
            await Skriv("k-strom", "1450");
            Sjekk("Uten nett legges endringen i køen", h.Lager.Ko.Count == 1, h.Lager.Ko.Count);
            ((FalskSupabase)Appvert.Supabase).UtenNett = false;
            await h.Lager.LastAsync();
            await Bilder.Vent(600);
            Sjekk("Køen sendes når nettet er tilbake", h.Lager.Ko.Count == 0 && Fordelt("k-strom") == 145000, h.Lager.Ko.Count + " " + Fordelt("k-strom"));

            // Tale
            long kafe = Fordelt("k-kafe"), mat = Fordelt("k-mat");
            await h.TaleAsync("flytt 200 fra kafé til dagligvarer");
            await Bilder.Vent(400);
            Sjekk("Tale flytter 200", Fordelt("k-kafe") == kafe - 20000 && Fordelt("k-mat") == mat + 20000, Fordelt("k-kafe") + " " + Fordelt("k-mat"));
            await h.TaleAsync("angre");
            await Bilder.Vent(700);
            Sjekk("«angre» setter det tilbake", Fordelt("k-kafe") == kafe && Fordelt("k-mat") == mat, Fordelt("k-kafe") + " " + Fordelt("k-mat"));
            await h.TaleAsync("lag middag");
            Sjekk("Ukjent tale endrer ingenting", Fordelt("k-kafe") == kafe && Fordelt("k-mat") == mat);
            await h.TaleAsync("flytt til dagligvarer");
            Sjekk("Tale uten beløp endrer ingenting", Fordelt("k-mat") == mat);

            // Sammenheng fra kategorien som er åpen
            h.AapneKategori("k-mat");
            await Bilder.Vent(500);
            await h.TaleAsync("flytt 100 fra kafé");
            await Bilder.Vent(500);
            Sjekk("«flytt 100 fra kafé» gjelder kategorien som er åpen", Fordelt("k-mat") == mat + 10000, Fordelt("k-mat"));
            await Bilder.Vent(500);
            Sjekk("Fordel-knappen viser det som mangler", Ui.Finn<Button>(h.Oeverst, b => Tekst(b.Content) == "Fordel 900 kr") != null);
            h.Lager.Angre();
            await Bilder.Vent(700);
            Sjekk("Angre i bobla", Fordelt("k-mat") == mat, Fordelt("k-mat"));
            await h.TilbakeAsync();
            Sjekk("Tilbake til Budsjett", ReferenceEquals(h.Oeverst, b), h.Oeverst.Navn);

            // Rulleplassen
            b.Rull.ChangeView(null, 120, null, true);
            await Bilder.Vent(300);
            double sted = b.Rull.VerticalOffset;
            h.AapneKategori("k-kafe");
            await Bilder.Vent(500);
            await h.TilbakeAsync();
            await Bilder.Vent(400);
            Sjekk("Samme sted i lista etter tilbake", Math.Abs(b.Rull.VerticalOffset - sted) < 1, b.Rull.VerticalOffset + " mot " + sted);

            // Kladd og avbryt
            h.NyTransaksjon();
            await Bilder.Vent(300);
            TextBox? mottaker = Ui.Finn<TextBox>(h.Oeverst, t => (t.Header as string) == "Mottaker");
            mottaker!.Text = "Prøvekjøp";
            await Bilder.Vent(200);
            await h.TilbakeAsync();
            Sjekk("Et påbegynt skjema blir kladd", h.Kladder.ContainsKey("transaksjon"));
            h.NyTransaksjon();
            await Bilder.Vent(300);
            Sjekk("Kladden kommer tilbake", Ui.Finn<TextBox>(h.Oeverst, t => (t.Header as string) == "Mottaker")?.Text == "Prøvekjøp");
            h.Kladder.Clear();
            await h.TilbakeAsync();
            h.Kladder.Clear();

            await h.TaleAsync("godta alle");
            await Bilder.Vent(500);
            Sjekk("«godta alle» viser Til gjennomgang", h.Oeverst is GjennomgangSkjerm, h.Oeverst.Navn);
            Sjekk("«godta alle» har angre", h.Lager.AngreTilbud != null);
            h.Lager.Angre();
            await h.TaleAsync("søk etter bakeri");
            Sjekk("Søk åpner alle transaksjoner", h.Oeverst is TransaksjonerSkjerm, h.Oeverst.Navn);
            await h.GaaTilAsync("budsjett");

            // Returen fra BankID: enhver nettside kan åpne en slik lenke
            Sjekk("budsjett://koblet godtas", Protokoll.ErRetur("budsjett://koblet") && Protokoll.ErRetur("\"C:\\Prøve\\Budsjett.exe\" \"budsjett://koblet/\""));
            Sjekk("Andre lenker avvises", !new[] { "", "budsjett://koblet?kode=1", "budsjett://koblet#x", "budsjett://annet", "budsjett://koblet --uninstall", "Budsjett.exe --i-kurven", "https://koblet" }.Any(Protokoll.ErRetur));
            // Mens en ny måned hentes, kan ingenting skrives eller sies inn i den
            var falsk = (FalskSupabase)Appvert.Supabase;
            var port = new TaskCompletionSource();
            Felt("k-kafe").Focus(FocusState.Programmatic);
            await Bilder.Vent(200);
            falsk.Port = port.Task;
            Task bytte = h.Lager.ByttManed(-14); // de siste tolv er alt hentet på forhånd
            await Bilder.Vent(500);
            Sjekk("Feltene er låst mens måneden hentes", b.Feltene.All(f => f.IsReadOnly));
            Sjekk("Det står at tallene hentes", Ui.Finn<TextBlock>(b, t => t.Text.StartsWith("Henter tallene for oktober", StringComparison.Ordinal)) != null);
            await h.TaleAsync("legg til 200 på kafé");
            Sjekk("Tale endrer ingenting mens måneden hentes", !h.Lager.Sender && h.Lager.Ko.Count == 0);
            falsk.Port = null;
            port.SetResult();
            await bytte;
            await Bilder.Vent(500);
            Sjekk("Feltene kan brukes når måneden er her", b.Feltene.All(f => !f.IsReadOnly) && h.Lager.TallForManeden);
            await h.Lager.GaTilDenneManed();
            await Bilder.Vent(400);

            // Avslutning med et beløp i feltet og en server som ikke svarer
            var stille = new TaskCompletionSource();
            falsk.Port = stille.Task;
            Felt("k-strom").Focus(FocusState.Programmatic);
            await Bilder.Vent(120);
            Felt("k-strom").Text = "1500";
            await Bilder.Vent(120);
            Task slutt = Vert.ForAvslutningAsync();
            Sjekk("Beløpet i feltet er i køen med en gang ved avslutning", h.Lager.Ko.Any(k => k.Handling == "fordel"), h.Lager.Ko.Count);
            Sjekk("Avslutningen venter noen sekunder, ikke for alltid", await Task.WhenAny(slutt, Task.Delay(8000)) == slutt);
            Sjekk("Appen er opptatt så lenge noe ikke er sendt", Vert.ErOpptatt());
            stille.SetResult();
            Sjekk("Talen ligger ikke i klartekst på PC-en", !System.IO.File.Exists(System.IO.Path.Combine(AppOppsett.Felles.Mapper.Data, "siste-tale.txt")));

            ut.AppendLine(feil == 0 ? "Alt gikk bra" : feil + " feil");
            return ut.ToString();
        }

        private static string? Tekst(object? innhold) => innhold switch
        {
            string t => t,
            TextBlock t => t.Text,
            Panel p => p.Children.Select(Tekst).FirstOrDefault(t => !string.IsNullOrEmpty(t)),
            _ => null,
        };
    }
}
