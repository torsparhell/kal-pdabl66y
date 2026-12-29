# Lokal koder (Tor 29.12.2026)
Får de lokale modellene på Visning til å bygge og rette apper, med faste steg og harde sperrer. Likt for alle modeller.

- **Kjør:** `node lokal-koder/kjor.mjs --prosjekt <mappe> --bestilling <fil> --modell <id>` (valgene står øverst i fila). Resultatet: `ut/rapport.md`.
- **Bestilling:** bruk `BESTILLING-MAL.md`. Regnede eksempler er viktigst; Claude foreslår dem, Tor sier riktig eller feil.
- **Tor godkjenner eksemplene først:** `--steg plan` lager `ut/eksempler.md`. Etter hans ja: samme kommando med `--fasit ut/fasit.json`.
- **Endre en app som finnes:** `--oppgave rett`. Bare utseendet: `--oppgave bilder`.
- **Rapporten har fire titler:** Ferdig og kontrollert · Bygget, men ikke ferdig kontrollert · Bygget, men med åpne feil · IKKE ferdig. Si aldri mer enn tittelen.
- **Ny modell:** én linje i `profiler.json`, og kjør småprøvene.
- **Ny regel:** bare når en feil har skjedd og et skript ikke kan stoppe den. Kan den sjekkes, legg den i `sjekk.mjs`. `REGLER.md` har høyst 15 regler, hvert kort høyst 10 linjer. Regler som ikke gir utslag i prøvene, skal ut.
- **Endrer du noe her:** `node lokal-koder/selvtest.mjs` og `node --test lokal-koder/prover/smaa.test.mjs` (gratis, sekunder), så prøvene: `prover/ko.json` på grenen `lokal-koder`. Svarene ligger på grenen `lokal-koder-svar`. iPhone-prøvene: `prover/ko-ios.json` på grenen `lokal-koder-ios`; de venter til PC-en er ledig.
- **Grenser:** ingen ekte data, nøkler eller nett. Modellen pusher aldri selv. Android bygges på PC-en, iPhone på MacBooken (`prover/abo-ios`, `prover/prosjekt-ios.json`). Mac-apper mangler ennå. Sperra mot farlig kode er et filter, ikke en mur.
