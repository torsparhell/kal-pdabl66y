# Bygget, men med åpne feil

24.5 minutter, 27 tester kjørt. Bygget av bit-qwen4-syn, kontrollert av bit-qwen4-syn.

## Åpne feil
- Bilde 1-rom.png: Ikonene i bunnmenyen er erstattet av bokstavforkortelsene «AA» og «GF», og Rom-fanen har ikke noe ikon i det hele tatt (Bunnmeny, midten og høyre fane (og venstre fane uten ikon))
- Bilde 2-rommet.png: Bunnmenyens ikoner vises som tekst/forkortelser («Rom», «AA», «GF») i stedet for tegnete ikoner; ser ut til å være ødelagte og viser meningsløse bokstavforkortelser (Bunnmeny nederst på skjermen)
- Bilde 3-oppgaven.png: «Tilbake»-knappen vises to ganger med tekst som renner sammen i samme knapp (Øverst til venstre i topplenjen)
- Bilde 3-oppgaven.png: Tittelen «Kjøkken» og «Rengjøre vask» ligger oppå hverandre og blirleserlig uklar (Toppmidten av topplenjen)
- Bilde 3-oppgaven.png: Teksten «Tørke benker» ligger oppå verdien «Rengjøre vask» i Navn-feltet (Første kort, Navn-feltet)
- Bilde 3-oppgaven.png: Grønn ✓-knapp dekker tekst i Navn-feltet og i Innsats-kortet (Høyre side av første og annet kort)
- Bilde 3-oppgaven.png: Grønne glidebanen trekker gjennom «Intervall»-etiketten, «7 dager» og +-knappene, så tekst og knapper blander seg (Første kort, Intervall-rad)
- Bilde 3-oppgaven.png: Statusteksten «Om N dager» er nesten helt dekket av «Lett»-brikken; bare endingen «…ver» skimtes (Andre kort, under Innsats-brikkene)
- Bilde 3-oppgaven.png: Fjerde «Hvem»-brikke er kuttet av utenfor høyre kant av skjermen og overlappes av en ✓-knapp (Tredje kort, øverste rad ytterst til høyre)
- Bilde 3-oppgaven.png: «Vaske oven» (avkortet navn) ligger oppå «Begge»-brikken og er kuttet (Tredje kort, venstre side)
- Bilde 3-oppgaven.png: «Om 40 dager» ligger oppå etiketten «Pause» slik at begge blir vanskelige å lese (Tredje kort, midten)
- Bilde 3-oppgaven.png: Motstridende statustekster samtidig på skjermen: «I morgen», «Om 40 dager» og «2 dager over» (Første, tredje kort og nederst i innholdet)
- Bilde 3-oppgaven.png: Stort tomt felt uten innhold under «2 dager over» ned til bunnmenyen (Nedre halvdel av skjermen)
- Bilde 3-oppgaven.png: Bunnmenyen viser merkelige forkortelser «Rom», «AA» og «GF» over/under etikettene «Rom», «Å gjøre» og «Grafer» – første fane har «Rom» to ganger og de to andre ser ut som manglende ikoner (Bunnmenyen nederst)
- Bilde 4-aa-gjore.png: Ikonene i bunnmenyen er erstattet av tekst: «Rom», «AA» og «GF» står over etikettene, slik at «AA» og «GF» blir rare tegn/forkortelser der ikon skulle vært, og «Rom» står dobbelt (Bunnmenyen, øverste rad i hver av de tre fanene)
- Bilde 5-grafer.png: Tittelen «desember 2026» ligger inntil/oppå venstre pil-knapp og bokstaven d blir delvis dekket av knappen (Øverst til venstre, overskriftsraden)
- Bilde 5-grafer.png: Alle søylene i «Per dag»-grafen har samme fulle høyde helt opp til toppen, så antall per dag kan ikke leses av; dessuten står søylene side om side i par med ulik fargerekkefølge (noen purpur–grønn, noen grønn–grønn, noen purpur–purpur) i stedet for stablet med Anna nederst (Grafen «Per dag», midten av skjermen)
- Bilde 6-rommet-moerkt.png: Ikonplassen i bunnmenyen viser bokstavtekst («Rom», «AA», «GF») i stedet for tegn/ikoner (Bunnmenyen, øverste linje i hver av de tre fanene)

## Ikke kontrollert
- Steget «krav» var slått av.
- Steget «fasit» var slått av.
- Steget «kontroll» var slått av.

## Endret
.../main/AndroidManifest.xml"                      |  0
.../main/java/no/sparhell/prove/Eksempel.kt"       |  0
.../main/java/no/sparhell/prove/Lager.kt"          |  0
.../main/java/no/sparhell/prove/MainActivity.kt"   | 24 +++++++++++++++-------
.../main/java/no/sparhell/prove/Modell.kt"         |  0
.../main/java/no/sparhell/prove/Regler.kt"         |  0
.../main/res/values/verdier.xml"                   |  0
.../test/java/no/sparhell/prove/LagerTest.kt"      |  0
.../test/java/no/sparhell/prove/ReglerTest.kt"     |  0
.../java/no/sparhell/prove/SkjermbilderTest.kt"    |  0
10 files changed, 17 insertions(+), 7 deletions(-)
