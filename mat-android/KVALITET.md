# Kvalitetssjekk før en ny versjon av Mat

Samme regler som Vaner: følg `vaner-android/KVALITET.md` punkt for punkt, med disse navnene:
- Funksjonstestene ligger i `app/src/test/java/no/sparhell/mat/Funksjonstester.kt` og trykker seg gjennom `MatApp()`.
- Hvert ønske Elisabeth har i sine egne ord er ett krav, med endret kode og en ny eller endret test (hard kontroll, Tor 14.12.2026).
- Testene er sperre i `.github/workflows/mat-android.yml`. Fjern eller svekk aldri en test for å få et bygg gjennom.
- Prøv på en gren `mat-test/<kort-navn>` før `main`.
- Øk `versionName` og legg en oppføring øverst i `app/src/main/assets/patchnotes.json`, bare med det hun faktisk kan se.
- Fortell aldri Elisabeth om nye funksjoner før de er installert hos henne.
- Ingen oppgaver i Tors gjøreliste for denne appen – det er Elisabeths app (Tor 14.12.2026).

## Ekstra for Mat (22.12.2026)
- **Kalorier er skjult** til hun slår dem på. Er bryteren av, skal verken ordet eller tallet finnes noe annet sted i appen (testen `kalorier_finnes_ingen_steder_foer_hun_slaar_dem_paa`).
- **Aldri en dommer:** appen sier aldri «for mye», «for lite», «over» eller «igjen», bruker aldri rødt for et tall, gir aldri poeng, rekker eller ros for mat, og foreslår aldri et måltall. Streken har samme farge før og etter målet.
- **Lagret med en gang:** måltidet er lagret når svaret kommer. Alt hun retter etterpå, lagres mens hun gjør det, og sletting kan angres.
- **Ærlige tall:** kilden står på hver vare, og et anslag fra Claude er alltid merket.
- **Mat og plager** (koblingen til Symptomer) er av som standard, regnes ut på telefonen, viser tallene, sorteres etter hvor ofte hun spiser maten, og sier aldri at noe er årsaken.
- **Personvern:** `Skjul.iDenneAppen = true` og `SkjulForSkjermbilde` fjernes aldri. Bildene ligger bare på telefonen.
