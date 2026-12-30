# Handle (Android)

Den delte dagligvarelista for Android (Tor 21.12.2026, skisse 3A). Pakke `no.sparhell.handle`, workflow `.github/workflows/handle-android.yml`.

- **Installere og oppdatere:** fast lenke https://github.com/torsparhell/kal-pdabl66y/releases/download/handle-android/Handle.apk (signert med samme opplastingsnøkkel som de andre Android-appene).
- **Selve lista** (data, kø uten nett, skjermene) ligger i `felles/HandleAndroid/` og er den samme som Hjem for Android viser. Her ligger bare innloggingen (`Konto.kt`) og rammen (`MainActivity.kt`).
- **Data:** tabellen `hjem_liste` med `liste = 'handle'` og databasefunksjonen `handle_varer` – samme som iPhone, Mac og nettsidene.
- **Innlogging:** vises i hovedvinduet når den mangler. Går den ut etter at lista er hentet, blir lista stående med «Du er logget ut» og «Logg inn» øverst (som på iPhone). En konto som ikke er Tors, ser ingenting før den har fått merket for handlelista (policyen `handle_delt`, se `supabase/migrasjoner/2026-12-21-handle_varer.sql`). Ikke slått på for noen konto ennå.
- **Koden ved innlogging (tofaktor, 29.12.2026):** «Skriv koden» etter passordet når kontoen har kode-app. Koden er delt med Hjem for Android og ligger i `hjem-android/tofaktor/`.
- **Utseende:** Androids egne Material You-farger. Utseendet bestemmer Elisabeth – spør henne før noe endres.
- Skjermene: hovedlista (sirkel + vare, hvem som la den inn når det er den andre, «Pleier å kjøpe», Handlet og tannhjul øverst, «Ny vare» nederst), «Ny vare» (forslag, «Lagt til: …», Ferdig), «Handlet» og Innstillinger. Angre i boblen nederst, dra ned for å oppdatere, virker uten nett.
