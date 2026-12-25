# elisabeth-felles – felles kode for Elisabeths apper

Startet 21.12.2026 (Tor: «vurder en felles kodebase for hennes apper … spesielt for chat»).

Inneholder det som før lå som nesten like kopier i `vaner-android/`, `loft-android/` og `hard75-android/`:

| Fil | Hva |
|---|---|
| `Felles.kt` | `AppInfo` (navn, nøkkel, funksjon – settes i hver apps `MainActivity`), nettkall, `Konto` (innlogging), `Chat` (meldingene i `trening_meldinger`), `Skjul` (personvern i skjermbildet), angre-boblen |
| `ClaudeChat.kt` | Claude-knappen, chatten, skjermbildet og `SkjulForSkjermbilde` |
| `Ikonvalg.kt` | Tre tegnede forslag til app-ikon under et svar i chatten (23.12.2026). Løft bruker den herfra, Vaner har en lik kopi |
| `Innlogging.kt` | Innlogging og nytt passord |
| `Oppdatering.kt`, `HvaErNytt.kt` | «Ny versjon er klar» og «Hva er nytt» |
| `SvarSjekk.kt` | Varsel når Claude har svart eller en ny versjon er klar |
| `Start.kt` | Den tomme appen som ligger klar når hun bestiller en ny: «Appen din lages nå» med stegene (23.12.2026). Virker bare når appen setter `AppInfo.tomApp` |
| `Tema.kt` | Creepy-cute, Søt goth, Mørk lime, Lyst og temaene fra Vaner (Kawaii, Halloween, Stjernehimmel, Mørk lilla, Grønn), pynt (flaggermus, skaller, hjerter). `FellesTema`: «Samme tema i alle appene» (`trening_data`, `app = 'felles'`), av til hun slår det på i en av appene; bryteren står i Mat (22.12.2026) |
| `Krasj.kt` | Krasjrapporter |
| `Feil.kt` | Feilbanner øverst (tjeneste, feilkode, «Prøv igjen») og `Feillogg` til `app_feil`, KI-venting (`KiVenter`, `KiFerdig`), logg ut-valget (`rememberLoggUt`, `rememberLoggUtValg`) – fra 21.12.2026 |

**Bruker modulen nå:** Symptomer (`symptomer-android/`), Mat (`mat-android/`) og 75 Hard (`hard75-android/`, fra 21.12.2026 – `settOppAppInfo()` i MainActivity.kt) fullt ut. Løft bruker bare `Feil.kt` (feilbanner, feillogg, KI-venting, logg ut-valget) fra 21.12.2026 – den har ellers egne kopier. Endringer her bygger bare Symptomer av seg selv; 75 Hard og Løft får dem med ved sitt neste bygg.
**Flyttes hit én om gangen:** Løft, Vaner – hver med eget bygg og egne funksjonstester, aldri alle samtidig.

Regler:
- En endring her bygger alle appene som bruker modulen. Kjør funksjonstestene for hver av dem før `main`.
- Ingen appspesifikke ting her (ingen `R`, ingen appens data). Det appen trenger å si, går gjennom `AppInfo`.
- Personvern: i helseapper setter appen `Skjul.iDenneAppen = true` og pakker innholdet i `SkjulForSkjermbilde`.
