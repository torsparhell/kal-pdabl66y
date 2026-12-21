# Kvalitetssjekk før en ny versjon av Symptomer

Samme regler som Vaner: følg `vaner-android/KVALITET.md` punkt for punkt, med disse navnene:
- Funksjonstestene ligger i `app/src/test/java/no/sparhell/symptomer/Funksjonstester.kt` og trykker seg gjennom `SymptomerApp()`.
- Hvert ønske Elisabeth har i sine egne ord er ett krav, med endret kode og en ny eller endret test (hard kontroll, Tor 14.12.2026).
- Testene er sperre i `.github/workflows/symptomer-android.yml`. Fjern eller svekk aldri en test for å få et bygg gjennom.
- Prøv på en gren `symptomer-test/<kort-navn>` før `main`.
- Øk `versionName` og legg en oppføring øverst i `app/src/main/assets/patchnotes.json`, bare med det hun faktisk kan se.
- Fortell aldri Elisabeth om nye funksjoner før de er installert hos henne.
- Ingen oppgaver i Tors gjøreliste for denne appen – det er Elisabeths app (Tor 14.12.2026).

## Ekstra for Symptomer (Tor 21.12.2026)
- **Personvern:** `Skjul.iDenneAppen = true` og `SkjulForSkjermbilde` rundt innholdet skal aldri fjernes – skjermbildet til Claude viser aldri tallene hennes. Testen `skjermbildet_til_claude_skjuler_tallene` passer på.
- **Ro, ikke uro:** ingen røde farger for vondt (styrke vises i temaets andre aksent), ingen poeng/rekker for symptomer, ingen lister over hva noe «kan være», ingen varsler hun ikke har slått på (unntak: «Hjalp det?» 2 timer etter at hun tok noe).
- **To trykk:** fra appen åpnes til noe er logget skal det aldri være mer enn to trykk. Nye felt i loggearket er valgfrie og kommer etter at tallet er lagret.
- **Mønstre** regnes ut på telefonen (`Analyse.kt`), viser alltid tallene funnet bygger på, og sier «for tidlig» når det er for lite data.
