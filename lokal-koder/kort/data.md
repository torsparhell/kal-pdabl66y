<!-- når: lagre|lager|synk|kø|tjener|database|nett|supabase|slett|angre -->
## Lagring og synk
- Det brukeren gjør, vises og lagres med en gang. Så sendes det. Uten nett ligger det i kø og går aldri tapt.
- Send bare feltene som er endret, ellers overskriver to telefoner hverandre.
- Hver endring har en unik id laget på telefonen, så den kan sendes to ganger uten dobbel virkning.
- Angre setter tilbake akkurat det som var, også når endringen alt er sendt.
- Gamle lagrede data skal kunne leses av den nye versjonen. Nye felt får standardverdi. Lag en test med gammelt format.
- Ingen lagring eller nett på hovedtråden. Fang feil, og vis dem. Aldri en tom catch.
