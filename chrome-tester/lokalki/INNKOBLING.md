# Steg 4: Tors verktøy (Chrome) bruker Lokal KI

1. Kopier `utvidelse.mjs` ved siden av `tjeneste.mjs`.
2. I `tjeneste.mjs`, øverst: `import { lagUtvidelse } from './utvidelse.mjs';`
3. Rett foran `async function behandle(req, res) {` (etter at `Feil`, `json`, `lesKropp`, `oppstart`, `lastet` finnes):

        const utvidelse = lagUtvidelse({ port: PORT, rot: R, Feil, somFeil, oppstart, lesKropp, json, modeller: () => KATALOG,
          erNedlastet, bareInkognito, lastet, medModell, strom, samle, lastUt, loggFeil });

4. FØRSTE linje i `behandle` (må stå før `tilgang.kontroller`, som avviser fremmed Origin):

        if (await utvidelse(req, res)) return;

5. Start tjenesten på nytt. Test: retting på en YouTube-video med engelsk autoteksting.

Sjekk ved innkobling at navnene over finnes slik i den nyeste `tjeneste.mjs` (KATALOG, somFeil, lastUt, samle, strom).

Utvidelsens ID finnes automatisk i Chrome-profilen på PC-en (navnet «Tors verktøy»). Finnes den ikke: legg
`{"id":"<32 bokstaver>"}` i `R/utvidelse.json`.

Først NÅR dette virker: slå grenen `lokalki-utvidelse` i repoet inn i `main` (push dit publiserer til Chrome Web Store).

## Prøvd 27.12.2026
- Utvidelsen lastet i ekte Chromium mot `utvidelse.mjs` med liksom-tjeneste: liste, retting, slipp, gammel Ollama-adresse
  byttes; nettside, fremmed utvidelse, manglende hode, videresendt kall og fremmed vertsnavn avvises.
- Innkoblet i en KOPI av `tjeneste.mjs` (kl. 10:44) med LOKALKI_LIKSOM=1: svarer, og vanlig `/api/chat` er fortsatt
  stengt for utvidelsen.
- IKKE prøvd: ekte modell (schema og «think off»), at ID-en faktisk finnes i Tors Chrome-profil, ekte YouTube-video.
