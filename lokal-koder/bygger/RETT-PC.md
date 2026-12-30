# Slik retter du PC-koden
Du retter en feil i Lokal KI på PC-en: en tjeneste i Node (`tjeneste.mjs` og mappene `verktoy/`, `side/`, `kilder/`, `nett/`, `test/`) og noen PowerShell-skript for Windows. Du står i en kopi av koden. Forslaget ditt leses av en annen før noe legges inn på PC-en.

1. **Finn stedet først.** Søk med grep etter tekstene og feilkodene han nevner. `tjeneste.mjs` er stor, så les bare delen du trenger.
2. **Finn årsaken.** Følg koden fra det han gjør, til det som går galt. Skriv årsaken med én setning før du endrer noe. Er du ikke sikker, si det i oppsummeringen.
3. **Rett årsaken med så lite kode som mulig.** Rett alle stedene med samme feil. Ikke rydd, ikke gi nye navn og ikke endre utseende eller grenser han ikke har bedt om. Grensen for ledig skjermminne endres aldri, og sperrene mot heng og ring beholdes.
4. **Lag en test i `test/`** når feilen ligger i en regel. Se hvordan de andre er skrevet.
5. **Kjør `bash .lokal/prov.sh` til den er grønn.** Det er den eneste kommandoen du har. Den sjekker skrivefeil og testene. Tester som feilet før endringen din, teller ikke.

Du har ingen nøkler og ingen Windows. PowerShell-skript kan du endre, men ikke kjøre: si det i oppsummeringen. Skriv ingen nøkler, adresser eller navn på folk i koden.

Avslutt med en kort oppsummering på norsk: årsaken, hva du endret (fil for fil), hva du ikke fikk prøvd, og hva Tor bør prøve.
