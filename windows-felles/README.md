# Felles grunnlag for Windows-appene

**Frosset (Tor 26.12.2026):** `gjoreliste-windows/`, `budsjett-windows/`, `almanakk-windows/` og denne mappa oppdateres ikke uten at Tor sier det eksplisitt. De er et unntak fra «alltid lik funksjon og design på tvers av plattformene»: endringer på iPhone, Mac og nett bygges ikke her. En endring i denne mappa bygger ingen av appene av seg selv.

**Bygges på PC-en (Tor 30.12.2026: «nei bygg på PC»):** ikke skriv `[ikke-pc]` uten at Tor ber om det.

Endrer du databasen eller en Edge-funksjon disse appene bruker, må det gamle fortsatt virke for dem: legg til felt, men ikke fjern eller gi nytt navn til noe.

Brukes av Gjøremål og Budsjett for Windows. Laget etter Brev for Windows (`brev-windows/`), som ikke bruker dette selv.

| Mappe | Innhold |
|---|---|
| `Felles.Core` | Uten skjerm: innlogging og kall til Supabase, sanntid, feilkø, innstillinger, talte kommandoer, talemodellen |
| `Felles.Core.Tests` | `dotnet test windows-felles/Felles.Core.Tests -c Release` (aldri mot det ekte prosjektet) |
| `Felles.App` | WinUI 3: oppstart, vindu, topp, banner, boble, stemme, innlogging, oppdatering |
| `Prove` | Viser alle kontrollene med oppdiktede tekster. Kopier herfra når du lager en app |

## En ny app, steg for steg

### 1. csproj
Kopier `Prove/Prove.csproj` og `Prove/app.manifest`, og bytt navn på `RootNamespace`, `AssemblyName`, `StartupObject`, `Product`
og ikonet. `AssemblyName` = `Id` under. NuGet-pakkene kommer med fra `Felles.App`; ikke skriv dem opp på nytt.

### 2. Program.cs
```csharp
public static class Program
{
    [STAThread]
    public static int Main(string[] args) => Oppstart.Kjor(new AppOppsett
    {
        Id = "Gjoremal",                 // exe, mapper, nøkler og packId. Uten æøå. Endres aldri senere
        Navn = "Gjøremål",
        Release = "gjoreliste-windows",  // GitHub-releasen oppdateringene ligger i
        FeilApp = "gjoreliste",          // Budsjett: "budsjett". «gjoremal» avvises av databasen
        ErOpptatt = () => Lager.Felles.HarKo,
        ForAvslutning = () => Lager.Felles.TomKoAsync(),
        VedAvlogging = () => Lager.Felles.LagreNaa(),
    }, args, () => new App());
}
```
`Lager` er bare et eksempel. Ikke gjør noe før `Oppstart.Kjor`: Velopack må komme først.
Farger: `Toppfarge` (#042C53), `Topptekst` (#B5D4F4) og `Aksent` (#2172F2) er som i Brev hvis du ikke setter dem.

### 3. App.xaml.cs
`App.xaml` skal bare ha `XamlControlsResources` (se `Prove/App.xaml`). Mørkt tema og farger settes av `Appvert`.
```csharp
public App() { InitializeComponent(); Appvert.Koble(this); }
protected override void OnLaunched(LaunchActivatedEventArgs args) => Appvert.AapneVindu(() => new HovedSide());
```
Da er dette ferdig: tittellinje, banner, husket vindusplass, X skjuler i kurven, én instans, uventede feil og oppdatering.
Flere vinduer: `Appvert.VisVindu(vindu, "innstillinger", 760, 720)`.

### 4. Toppen
```xml
<felles:MagasinTopp x:Name="Topp" Tittel="I dag" LoggInn="LoggInn_Click" />  <!-- xmlns:felles="using:Felles.App" -->
```
```csharp
Topp.Meny = meny;                         // MenuFlyout under tittelen. Uten: ingen pil
Topp.Etikett = "3 igjen";                 // siste ledd i datolinja. Null = tittelen
Topp.Knapper = rad;                       // StackPanel, Horizontal, Spacing 8
rad.Children.Add(Toppknapp.Ikon("\uE713", "Innstillinger", Aapne));
rad.Children.Add(Toppknapp.Vanlig("\uE72C", "Hent", "Hent på nytt (F5)", Hent));
rad.Children.Add(Toppknapp.Hoved("\uE710", "Nytt gjøremål", "Nytt gjøremål (Ctrl+N)", Nytt));
Topp.Sok = new AutoSuggestBox { PlaceholderText = "Søk i gjøremål", QueryIcon = new SymbolIcon(Symbol.Find) };
Topp.VisLoggInn = !Appvert.Supabase.ErInnlogget;
```
«Start på nytt for å oppgradere» ligger alt i toppen.

### 5. Stemme
```csharp
var stemme = new Stemmeknapp
{
    Boble = Boble,                                   // AngreBoble nederst i vinduet
    AapneInnstillinger = () => VisInnstillinger(),   // siden med <felles:Stemmepanel />
    Kommandoer = new Talekommandoer("oppgaven", "gjøremålet")
        .Legg("ferdig", _ => FullforValgtAsync(), "ferdig", "kryss av")
        .Legg("søk", ord => SokAsync(ord), "søk etter *", "finn *")
        .Fritekst(tekst => NyttGjoremalAsync(tekst)),
};
rad.Children.Add(stemme);
// Ctrl+M: await stemme.TrykkAsync();
```
- Et uttrykk må passe hele setningen. Slutter det på `*`, får handlingen resten.
- Kaster handlingen, kommer banneret med «Prøv igjen», som bruker det samme som ble sagt.
- Trykk igjen mens den lytter: ferdig å snakke. «Avbryt» i bobla forkaster.
- `Stemmepanel` åpner mikrofonen til testmåleren mens den vises. Sett `Lytter="False"` når den ligger bak en annen fane.
- Talemodellen (0,5 GB) lastes ned første gang. Har Brev den i `%LOCALAPPDATA%\Brev\modeller`, brukes den derfra; ellers
  ligger den i `%LOCALAPPDATA%\Sparhell\modeller`, felles for appene. SHA-256 sjekkes før bruk. Summen er den samme som i Brev,
  og stemmer med fila på Tors PC (26.12.2026).

### 6. Oppdatering
Ingen kode i appen. Den ser etter ny versjon 15 sekunder etter start og hvert 30. minutt, laster ned i det stille, og viser
knappen. En nedlastet versjon som ikke er lagt inn, legges inn stille ved neste åpning før vinduet vises
(`Startoppdatering.cs`, bare når appen ikke alt kjører, samme versjon prøves bare én gang). Brev kompilerer inn den samme
fila. En skjerm som dekker toppen (innlogging, lås), skal ha `OppdateringsKnapp` selv. Ligger appen i kurven og `ErOpptatt` er usann, oppgraderer den seg selv. Kjørt fra en byggemappe gjør den ingenting.
Workflowen: se `bygg-mal.md`.

### 7. Når appen åpnes av en lenke

En ny start av en app som alt kjører, henter fram vinduet og gir kommandolinja til `Appvert.StartetIgjen`. Budsjett bruker det for
`budsjett://` etter BankID. Sjekk innholdet strengt: enhver nettside kan åpne en slik lenke. Fjern protokollen igjen i
`AppOppsett.VedAvinstallering`. `Appvert.Varsle(tittel, tekst)` viser et varsel fra systemkurven.

## Kall til serveren
```csharp
string svar = await Appvert.Supabase.SendAsync(HttpMethod.Get, "rest/v1/tasks?select=*");
```
- Kod mot `ISupabase`, så motoren kan testes uten nett. `SupabaseFeil.UtenNett` = legg i kø og prøv igjen.
- Supabase gir normalt høyst 1000 rader per kall. Hent flere med `limit` og `offset`.
- Innlogging: `<felles:Innlogging />`. Den viser «Logg ut» når noen er innlogget.
- Koden fra kode-appen (tofaktor, 29.12.2026): `LoggInnAsync` kaster `SupabaseFeil` med `KreverKode`, og `VenterPaaKode` er sant. Ingenting er lagret før
  `BekreftKodeAsync(kode)`. `AvbrytKode()` = «Tilbake». En lagret innlogging uten kode gir det samme ved neste fornyelse. Eget skjema: bruk `Kodefelt.Koble`.
  Reglene står i `Felles.Core/Tofaktor.cs`, som også kompileres inn i Brev.Core.

```csharp
var sanntid = new Sanntid(((SupabaseKlient)Appvert.Supabase).TilgangEllerNullAsync, "gjoremal-windows",
    new[] { new SanntidTabell("tasks") }, Logg.Info);
sanntid.Endret += tabell => Appvert.PaaVinduet("Hente gjøremålene", () => Hent(tabell)); // null = hent alt
sanntid.Start();
Appvert.VinduetVises += (_, _) => sanntid.Vekk();                // etter dvale
Appvert.Supabase.InnloggingEndret += (_, _) => sanntid.Vekk();   // rett etter innlogging
```
Tabellen må være med i publikasjonen `supabase_realtime`, ellers kommer det aldri noe.

## Feil, angre og innstillinger
```csharp
Feilbanner.Vis("Lagre", feil, () => LagreAsync());   // banner, logg og app_feil
Feilbanner.Skjul("Lagre");                           // når det virker igjen

Boble.Vis("Fullført", angre: () => Tilbake(), sekunder: 6, utenAngre: () => SendTilServeren());

var valg = new Innstillingsfil<Valg>(Path.Combine(AppOppsett.Felles.Mapper.Data, "innstillinger.json"), Logg.Info);
valg.Verdi.Sortering = "dato";
valg.Lagre();
```
- `utenAngre` kjøres én gang når det ikke ble angret, også når en ny boble tar over. Avsluttes appen mens bobla står, kjøres den
  ikke: legg endringen i køen på disk med en gang hvis den ikke tåler å bli borte.
- **Bruk `Appvert.PaaVinduet`, ikke `DispatcherQueue.TryEnqueue`.** En feil som slipper ut av `TryEnqueue`, stopper hele appen.
  I klokker (`Tick`): `Appvert.Vern("Hente", () => Hent())`.
- `NorskFeil` når du selv vil si hva som er galt. Andre feil får en norsk forklaring.
- Hendelser fra `ISupabase` og `Sanntid` kan komme på en bakgrunnstråd.

## Bygging
```
dotnet publish windows-felles/Prove -c Release -o <mappe>
```
Bygg én app om gangen fra samme mappe: to samtidige bygg skriver til de samme `obj`-mappene i `windows-felles`.
