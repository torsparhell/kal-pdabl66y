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
og står midt i vinduet (til den ekte hovedsiden er bygget).

## Logger

Feil vises ikke på skjermen. De skrives til tekstfiler her:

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
| `Brev.App/MainWindow.xaml` | Hovedvinduet – et skall som viser én side. Nå en plassholder (`Views/PlassholderSide`). |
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
- **Bytte hovedside:** endre `Hovedside` i `MainWindow.xaml.cs`. Oppdateringskoden trenger ikke røres.
  `<views:OppdateringsKnapp />` kan flyttes inn nederst i venstre kolonne på den nye siden.
- **Brukerdata** (kontoer, e-postlager) bør ikke ligge i `%LOCALAPPDATA%\Brev\`. Den mappa er appens
  installasjonsmappe og slettes ved avinstallering. Bruk `%APPDATA%\Brev\` for det som skal overleve.
- **Google-innlogging:** hemmelighetene `BREV_GOOGLE_CLIENT_ID` og `BREV_GOOGLE_CLIENT_SECRET` i GitHub
  blir til `ByggKonstanter.GoogleClientId` og `ByggKonstanter.GoogleClientSecret` når appen bygges.
  Tomme verdier er greit.
- **Kjøre fra byggemappa** (uten installasjon) går fint: da er oppdateringen slått av, og ingenting logges.
- **Kodesignering** finnes ikke ennå. Se kommentaren i steget «Pakk» i workflowen.
