# elisabeth-felles – felles kode for Elisabeths apper

Startet 21.12.2026 (Tor: «vurder en felles kodebase for hennes apper … spesielt for chat»).

Alle fem appene bruker modulen fullt ut fra 25.12.2026. Før lå dette som nesten like kopier i hver app:

| Fil | Hva |
|---|---|
| `Felles.kt` | `AppInfo` (navn, nøkkel, funksjon – settes i hver apps `MainActivity`), nettkall, `Konto` (innlogging), `Chat` (meldingene i `trening_meldinger`), `Skjul` (personvern i skjermbildet), angre-boblen |
| `ClaudeChat.kt` | Claude-knappen, chatten, skjermbildet og `SkjulForSkjermbilde` |
| `Ikonvalg.kt` | Tre tegnede forslag til app-ikon under et svar i chatten (23.12.2026).  |
| `Innlogging.kt` | Innlogging og nytt passord |
| `Oppdatering.kt`, `HvaErNytt.kt` | «Ny versjon er klar» og «Hva er nytt» |
| `SvarSjekk.kt` | Varsel når Claude har svart eller en ny versjon er klar |
| `Start.kt` | Den tomme appen som ligger klar når hun bestiller en ny: «Appen din lages nå» med stegene (23.12.2026). Virker bare når appen setter `AppInfo.tomApp` |
| `Tema.kt` | Creepy-cute, Søt goth, Mørk lime, Lyst og temaene fra Vaner (Kawaii, Halloween, Stjernehimmel, Mørk lilla, Grønn), pynt (flaggermus, skaller, hjerter). `FellesTema`: «Samme tema i alle appene» (`trening_data`, `app = 'felles'`), av til hun slår det på i en av appene; bryteren står i Mat (22.12.2026) |
| `Krasj.kt` | Krasjrapporter |
| `Feil.kt` | Feilbanner øverst (tjeneste, feilkode, «Prøv igjen») og `Feillogg` til `app_feil`, KI-venting (`KiVenter`, `KiFerdig`), logg ut-valget (`rememberLoggUt`, `rememberLoggUtValg`) – fra 21.12.2026 |

**Bruker modulen:** Vaner, Løft, 75 Hard, Symptomer, Mat og de nye appene (`e1` …). Hver app har `settOppAppInfo()` i `MainActivity.kt`, som også kalles fra
`Application`-klassen, så varsler og synk i bakgrunnen virker. Bare meldingene, dataene og det appen handler om, er hver apps egne.

Det som er spesielt for en app, styres med `AppInfo`:
- **Vaner:** egen meldingstabell (`meldingTabell`), krypterte innloggingsnøkler (`Hemmelig.kt`), ny konto med invitasjonskode (`nyKonto`), egne farger i `Tema.kt`.
- **Løft:** egne farger for de fire første temaene (`Tema.loft()`).

**Bilder fra Claude (25.12.2026):** ligger det et bilde (base64) i kolonnen `bilde` på en melding med `rolle = 'claude'`, vises det i chatten.

**Utgave i stillhet (25.12.2026):** `update vaner_oppsett set verdi = 'av' where nokkel = 'versjonsvarsel';` før utgaven legges ut. Da kommer det ikke noe varsel
på telefonen om den. Sett den til `på` igjen et døgn etter. Virker for utgaver som kommer etter 25.12.2026.

Endringer her bygger Symptomer, Mat og e1 av seg selv. Vaner, Løft og 75 Hard får dem ved sitt neste bygg.

Regler:
- En endring her bygger alle appene som bruker modulen. Kjør funksjonstestene for hver av dem før `main`.
- Ingen appspesifikke ting her (ingen `R`, ingen appens data). Det appen trenger å si, går gjennom `AppInfo`.
- Personvern: i helseapper setter appen `Skjul.iDenneAppen = true` og pakker innholdet i `SkjulForSkjermbilde`.
