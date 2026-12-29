<!-- når: dato|frist|forfall|ferie|sesong|måned|beløp|sum|prosent|rente|poeng|teller|regel -->
## Datoer, tall og regler
- Skriv regelen med egne ord i en kommentar, og regn ett eksempel for hånd før du koder.
- «Skyver én dag» for hver dag i en periode betyr å telle alle dagene, ikke bare å hoppe forbi perioden.
- «Til og med» tar med dagen, «før» og «etter» gjør det ikke. Test begge endene.
- Prøv alltid: ingen verdi, null, én, akkurat på grensa, to perioder som overlapper, årsskifte, skuddår.
- Regneregler ligger i egne funksjoner uten skjerm, lagring eller dagens dato. Dagens dato er alltid en parameter.
- Penger regnes i øre som heltall, aldri desimaltall.
- Norsk sortering har æ, ø, å sist. Bruk Collator for nb.
