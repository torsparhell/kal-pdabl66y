# Gjøremål for Windows: design

## GJELDER NÅ

Tor valgte skissen 26.12.2026. Appen er frosset etter lansering: ingen endringer uten at Tor ber om det.

**Uttrykk**
- Magasinstil som Brev for Windows: overskrifter i Georgia, resten i Segoe UI, mørk flate, ingen venstremeny.
- Farger: topp #04342C, topptekst #9FE1CB, aksent #1D9E75, lys grønn #5DCAA5, flate #1A1A1B, klart kort #10302A. Alle står i `Ui.cs`.
- Aldri rødt. Feil og miner er oransje.

**Hovedsiden, ovenfra**
1. Datolinje, tittel som er meny til alle sidene, tannhjul, oppdater, «Se etter ny versjon», «Claude», «Ny oppgave», mikrofon.
2. Stort poengtall, «N av M oppgaver», Hjemme-ringen, stripa. «Dagens strekning» kan velges i Innstillinger.
3. (Når målet er nådd, er «N av M oppgaver», stripa, strekningen og «+N andre» borte, som på Mac.) «+N andre», ajour-datoen og «Siden sist» til venstre. Oppvask, Klesvask, Søppel og Fontene til høyre. Blir det trangt, går «Siden sist» først, så kortes tekstene, og til slutt navnene på husarbeidet.
4. Søk i full bredde.
5. Dagens hjemmeting, så Gjøremål: «Handle N ting», det første kortet «Klar til å trykke», oppgavene, «Vis 5 til».

- Tall og husarbeid står bare på hovedsiden.
- Én rad er én oppgave: sirkel, tittel med frist i grått, poeng, «Ikke nå». Lange titler brytes, aldri «…».
- Poengtallet teller opp, «+N» spretter fram, og toppen blir lysegrønn med konfetti når dagsmålet er nådd. Er animasjoner slått av i Windows, står alt stille.

**En åpnet side**
- Fyller vinduet. Tilbake øverst til venstre og Esc går til samme sted i lista.
- Oppgaven: Gjort, Ikke nå, Gi til, «···» og mikrofon i toppen. Tittel med blyant, kilde og frist, notat, «Hjelp meg med denne» og «Si noe», så prioritet, prosjekt og resten på hver sin linje.

**Slik skal det føles**
- Det Claude har klart er en liten gave: grønn ring som spinner mens han jobber, et lite sprett når svaret er klart, to eller tre likestilte valg og alltid en vei ut.
- Aldri antallet i hele bunken, aldri tallene bak dagsmålet, aldri «forsinket».
- Ingen bokser som må trykkes bort. Feil står i banneret, og det som er gjort, kan angres i bobla.
- Talte kommandoer gjøres med en gang: «Hørte «hev prioriteten» · Angre». Lages det noe nytt, sier bobla hva: «Ny oppgave: «Ta med kvitteringen» · Angre». Forstår den ikke, sier den det og endrer ingenting.
- Alle handlinger har en synlig knapp. Høyreklikk og hurtigtaster kommer i tillegg.

## Valgt under byggingen

| Valg | Grunn |
|---|---|
| Datolinja har med datoen: «lørdag · 26. desember · i dag» | Skissen hadde bare måneden |
| Åtte oppgaver før «Vis 5 til» når innstillingen er tre | Samme regel som på Mac |
| Kapselen med poeng er fylt når prioriteten er hevet, og svakere når den er dempet | Som på Mac |
| «Prøvedata» i oransje ved datoen eller knappene | Bare i prøvemodus |

## Koden ved innlogging (tofaktor, Tor 29.12.2026, godkjent)
Etter riktig e-post og passord, når kontoen har kode-app: «Skriv koden», «Fra Proton Authenticator», ett felt og «Tilbake», i det samme skjemaet. Sender av seg selv ved siste siffer. Feil kode: «Feil kode. Prøv igjen.» under feltet, og feltet tømmes. Lista og endringene som venter røres ikke før koden er godtatt. Oppførselen er felles: `Kodefelt` i `windows-felles/Felles.App`. QR-koden settes opp i Gjøreliste på iPhone eller Mac.

- 30.12.2026 (Tor): «Se etter ny versjon» står på knapperaden i toppen, sammen med de andre knappene, aldri i Innstillinger. Lys ramme og tekst; fylt lys med mørk tekst når en ny versjon er klar, så den aldri går i ett med toppen.
