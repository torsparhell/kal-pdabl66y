# Gjøremål for Windows

Windows-utgaven av Gjøreliste (C#, WinUI 3). Den kan det samme som Mac-appen og ser ut som Brev for Windows.
**Appen er frosset etter lansering:** ikke endre den uten at Tor ber om det.

- `DESIGN.md`: Tors valg. Les «GJELDER NÅ» først.
- `PARITET.md`: alt appen kan, hurtigtastene, talekommandoene og avvikene fra Mac.
- `../windows-felles/README.md`: vindu, oppdatering, stemme og innlogging, felles med de andre Windows-appene.

## Delene

| Mappe | Innhold |
|---|---|
| `Gjoreliste.Core` | Motoren: oppgaver, poeng, kø, lagring, tale og reglene i pausespillene. Ingen skjerm |
| `Gjoreliste.Core.Tests` | Testene av motoren |
| `Gjoreliste.App` | Skjermene. `Skall.cs` er vinduet, `Topp.cs` toppen, `Listeside.cs` listene, `OppgaveSide.cs` oppgaven, `Prove/` prøvemodus |

## Bruk

- **Innlogging:** samme e-post og passord som i Gjøreliste på iPhone.
- **X skjuler appen i systemkurven.** «Avslutt» ligger der.
- **Uten nett** ligger endringene på PC-en og sendes når nettet er tilbake.
- **Varsler** med «Gjort» og «Ikke nå» kommer mens appen går, også fra kurven. Er appen avsluttet, kommer de ikke.
- **Lenken `gjoreliste://task/<id>`** åpner en oppgave og kan ikke gjøre noe annet. Den registreres bare av den installerte appen, for brukeren selv, og fjernes når appen avinstalleres.

## Bygge og prøve

```
dotnet build gjoreliste-windows/Gjoreliste.sln -c Release -p:Platform=x64
dotnet test gjoreliste-windows/Gjoreliste.Core.Tests -c Release
```

Prøvemodus har oppdiktede data i minnet, egen mappe (`%LOCALAPPDATA%\GjoremalProve`) og ingen kall på nettet:

```
Gjoremal.exe --prove
Gjoremal.exe --prove --side husarbeid
Gjoremal.exe --prove --i-kurven --bilde hoved C:\sti\bilde.jpg --bredde 720 --hoyde 800
```

`--bilde selvtest fil` prøver valg, kryss ved lukking, hjemmeting i møte og tale i den ekte skjermen, og skriver svarene til `fil.txt`.

`--bilde` krever `--prove` og `--i-kurven`. Vinduet ligger da utenfor skjermen, kan ikke bli det aktive, og appen avslutter selv.
Navnene på sidene står i `Gjoreliste.App/Prove/Bilder.cs`.
