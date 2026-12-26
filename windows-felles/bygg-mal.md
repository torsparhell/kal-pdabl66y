# Workflow for en ny Windows-app

Kopier `.github/workflows/brev-windows.yml` og endre dette. Alt annet kan stå.

| Hva | Brev | Gjøremål | Budsjett |
|---|---|---|---|
| Fil og `concurrency.group` | `brev-windows` | `gjoreliste-windows` | `budsjett-windows` |
| `name` | Brev Windows | Gjøremål Windows | Budsjett Windows |
| `RELEASE` = `AppOppsett.Release` | `brev-windows` | `gjoreliste-windows` | `budsjett-windows` |
| `--packId` = `AppOppsett.Id` = `AssemblyName` | `Brev` | `Gjoremal` | `Budsjett` |
| `--mainExe` | `Brev.exe` | `Gjoremal.exe` | `Budsjett.exe` |
| `--packTitle` (startmenyen) | Brev | Gjøremål | Budsjett |
| Installasjonsprogram | `Brev-win-Setup.exe` | `Gjoremal-win-Setup.exe` | `Budsjett-win-Setup.exe` |

1. **`paths`:** appens mappe, `windows-felles/**` og workflow-fila. Behold `"!**/*.md"`. En endring i `windows-felles/` bygger da begge
   appene, så de frosne appene får en ny versjon. Vil Tor ikke ha det, ta bort linja og kjør workflowen for hånd ved behov.
2. **`designsjekk`:** `sparse-checkout` må ha appens mappe, og kommandoen appens navn. Appen må også stå i lista over apper i
   `.github/scripts/design-sjekk.py` (linja med `"brev-windows"`). Skriptet kjenner bare mapper som slutter på `-windows`,
   så `windows-felles/` sjekkes ikke av det.
3. **Mellomlager:** `key` og `restore-keys` med appens navn, og
   `hashFiles('<app>-windows/**/*.csproj', 'windows-felles/**/*.csproj')`.
4. **Tester:** to linjer, `windows-felles/Felles.Core.Tests` og appens egne. Sjekk `$LASTEXITCODE` etter hver, og bruk
   `Tee-Object -Append` på den andre, ellers mangler den første i feilsammendraget.
5. **Bygg:** stien til appens csproj, og `<Id>.exe` og `<Id>.pri` i kontrollene. Gjør gjerne manglende `.pri` til en feil: uten den
   starter ikke appen. Fjern hele `env`-blokka med `BREV_GOOGLE_*`, og hemmelighetene i toppkommentaren.
6. **Pakk:** legg til `--skipVeloAppCheck` (vpk finner ikke `VelopackApp`, som ligger i `Oppstart.Kjor`), `--packId`, `--mainExe`, `--packTitle`, `--icon <app>/Assets/<Id>.ico`, navnet på Setup-fila og `<Id>-$env:VERSJON-full.nupkg`.
7. **Legg ut:** `$tittel`, teksten i `--notes`, Setup-navnet (fire steder) og oppsummeringen. Behold `--latest=false` og rekkefølgen med
   `releases.win.json` til slutt.
8. **Logger ved feil:** `name: <app>-windows-logger`.

Uendret: `VPK_VERSJON` (`1.2.161`, samme som Velopack i `windows-felles/Felles.App/Felles.App.csproj`), `VERSJON`
(`0.1.<kjørenummer>`, må alltid øke), `BEHOLD_VERSJONER`, `velg-maskin` og `contents: write`.

Workflowen kan ikke prøves før releasen finnes: første kjøring lager den. Sjekk etterpå at
`https://github.com/torsparhell/kal-pdabl66y/releases/download/<RELEASE>/releases.win.json` svarer, og at en installert app viser
knappen etter kjøring nummer to.
