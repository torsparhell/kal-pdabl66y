# Budsjett for Windows

Windows-utgaven av Budsjett (C#, WinUI 3). Den kan det samme som Mac-appen og ser ut som Brev for Windows.
**Appen er frosset etter lansering:** ikke endre den uten at Tor ber om det. **Unntak (Tor 26.12.2026):** til og med 3.1.2027 er den med i alt som endres i Budsjett på iPhone og Mac.

- `DESIGN.md`: Tors valg. Les «GJELDER NÅ» først.
- `PARITET.md`: alt appen skal kunne, hurtigtastene, talekommandoene og avvikene fra Mac.
- `../windows-felles/README.md`: vindu, oppdatering, stemme og innlogging, felles med de andre Windows-appene.

## Delene

| Mappe | Innhold |
|---|---|
| `Budsjett.Core` | Motoren: regning, kø, lagring, tolking av tale. Ingen skjerm |
| `Budsjett.Core.Tests` | Testene av motoren |
| `Budsjett.App` | Skjermene. `Sider/` har én fil per side, `Prove/` har prøvemodus |

## Bruk

- **Innlogging:** samme e-post og passord som i Gjøreliste. Bankene er koblet på serveren og følger kontoen.
- **X skjuler appen i systemkurven.** «Avslutt» ligger der.
- **BankID** åpnes i nettleseren. Når du er ferdig der, kommer appen fram igjen. Skjer det ikke, åpner du den selv, og kontoene hentes.
- **Uten nett**, eller når innloggingen er utløpt, vises de siste tallene. Endringer venter på PC-en og sendes når det går igjen, også om appen er lukket imens.
- Filene på PC-en er kryptert for Windows-brukeren.

## Bygge og prøve

```
dotnet build budsjett-windows/Budsjett.App -c Release -p:Platform=x64
dotnet test budsjett-windows/Budsjett.Core.Tests -c Release
```

Prøvemodus har oppdiktede tall, egen mappe (`%LOCALAPPDATA%\BudsjettProve`) og ingen kall på nettet:

```
Budsjett.exe --prove
Budsjett.exe --i-kurven --selvtest C:\sti\resultat.txt
Budsjett.exe --i-kurven --bilde alle C:\sti\mappe
Budsjett.exe --i-kurven --bilde budsjett C:\sti\bilde.jpg 720x800
```

`--bilde` og `--selvtest` er alltid prøve. Vinduet ligger utenfor skjermen, tar aldri tastaturet, og appen avslutter selv.
Navnene på sidene står i `Budsjett.App/Prove/Bilder.cs`. `--bilde innlogging` viser innloggingen.
