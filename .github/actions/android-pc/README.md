# Android bygges på Windows-PC-en først (Tor 28.12.2026)
Alle `*-android.yml`, prøvebygget av Android og Vaner-skjermbildene velger maskin med `.github/workflows/android-maskin.yml`: PC-en (`torspc`) når den er på og ledig, ellers GitHub. `[ikke-pc]` i commit-meldingen tvinger GitHub.
- `.github/actions/android-pc` gjør PC-en klar med verktøyene fra `N:\venner-bygg\verktoy` (Java, Gradle 8.14.3, python, jq) og en egen kopi av Android SDK. Ingenting installeres, og venneoppsettet endres ikke. Bare Android 36 og build-tools 35 ligger der, så `compileSdk` skal være 36.
- Testing og signering er to jobber med hvert sitt Gradle-lager, også når begge går på PC-en. Tor godtok 28.12.2026 at appene signeres der. Nøkkelen slettes etter hvert bygg.
- Byggetjenesten `torspc` kjører med full tilgang til PC-en (Windows-brukeren SYSTEM), som for Windows-appene.
- Endrer du bare byggeoppsettet: `send.py … --uten-bygg`, ellers sendes en ny, lik utgave til Google Play.
- Ny Android-app: kopier en av workflow-filene, så følger maskinvalget med.
