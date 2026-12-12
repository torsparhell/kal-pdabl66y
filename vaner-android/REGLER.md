# Regler for Vaner (flyttet uendret fra CLAUDE.md 12.12.2026)

Les denne før du endrer noe i `vaner-android/`. «Elisabeths data er hellige» står fortsatt i `CLAUDE.md` og gjelder alltid.

Vaner (habittracker for Elisabeth) er bare Android: `vaner-android/`, pakkenavn `no.sparhell.vaner`, workflow `vaner-android.yml` (AAB som GitHub-release `vaner-android`, lastes opp i Google Play Console → Intern testing).
**Vaner: hver ny `versionName` skal ha en oppføring øverst i `vaner-android/app/src/main/assets/patchnotes.json`** (Tor 01.12.2026). Elisabeth ser den i appen etter oppdateringen. Skriv bare om det hun faktisk kan se eller merke nå, i du-form, 1–3 korte punkter.
**Vaner: kvalitetssjekk før hver ny versjon (Tor 03.12.2026).** Følg `vaner-android/KVALITET.md`: skriv ned bestillingen og det som ikke er sagt, lag en funksjonstest i `Funksjonstester.kt` som bruker funksjonen fra appstart, prøv på en `vaner-test/…`-gren før `main`, og svar på sluttkontrollen i commit-meldingen. Funksjonstestene er en sperre i `vaner-android.yml`: feiler én, kommer ingen versjon ut.
**Vaner: fortell aldri Elisabeth om nye funksjoner før de er installert hos henne** (Tor 03.12.2026). Til da får hun bare «Det har kommet en ny oppdatering av Vaner» med knappen «Hent oppdateringen» (`vaner_meldinger.knapp = 'oppdater'`). Hva som er nytt ser hun i patchnotes-boblen etter installasjonen. Edge-funksjonene `vaner-claude` og `vaner-agent` passer på dette ut fra `vaner_oppsett.siste_versjon`; pusher du en ny Vaner-versjon for hånd, oppdater `siste_versjon` når bygget er i Play.

