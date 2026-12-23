# Ny app til Elisabeth – oppskrift for Claude-chatten i Tors Chrome

Tor har fått varselet «En ny app til Elisabeth må opprettes». Han trenger bare å si ja til det Google Play krever.
**Spør ham ikke om hva appen er, og fortell det ikke.** Les aldri `elisabeth_onsker` eller chattene hennes: du trenger bare nøkkelen.

1. **Hvilken:** `select * from elisabeth_nye_apper_venter();` gir nøkkelen (`e1`), pakkenavnet og et nøytralt navn til Google Play (`App 1`).
2. **Skallet:** `python3 trening/ny-app/lag.py e1`. Push det på grenen `e1-test/start`, og vent til testene er grønne. Flett så til `main`. Da bygges `E1.aab`
   (release `e1-android`). Det lastes ikke opp av seg selv ennå.
3. **Google Play Console** (kontoen TorSparhell): Opprett app → navn `App 1`, norsk, app, gratis. Erklæringene og vilkårene godtar Tor selv.
   Intern testing → ny versjon → last opp `E1.aab` → rull ut. Legg til den samme testerlista som de andre appene hennes har.
   Gi tjenestekontoen som laster opp de andre appene, tilgang til denne. Kopier lenken testerne bruker (`https://play.google.com/apps/internaltest/…`).
4. **Automatisk opplasting på:** `gh variable set PLAY_E1 -b ja -R torsparhell/<repoet som bygger>`.
5. **Slipp ønsket løs:** `select elisabeth_ny_app_klar('e1', '<lenken>');`. Vakta starter byggejobben, som lager appen hun ba om. Når den er ute, får hun lenken i
   chatten der hun bestilte den. Send henne ingenting selv.

Navnet i Google Play kan byttes senere (Butikkoppføring), men pakkenavnet kan ikke.
Angre før punkt 5: slett `e1-android/` og workflowen. Bestillingen blir liggende.
Bygges appene fra `elisabeth-apper`, kjøres `lag.py` der, og `omkobling/synk.py` må ha med mappene `e<tall>-android`.
