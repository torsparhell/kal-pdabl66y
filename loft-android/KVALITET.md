# Kvalitetssjekk før en ny Løft-versjon

Samme regler som Vaner: følg `vaner-android/KVALITET.md` punkt for punkt (Tor 03.12.2026 og 14.12.2026).

Kort:
- Del Elisabeths egne ord opp i krav – ett krav per ting hun ber om. Hvert krav skal ha endret kode **og** en ny eller endret test i
  `app/src/test/java/no/sparhell/loft/Funksjonstester.kt` som trykker seg gjennom appen fra `LoftApp()`.
- Testene er sperre i `.github/workflows/loft-android.yml`. Feiler én, kommer ingen versjon ut. Fjern eller svekk aldri en test.
- Byggejobben `trening-claude.yml` kjører en egen kontrollør (`trening/agent/kontroll.md` + `kontroll.py`). Mangler noe, får hun
  ærlig beskjed og kan skrive «prøv igjen». Ingen oppgaver til Tor – det er hennes app.
- Øk `versionName` og legg en oppføring øverst i `app/src/main/assets/patchnotes.json` (bare det hun faktisk ser).
- Fortell aldri om nye funksjoner før de er installert hos henne.
- Bare oppdiktede data i tester og skjermbilder. Elisabeths data er hellige.
