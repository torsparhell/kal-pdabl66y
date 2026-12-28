# React Native i Hjemme for Android (plan, ingenting er laget)
**Anbefaling: gjør det, men etter at iPhone og iPad er i daglig bruk.** Lag React Native som et eget bibliotek (AAR) som `hjem-android` lenker til, slik iOS gjør. Første versjon får bare siden «Fliser». Resten av appen er som før.

## Krav fra versjonene i `package.json` (lest i pakkene: Expo 58, React Native 0.88.2)
| | React Native | `hjem-android` nå | Følge |
|---|---|---|---|
| Laveste Android | API 24 | API 26 | Greit |
| Bygges mot (`compileSdk`) | 37 | 36 | Må trolig opp |
| Android-verktøyet (AGP) | 9.2.1 | 8.11.1 | Biblioteket bygges for seg, med sitt eget |
| Kotlin | 2.2.0 | 2.1.21 | Bør opp til 2.2 |
| NDK | 27.1 | ingen | Bare der biblioteket bygges |
| Node | 22.13 eller nyere | ingen | Bare der biblioteket bygges |

## Bygging
`expo prebuild --platform android`, så `expo-brownfield` sin Android-bygging. Den gir en AAR som lagres på byggemaskinen med samme «motor»-nøkkel som på iOS. Uendret kode koster da nesten ingenting. Kobles alt rett inn i `hjem-android` i stedet, må hele appen over på det nye verktøyet samtidig. Derfor eget bibliotek.

## Størrelse
Ikke målt: pakkelageret (Maven) var stengt her. Anslag: 15–25 MB større for én prosessortype, to til fire ganger så mye med alle. Bygg bare for `arm64-v8a`, og mål det første bygget. `expo-video` er tung og kan utelates der siden ikke trenger den.

## Kode over nett, med samme kontroll
- Android trenger sin egen fil (`export:embed --platform android`) og sin egen oppføring i raden `hjem.prove.rn`, med plattform. iOS-fila kan ikke brukes.
- Lag `RNKode` i Kotlin: riktig motor og bro, kontroll av sha256, prøvestart, tilbake til den innebygde ved feil, og en liste over dårlige utgaver.
- Startmalen i `expo-brownfield` laster bare den innebygde fila. Verten må lages med valgfri filsti. **Dette er det mest usikre punktet, og bør prøves først.**

## Broen, i rekkefølge
1. `start` og `tilstand` (vegger, profil, `kan`), `lagre`, `slett`, `rad`, `husk`, `ferske`, `sendt` og `mottatt`: nok til hele «Fliser».
2. Kø uten nett og fletting, med de samme prøvene som `Fletting.swift`.
3. Kilder til levende forhåndsvisning: vær, handleliste, huskeliste, beskjeder, bilder og kalender. Post og penger vises som eksempel.
4. `dato`, `lukkSide`, tilbakeknappen, `feil` til loggen, og sperren fra «Elisabeths fliser», i Kotlin og ikke bare i React Native.

Fire Android-ting i React Native-koden:
- **Ikoner:** `Ikon` i `felles.tsx` sender navn fra Apple, og `expo-symbols` viser da ingenting på Android. Det trengs en oversettelse til Googles symboler, én gang i `Ikon`.
- **Skrift:** `ui-rounded` finnes ikke. Legg ved en rund skrift, eller bruk systemets.
- **Arket med alle valgene** bruker Apples arkvisning. Se over det på Android.
- **Fart:** flisene er laget for iPad. Prøv lista på den tregeste telefonen.

## Arbeid
1. Prøvebygg med én tom side, lastet fra en fil over nett (avgjør om planen holder).
2. Punkt 1 i broen, ikonene, og sending til iPaden.
3. Kilder, kø og fletting. Så testversjon til telefonene.
