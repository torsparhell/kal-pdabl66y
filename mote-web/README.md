# Møter – artefakten

`artefakt.html` er kilden til artefakten «Møter» på claude.ai (claude.ai/artifact/EgYcfrGUB6pGZi5CY688ns). Den publiseres med Claude, ikke via GitHub Pages.

Artefakten skal ha de samme funksjonene som iPhone- og Mac-appen (Tor 2.12.2026): saksliste med standpunkt, notater, dokumenter, referat under saken og opptak knyttet til saken. Den bruker Supabase-koblingen «Supabase uten masing» og de samme tabellene (`mote_moter`, `mote_saker`, `mote_dokumenter`, `referat_sessions`).

Et opptak hører til en sak når det har `sak_id`, eller når det har en «SAK <nr>: <tittel>»-markering (fra «Vi er her» / «Ta opp denne saken»). Referatet deles per sak med linjer som starter med «Sak <nr> …» under PER SAK.

Publiser aldri artefakten mens Tor tar opp med den.

**Visning (Tor 2.12.2026):** Øverst i møtelista velger du Automatisk, Mobil eller Mac. Mac viser møtelista som sidemeny til venstre og møtet til høyre, som Mac-appen. Mobil viser én ting om gangen, som iPhone-appen. Automatisk velger Mac når vinduet er minst 900 punkter bredt. Valget huskes i nettleseren.

**Lik appen etter ombyggingen 12.12.2026:** Møtet har én topplinje («tid · sted · ta stilling: 3 av 7 gjenstår»), så sakslista og opptakene, og under dem Sammendrag, Forrige møte, Mine notater og Dokumenter. I saken står standpunktknappene, notatene og dokumentene øverst. «Program og saker» har bare «Ferdig»: endringer lagres av seg selv ca. 1 sekund etter siste endring og når arket lukkes, og et punkt som tas bort kan hentes tilbake med «Angre» i boblen nederst. Ikke publisert ennå – publiser `artefakt.html` når Tor ikke tar opp.

**Del notatene mine (12.12.2026):** knappen «Del notatene mine» øverst i møtet og en liten deleknapp ved «Mine notater» i saken deler ren tekst (delingsarket der det finnes, ellers kopieres teksten). Ikke publisert ennå.

**Endre møtet, arkiver og søk som finner alt (skisse 7 og 12, 12.12.2026):** «Endre møtet» øverst i møtet åpner et ark med Tittel, Organ, Tid og Sted som lagres av seg selv (bare «Ferdig»), og «Arkiver møtet» nederst. Et arkivert møte (`mote_moter.arkivert`) er ute av møtelista og «Ta stilling», men alt i det er beholdt; «Arkiverte møter» nederst i møtelista har «Hent tilbake». Søk viser seksjonene Møter, Saker, Mine notater, Dokumenter og Opptak og referat (`mote_sok` + `mote_sok_mer`). Ikke publisert ennå.

**Slett opptak (feiljakt gj-b29-09, Tor valgte B 12.12.2026):** knappen «Slett» ved «Lagre»/«Kopier alt» under transkripsjonen sletter opptaket som vises – med en gang, med «Angre» i boblen i 6 sekunder, som i appene. I databasen (`referat_sessions.deleted`) først når boblen er borte eller siden skjules; id-en huskes i nettleseren (`mote-opptak-slettet`) til serveren har tatt imot slettingen. Ikke publisert ennå.

**Feiljakt gammel kode (13.12.2026):** heldagsmøte pågår hele dagen (som i appene), og «Endre møtet» legger verdiene tilbake når lagringen feiler, så neste forsøk sender endringen. Ikke publisert ennå.

**Køen sperres ikke lenger av én rad (feiljakt 2026-12-22-fe-mote-1):** «Arkiver møtet» og endring av tid/«Hele dagen» sendes med riktig type (tidspunkt og ja/nei, ikke tekst). En rad databasen avviser for godt, legges til side i nettleseren (`mote-skrivko-avvist`, de 50 siste), vises i feilbanneret og lagres i `app_feil` – resten av køen (notater, standpunkt) går videre. Nett- og innloggingsfeil lar raden ligge og prøver igjen som før.

**Lageret i nettleseren (feiljakt 2026-12-22-yt-mote-10):** opptak som serveren alt har i samme utgave, lagres uten `raw`, `rawText` og `rawSum` (før lå hvert opptak der tre ganger, og grensa på ca. 5 MB ble nådd etter rundt ti lange opptak). Usendte opptak lagres hele. Mangler `raw` når noe skal sendes, henter `push()` originalen fra serveren først, så ingenting bygges om fra ren tekst. Møtenotatet skriver lageret ett sekund etter siste tegn og når siden skjules – teksten ligger i skrivekøen imens. Søket kjører de to spørringene samtidig. Svaret fra «Spør om saken» huskes per sak (`sakSvar`).

**Sakslista tegnes lettere (feiljakt 2026-12-22-yt-mote-11):** innholdet i en lukket sak lages først når saken åpnes (`innRamme`, `fyllSak`, `sakInn` i `visSaker`). Trenger ny kode noe inne i en sak, må saken være åpen (`apne.add(id)` før `visSaker()`), ellers finnes ikke elementet. Påbegynt spørsmål i «Spør om saken» huskes per sak (`sakSpor`).

**Like utgaver (22.12.2026):** «Ferdig forberedt» og «Merk som lest/ulest» går gjennom skrivekøen (`KO_LOV`, `KO_TYPE`: ja/nei). «Spør om møtet» (`sporMote`) og «Lag sammendrag på nytt» (`oppsummer`) bruker de samme Edge-kallene som appene. Filteret bygges av møtene (`fyllKat`) og lagres i `mote-kat` (`organ:<navn>` for ett organ). Referater fra flere opptak av samme sak hentes med `referater(k)`. Ikke publisert ennå.
