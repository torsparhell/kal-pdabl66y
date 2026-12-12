# Brev for Windows

Windows-utgaven av Brev (e-postappen). En ekte Windows-app (C#, WinUI 3), ikke en nettside.
Designbeslutningene står i `DESIGN.md`.

## Installere første gang

1. Last ned installasjonsprogrammet:
   https://github.com/torsparhell/kal-pdabl66y/releases/download/brev-windows/Brev-win-Setup.exe
2. Åpne fila. Windows viser en blå boks («Windows beskyttet PC-en din»), fordi appen ikke er
   kodesignert. Trykk **Mer info** og så **Kjør likevel**. Det skjer bare denne ene gangen.
3. Brev installerer seg og starter. Den ligger i Start-menyen og på skrivebordet etterpå.

Ingenting annet trengs på PC-en. Alt appen bruker, følger med.

## Oppdateringer – som i Chrome

- Mens Brev er åpen, ser den etter en ny versjon rett etter oppstart og så hvert 30. minutt,
  og laster den ned i det stille. Du merker ingenting.
- Når den nye versjonen er lastet ned, kommer den blå knappen **Start på nytt for å oppgradere**
  nederst til venstre. Ett trykk, så starter Brev på nytt i ny versjon. Ingen spørsmål.
- Trykker du ikke på knappen, legges den nye versjonen inn av seg selv når du lukker Brev.
  Neste gang du åpner Brev, er det den nye versjonen.
- Var det ikke nett eller noe annet gikk galt, prøver den igjen ved neste sjekk. Du får aldri en feilboks.

En ny versjon lages hver gang noe i `brev-windows/` endres på `main`. Versjonen heter `0.1.<byggnummer>`
og står under Innstillinger → Generelt.

## Slik virker den (steg 2, 12.12.2026)

- **Første gang:** «Legg til e-postkonto» midt i vinduet. Velg **Annen e-post (IMAP)**, skriv adresse og passord –
  serverne fylles ut av seg selv (kan endres under «Servere»). «Legg til» prøver innloggingen før kontoen lagres.
  **Gmail med «Logg inn med Google» kommer i neste versjon** (knappen er grå til Google-nøkkelen er lagt inn i bygget).
  Til da kan Gmail legges til som IMAP med et app-passord fra Google.
- **Tre kolonner:** postkassene til venstre (Innboks med antall uleste, Festet, Sendt, Kladd, Arkiv, kontoene med mappene
  sine), lista i midten, e-posten til høyre. Venstre kolonne foldes til en smal stripe med knappen øverst eller `/`.
- **E-posten** vises som i Spark, med bilder. Lenker åpnes i nettleseren. Vedlegg er kort under hodet: klikk lagrer i
  Nedlastinger og åpner fila, høyreklikk gir «Lagre som».
- **Lest:** en e-post merkes som lest når den har vært åpen i 2 sekunder (kan endres i Innstillinger → Generelt).
- **Arkiver, Slett, Flytt:** raden glir ut med en gang, og bobla nederst har «Angre» (eller Ctrl+Z). Sveip med to fingre
  mot venstre på styreflaten arkiverer også. Høyreklikk på en rad gir alle handlingene.
- **Henting:** ved oppstart, hvert 2. minutt og med F5. Får Brev ikke hentet fra en konto, står det en stille linje
  øverst i lista med «Prøv igjen» – aldri en boks.
- **Taster:** E arkiver, Delete/# slett, U lest/ulest, S fest, Enter åpne, Esc lukk e-posten (lista blir bred), F5 hent,
  Ctrl+Z angre, `/` smal venstrekolonne. Lista står også i Innstillinger → Hurtigtaster.
- **Søket** leter bare i e-posten som alt er hentet (avsender, emne, forhåndsvisning). Søk på serveren kommer senere.
- **Festet** viser festede e-poster i innboksene.

Kommer i neste steg: skrive, svare og videresende (og den blå «Ny e-post»-knappen), Ctrl+K, søk på serveren,
samtaler som kort, Utsett, Filtre.

## Hvor dataene ligger

| Hva | Hvor |
|---|---|
| Kontoene (uten passord) og innstillingene | `%APPDATA%\Brev\kontoer.json` og `innstillinger.json` – overlever avinstallering |
| Passord og Google-nøkler | Windows' Legitimasjonsbehandling (Credential Manager), som «Brev/…» |
| Logg | `%LOCALAPPDATA%\Brev\logg\` |
| Buffer for visning av e-post (WebView2) | `%LOCALAPPDATA%\Brev\visning\` |

Den eneste boksen Brev viser, er en uventet feil (krasj): den har hele feilteksten og knappen **Kopier feilteksten**,
så du kan sende den til Claude.

## Logger

Feil skrives også til tekstfiler her:

```
%LOCALAPPDATA%\Brev\logg\
```

(Lim inn linja i adressefeltet i Filutforsker.) Én fil per dag, `brev-ÅÅÅÅ-MM-DD.log`. Filer eldre enn
14 dager slettes av seg selv.

## Hva som ligger hvor

| Mappe / fil | Innhold |
|---|---|
| `Brev.App/` | Selve appen: vinduet og oppdateringen. |
| `Brev.App/Program.cs` | Oppstarten: Velopack først, så «bare én Brev om gangen», så vinduet. |
| `Brev.App/MainWindow.xaml` | Hovedvinduet – tittellinja og et skall som viser hovedsiden. |
| `Brev.App/Views/HovedSide.xaml` | De tre kolonnene: postkassene (NavigationView), lista og leseren (WebView2). Angre-bobla. |
| `Brev.App/Views/LeggTilKonto.xaml` | Det ene skjemaet for ny konto (første oppstart og Innstillinger → Kontoer). |
| `Brev.App/Views/InnstillingerVindu.xaml` | Innstillinger som eget vindu: Generelt, Kontoer, Hurtigtaster. |
| `Brev.App/Views/SveipFlate.cs` | Sveip for å arkivere (styreflate og berøring). |
| `Brev.App/Views/Feilvisning.cs` | Boksen for uventede feil (Kopier feilteksten). |
| `Brev.App/ViewModels/` | Radene i lista og datogruppene (endrer bare det som er endret, så lista ikke hopper). |
| `Brev.App/Services/Epost.cs` | Kontoene, hemmelighetene, Google og e-postmotoren samlet ett sted. |
| `Brev.App/Services/WindowsHemmeligheter.cs` | Passord i Windows' Legitimasjonsbehandling. |
| `Brev.App/Services/EpostHtml.cs` | Gjør e-posten om til siden som vises (mørk når e-posten ikke har egen bakgrunn). |
| `Brev.App/Services/UpdateService.cs` | Oppdateringen (sjekk, nedlasting, omstart). |
| `Brev.App/Views/OppdateringsKnapp.xaml` | Den blå knappen. Kan flyttes hvor som helst; den styrer seg selv. |
| `Brev.App/Services/Logg.cs` | Loggfilene. |
| `Brev.Core/` | E-postmotoren (kontoer, henting, sending). Ingen skjermbilder. |
| `Brev.Core.Tests/` | Automatiske tester av motoren. Kjøres før hvert bygg. |
| `Brev.sln` | Samler de tre prosjektene (for Visual Studio). |
| `../.github/workflows/brev-windows.yml` | Bygget: tester, bygger, pakker og legger ut. |

## For den som bygger (Claude)

- **Bygg:** workflowen «Brev Windows» på `windows-latest`. Den kjører testene, `dotnet publish`, pakker
  med Velopack (`vpk pack`) og laster opp til den faste GitHub-releasen `brev-windows`.
  Status: `python3 .github/scripts/bygg-status.py brev-windows`.
- **Oppdateringskilden** er den faste releasen, lest som vanlige filer
  (`…/releases/download/brev-windows/releases.win.json`). Ikke bruk «siste release» – repoet har
  releaser for andre apper. Releasen merkes aldri som «latest».
- **Samme Velopack-versjon to steder:** `Velopack` i `Brev.App/Brev.App.csproj` og `VPK_VERSJON` i workflowen.
- **Hovedsiden** er `Views/HovedSide` (satt i `MainWindow.xaml.cs`). `<views:OppdateringsKnapp />` står i
  `PaneFooter` nederst i venstre kolonne.
- **Brukerdata** (kontoer, innstillinger) ligger i `%APPDATA%\Brev\` (`Services/Appmapper`). `%LOCALAPPDATA%\Brev\`
  er installasjonsmappa til Velopack og slettes ved avinstallering – der ligger bare logg og visningsbuffer.
- **Kontofargene** er `colorIndex` i kontoen og samme fargeliste som `brev-ios/Brev/Theme.swift` (`Services/Farger.cs`).
- **Ingen bokser:** feil vises som linje i lista eller i angre-bobla. Eneste unntak er krasj (`Views/Feilvisning`).
- **Google-innlogging:** hemmelighetene `BREV_GOOGLE_CLIENT_ID` og `BREV_GOOGLE_CLIENT_SECRET` i GitHub
  blir til `ByggKonstanter.GoogleClientId` og `ByggKonstanter.GoogleClientSecret` når appen bygges.
  Tomme verdier er greit.
- **Kjøre fra byggemappa** (uten installasjon) går fint: da er oppdateringen slått av, og ingenting logges.
- **Kodesignering** finnes ikke ennå. Se kommentaren i steget «Pakk» i workflowen.
