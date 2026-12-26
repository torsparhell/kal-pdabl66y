using System.Net.Http;
using System.Text.RegularExpressions;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;

namespace Gjoremal;

/// <summary>
/// Claude-knappen, som i Brev: Tor sier hva som bør endres i appen. Den tar bilde av vinduet, lytter, noterer hvor musa er når
/// han sier «her» eller «dette», og Claude gjør det om til en oppgave. Den bygges først når Tor ber om det i en chat.
/// </summary>
internal sealed partial class ClaudeSide : Side
{
    public sealed record Pek(string Ord, int X, int Y, string Element);

    private static readonly (string Kode, string Navn)[] Typer =
        { ("feil", "Feil"), ("design", "Design"), ("ønske", "Ønske"), ("integrasjon", "Integrasjon"), ("felles", "Felles kode"), ("synk", "Synk"), ("annet", "Annet") };

    [GeneratedRegex("^(her|dette|denne|der|disse|den)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex Pekeord();

    private static CancellationTokenSource? _lytter;

    private readonly ScrollViewer _rull;
    private readonly Skjermfangst.Bilde? _bilde;
    private readonly string _skjerm, _elementer;
    private readonly List<Pek> _pek;
    private readonly TextBox _tekst = Ui.Skrivefelt("Det Claude skal gjøre", flere: true), _tittel = Ui.Skrivefelt("Tittel");
    private readonly StackPanel _type = Ui.Kolonne(0), _ko = Ui.Kolonne(0);
    private readonly TextBlock _status = Ui.T("", 13, Ui.Topptekst), _kotittel = Ui.Overskrift("Venter på bygging");
    private readonly Button _mer, _lagre;
    private string _tale, _valgt;

    /// <summary>Starter fra det Tor ser på. Et nytt trykk mens den lytter, avbryter.</summary>
    public static void Start(Skall s) => Skall.Kjor("Claude", async () =>
    {
        if (_lytter != null) { _lytter.Cancel(); return; }
        if (!s.Motor.Innlogget) { s.Melding("Logg inn først, så kan Claude ta imot."); s.Aapne(new InnstillingerSide(s, "konto")); return; }
        if (s.Oppe is ClaudeSide) return;
        string skjerm = s.Oppe?.Navn ?? s.Liste.Navn;
        Window vindu = Appvert.Vindu!;
        Skjermfangst.Bilde? bilde = await Skjermfangst.TaAsync(vindu);
        if (Program.Prove)
        {
            // Prøvemodus tar aldri opp lyd
            JsonNode? p = await SendAsync(new() { ["handling"] = "tolk", ["tale"] = "Større skrift i lista" });
            s.Aapne(new ClaudeSide(s, bilde, "Titlene her kan være større", p, skjerm, "", new() { new("her", (bilde?.Bredde ?? 400) / 3, (bilde?.Hoyde ?? 300) * 3 / 5, "") }));
            return;
        }
        using var avbryt = new CancellationTokenSource();
        _lytter = avbryt;
        DispatcherQueueTimer klokke = vindu.DispatcherQueue.CreateTimer();
        var spor = new List<(TimeSpan Tid, int X, int Y)>();
        void Status(string t) => s.Melding(t, 60, ("Avbryt", null, avbryt.Cancel));
        try
        {
            string elementer = Skjermfangst.Mus(vindu) is var (mx, my) ? Skjermfangst.Under(vindu, mx, my) : "";
            DateTime start = DateTime.UtcNow;
            klokke.Interval = TimeSpan.FromMilliseconds(100);
            klokke.Tick += (_, _) => { if (Skjermfangst.Mus(vindu) is var (x, y)) spor.Add((DateTime.UtcNow - start, x, y)); };
            klokke.Start();
            Status("Lytter · pek og snakk om appen");
            byte[] lyd = await Stemme.TaOppAsync(avbryt.Token, pause: TimeSpan.FromSeconds(3));
            klokke.Stop();
            if (lyd.Length == 0) { s.Melding("Hørte ingenting."); return; }
            Status("Tolker");
            var deler = await Stemme.GjenkjennDelerAsync(lyd, avbryt.Token);
            string tale = string.Join(" ", deler.Select(d => d.Tekst)).Trim();
            if (tale.Length == 0) { s.Melding("Fikk ikke tak i hva du sa."); return; }
            List<Pek> pek = Finn(deler, spor, Stemme.OpptakStart - start, vindu, bilde?.Skala ?? 1);
            JsonNode? svar = await SendAsync(Inn("tolk", tale, skjerm, elementer, pek), avbryt.Token);
            s.Melding("Claude har gjort det om til en oppgave.", 2);
            s.Aapne(new ClaudeSide(s, bilde, tale, svar, skjerm, elementer, pek));
        }
        catch (OperationCanceledException) { s.Melding("Avbrutt.", 1.5); }
        catch { s.Melding("", 0); throw; }
        finally { klokke.Stop(); _lytter = null; }
    });

    private static List<Pek> Finn(List<(TimeSpan Start, TimeSpan Slutt, string Tekst)> deler, List<(TimeSpan Tid, int X, int Y)> spor, TimeSpan flytt, Window vindu, double skala)
    {
        var pek = new List<Pek>();
        if (spor.Count == 0) return pek;
        foreach (var (s, e, tekst) in deler)
        {
            string[] ord = tekst.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            for (int i = 0; i < ord.Length && pek.Count < 12; i++)
            {
                string rent = ord[i].Trim('.', ',', '!', '?', '«', '»', '"', ':', ';').ToLowerInvariant();
                if (!Pekeord().IsMatch(rent)) continue;
                // Talen har tid per del, ikke per ord: anslå ordet ut fra plassen i delen
                TimeSpan naar = s + (e - s) * ((i + 0.5) / ord.Length) + flytt;
                var (_, x, y) = spor.MinBy(p => Math.Abs((p.Tid - naar).Ticks));
                pek.Add(new(rent, (int)(x * skala), (int)(y * skala), Skjermfangst.Under(vindu, x, y)));
            }
        }
        return pek;
    }

    private static JsonObject Inn(string handling, string tale, string skjerm, string elementer, List<Pek> pek) => new()
    {
        ["handling"] = handling, ["app"] = "gjoreliste", ["plattform"] = "windows", ["skjerm"] = skjerm, ["tale"] = tale, ["elementer"] = elementer,
        ["pek"] = new JsonArray(pek.Select(p => (JsonNode?)new JsonObject { ["ord"] = p.Ord, ["x"] = p.X, ["y"] = p.Y, ["element"] = p.Element }).ToArray()),
    };

    private static async Task<JsonNode?> SendAsync(JsonObject inn, CancellationToken avbryt = default)
    {
        inn["app"] ??= "gjoreliste";
        string svar = await Appvert.Supabase.SendAsync(HttpMethod.Post, "functions/v1/app-claude", inn.ToJsonString(), null, avbryt);
        try { return JsonNode.Parse(svar); }
        catch (System.Text.Json.JsonException feil) { throw new NorskFeil("Claude svarte med noe appen ikke forstod. Prøv igjen.", feil); }
    }

    private ClaudeSide(Skall s, Skjermfangst.Bilde? bilde, string tale, JsonNode? svar, string skjerm, string elementer, List<Pek> pek) : base(s)
    {
        (_bilde, _tale, _skjerm, _elementer, _pek, _valgt) = (bilde, tale, skjerm, elementer, pek, Json.Str(svar?["type"]) ?? "annet");
        _tekst.MinHeight = 110;
        _tekst.Text = Json.Str(svar?["tekst"]) ?? tale;
        _tittel.Text = Json.Str(svar?["tittel"]) ?? "";
        _mer = Ui.Knapp("Si mer", SiMer, "mikrofon", Stil.Topp);
        _lagre = Ui.Knapp("Lagre", Lagre_, "hake", Stil.Hoved);
        Typene();
        StackPanel p = Ui.Kolonne(10, Ui.Rad(9, Ui.Ikon("gnist", 20, Ui.Lys), Ui.Overskrift("Claude", 25)));
        if (bilde != null)
        {
            p.Children.Add(Bildet(bilde));
            p.Children.Add(Ui.T("Bildet av Gjøremål da du trykket." + (pek.Count > 0 ? " Ringene er der musa var da du sa «" + string.Join("», «", pek.Select(x => x.Ord).Distinct()) + "»." : ""), 12, Ui.Graa));
        }
        Ui.Fyll(p, Ui.T("Det Claude skal gjøre", 13, Ui.Graa), _tekst, Ui.T("Tittel", 13, Ui.Graa), _tittel, Ui.T("Type", 13, Ui.Graa), _type,
            Ui.Flyt(_lagre, _mer, Ui.Knapp("Avbryt", s.Tilbake, null, Stil.Ren, "Lukker uten å lagre"), _status).Med(0, 6), _kotittel.Med(0, 18), _ko);
        _rull = Rull(p, 760);
        HentKo();
    }

    public override string Navn => "Claude";
    public override FrameworkElement Innhold => _rull;

    private void Typene()
    {
        _type.Children.Clear();
        _type.Children.Add(Ui.Flyt(Typer.Select(t =>
        {
            Button b = Ui.Knapp(t.Navn, () => { _valgt = t.Kode; Typene(); }, null, t.Kode == _valgt ? Stil.Hoved : Stil.Ramme);
            return (UIElement)b.Navn("Type: " + t.Navn + (t.Kode == _valgt ? ", valgt" : ""));
        }).ToArray()));
    }

    private UIElement Bildet(Skjermfangst.Bilde b)
    {
        var kilde = new BitmapImage();
        kilde.SetSource(new MemoryStream(b.Jpeg).AsRandomAccessStream());
        var c = new Canvas { Width = b.Bredde, Height = b.Hoyde };
        c.Children.Add(new Image { Source = kilde, Width = b.Bredde, Height = b.Hoyde, Stretch = Stretch.Fill });
        double r = Math.Max(18, b.Bredde / 45.0);
        foreach (Pek p in _pek)
        {
            var ring = new Ellipse { Width = r * 2, Height = r * 2, Stroke = Ui.Oransje, StrokeThickness = Math.Max(3, r / 6) };
            Canvas.SetLeft(ring, p.X - r);
            Canvas.SetTop(ring, p.Y - r);
            c.Children.Add(ring);
        }
        return new Border { CornerRadius = new CornerRadius(8), BorderThickness = new Thickness(1), BorderBrush = Ui.Ramme, HorizontalAlignment = HorizontalAlignment.Left, Child = new Viewbox { Child = c, MaxHeight = 300 } }.Navn("Bilde av vinduet");
    }

    private void SiMer() => Skall.Kjor("Claude", async () =>
    {
        if (_lytter != null) { _lytter.Cancel(); return; }
        if (Program.Prove) { _status.Text = "Prøvemodus tar ikke opp lyd"; return; }
        using var avbryt = new CancellationTokenSource();
        _lytter = avbryt;
        try
        {
            _status.Text = "Lytter";
            byte[] lyd = await Stemme.TaOppAsync(avbryt.Token, pause: TimeSpan.FromSeconds(3));
            _status.Text = "Tolker";
            string mer = lyd.Length == 0 ? "" : (await Stemme.GjenkjennAsync(lyd, avbryt.Token)).Trim();
            if (mer.Length == 0) { _status.Text = "Hørte ingenting"; return; }
            _tale = (_tale + " " + mer).Trim();
            JsonNode? svar = await SendAsync(Inn("tolk", _tale, _skjerm, _elementer, _pek), avbryt.Token);
            _tekst.Text = Json.Str(svar?["tekst"]) ?? _tekst.Text;
            _tittel.Text = Json.Str(svar?["tittel"]) ?? _tittel.Text;
            _valgt = Json.Str(svar?["type"]) ?? _valgt;
            Typene();
            _status.Text = "";
        }
        catch (OperationCanceledException) { _status.Text = ""; }
        catch { _status.Text = ""; throw; }
        finally { _lytter = null; }
    });

    public override void Lukket() => _lytter?.Cancel();

    /// <summary>Lagringen som er på vei. Appen venter på den før den avsluttes.</summary>
    public static Task Lagring { get; private set; } = Task.CompletedTask;

    private void Lagre_() => Skall.Kjor("Claude: lagre", async () =>
    {
        if (_tekst.Text.Trim().Length == 0) { _tekst.Focus(FocusState.Programmatic); return; }
        _lagre.IsEnabled = false;
        _status.Text = "Lagrer";
        try
        {
            JsonObject inn = Inn("lagre", _tale, _skjerm, _elementer, _pek);
            (inn["type"], inn["tittel"], inn["tekst"]) = (_valgt, _tittel.Text.Trim(), _tekst.Text.Trim());
            (inn["versjon"], inn["bilde"]) = (UpdateService.Felles.DenneVersjonen, _bilde == null ? null : Convert.ToBase64String(_bilde.Jpeg));
            Task<JsonNode?> sending = SendAsync(inn);
            Lagring = sending.ContinueWith(_ => { }, TaskScheduler.Default);
            await sending;
            if (ReferenceEquals(S.Oppe, this)) S.Tilbake();
            S.Melding("Lagret. Bygges når du sier «bygg tilbakemeldingene» i en chat.");
        }
        catch { _status.Text = ""; _lagre.IsEnabled = true; throw; }
    });

    private void HentKo() => Skall.Kjor("Claude: køen", async () =>
    {
        JsonArray rader = (await SendAsync(new() { ["handling"] = "liste" }))?["rader"] as JsonArray ?? new();
        _ko.Children.Clear();
        _kotittel.Text = "Venter på bygging (" + rader.Count + ")";
        foreach (JsonNode? r in rader)
        {
            string id = Json.Str(r?["id"]) ?? "", tittel = Json.Str(r?["tittel"]) ?? "", type = Json.Str(r?["type"]) ?? "";
            var plass = new Border();
            void Vis(bool ute) => plass.Child = Ui.Linje(Ui.Kolonner("a*a", 10, Ui.Kapsel(Typer.FirstOrDefault(t => t.Kode == type).Navn ?? "Annet"), Ui.T(ute ? "Tatt ut: " + tittel : tittel, 14, ute ? Ui.Graa : Ui.Tekst),
                Ui.Knapp(ute ? "Angre" : "Ta ut", () => Skall.Kjor("Claude: køen", async () => { await SendAsync(new() { ["handling"] = ute ? "gjenopprett" : "dropp", ["id"] = id }); Vis(!ute); }), null, Stil.Ren).Navn((ute ? "Angre: " : "Ta ut av køen: ") + tittel)), luft: 5);
            Vis(false);
            _ko.Children.Add(plass);
        }
        if (rader.Count > 0) _ko.Children.Add(Ui.T("Bygges når du sier «bygg tilbakemeldingene» i en chat.", 12, Ui.Graa).Med(0, 8));
    });
}
