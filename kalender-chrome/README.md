# Avsender og møterom (Chrome-utvidelse)

Til calendar.google.com. Viser ved Lagre hvem invitasjonen sendes fra (grønt = kasserer-adressen, oransje = en annen
kalenders group-adresse, med knapp som retter det), og en knapp «Book Møterom» over gjestelista. Knappen bytter til
hovedkalenderen hvis Møterom er valgt, og legger Møterom inn som gjest. Da blir kasserer-adressen avsender.

Tor valgte skisse B 11.12.2026.

## Installere
1. Last ned mappen (eller zip-fila fra chatten) og pakk den ut.
2. Åpne `chrome://extensions`, slå på «Utviklermodus» øverst til høyre.
3. «Last inn upakket» og velg mappen `kalender-chrome`.

## Første gang
Utvidelsen må vite adressen til Møterom-kalenderen. Trykk «Finn møterommet» i et møte (eller åpne Innstillinger →
Møterom selv). Utvidelsen leser adressen fra innstillingssiden og husker den. Kalendere med «rom» i navnet lagres.

## Ikke med ennå
- «Ledig 17–19» fra skissen. Det krever at utvidelsen logger inn i Google Kalender for å lese rommets opptatt-tider.
- Google endrer siden sin uten varsel. Finner utvidelsen ikke knappene, legger den merket og knappen øverst til høyre
  i stedet, og feil står i en boble nederst.
