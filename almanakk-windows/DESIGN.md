# Design: Almanakk for Windows

## GJELDER NÅ (26.12.2026)

Tor godkjente skissen 26.12.2026. Appen skal kunne det samme som på Mac, se ut som Brev for Windows i Magasin, og **fryses
etter lansering**: ikke endre noe her uten at Tor ber om det.

**Vinduet**
- Mørk lilla topp (#26215C), mørk flate under, Brevs blå på det som er valgt og på hovedknappene. Georgia i titler og grupper.
- Ingen venstremeny. Tittelen («Januar 2027») er menyen: liten kalender, kalendersett, spørreundersøkelser og kalenderne per konto.
- Øverst til høyre: «1 vakt endret i TPO» når det gjelder, «Se etter ny versjon», tannhjul, oppdater, Finn et tidspunkt, Ny hendelse, mikrofon.
- Linje to: forrige, I dag, neste, Dag, Uke, Måned, Liste. Til høyre settene med ikon og Bursdager. Under: søket.
- I et smalt vindu brytes knappene til ny linje. Ingenting forsvinner.
- Det som åpnes, fyller vinduet, med «← Januar» øverst til venstre. Esc gjør det samme. Kalenderen står der den sto.

**Måned**
- Seks uker synlige, ruller jevnt uten ende og stopper på en uke.
- En hendelse over flere dager er **ett sammenhengende bånd** med navnet én gang. Skissen viste ett felt per dag.
- Nattevakter ligger midt over midnatt. Slutten på en natt inn i ny uke er kort og skravert (kan velges i innstillingene).
- Får ikke alt plass, står det «5 til», som åpner dagen. Lange navn klippes rett av, aldri med prikker.
- Ett klikk åpner hendelsen, dobbeltklikk i tomt felt lager en ny, dagtallet åpner dagen. Dra for å flytte.
- Vakt endret i TPO har oransje ramme og trekant.

**Hendelsen**
- Rekkefølgen i skissen: tittel, tid, svar, sted, deltakere, vedlegg, så kalender, e-post og notat, og «Samme dag» nederst.
- Ingen reisetid. «Kart» åpner ruta i nettleseren.

**Deltakere får aldri noe uten at Tor velger det.** Valget kommer som en linje nederst, og knappene sier hele handlingen: «Flytt og
send oppdatering til deltakerne», «Flytt uten å sende», «Avbryt». Det gjelder også tale, angre og det som venter på nett. Tale kan
ikke sende invitasjoner; den åpner skjemaet utfylt.

**Ny hendelse:** Ctrl+N åpner hurtigfeltet, som viser tolkningen mens han skriver. Ctrl+Skift+N åpner skjemaet.
«Avbryt» forkaster, og lagrer aldri kladd.

**Stemme:** gjøres med en gang når det er sikkert, med «Hørte «…» · Angre» nederst. Er dagen en annen enn i dag, står den også. Mangler tiden,
eller kan den bety to ting, åpnes hurtigfeltet utfylt, og det står at ingenting er lagt inn. «Flytt», «slett» og «avlys» åpner hendelsen, men
endrer ingenting. Knappene gjør resten.

**Det som ikke er sendt:** en linje under søket sier hvor mange endringer som venter, og hvilke Google avviste («Prøv igjen», «Forkast»).
«Logg ut» sier hva som går tapt før noe tømmes.

**Systemkurven:** venstreklikk åpner panelet med hurtigfelt og de neste sju dagene. Høyreklikk gir menyen. X skjuler vinduet.

**Farger og ord:** aldri rødt om noe Tor skal gjøre, oransje i stedet. Aldri prikker i tekst. Alltid mørkt.

## Historikk

- 26.12.2026: Første utgave, etter Tors godkjente skisse.

## Koden ved innlogging (tofaktor, Tor 29.12.2026, godkjent)
Etter riktig e-post og passord, når kontoen har kode-app: «Skriv koden», «Fra Proton Authenticator», ett felt og «Tilbake», i det samme skjemaet. Sender av seg selv ved siste siffer. Feil kode: «Feil kode. Prøv igjen.» under feltet, og feltet tømmes. Kalenderen og endringene som venter røres ikke før koden er godtatt. Oppførselen er felles: `Kodefelt` i `windows-felles/Felles.App`. QR-koden settes opp i Gjøreliste på iPhone eller Mac.
- 30.12.2026: Appen setter ikke lenger «(digitalt)» i titlene, det gjør serveren (Tor kl. 14.40: «er i bruk og må fikses»).

- 30.12.2026 (Tor): «Se etter ny versjon» står på knapperaden i toppen, sammen med de andre knappene, aldri i Innstillinger. Lys ramme og tekst; fylt lys med mørk tekst når en ny versjon er klar, så den aldri går i ett med toppen.
