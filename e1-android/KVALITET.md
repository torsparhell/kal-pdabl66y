# Kvalitetssjekk før en ny versjon

Følg `vaner-android/KVALITET.md` punkt for punkt. Funksjonstestene ligger i `app/src/test/java/no/sparhell/e1/Funksjonstester.kt` og trykker
seg gjennom `NyApp()`. De er sperre i `.github/workflows/e1-android.yml`: fjern eller svekk aldri en test for å få et bygg gjennom.
