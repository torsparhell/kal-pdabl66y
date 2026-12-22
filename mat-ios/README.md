# Mat – Tors matlogg (iPhone)

Startet 22.12.2026. Bundle-ID `no.sparhell.mat`, workflow `mat-ios.yml`. Elisabeths app er en egen (`mat-android/`).

- **Innlogging:** Gjøreliste-kontoen.
- **Data:** `mat_maltider` og `mat_profil` (bare Tor, RLS). Kopi på telefonen i `Application Support/mat/`. Bildene ligger bare på telefonen.
- **Tolking og oppslag:** Edge-funksjonen `mat` (`supabase/functions/mat`, deles med Elisabeths app). Claude finner matvarene og mengden, tallene kommer fra Matvaretabellen (`mat_matvarer`, oppdateres den 2. hver måned). Har ingen kilde varen, brukes Claudes anslag, merket «anslag».
- **Strekkoder:** egne skannede varer (`mat_varer`) → Kassalapp → Open Food Facts → bilde av næringstabellen. Kassalapp er av til hemmeligheten `KASSALAPP_KEY` ligger i Supabase.
- **Helse:** skriver kalorier og næring per måltid, leser vekta. Slås av i Innstillinger.
- **Løft:** Uka leser når øktene var. **Gjøreliste:** 5 poeng per måltid, høyst 15 per dag (trigger `mat_poeng`).
- **Kaloritallet i målene** kan ikke settes under 1500.
- **Regnereglene** (`Regler.swift`) prøves med `mat-ios/tester/kjor.sh`, som er sperre i bygget.
- Feillogg og krasjrapporter: `mat-tor` (`mat` er Elisabeths).
