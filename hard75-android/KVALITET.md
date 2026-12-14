# Kvalitetssjekk før en ny versjon av 75 Hard

Samme regler som Vaner: følg `vaner-android/KVALITET.md` punkt for punkt, med disse navnene:
- Funksjonstestene ligger i `app/src/test/java/no/sparhell/hard75/Funksjonstester.kt` og trykker seg gjennom `Hard75App()`.
- Hvert ønske Elisabeth har i sine egne ord er ett krav, med endret kode og en ny eller endret test (hard kontroll, Tor 14.12.2026).
- Testene er sperre i `.github/workflows/hard75-android.yml`. Fjern eller svekk aldri en test for å få et bygg gjennom.
- Prøv på en gren `hard75-test/<kort-navn>` før `main`.
- Øk `versionName` og legg en oppføring øverst i `app/src/main/assets/patchnotes.json`, bare med det hun faktisk kan se.
- Fortell aldri Elisabeth om nye funksjoner før de er installert hos henne.
- Ingen oppgaver i Tors gjøreliste for denne appen – det er Elisabeths app (Tor 14.12.2026).
