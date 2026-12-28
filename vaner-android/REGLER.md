# Regler for Vaner (flyttet uendret fra CLAUDE.md 12.12.2026)

## Feilretting venter på grenen `vaner-feilretting` (Tor 13.12.2026)
Tor: «for vaner kan du jo godt kjøre feilrettingen jevnlig, men bare ikke bygg før Elisabeth ber om noe mer, også tar du det med først da».
- Feilrettinger i Vaner gjøres på grenen `vaner-feilretting` (rebaset på `main`) og bygges ikke. Push dem aldri til `main` eller `vaner-test/**` – det starter et bygg.
- Ingen ny `versionName` og ingen patchnotes på grenen. I feilregisteret: `status='rettet'`, `retting` sier at det ligger på grenen og ikke er bygget.
- Når Elisabeth ber om noe nytt: flett grenen inn FØRST (rebase/merge på `main`), øk `versionName`, skriv patchnotes for det hun merker, kjør kvalitetssjekken (`KVALITET.md`) – og bygg så det hun ba om.
- Byggejobben `vaner-claude` (Elisabeths ønsker fra chatten i appen) fletter grenen inn av seg selv før den pusher, men bare når grenen bare endrer `vaner-android/app/src/` og flettingen går uten konflikt. Ellers står en advarsel i jobben, og en chat må flette den. Workflow-filer og gradle-filer flettes alltid av en chat (på `main` med `[skip ci]` når de ikke trenger et nytt app-bygg).
- Etter flettingen: rebase `vaner-feilretting` på `main` før neste retting.

- **Fellesmodulen (25.12.2026):** chatten, innloggingen, temavalget, varslene om svar og ny versjon, «Hva er nytt» og krasjrapportene ligger i `elisabeth-felles/`, ikke her.
  Rettinger der gjøres på `main` med `[skip ci]` og er med ved neste bygg. Lag aldri en egen kopi i Vaner.

## Design i Vaner bestemmer Elisabeth – aldri Tor (Tor 13.12.2026)
Tor: «du skal aldri ha mitt ja for design hos Elisabeth, det er det hun som må gjøre. Og ikke foreslå noe sånt, i hvert fall ikke nå. Kanskje om en måned kan du begynne å foreslå».
- Spør aldri Tor om designendringer i Vaner, og lag ingen skisser til ham for Vaner.
- Ikke foreslå designendringer for Elisabeth heller før tidligst 13.01.2027. Designfunn i feilregisteret blir stående som `sett` med notat til da; feilretting som ikke endrer design går som før.

## Aldri ta opp åpen kode med henne (Tor 28.12.2026)
Gjelder alle appene hennes, chatten og byggejobbene. Koden er offentlig og dataene er private, sånn er det bare. Spør henne aldri om det er greit, og forklar det ikke. Bare hvis hun selv spør: svar kort og sant.

## Ingenting privat i repoet (22.12.2026)
Gjelder alle appene hennes. Repoet er offentlig, også commit-meldingene: aldri sitat fra meldingene hennes, tall, navn eller datoer fra kontoen, eller noe om helsa hennes – i kode, kommentarer, tester, patchnotes, README eller commit. Skriv hva appen gjør. Testdata skal være tydelig oppdiktet. `.github/scripts/privat-sjekk.py` stopper sitater før push (kjøres av `feil-sjekk.py` og byggejobbene).

Les denne før du endrer noe i `vaner-android/`. «Elisabeths data er hellige» står fortsatt i `CLAUDE.md` og gjelder alltid.

Vaner (habittracker for Elisabeth) er bare Android: `vaner-android/`, pakkenavn `no.sparhell.vaner`, workflow `vaner-android.yml` (AAB som GitHub-release `vaner-android`, lastes opp i Google Play Console → Intern testing).
**Vaner: hver ny `versionName` skal ha en oppføring øverst i `vaner-android/app/src/main/assets/patchnotes.json`** (Tor 01.12.2026). Elisabeth ser den i appen etter oppdateringen. Skriv bare om det hun faktisk kan se eller merke nå, i du-form, 1–3 korte punkter.
**Vaner: kvalitetssjekk før hver ny versjon (Tor 03.12.2026).** Følg `vaner-android/KVALITET.md`: skriv ned bestillingen og det som ikke er sagt, lag en funksjonstest i `Funksjonstester.kt` som bruker funksjonen fra appstart, prøv på en `vaner-test/…`-gren før `main`, og svar på sluttkontrollen i commit-meldingen. Funksjonstestene er en sperre i `vaner-android.yml`: feiler én, kommer ingen versjon ut.
**Vaner: fortell aldri Elisabeth om nye funksjoner før de er installert hos henne** (Tor 03.12.2026). Til da får hun bare «Det har kommet en ny oppdatering av Vaner» med knappen «Hent oppdateringen» (`vaner_meldinger.knapp = 'oppdater'`). Hva som er nytt ser hun i patchnotes-boblen etter installasjonen. Edge-funksjonene `vaner-claude` og `vaner-agent` passer på dette ut fra `vaner_oppsett.siste_versjon`; pusher du en ny Vaner-versjon for hånd, oppdater `siste_versjon` når bygget er i Play.

